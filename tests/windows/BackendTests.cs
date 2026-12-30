using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using Nyxuri.Windows;

// Runs only from a TempEnv. The only executable this test can start is itself.
internal static class BackendTests
{
    private const string PackageId = "Example.App";
    private const string StoreId = "Demo.Editor_1234567890abc!Main";
    private static readonly string Self = Assembly.GetExecutingAssembly().Location;
    private static readonly string Home = Path.GetDirectoryName(Self);
    private static readonly string FakeWinget = Path.Combine(Home, "winget.exe");

    private static void Check(bool value, string reason)
    {
        if (!value) throw new InvalidOperationException(reason);
    }

    private static void Shortcut(string path, string target, string arguments)
    {
        object shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell", true));
        object link = null;
        try
        {
            link = shell.GetType().InvokeMember("CreateShortcut", BindingFlags.InvokeMethod,
                                                null, shell, new object[] { path });
            link.GetType().InvokeMember("TargetPath", BindingFlags.SetProperty, null, link, new object[] { target });
            link.GetType().InvokeMember("Arguments", BindingFlags.SetProperty, null, link, new object[] { arguments });
            link.GetType().InvokeMember("Save", BindingFlags.InvokeMethod, null, link, null);
        }
        finally
        {
            if (link != null) Marshal.ReleaseComObject(link);
            Marshal.ReleaseComObject(shell);
        }
    }

