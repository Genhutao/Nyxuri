// Compiled against the real companion. Never launch user programs or change
// host registrations. All files live inside the Python test's TempEnv.
using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;

namespace Nyxuri.Windows
{
    internal static class CompanionTests
    {
        private static int count;
        private static void Check(bool pass, string caseName)
        {
            if (!pass) throw new Exception("Failed: " + caseName);
            count++;
        }

        private static bool Accept(string json)
        {
            int seq;
            string op, key;
            bool zh;
            return Bridge.Parse(json, out seq, out op, out key, out zh);
        }

        private static bool Accept(string op, string key)
        {
            return Accept(Bridge.Serialize(new { seq = 12, op = op, key = key, zh = true }));
        }

        private static void Protocol()
        {
            string id = new String('a', 32);
            Check(Accept("launch", "app-" + id), "app id");
            Check(Accept("forget", "exe-" + id), "portable id");
            Check(Accept("get", "pkg-" + id), "transient id");
            Check(Accept("search", "Visual Studio 代码"), "localized search");
            Check(Accept("install", "visual-studio-code"), "catalog id");
            Check(Accept("hotkey", "on"), "shortcut opt-in");
            Check(!Accept("hotkey", "ctrl+other"), "no keybinding injection");
            Check(!Accept("get", "Publisher.External"), "unapproved package");
            Check(!Accept("launch", @"C:\somewhere.exe"), "path");
            Check(!Accept("launch", "app-" + id + "\n"), "line break");
            Check(!Accept("forget", "app-" + id), "no system shortcut edit");
            Check(!Accept("search", "--interactive"), "option");
            Check(!Accept("search", "editor -i"), "trailing option");
            Check(!Accept("search", "query|shell"), "metacharacters");
            Check(!Accept("search", new String('a', 81)), "input bound");
            Check(!Accept("website", "https://example.org/"), "unapproved website");
            Check(!Accept("file", "apps"), "unknown command");
            Check(!Accept("ping", "extra"), "unexpected key");
            Check(!Accept("{\"seq\":1,\"op\":\"ping\",\"key\":\"\",\"zh\":true,\"x\":0}"), "unexpected field");
            Check(!Accept("{\"seq\":0,\"op\":\"ping\",\"key\":\"\",\"zh\":true}"), "nonpositive sequence");
            Check(!Accept("{\"seq\":1,\"op\":\"ping\",\"key\":\"\",\"zh\":1}"), "wrong type");
            Check(!Accept(new String('{', 513)) && !Accept("null"), "bounded json");
            const string origin = StudioWindow.Address;
            Check(StudioWindow.Trusted(origin, origin), "embedded page");
            Check(!StudioWindow.Trusted(origin, origin + "#frame"), "foreign document");
            Check(!StudioWindow.Trusted("file:///studio.html", origin), "foreign sender");
            const string blob = "blob:https://nyxuri.invalid/abcd";
            foreach (var name in new[] { "Nyxuri-Desktop.zip", "nyxuri-profile.json", "80-studio.toml",
                                          "Nyxuri-Style.json", "Nyxuri-Apps.json", "Nyxuri-Apps.txt", "Nyxuri-Spatial.png" })
                Check(StudioWindow.CanExport(blob, name), name);
            Check(StudioWindow.CanExport("data:image/webp;base64,YQ==", "nyxuri-vesper.webp"), "wallpaper");
            Check(!StudioWindow.CanExport("https://nyxuri.invalid/studio", "Nyxuri-Apps.json"), "remote file");
            Check(!StudioWindow.CanExport("blob:https://nyxuri.invalid.example/", "Nyxuri-Desktop.zip"), "secondary origin");
            Check(!StudioWindow.CanExport(blob, "nyxuri-profile.json.exe"), "wrong extension");
            Check(!StudioWindow.CanExport(blob, "other.png"), "only the spatial snapshot");
            Check(!StudioWindow.CanExport(blob, "Nyxuri-Spatial.png.exe"), "extra extension");
            Check(!StudioWindow.CanExport("data:image/png;base64,YQ==", "Nyxuri-Spatial.png"), "local blob only");
            Check(!StudioWindow.CanExport("blob:https://nyxuri.invalid.example/abcd", "Nyxuri-Spatial.png"), "PNG origin");
            Check(StudioWindow.ExportName(blob, "Nyxuri-Spatial (1).png") == "Nyxuri-Spatial.png", "PNG collision");
            Check(StudioWindow.ExportName(blob, "Nyxuri-Desktop (12).zip") == "Nyxuri-Desktop.zip", "ZIP collision");
            Check(StudioWindow.ExportName("https://nyxuri.invalid/", "Nyxuri-Spatial (1).png") == null, "collision origin");
            foreach (var invalid in new[] { "other (1).png", "Nyxuri-Spatial (1).png.exe", "Nyxuri-Spatial (01).png",
                                            "Nyxuri-Spatial (1) (2).png", "Nyxuri-Spatial (1).png\n", @"..\Nyxuri-Spatial (2).png" })
                Check(StudioWindow.ExportName(blob, invalid) == null, "unrecognized collision");
            string page;
            bool portable;
            Check(Desktop.Options(new string[0], out page, out portable) && page == "" && !portable, "default page");
            Check(Desktop.Options(new[] {"--apps", "--portable"}, out page, out portable) && page == "apps" && portable,
                  "portable start");
            Check(Desktop.Options(new[] {"--spatial"}, out page, out portable) && page == "spatial" && !portable,
                  "spatial overview");
            Check(Desktop.Options(new[] {"--portable", "--motion"}, out page, out portable) && page == "motion" && portable,
                  "portable motion preview");
            Check(!Desktop.Options(new[] {"--motion", "--spatial"}, out page, out portable), "multiple spatial destinations");
            Check(!Desktop.Options(new[] {"--motion=example"}, out page, out portable), "no freeform target");
            Check(!Desktop.Options(new[] {"--store", "--home"}, out page, out portable), "ambiguous page");
            Check(!Desktop.Options(new[] {"--portable", "some.exe"}, out page, out portable), "no paths");
        }

