using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Nyxuri.Windows
{
    public sealed class PackageInfo
    {
        public string id, state, version, availableVersion;
    }

    public sealed class PackageSnapshot
    {
        public bool available, truncated;
        public string code;
        public PackageInfo[] items;
    }

    public sealed class PackageCompletion
    {
        public string id, action, code;
        public int? exitCode;
    }

    public sealed class SearchEntry
    {
        public string id, name, packageId, version;
    }

    public sealed class SearchSnapshot
    {
        public string code;
        public SearchEntry[] items = new SearchEntry[0];
    }

    public sealed class Packages
    {
        private const int MaxCatalogSize = 512, MaxTermLength = 80;
        private const int SearchLifetimeSeconds = 10 * 60;
        private const int MaxOutputChars = 1024 * 1024;
        private static readonly Regex Identifier = new Regex(
            @"\A[A-Za-z0-9][A-Za-z0-9_+-]*(\.[A-Za-z0-9][A-Za-z0-9_+-]*)+\z",
            RegexOptions.CultureInvariant);
        private readonly List<string> ids = new List<string>();
        private readonly HashSet<string> allowed = new HashSet<string>(StringComparer.Ordinal);
        private readonly Func<string> findExecutable;
        private readonly Func<ProcessStartInfo, Process> run;
        private readonly int queryTimeout;
        private int busy;
        private readonly Func<long> seconds;
        private readonly object searchLock = new object();
        private Dictionary<string, string> results = new Dictionary<string, string>(StringComparer.Ordinal);
        private long generation, expires;

        public event Action<PackageCompletion> Finished;

        public Packages(IEnumerable<string> catalogIds)
            : this(catalogIds, BackendNative.WinGetPath, Process.Start, 45000) { }

        internal Packages(IEnumerable<string> catalogIds, Func<string> findExecutable,
                          Func<ProcessStartInfo, Process> run, int queryTimeout, Func<long> seconds = null)
        {
            this.findExecutable = findExecutable;
            this.run = run;
            this.queryTimeout = queryTimeout;
            this.seconds = seconds ?? (() => Stopwatch.GetTimestamp() / Stopwatch.Frequency);
            if (catalogIds == null) return;
            int count = 0;
            foreach (var id in catalogIds)
            {
                if (++count > MaxCatalogSize)
                    throw new ArgumentException("Package catalog exceeds 512 entries.");
                if (ValidId(id) && allowed.Add(id)) ids.Add(id);
            }
        }

        internal static bool ValidId(string id)
        {
            return !String.IsNullOrEmpty(id) && id.Length <= 128 && Identifier.IsMatch(id);
        }

        private string Locate()
        {
            try { return findExecutable(); }
            catch (Exception) { return null; }
        }

        private PackageSnapshot Empty(string code)
        {
            var items = new PackageInfo[ids.Count];
            for (int i = 0; i < items.Length; i++)
                items[i] = new PackageInfo { id = ids[i], state = "unknown" };
            return new PackageSnapshot { available = code != "unavailable", code = code, items = items };
        }

        // Read both pipes concurrently, bounding retained memory even for one
        // very long line. Never return raw output (installed names, paths) to JS.
        private sealed class Drain
        {
            private readonly Thread thread;
            internal bool Failed, Truncated;
            internal string Output;

            internal Drain(TextReader reader, int limit)
            {
                thread = new Thread(() => {
                    try
                    {
                        var text = new StringBuilder();
                        var chunk = new char[4096];
                        int n;
                        while ((n = reader.Read(chunk, 0, chunk.Length)) != 0)
                        {
                            int keep = Math.Min(n, limit - text.Length);
                            if (keep != n) Truncated = true;
                            if (keep > 0) text.Append(chunk, 0, keep);
                        }
                        Output = text.ToString();
                    }
                    catch (Exception) { Failed = true; }
                });
                thread.IsBackground = true;
                thread.Start();
            }

            internal bool Done() { return thread.Join(2000) && !Failed; }
        }

        // WinGet reports HRESULTs as signed process exit codes. Do not depend
        // on translated error messages, or infer absence from a failed query.
        // microsoft/winget-cli: doc/windows/package-manager/winget/returnCodes.md
        private static string Failure(int exitCode)
        {
            switch (unchecked((uint)exitCode))
            {
                case 0x8A150014: return "empty";
                case 0x8A150046: return "source_agreement";
                case 0x8A15000B: case 0x8A15000D: case 0x8A15000F:
                case 0x8A150012: case 0x8A150015: case 0x8A15001A:
                case 0x8A15003F: case 0x8A150045: case 0x8A15004B:
                case 0x80072EE2: case 0x80072EE7: case 0x80072EFD:
                case 0x80072EFE: case 0x80072F8F:
                    return "source_unavailable";
                default: return "query_failed";
            }
        }

        private string Read(string path, string arguments, out string text, out bool warning)
        {
            text = null;
            warning = false;
            var request = new ProcessStartInfo(path, arguments) {
                WorkingDirectory = Path.GetDirectoryName(path),
                UseShellExecute = false, CreateNoWindow = true,
                RedirectStandardOutput = true, RedirectStandardError = true, RedirectStandardInput = true,
                StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8
            };
            using (var process = run(request))
            {
                if (process == null) return "query_failed";
                try
                {
                    process.StandardInput.Close();
                    var stdout = new Drain(process.StandardOutput, MaxOutputChars);
                    var stderr = new Drain(process.StandardError, 8192);
                    if (!process.WaitForExit(queryTimeout)) return "timeout";
                    if (!stdout.Done() || !stderr.Done()) return "query_failed";
                    if (process.ExitCode != 0) return Failure(process.ExitCode);
                    if (stdout.Truncated) return "partial";
                    warning = stderr.Truncated || BackendPackageTable.HasWarning(stderr.Output);
                    text = stdout.Output;
                    return "ok";
                }
                finally
                {
                    // Only our own noninteractive read operation can time out.
                    if (!process.HasExited)
                    {
                        try { process.Kill(); process.WaitForExit(2000); }
                        catch (InvalidOperationException) { }
                    }
                }
            }
        }

        // The host calls Query only on an explicit user action. WinGet may
        // refresh its source. No license or source agreement is auto-accepted.
        public PackageSnapshot Query()
        {
            if (Interlocked.CompareExchange(ref busy, 1, 0) != 0) return Empty("busy");
            try
            {
                var path = Locate();
                if (String.IsNullOrEmpty(path)) return Empty("unavailable");
                if (ids.Count == 0) return Empty("ok");
                string text;
                bool warning;
                string code = Read(path, "list --source winget --disable-interactivity", out text, out warning);
                var result = Empty(code == "empty" ? "query_failed" : code);
                result.truncated = code == "partial";
                return code == "ok" ? BackendPackageTable.Parse(result, text, warning) : result;
            }
            catch (Exception) { return Empty("query_failed"); }
            finally { Interlocked.Exchange(ref busy, 0); }
        }

        private static bool ValidQuery(string value)
        {
            if (String.IsNullOrEmpty(value) || value[0] == '-' || value.Contains(" -"))
                return false;
            if (!Regex.IsMatch(value, @"\A[\p{L}\p{M}\p{Nd} ._+-]+\z") ||
                !Regex.IsMatch(value, @"[\p{L}\p{Nd}]")) return false;
            return !Regex.IsMatch(value, @"\.(exe|cmd|ps1|bat) +|\Awinget +(install|upgrade|uninstall|list|search|source|show|download|export|import)( |$)",
                                  RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        }

        public SearchSnapshot Search(string query)
        {
            long round;
            lock (searchLock)
            {
                // All new attempts invalidate old choices, including failed ones.
                round = ++generation;
                results.Clear();
            }
            string term = query == null || query.Length > MaxTermLength ? null : query.Trim(' ');
            if (!ValidQuery(term))
                return new SearchSnapshot { code = "invalid_query" };
            if (Interlocked.CompareExchange(ref busy, 1, 0) != 0)
                return new SearchSnapshot { code = "busy" };
            try
            {
                string path = Locate();
                if (String.IsNullOrEmpty(path)) return new SearchSnapshot { code = "unavailable" };
                // The bounded, validated term contains neither quotes nor backslashes.
                string args = "search --query \"" + term + "\" --source winget --count 30 --disable-interactivity";
                string text;
                bool warning;
                string code = Read(path, args, out text, out warning);
                if (code != "ok") return new SearchSnapshot { code = code };
                if (warning) return new SearchSnapshot { code = "query_failed" };
                SearchSnapshot snapshot = BackendPackageTable.ParseSearch(text);
                var next = new Dictionary<string, string>(StringComparer.Ordinal);
                foreach (var item in snapshot.items)
                {
                    item.id = "pkg-" + Guid.NewGuid().ToString("N");
                    next.Add(item.id, item.packageId);
                }
                lock (searchLock)
                {
                    if (generation != round) return new SearchSnapshot { code = "busy" };
                    results = next;
                    expires = seconds() + SearchLifetimeSeconds;
                }
                return snapshot;
            }
            catch (Exception) { return new SearchSnapshot { code = "query_failed" }; }
            finally { Interlocked.Exchange(ref busy, 0); }
        }

        // Never add dynamic search results to the persistent catalog. Only
        // the latest private mapping, not a package ID supplied by JS, can
        // authorize an installation. A started request consumes its token.
        private string SearchArguments(string id)
        {
            string package;
            if (id == null || id.Length != 36 || seconds() >= expires ||
                !results.TryGetValue(id, out package) || !ValidId(package)) return null;
            return Command(package, "install");
        }

        internal string PreviewSearch(string id)
        {
            lock (searchLock)
            {
                string args = SearchArguments(id);
                return args == null ? null : "winget " + args;
            }
        }

        public OperationResult StartSearch(string id)
        {
            lock (searchLock)
            {
                string args = SearchArguments(id);
                if (args == null) return new OperationResult("invalid_id");
                var result = StartRequest(id, "install", args);
                if (result.ok) results.Remove(id);
                return result;
            }
        }

        private void Observe(Process process, string id, string action)
        {
            var result = new PackageCompletion { id = id, action = action, code = "exit_unknown" };
            try
            {
                process.WaitForExit();
                result.exitCode = process.ExitCode;
                result.code = result.exitCode == 0 ? "exit_ok" : "exit_failed";
            }
            catch (Exception) { }
            finally
            {
                process.Dispose();
                Interlocked.Exchange(ref busy, 0);
            }

            Notify(result);
        }

        private void Notify(PackageCompletion result)
        {
            // Exit status describes WinGet, not the installed state. Refreshing
            // that state is a separate, explicitly requested list operation.
            var notify = Finished;
            if (notify != null)
            {
                try { notify(result); }
                catch (Exception) { } // The window may already have closed.
            }
        }

        private string Arguments(string id, string action)
        {
            if (!ValidId(id) || !allowed.Contains(id) || (action != "install" && action != "upgrade"))
                return null;
            return Command(id, action);
        }

        private static string Command(string id, string action)
        {
            return action + " --id " + id + " --exact --source winget --interactive" +
                   (action == "install" ? " --no-upgrade" : "");
        }

        internal string Preview(string id, string action)
        {
            string args = Arguments(id, action);
            return args == null ? null : "winget " + args;
        }

        // Trusted catalog, exact case-sensitive match, no shell or PATH lookup.
        public OperationResult Start(string id, string action)
        {
            string args = Arguments(id, action);
            if (args == null)
                return new OperationResult(action == "install" || action == "upgrade" ? "invalid_id" : "invalid_action");
            return StartRequest(id, action, args);
        }

        private OperationResult StartRequest(string id, string action, string args)
        {
            if (Interlocked.CompareExchange(ref busy, 1, 0) != 0) return new OperationResult("busy");
            Process process = null;
            bool observing = false;
            try
            {
                var path = Locate();
                if (String.IsNullOrEmpty(path)) return new OperationResult("unavailable");
                process = run(new ProcessStartInfo(path, args) {
                    WorkingDirectory = Path.GetDirectoryName(path), UseShellExecute = false,
                    CreateNoWindow = false, WindowStyle = ProcessWindowStyle.Normal
                });
                if (process == null) return new OperationResult("start_failed");
                observing = ThreadPool.QueueUserWorkItem(_ => Observe(process, id, action));
                return new OperationResult("started");
            }
            catch (Exception) { return new OperationResult(process == null ? "start_failed" : "started"); }
            finally
            {
                if (!observing)
                {
                    if (process != null)
                    {
                        process.Dispose();
                        Notify(new PackageCompletion { id = id, action = action, code = "exit_unknown" });
                    }
                    Interlocked.Exchange(ref busy, 0);
                }
            }
        }
    }
}