    private static void TestPrograms()
    {
        string user = Directory.CreateDirectory(Path.Combine(Home, "user")).FullName;
        string common = Directory.CreateDirectory(Path.Combine(Home, "common")).FullName;
        string nested = Directory.CreateDirectory(Path.Combine(user, "常用工具")).FullName;
        string linkPath = Path.Combine(nested, "Editor.lnk");
        string explorer = Path.Combine(Home, "explorer.exe");
        File.Copy(Self, explorer);
        Shortcut(linkPath, Self, "--private-argument");
        Shortcut(Path.Combine(common, "Duplicate.lnk"), Self, "--private-argument");
        Shortcut(Path.Combine(common, "Profile.lnk"), Self, "--another-profile");
        Shortcut(Path.Combine(common, "Alias.lnk"), explorer, @"shell:AppsFolder\" + StoreId);
        Shortcut(Path.Combine(common, "Missing.lnk"), Path.Combine(Home, "gone.exe"), "");
        File.WriteAllText(Path.Combine(common, "Invalid.lnk"), "not a shortcut");
        File.WriteAllText(Path.Combine(common, "Never.url"), "not a program");
        bool packaged = false, includeStore = true;
        string opened = null;
        int opens = 0, images = 0;
        var programs = new Programs(user, common, add => {
            if (!includeStore) return false;
            add(StoreId, "Editor");
            add(StoreId, "Duplicate Store app");
            add(@"C:\Windows\cmd.exe", "Raw path");
            add(StoreId + " --help", "Command");
            add(StoreId + "\n", "Newline");
            return false;
        }, (target, store) => { opens++; opened = target; packaged = store; },
        path => { images++; return BackendNative.Icon(path); });

        var first = programs.Refresh();
        Check(first.apps.Length == 3 && first.warnings.Length == 0, "deduplication and broken links");
        Check(images == 0 && opens == 0, "enumeration has no activation or icon extraction");
        Check(first.sources.Length == 3 && !first.truncated, "source coverage");
        Check(first.apps.Count(x => x.name == "Editor") == 2, "same label, different targets");
        var editor = first.apps.Single(x => x.name == "Editor" && x.source == "desktop");
        var storeApp = first.apps.Single(x => x.source == "store");
        Check(editor.folder == "常用工具" && editor.keywords == Path.GetFileNameWithoutExtension(Self), "search metadata");
        string json = new JavaScriptSerializer().Serialize(first);
        Check(!json.Contains("private-argument") && !json.Contains(StoreId) && !json.Contains(".lnk") &&
              !json.Contains("Duplicate"), "private metadata is not serialized");
        Check(first.apps.Select(x => x.id).SequenceEqual(programs.Refresh().apps.Select(x => x.id)),
              "refresh must keep opaque IDs stable");

        includeStore = false;
        Check(programs.Refresh().apps.Any(x => x.name == "Alias"), "fallback shortcut while Store is absent");
        includeStore = true;
        Check(programs.Refresh().apps.All(x => x.name != "Alias"), "alias disappears when Store recovers");

        foreach (string input in new[] { null, "", linkPath, Self, StoreId, editor.id + "\n", "app-" + new string('x', 32) })
        {
            Check(programs.Launch(input).code == "invalid_id", "untrusted launch");
            Check(programs.Icon(input) == null, "untrusted icon lookup");
        }
        Check(opens == 0 && images == 0, "unknown tokens have no side effects");
        string png = programs.Icon(editor.id);
        Check(png != null && png.StartsWith("data:image/png;base64,"), "native shortcut icon");
        using (var memory = new MemoryStream(Convert.FromBase64String(png.Substring(png.IndexOf(',') + 1))))
        using (var icon = new Bitmap(memory))
            Check(icon.Size == new Size(64, 64), "bounded icon dimensions");
        Check(programs.Icon(editor.id) == png && images == 1, "icon cache");
        string profile = first.apps.Single(x => x.name == "Profile").id;
        Check(programs.Icon(profile) == png && images == 1, "ordinary executable icon shared by profiles");
        Check(programs.Launch(editor.id).ok && opened == linkPath && !packaged, "validated shortcut");
        var request = BackendNative.ShortcutRequest(opened);
        Check(request.FileName == linkPath && request.Arguments.Length == 0 &&
              request.Verb == "open" && request.UseShellExecute, "open the verified shortcut with no extra arguments");
        Check(programs.Launch(storeApp.id).ok && opened == StoreId && packaged, "validated package");
        File.Delete(linkPath);
        Shortcut(linkPath, Self, "--changed-after-discovery");
        Check(programs.Launch(editor.id).code == "stale" && opens == 2, "reject replaced shortcut");
        File.Delete(Path.Combine(common, "Duplicate.lnk"));
        programs.Refresh();
        Check(programs.Launch(editor.id).code == "invalid_id", "discard stale launch map");

        var noSources = new Programs("", "", add => { throw new IOException(); }, null, null).Refresh();
        Check(noSources.apps.Length == 0 && noSources.warnings.Length == 3, "source degradation");
    }

    private static void TestShellExecute()
    {
        string user = Directory.CreateDirectory(Path.Combine(Home, "Synthetic Menu")).FullName;
        string shared = Directory.CreateDirectory(Path.Combine(Home, "Synthetic Shared")).FullName;
        string directory = Path.Combine(Home, "Fixture Files");
        string exe = Path.Combine(directory, "Windowless Probe.exe");
        string token = Guid.NewGuid().ToString("N");
        string marker = Path.Combine(directory, token + ".done");
        File.WriteAllText(Path.Combine(directory, token + ".waiting"), "");
        string link = Path.Combine(user, "启动测试.lnk");
        Shortcut(link, exe, token);
        string target, arguments, working, icon;
        Check(BackendNative.ReadShortcut(link, out target, out arguments, out working, out icon) &&
              target == exe && arguments == token, "only the isolated windowless fixture may run");

        var programs = new Programs(user, shared, add => false, BackendNative.Activate, null);
        ProgramInfo selected = programs.Refresh().apps.Single();
        Check(programs.Launch(selected.id).ok, "ShellExecute accepted the verified shortcut");
        var timer = Stopwatch.StartNew();
        while (!File.Exists(marker) && timer.ElapsedMilliseconds < 30000) Thread.Sleep(10);
        Check(File.Exists(marker), "windowless fixture received its private challenge");
        // The launch API returns immediately. Reap the fixture before TempEnv
        // cleanup, even when this test is run on its own.
        try
        {
            using (var child = Process.GetProcessById(Int32.Parse(File.ReadAllText(marker))))
                Check(child.WaitForExit(10000), "fixture exit");
        }
        catch (ArgumentException) { } // Already exited.
    }

    private static void TestBounds()
    {
        string root = Directory.CreateDirectory(Path.Combine(Home, "empty")).FullName;
        int calls = 0;
        var programs = new Programs(root, root, add => {
            for (int i = 0; i < 4200; i++)
                add(StoreId + i, "Tool\u202e\ud800 " + i);
            return false;
        }, null, path => { Interlocked.Increment(ref calls); return "image"; });
        ProgramSnapshot snapshot = programs.Refresh();
        Check(snapshot.truncated && snapshot.warnings.Contains("truncated") && snapshot.apps.Length == 4096,
              "bounded snapshot");
        Check(snapshot.apps.All(a => !a.name.Contains("\u202e") && !a.name.Contains("\ud800")),
              "strip unsafe display controls, preserve valid names");
        string id = snapshot.apps[0].id;
        var readers = Enumerable.Range(0, 8).Select(n => new Thread(() => programs.Icon(id))).ToArray();
        foreach (Thread reader in readers) reader.Start();
        foreach (Thread reader in readers) Check(reader.Join(5000), "concurrent icon read");
        Check(calls == 1, "one request per icon");
        for (int i = 1; i <= 160; i++) programs.Icon(snapshot.apps[i].id);
        Check(calls == 161 && programs.Icon(id) == "image" && calls == 162, "bounded icon cache");
        snapshot.apps[0].id = "foreign";
        Check(programs.Icon("foreign") == null, "mutating a DTO cannot alter trusted keys");
    }

    private static string Row(string label, string id, string current, string update, string source)
    {
        int wide = label.Count(c => c >= 0x4e00 && c <= 0x9fff);
        return label.PadRight(30 - wide) + id.PadRight(28) +
            current.PadRight(current == "版本" ? 13 : 15) +
            update.PadRight(update == "可用" || update == "匹配" ? 13 : 15) + source + "\r\n";
    }

    private static string Table(bool chinese)
    {
        return "\r  -\r\u001b[?25l\r\n" +
               (chinese ? Row("名称", "ID", "版本", "可用", "源") : Row("Name", "Id", "Version", "Available", "Source")) +
               new string('-', 94) + "\r\n" +
               Row("Private machine label", PackageId, "1.2.0", "1.3.0", "winget") +
               Row("示例工具", "Other.App", "7.0", "", "winget") +
               Row("Missing.Package", "Other.App.More", "9", "", "winget") +
               Row("Editor", "name.case", "3.0", "", "winget");
    }

    private static PackageSnapshot Parse(string text)
    {
        return BackendPackageTable.Parse(new PackageSnapshot {
            available = true, code = "ok", items = new[] { PackageId, "Other.App", "Missing.Package", "Name.Case" }
                .Select(id => new PackageInfo { id = id, state = "unknown" }).ToArray()
        }, text);
    }

    private static void TestTable()
    {
        foreach (bool chinese in new[] { true, false })
        {
            var snapshot = Parse(Table(chinese));
            Check(snapshot.code == "ok" && snapshot.items[0].state == "update", "current and available");
            Check(snapshot.items[0].version == "1.2.0" && snapshot.items[0].availableVersion == "1.3.0", "versions");
            Check(snapshot.items[1].state == "installed", "CJK alignment");
            Check(snapshot.items[2].state == "absent" && snapshot.items[3].state == "absent",
                  "names, substrings and wrong case do not match");
            Check(!new JavaScriptSerializer().Serialize(snapshot).Contains("Private machine label"), "no raw list");
        }
        var shortTable = "Name      Id                 Version  Source\n------------------------------------------\n" +
                         "One       Example.App        1.0      winget\n";
        var noUpdate = Parse(shortTable);
        Check(noUpdate.code == "ok" && noUpdate.items[0].state == "installed" &&
              noUpdate.items[0].availableVersion == null, "optional available column");
        Check(Parse(shortTable.Replace("Source", "Available").Replace("winget", "2.0")).items[0].state == "update",
              "optional source column");
        var truncated = Parse(Table(false) + Row("Other", "Missing.Pack…", "1", "", "winget"));
        Check(truncated.truncated && truncated.code == "partial" && truncated.items[0].state == "update" &&
              truncated.items[2].state == "unknown", "partial output cannot prove absence");
        Check(Parse("").code == "unsupported_output", "empty response");
        Check(Parse(shortTable.Replace("Version", "Channel")).code == "unsupported_output",
              "reject unknown table schemas");
        Check(Parse(shortTable.Replace("Source", "Serial").Replace("winget", "123")).code == "unsupported_output",
              "an arbitrary number must not become an available version");
        var narrow = Parse("名称   ID           版本 可用\n----------------------------------\n" +
                           "工具…  Example.App  1.0  2.0\n" +
                           "编辑器 Missing.Pac… 1.0\n");
        Check(narrow.code == "partial" && narrow.truncated && narrow.items[0].state == "update" &&
              narrow.items[2].state == "unknown" && narrow.items[3].state == "absent",
              "truncated IDs never prove a match, other exact IDs survive");
        var wrongSource = Parse(shortTable.Replace("winget", "msstore"));
        Check(wrongSource.items[0].state == "unknown", "ignore foreign sources");
        var stale = Parse("尝试更新源失败: winget\n" + Table(true));
        Check(stale.code == "partial" && stale.items[0].state == "installed" &&
              stale.items[0].availableVersion == null && stale.items[2].state == "unknown",
              "stale cached source proves neither absence nor available upgrades");
        var clippedVersion = Parse(shortTable.Replace("1.0", "1.…"));
        Check(clippedVersion.truncated && clippedVersion.items[0].state == "installed" &&
              clippedVersion.items[0].version == null, "do not export clipped versions");
        var unknown = Parse(shortTable.Replace("1.0", "???"));
        Check(unknown.items[0].state == "installed" && unknown.items[0].version == null, "unknown version");
        Check(Parse("Unable to load source\n").items.All(x => x.state == "unknown"), "unrecognized response");
        Check(Parse(Table(false) + "broken row\n").items[2].state == "unknown", "bad row");
        var duplicate = Parse(Table(false) + Row("Other", PackageId, "0.9.0", "", "winget"));
        Check(duplicate.items[0].state == "update" && duplicate.items[0].version == null,
              "coinstalled versions are not guessed");
    }

    private static Process TestProcess(ProcessStartInfo request, string mode)
    {
        // This replacement is the only process launch in the fixture.
        request.FileName = Self;
        request.Arguments = "fixture-" + mode;
        request.CreateNoWindow = true;
        request.WorkingDirectory = Home;
        return Process.Start(request);
    }

    private static void TestPackages()
    {
        int runs = 0;
        string args = null, mode = null;
        var catalog = new[] { PackageId, "Notepad++.Notepad++", PackageId, "--bad", "Example.App\n", "A B.C" };
        var packages = new Packages(catalog, () => FakeWinget, request => {
            runs++;
            Check(request.FileName == FakeWinget && !request.UseShellExecute && !request.CreateNoWindow &&
                  request.Verb == "" && !request.RedirectStandardInput && !request.RedirectStandardOutput &&
                  !request.RedirectStandardError && request.WindowStyle == ProcessWindowStyle.Normal,
                  "installer must be visible, interactive and non-elevated");
            args = request.Arguments;
            return TestProcess(request, mode);
        }, 30000);
        foreach (var id in new[] { null, "", "example.app", "Other.App", "--bad", "Example.App\n",
                                   "A B.C", "Example.App --silent", "Example.App&whoami", Self })
            Check(packages.Start(id, "install").code == "invalid_id", "no foreign identifiers");
        foreach (var action in new[] { null, "", "uninstall", "upgrade --all", "Install", "install\n" })
            Check(packages.Start(PackageId, action).code == "invalid_action", "no foreign verbs");
        Check(packages.Preview("Other.App", "install") == null && packages.Preview(PackageId, "delete") == null,
              "no preview for rejected requests");
        Check(runs == 0, "invalid actions do not spawn processes");

        var missing = new Packages(catalog, () => null, null, 1);
        Check(missing.Start(PackageId, "install").code == "unavailable", "missing executable");
        var unavailable = missing.Query();
        Check(unavailable.items.Length == 2 && unavailable.items.All(x => x.state == "unknown") &&
              !unavailable.available, "missing executable is not absence");

        using (var finished = new ManualResetEventSlim())
        {
            PackageCompletion completion = null;
            packages.Finished += value => { completion = value; finished.Set(); };
            foreach (string action in new[] { "install", "upgrade" })
            {
                string id = action == "install" ? PackageId : "Notepad++.Notepad++";
                mode = action;
                string gate = Path.Combine(Home, "release-" + action);
                finished.Reset();
                Check(packages.Start(id, action).ok, "interactive request");
                try
                {
                    Check(args == action + " --id " + id + " --exact --source winget --interactive" +
                        (action == "install" ? " --no-upgrade" : ""), "fixed arguments");
                    Check(packages.Preview(id, action) == "winget " + args, "confirmation mirrors the executed arguments");
                    Check(packages.Start(id, action).code == "busy" && packages.Query().code == "busy",
                          "prevent concurrent WinGet operations");
                }
                finally { File.WriteAllText(gate, "ready"); }
                Check(finished.Wait(30000) && completion.id == id && completion.action == action,
                      "process completion");
                Check(action == "install" ? completion.code == "exit_ok" && completion.exitCode == 0
                      : completion.code == "exit_failed" && completion.exitCode == 9, "exit status");
            }
        }
        Check(runs == 2, "exactly one launch per request");
    }

    private static void TestQuery()
    {
        foreach (string mode in new[] { "list", "fail", "oversized", "timeout", "agreement", "offline",
                                        "missing-source", "warning" })
        {
            var packages = new Packages(new[] { PackageId }, () => FakeWinget, request => {
                Check(request.FileName == FakeWinget && !request.UseShellExecute && request.CreateNoWindow &&
                      request.Arguments == "list --source winget --disable-interactivity" &&
                      request.RedirectStandardInput && request.RedirectStandardOutput && request.RedirectStandardError,
                      "fixed read-only command shape");
                return TestProcess(request, mode);
            }, mode == "timeout" ? 100 : 30000);
            var result = packages.Query();
            string expected = mode == "fail" ? "query_failed" :
                              mode == "oversized" || mode == "warning" ? "partial" :
                              mode == "timeout" ? "timeout" :
                              mode == "agreement" ? "source_agreement" :
                              mode == "offline" || mode == "missing-source" ? "source_unavailable" : "ok";
            Check(result.available && result.code == expected, "query status: " + mode);
            string state = mode == "list" ? "update" : mode == "warning" ? "installed" : "unknown";
            Check(result.items[0].state == state, "fail closed: " + mode);
            Check(result.truncated == (mode == "oversized"), "bounded capture");
        }
    }

    private static string SearchHeader(bool chinese)
    {
        return (chinese ? Row("名称", "ID", "版本", "匹配", "源") : Row("Name", "Id", "Version", "Match", "Source"))
            + new string('-', 94) + "\r\n";
    }

    private static void TestSearchTables()
    {
        string valid = Row("编辑器", "Example.Editor", "4.8.2", "Tag: edit", "winget");
        string bad = Row("Clip…", "Example.Name", "1.0", "", "winget")
                   + Row("Broken", "Example.Prefix…", "1.0", "", "winget")
                   + Row("Broken", "Example.Version", "1.…", "", "winget")
                   + Row("Broken", "Example.Match", "1.0", "Tag: bro…", "winget")
                   + Row("Foreign", "Example.Other", "1.0", "", "msstore")
                   + Row("Invalid", "NoDot", "1.0", "", "winget")
                   + Row("Invalid", "Example.X -y", "1.0", "", "winget")
                   + Row("Invalid", "Example.Bad\u200bID", "1.0", "", "winget");
        foreach (bool chinese in new[] { true, false })
        {
            string header = SearchHeader(chinese);
            var result = BackendPackageTable.ParseSearch(header + valid + bad);
            Check(result.code == "partial" && result.items.Length == 1 &&
                  result.items[0].packageId == "Example.Editor" && result.items[0].name == "编辑器",
                  "only complete, aligned WinGet rows are choices");
            Check(BackendPackageTable.ParseSearch(header + valid + valid.ToUpperInvariant()
                  .Replace("WINGET", "winget")).items.Length == 0, "ambiguous duplicate identifiers");
            Check(BackendPackageTable.ParseSearch("source warning\n" + header + valid).items.Length == 0,
                  "no choices from stale sources");
        }
        Check(BackendPackageTable.ParseSearch(Table(true)).items.Length == 0, "list is not search");
        var narrow = BackendPackageTable.ParseSearch(
            "Name    Id              Version\n--------------------------------\n" +
            "Editor  Example.Editor  1.0\n");
        Check(narrow.code == "ok" && narrow.items.Length == 1, "match and source may be omitted");
        string many = SearchHeader(false);
        for (int i = 0; i < 31; i++) many += Row("App", "Example.Item" + i, "1", "", "winget");
        var limited = BackendPackageTable.ParseSearch(many);
        Check(limited.code == "partial" && limited.items.Length == 30, "result cap");
    }

    private static void TestSearch()
    {
        string mode = "search", requestText = null;
        int starts = 0;
        long seconds = 100;
        Packages packages = null;
        packages = new Packages(new[] { "Trusted.Catalog" }, () => FakeWinget, request => {
            starts++;
            requestText = request.Arguments;
            Check(request.FileName == FakeWinget && !request.UseShellExecute && request.Verb == "",
                  "trusted executable only");
            if (mode == "search-install")
            {
                Check(!request.CreateNoWindow && !request.RedirectStandardInput, "visible installation");
                return TestProcess(request, mode);
            }
            Check(request.CreateNoWindow && request.RedirectStandardInput && request.RedirectStandardOutput &&
                  request.RedirectStandardError, "noninteractive read");
            if (mode == "superseded")
                Check(packages.Search("new").code == "busy", "no concurrent search");
            return TestProcess(request, mode);
        }, 30000, () => seconds);
        foreach (string invalid in new[] { null, "", "  ", "-v", "  -x", "Editor --source custom", "\nname",
                                          "foo\tbar", "a\"b", "foo&bar", "a|b", "a/b", @"C:\x", "x\r",
                                          "winget install Example.Editor", "cmd.exe run", new string('x', 81) })
            Check(packages.Search(invalid).code == "invalid_query", "invalid input");
        Check(starts == 0, "rejected terms never spawn");
        var first = packages.Search("  Visual Studio Code  ");
        Check(first.code == "ok" && first.items.Length == 1, "search returns native choices");
        Check(requestText == "search --query \"Visual Studio Code\" --source winget --count 30 --disable-interactivity",
              "multiword term stays one argument");
        string old = first.items[0].id;
        Check(old.StartsWith("pkg-") && old.Length == 36 && first.items[0].packageId == "Example.Editor",
              "readable metadata, opaque authorization");
        Check(packages.PreviewSearch("Example.Editor") == null &&
              packages.StartSearch("Trusted.Catalog").code == "invalid_id" &&
              packages.Start("Example.Editor", "install").code == "invalid_id", "capabilities do not mix");
        first.items[0].packageId = "Other.Package";
        string command = "install --id Example.Editor --exact --source winget --interactive --no-upgrade";
        Check(packages.PreviewSearch(old) == "winget " + command, "private selection cannot be rewritten");
        string next = packages.Search("开发工具 C++").items.Single().id;
        Check(requestText == "search --query \"开发工具 C++\" --source winget --count 30 --disable-interactivity",
              "Unicode literal query");
        Check(next != old && packages.StartSearch(old).code == "invalid_id", "latest results only");
        seconds += 600;
        Check(packages.StartSearch(next).code == "invalid_id", "expired selection");
        old = packages.Search(".NET SDK").items.Single().id;
        mode = "empty";
        Check(packages.Search("nothing").code == "empty" && packages.PreviewSearch(old) == null,
              "failed or empty replacement revokes old choices");
        mode = "superseded";
        Check(packages.Search("stale").code == "busy", "in-flight stale response discarded");
        mode = "search";
        string token = packages.Search("7-Zip").items.Single().id;
        using (var finished = new ManualResetEventSlim())
        {
            PackageCompletion completion = null;
            packages.Finished += value => { completion = value; finished.Set(); };
            mode = "search-install";
            Check(packages.PreviewSearch(token) == "winget " + command && packages.StartSearch(token).ok,
                  "approved latest choice");
            Check(requestText == command && packages.StartSearch(token).code == "invalid_id",
                  "only an exact install, single use");
            Check(finished.Wait(30000) && completion.id == token && completion.action == "install" &&
                  completion.code == "exit_ok", "completion uses opaque ID");
        }
    }

    private static int Fixture(string mode)
    {
        if (mode == "timeout") { Thread.Sleep(15000); return 1; }
        if (mode == "install" || mode == "upgrade")
        {
            var watch = Stopwatch.StartNew();
            while (!File.Exists(Path.Combine(Home, "release-" + mode)))
            {
                if (watch.ElapsedMilliseconds > 30000) return 2;
                Thread.Sleep(10);
            }
            return mode == "install" ? 0 : 9;
        }
        if (mode == "search-install") return 0;
        if (mode == "empty") return unchecked((int)0x8A150014);
        Console.OutputEncoding = new UTF8Encoding(false);
        if (mode == "search" || mode == "superseded")
        {
            Console.Write(SearchHeader(true) + Row("示例编辑器", "Example.Editor", "1.0", "", "winget"));
            return 0;
        }
        if (mode == "warning") Console.Error.Write(new string('x', 200000));
        else Console.Error.Write("\r   /\r   |\r");
        // Even plausible stale output must not override a failed WinGet exit.
        Console.Write(Table(true));
        if (mode == "agreement") return unchecked((int)0x8A150046);
        if (mode == "offline") return unchecked((int)0x80072EE7);
        if (mode == "missing-source") return unchecked((int)0x8A150012);
        if (mode == "oversized") Console.Write(new string('x', 1100000));
        return mode == "fail" ? 5 : 0;
    }

    private static int Main(string[] args)
    {
        if (Environment.GetEnvironmentVariable("NYXURI_TEST_MODE") != "1" ||
            Environment.GetEnvironmentVariable("HOME") != Home || args.Length != 1) return 2;
        if (args[0].StartsWith("fixture-", StringComparison.Ordinal)) return Fixture(args[0].Substring(8));
        try
        {
            switch (args[0])
            {
                case "programs": TestPrograms(); break;
                case "bounds": TestBounds(); break;
                case "shell-execute": TestShellExecute(); break;
                case "search": TestSearch(); break;
                case "search-table": TestSearchTables(); break;
                case "table": TestTable(); break;
                case "packages": TestPackages(); break;
                case "query": TestQuery(); break;
                default: return 2;
            }
            Console.WriteLine("PASS " + args[0]);
            return 0;
        }
        catch (Exception e) { Console.Error.WriteLine(e); return 1; }
    }
}