        private static void LocalPrograms(string root)
        {
            string index = Path.Combine(root, "programs.json");
            var a = Path.Combine(root, "绘画 Sample.exe");
            var b = Path.Combine(root, "other.exe");
            var bad = Path.Combine(root, "invalid.exe");
            File.Copy(Assembly.GetExecutingAssembly().Location, a);
            File.Copy(a, b);
            File.WriteAllText(bad, "MZ");
            int launches = 0;
            Action<string> callback = delegate(string path) {
                Check(path == a, "exact selected path");
                launches++;
            };
            var first = new PortablePrograms(root, callback);
            var second = new PortablePrograms(root, callback);
            Check(!first.Add(bad).ok, "invalid exe");
            Check(!first.Add(index).ok, "wrong extension");
            Check(!first.Add(@"\\network\share\test.exe").ok, "no network");
            Check(!first.Add(Path.GetFileName(a)).ok, "no relative path");
            Check(first.Add(a).ok && launches == 0, "adding never launches");
            var row = first.Entries().Single();
            Check(row.name == Path.GetFileNameWithoutExtension(a), "display name");
            Check(!Bridge.Serialize(row).Contains(root), "no file paths in web results");
            Check(first.Add(a).ok && first.Entries().Single().id == row.id, "stable duplicate");
            Check(second.Add(b).ok && first.Entries().Length == 2, "multi-window edit");
            Check(first.Launch(row.id).ok && launches == 1, "launch by id");
            File.AppendAllText(a, "changed", Encoding.ASCII);
            Check(first.Launch(row.id).code == "stale" && launches == 1, "stale item");
            Check(first.Icon(row.id) == null, "no icon extraction for stale item");
            Check(second.Forget(row.id).ok && File.Exists(a), "forget keeps file");
            Check(!first.Launch(row.id).ok && launches == 1, "old view cannot launch removed entry");
            Check(first.Entries().Length == 1, "rescan");
            Check(!Directory.GetFiles(root).Any(path => Path.GetFileName(path).StartsWith("programs.json.",
                StringComparison.OrdinalIgnoreCase)), "no temporary or lock files");
            const string broken = "[{\"id\":\"bad\"}]";
            File.WriteAllText(index, broken);
            var corrupted = new PortablePrograms(root, callback);
            Check(corrupted.Unreadable && !corrupted.Add(a).ok && !first.Forget(row.id).ok, "broken index preserved");
            Check(File.ReadAllText(index) == broken, "no overwrite after parse failure");
        }

        public static int Main(string[] args)
        {
            try
            {
                Check(args.Length == 0, "no parameters");
                Protocol();
                LocalPrograms(Environment.CurrentDirectory);
                Console.WriteLine("COMPANION PASS " + count);
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine("Check " + count + ": " + error.GetType().Name);
                Console.Error.WriteLine(error.Message);
                return 1;
            }
        }
    }
}
