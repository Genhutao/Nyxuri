using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Nyxuri.Windows
{
    public sealed class OperationResult
    {
        public bool ok;
        public string code;
        public OperationResult() { }
        internal OperationResult(string status) { ok = status == "started"; code = status; }
    }

    public sealed class ProgramInfo
    {
        public string id, name, source, folder, keywords;
        internal ProgramInfo Copy() { return (ProgramInfo)MemberwiseClone(); }
    }

    public sealed class ProgramSnapshot
    {
        public ProgramInfo[] apps;
        public string[] sources, warnings;
        public bool truncated;
    }

    // The only key accepted from the UI is an opaque ID in the current snapshot.
    // Neither a command line, a shortcut path nor an AUMID crosses the bridge.
    public sealed class Programs
    {
        private const int ScanLimitMs = 20000, MaxEntries = 4096, MaxLinks = 8192;
        private const int MaxLinkBytes = 1024 * 1024, MaxWorkers = 3;

        private sealed class Entry
        {
            internal ProgramInfo Info;
            internal string Location, Fingerprint, Target, Icon, StoreAlias;
            internal bool Packaged;
        }

        private sealed class Shortcut
        {
            internal string Path, Folder;
            internal volatile Entry Result;
        }

        private sealed class Scan
        {
            internal readonly Dictionary<string, Entry> Entries = new Dictionary<string, Entry>();
            internal readonly List<Shortcut> Links = new List<Shortcut>();
            internal readonly List<string> Sources = new List<string>();
            internal readonly List<string> Warnings = new List<string>();
            internal readonly Stopwatch Elapsed = Stopwatch.StartNew();
            internal int Remaining { get { return (int)Math.Max(0, ScanLimitMs - Elapsed.ElapsedMilliseconds); } }
            internal int Examined;
            internal bool Truncated;
        }

        private static readonly Regex StoreName = new Regex(
            @"\A[A-Za-z0-9][A-Za-z0-9.-]{2,49}_[A-Za-z0-9]{13}![A-Za-z0-9][A-Za-z0-9._-]{0,63}\z",
            RegexOptions.CultureInvariant);

        private readonly string user, common;
        private readonly Func<Action<string, string>, bool> readStore;
        private readonly Action<string, bool> activate;
        private readonly Func<string, string> image;
        private int storeBusy, linkWorkers;
        private readonly object refreshLock = new object(), sync = new object();
        private Dictionary<string, Entry> entries = new Dictionary<string, Entry>();
        private readonly Dictionary<string, Lazy<string>> icons = new Dictionary<string, Lazy<string>>();
        private readonly Queue<string> iconOrder = new Queue<string>();

        public Programs() : this(
            Environment.GetFolderPath(Environment.SpecialFolder.Programs),
            Environment.GetFolderPath(Environment.SpecialFolder.CommonPrograms),
            BackendNative.ReadStore, BackendNative.Activate, BackendNative.Icon) { }

        internal Programs(string userRoot, string sharedRoot, Func<Action<string, string>, bool> store,
                          Action<string, bool> launcher, Func<string, string> icons)
        {
            user = userRoot;
            common = sharedRoot;
            readStore = store;
            activate = launcher;
            image = icons;
        }

        internal static bool IsStoreId(string id)
        {
            return !String.IsNullOrEmpty(id) && id.Length <= 129 && StoreName.IsMatch(id);
        }

        private static string Label(string value, int limit)
        {
            if (String.IsNullOrEmpty(value)) return "";
            var result = new StringBuilder();
            for (int i = 0; i < value.Length && result.Length < limit; i++)
            {
                char c = value[i];
                if (Char.IsControl(c) || c == '\u061c' || c == '\u200e' || c == '\u200f' ||
                    (c >= '\u2028' && c <= '\u202e') || (c >= '\u2066' && c <= '\u2069')) continue;
                if (Char.IsSurrogate(c))
                {
                    if (result.Length + 2 <= limit && Char.IsSurrogatePair(value, i))
                        result.Append(c).Append(value[++i]);
                    continue;
                }
                result.Append(c);
            }
            return result.ToString().Trim();
        }

        private static string Id(string identity)
        {
            using (var sha = SHA256.Create())
            {
                var bytes = sha.ComputeHash(Encoding.UTF8.GetBytes(identity));
                return "app-" + BitConverter.ToString(bytes, 0, 16).Replace("-", "").ToLowerInvariant();
            }
        }

        private static string Fingerprint(Stream file)
        {
            using (var sha = SHA256.Create())
                return Convert.ToBase64String(sha.ComputeHash(file));
        }

        private static bool LocalPath(string path)
        {
            if (String.IsNullOrEmpty(path) || path.Length < 3 || path.Length > 259 ||
                path[1] != ':' || path[2] != '\\' || path.IndexOf(':', 2) >= 0)
                return false;
            var type = new DriveInfo(path.Substring(0, 3)).DriveType;
            return type == DriveType.Fixed || type == DriveType.Removable;
        }

        private static bool Plain(string path, bool directory)
        {
            if (!LocalPath(path)) return false;
            FileAttributes attr = File.GetAttributes(path);
            return (attr & FileAttributes.ReparsePoint) == 0 &&
                   ((attr & FileAttributes.Directory) != 0) == directory;
        }

        private static void AddStore(Scan scan, string id, string name)
        {
            if (!IsStoreId(id)) return;
            name = Label(name, 160);
            if (name.Length == 0) return;
            string key = Id("store:" + id.ToUpperInvariant());
            if (scan.Entries.ContainsKey(key)) return;
            if (scan.Entries.Count >= MaxEntries) { scan.Truncated = true; return; }
            scan.Entries.Add(key, new Entry {
                Packaged = true, Location = id, Icon = BackendNative.AppsFolder + "\\" + id,
                Info = new ProgramInfo { id = key, name = name, source = "store", folder = "",
                    keywords = id.Substring(0, id.IndexOf('_')).Replace('.', ' ') }
            });
        }

        private static Entry ReadShortcut(Shortcut link, Dictionary<string, Entry> previous)
        {
            string path = link.Path;
            if (!Plain(path, false)) return null;
            string target, arguments, working, icon, fingerprint;
            using (var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                if (file.Length < 1 || file.Length > MaxLinkBytes) return null;
                fingerprint = Fingerprint(file);
                Entry known;
                if (previous.TryGetValue(path, out known) && known.Fingerprint == fingerprint &&
                    File.Exists(known.Target)) return known;
                if (!BackendNative.ReadShortcut(path, out target, out arguments, out working, out icon))
                    return null;
            }
            if (!LocalPath(target) || !target.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                return null;
            target = Path.GetFullPath(target);
            if (!File.Exists(target)) return null;
            string name = Label(Path.GetFileNameWithoutExtension(path), 160);
            if (name.Length == 0) return null;
            string exe = Path.GetFileNameWithoutExtension(target), alias = null;
            // A packaged app may also have a desktop alias. Prefer its AUMID.
            if (String.Equals(exe, "explorer", StringComparison.OrdinalIgnoreCase))
            {
                const string prefix = @"shell:AppsFolder\";
                string command = arguments.Trim().Trim('"');
                if (command.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) &&
                    IsStoreId(command.Substring(prefix.Length)))
                    alias = Id("store:" + command.Substring(prefix.Length).ToUpperInvariant());
            }

            // Preserve separate profiles and working directories for the same executable.
            string key = Id("desktop:" + target.ToUpperInvariant() + "\0" + arguments + "\0" +
                            working.ToUpperInvariant());
            return new Entry {
                Location = path, Fingerprint = fingerprint, Target = target, StoreAlias = alias,
                Icon = LocalPath(icon) ? path : target,
                Info = new ProgramInfo { id = key, name = name, source = "desktop",
                    folder = Label(link.Folder.Replace("\\", " / "), 120), keywords = Label(exe, 120) }
            };
        }

        private void LoadShortcuts(Scan scan)
        {
            if (scan.Links.Count == 0) return;
            var previous = new Dictionary<string, Entry>(StringComparer.OrdinalIgnoreCase);
            foreach (Entry entry in entries.Values)
                if (!entry.Packaged) previous[entry.Location] = entry;

            // ShellLink is apartment-threaded. Bound concurrency and release
            // every COM object on its own STA before publishing the snapshot.
            int cursor = -1;
            ThreadStart read = () => {
                try
                {
                    while (scan.Remaining > 0)
                    {
                        int index = Interlocked.Increment(ref cursor);
                        if (index >= scan.Links.Count) return;
                        Shortcut link = scan.Links[index];
                        try { link.Result = ReadShortcut(link, previous); }
                        catch (Exception) { } // A broken link cannot invalidate a whole menu.
                    }
                }
                finally { Interlocked.Decrement(ref linkWorkers); }
            };
            // A stalled Shell extension can outlive this scan. Do not wait
            // indefinitely or create more and more threads on later refreshes.
            var workers = new List<Thread>();
            int count = Math.Min(MaxWorkers, 1 + scan.Links.Count / 32);
            for (int i = 0; i < count && Volatile.Read(ref linkWorkers) < MaxWorkers; i++)
            {
                var worker = new Thread(read) { IsBackground = true };
                worker.SetApartmentState(ApartmentState.STA);
                Interlocked.Increment(ref linkWorkers);
                try { worker.Start(); }
                catch { Interlocked.Decrement(ref linkWorkers); throw; }
                workers.Add(worker);
            }
            foreach (Thread worker in workers)
                if (!worker.Join(scan.Remaining)) scan.Truncated = true;
            if (cursor + 1 < scan.Links.Count) scan.Truncated = true;
        }

        private static void MergeShortcuts(Scan scan)
        {
            // Merge in discovery order, not completion order. User shortcuts
            // have priority over equivalent machine-wide entries.
            foreach (Shortcut link in scan.Links)
            {
                Entry entry = link.Result;
                if (entry == null || scan.Entries.ContainsKey(entry.Info.id)) continue;
                if (entry.StoreAlias != null && scan.Entries.ContainsKey(entry.StoreAlias)) continue;
                if (scan.Entries.Count >= MaxEntries) { scan.Truncated = true; break; }
                scan.Entries.Add(entry.Info.id, entry);
            }
        }

        private static void ReadMenu(Scan scan, string root, string source)
        {
            try
            {
                if (!Plain(root, true)) throw new DirectoryNotFoundException();
                root = Path.GetFullPath(root).TrimEnd('\\');
                var pending = new Queue<string>();
                pending.Enqueue(root);
                while (pending.Count > 0)
                {
                    string directory = pending.Dequeue();
                    if (directory.Length > 240) continue;
                    string folder = directory.Length == root.Length ? "" : directory.Substring(root.Length + 1);
                    try
                    {
                        foreach (string entry in Directory.EnumerateFileSystemEntries(directory))
                        {
                            if (++scan.Examined > MaxLinks || scan.Remaining <= 0)
                            {
                                scan.Truncated = true;
                                return;
                            }
                            try
                            {
                                if (entry.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase))
                                    scan.Links.Add(new Shortcut { Path = entry, Folder = folder });
                                else if (Plain(entry, true))
                                    pending.Enqueue(entry);
                            }
                            catch (Exception) { } // Ignore broken, blocked or disappearing shortcuts.
                        }
                    }
                    catch (IOException) { if (directory == root) throw; }
                    catch (UnauthorizedAccessException) { if (directory == root) throw; }
                }
                scan.Sources.Add(source);
            }
            catch (Exception) { scan.Warnings.Add(source + "_unavailable"); }
        }

        // The AppsFolder namespace and filesystem menus are independent.
        // A slow or unavailable namespace must not hide the desktop library.
        private Thread BeginStore(Scan store)
        {
            if (Interlocked.CompareExchange(ref storeBusy, 1, 0) != 0) return null;
            var worker = new Thread(() => {
                try
                {
                    store.Truncated = readStore((id, name) => AddStore(store, id, name)) || store.Truncated;
                    store.Sources.Add("store");
                }
                catch (Exception) { store.Warnings.Add("store_unavailable"); }
                finally { Interlocked.Exchange(ref storeBusy, 0); }
            }) { IsBackground = true };
            worker.SetApartmentState(ApartmentState.STA);
            worker.Start();
            return worker;
        }

        public ProgramSnapshot Refresh()
        {
            lock (refreshLock)
            {
                var scan = new Scan();
                var store = new Scan();
                var reader = BeginStore(store);
                ReadMenu(scan, user, "user");
                ReadMenu(scan, common, "common");
                LoadShortcuts(scan);
                if (reader != null && reader.Join(scan.Remaining))
                {
                    scan.Sources.AddRange(store.Sources);
                    scan.Warnings.AddRange(store.Warnings);
                    scan.Truncated |= store.Truncated;
                    foreach (var pair in store.Entries) scan.Entries.Add(pair.Key, pair.Value);
                }
                else scan.Warnings.Add("store_unavailable");
                MergeShortcuts(scan);
                if (scan.Truncated) scan.Warnings.Add("truncated");
                var apps = new List<ProgramInfo>();
                foreach (var entry in scan.Entries.Values) apps.Add(entry.Info.Copy());
                apps.Sort((a, b) => {
                    int order = StringComparer.CurrentCultureIgnoreCase.Compare(a.name, b.name);
                    return order == 0 ? StringComparer.Ordinal.Compare(a.id, b.id) : order;
                });
                lock (sync)
                {
                    entries = scan.Entries;
                    icons.Clear();
                    iconOrder.Clear();
                }
                return new ProgramSnapshot { apps = apps.ToArray(), sources = scan.Sources.ToArray(),
                    warnings = scan.Warnings.ToArray(), truncated = scan.Truncated };
            }
        }

        private bool Lookup(string id, out Entry entry)
        {
            entry = null;
            return id != null && id.Length == 36 && entries.TryGetValue(id, out entry);
        }

        // Hold a read lease through ShellExecute. A shortcut replaced or
        // rewritten after the snapshot needs a fresh scan and user selection.
        private static FileStream Verify(Entry entry)
        {
            if (!Plain(entry.Location, false) || !File.Exists(entry.Target)) return null;
            var file = new FileStream(entry.Location, FileMode.Open, FileAccess.Read, FileShare.Read);
            try
            {
                if (file.Length <= MaxLinkBytes && Fingerprint(file) == entry.Fingerprint)
                    return file;
            }
            catch { file.Dispose(); throw; }
            file.Dispose();
            return null;
        }

        private string ReadImage(Entry entry)
        {
            try
            {
                using (var file = entry.Packaged ? null : Verify(entry))
                {
                    if (!entry.Packaged && file == null) return null;
                    return image(entry.Icon);
                }
            }
            catch (Exception) { return null; }
        }

        public string Icon(string id)
        {
            Entry entry;
            Lazy<string> requested;
            lock (sync)
            {
                if (!Lookup(id, out entry)) return null;
                if (!icons.TryGetValue(entry.Icon, out requested))
                {
                    if (icons.Count >= 160) icons.Remove(iconOrder.Dequeue());
                    requested = new Lazy<string>(() => ReadImage(entry));
                    icons.Add(entry.Icon, requested);
                    iconOrder.Enqueue(entry.Icon);
                }
            }
            string result = requested.Value;
            lock (sync)
            {
                Entry current;
                return Lookup(id, out current) && current == entry ? result : null;
            }
        }

        public OperationResult Launch(string id)
        {
            Entry entry;
            lock (sync)
                if (!Lookup(id, out entry)) return new OperationResult("invalid_id");
            try
            {
                using (var file = entry.Packaged ? null : Verify(entry))
                {
                    if (!entry.Packaged && file == null) return new OperationResult("stale");
                    lock (sync)
                    {
                        Entry current;
                        if (!Lookup(id, out current) || current.Location != entry.Location ||
                            current.Fingerprint != entry.Fingerprint) return new OperationResult("stale");
                    }
                    activate(entry.Location, entry.Packaged);
                    return new OperationResult("started");
                }
            }
            catch (IOException) { return new OperationResult("stale"); }
            catch (Exception) { return new OperationResult("launch_failed"); }
        }
    }
}
