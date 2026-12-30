using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace Nyxuri.Windows
{
    // Messages describe a small, closed set of UI actions. A message can
    // reference a live opaque program ID or a compiled catalog ID. Search accepts a
    // bounded phrase. Install never accepts package names, URLs or commands.
    internal sealed class Bridge : IDisposable
    {
        private sealed class App
        {
            public string id { get; set; }
            public string winget { get; set; }
            public string name { get; set; }
            public string website { get; set; }
        }
        private readonly Form window;
        private readonly Dictionary<string, App> catalog;
        private readonly string start;
        private readonly Action<object> send;
        private readonly Func<bool, bool> quickKey;
        private readonly Programs programs = new Programs();
        private readonly PortablePrograms personal;
        private readonly Packages packages;
        private readonly HashSet<string> pending = new HashSet<string>();
        private bool disposed, prompting;

        internal Bridge(Form owner, string path, string start, Action<object> send, Func<bool, bool> quickKey)
        {
            window = owner;
            this.start = start;
            this.send = send;
            this.quickKey = quickKey;
            personal = new PortablePrograms(path);
            var json = Encoding.UTF8.GetString(Desktop.Resource("apps.json"));
            catalog = new JavaScriptSerializer().Deserialize<App[]>(json).ToDictionary(a => a.id, StringComparer.Ordinal);
            packages = new Packages(catalog.Values.Select(a => a.winget).Where(id => !String.IsNullOrEmpty(id)));
            packages.Finished += Finished;
        }

        private void Finished(PackageCompletion completion)
        {
            if (!disposed) send(new { type = "finished", result = completion });
        }

        internal static string Serialize(object obj)
        {
            return new JavaScriptSerializer { MaxJsonLength = 8 * 1024 * 1024 }.Serialize(obj);
        }

        internal static bool Parse(string json, out int seq, out string op, out string key, out bool zh)
        {
            seq = 0; key = op = ""; zh = false;
            if (String.IsNullOrEmpty(json) || json.Length > 512) return false;
            Dictionary<string, object> msg;
            try
            {
                msg = new JavaScriptSerializer { RecursionLimit = 3 }
                    .Deserialize<Dictionary<string, object>>(json);
            }
            catch (Exception) { return false; }
            if (msg == null || msg.Count != 4 || !msg.ContainsKey("seq") || !msg.ContainsKey("op") ||
                !msg.ContainsKey("key") || !msg.ContainsKey("zh") || !(msg["seq"] is int) ||
                !(msg["op"] is string) || !(msg["key"] is string) || !(msg["zh"] is bool)) return false;
            seq = (int)msg["seq"];
            op = (string)msg["op"];
            key = (string)msg["key"];
            zh = (bool)msg["zh"];
            if (seq <= 0 || key.Length > 80) return false;
            switch (op)
            {
                case "ping": case "programs": case "packages": case "add":
                    return key == "";
                case "hotkey":
                    return key == "on" || key == "off";
                case "search":
                    return Regex.IsMatch(key, @"\A[\p{L}\p{N}._+][\p{L}\p{M}\p{N}._+ \-]*\z") &&
                           !key.Contains(" -");
                case "get":
                    return Regex.IsMatch(key, @"\Apkg-[a-f0-9]{32}\z");
                case "forget":
                    return Regex.IsMatch(key, @"\Aexe-[a-f0-9]{32}\z");
                case "icon": case "launch":
                    return Regex.IsMatch(key, @"\A(?:app|exe)-[a-f0-9]{32}\z");
                case "website": case "install": case "upgrade":
                    return Regex.IsMatch(key, @"\A[a-z0-9]+(?:-[a-z0-9]+)*\z");
                default: return false;
            }
        }

        internal async void Receive(string json)
        {
            int seq;
            string op, key;
            bool zh;
            if (disposed || !Parse(json, out seq, out op, out key, out zh)) return;
            string lockKey = op == "icon" ? op + key : op;
            if (pending.Count >= 16 || prompting || !pending.Add(lockKey))
            {
                send(new { seq, error = "busy" });
                return;
            }
            try
            {
                object result = await Invoke(op, key, zh);
                if (!disposed) send(new { seq, result });
            }
            catch (Exception)
            {
                if (!disposed) send(new { seq, error = "failed" });
            }
            finally { pending.Remove(lockKey); }
        }

        private async Task<object> Invoke(string op, string key, bool zh)
        {
            bool portable = key.StartsWith("exe-", StringComparison.Ordinal);
            switch (op)
            {
                case "ping": return new { version = 1, page = start };
                case "hotkey": return new { enabled = quickKey(key == "on") };
                case "programs":
                    return await Task.Run(() =>
                    {
                        var snapshot = programs.Refresh();
                        snapshot.apps = snapshot.apps.Concat(personal.Entries()).ToArray();
                        if (personal.Unreadable)
                            snapshot.warnings = snapshot.warnings.Concat(new[] { "unreadable" }).ToArray();
                        return snapshot;
                    });
                case "icon":
                    return await Task.Run(() => portable ? personal.Icon(key) : programs.Icon(key));
                case "launch":
                    return await Task.Run(() => portable ? personal.Launch(key) : programs.Launch(key));
                case "forget":
                    return await Task.Run(() => personal.Forget(key));
                case "add":
                    string selected;
                    prompting = true;
                    try
                    {
                        using (var open = new OpenFileDialog {
                            Title = zh ? "添加便携程序 · 仅添加入口，不会运行" : "Add a portable program without running it",
                            Filter = zh ? "本地 Windows 程序 (*.exe)|*.exe" : "Local Windows program (*.exe)|*.exe",
                            Multiselect = false, CheckFileExists = true, RestoreDirectory = true, DereferenceLinks = false
                        })
                        {
                            if (open.ShowDialog(window) != DialogResult.OK) return Rejected("cancelled");
                            selected = open.FileName;
                        }
                    }
                    finally { prompting = false; }
                    return await Task.Run(() => personal.Add(selected));
                case "packages":
                    return await Task.Run(() => packages.Query());
                case "search":
                    return await Task.Run(() => packages.Search(key));
                case "get":
                    string command = packages.PreviewSearch(key);
                    if (command == null) return Rejected("expired");
                    if (!Confirm(zh ? "安装此搜索结果" : "Install this search result", command, zh))
                        return Rejected("cancelled");
                    var outcome = await Task.Run(() => packages.StartSearch(key));
                    return outcome.code == "invalid_id" ? Rejected("expired") : outcome;
            }
            App app;
            if (!catalog.TryGetValue(key, out app)) return Rejected("invalid_id");
            if (op == "website")
            {
                Uri site;
                if (!Uri.TryCreate(app.website, UriKind.Absolute, out site) || site.Scheme != Uri.UriSchemeHttps ||
                    !String.IsNullOrEmpty(site.UserInfo)) return Rejected("invalid_id");
                Process.Start(new ProcessStartInfo(site.AbsoluteUri) { UseShellExecute = true });
                return new OperationResult { ok = true, code = "started" };
            }
            if ((op != "install" && op != "upgrade") || String.IsNullOrEmpty(app.winget))
                return Rejected("invalid_action");
            bool update = op == "upgrade";
            string title = zh ? (update ? "更新" : "安装") : (update ? "Update" : "Install");
            string preview = packages.Preview(app.winget, op);
            if (preview == null) return Rejected("invalid_id");
            if (!Confirm(title + " " + app.name, preview, zh)) return Rejected("cancelled");
            return await Task.Run(() => packages.Start(app.winget, op));
        }

        private bool Confirm(string title, string preview, bool zh)
        {
            string text = title + (zh ? "？" : "?") + "\n\n" +
                preview + "\n\n" +
                (zh ? "WinGet 将连接软件源。请在安装窗口中检查发布者、许可和权限。"
                    : "WinGet will contact its source. Review the publisher, license and permissions in the installer.");
            prompting = true;
            try
            {
                return MessageBox.Show(window, text, "Nyxuri · WinGet", MessageBoxButtons.OKCancel,
                                       MessageBoxIcon.Information, MessageBoxDefaultButton.Button2) == DialogResult.OK;
            }
            finally { prompting = false; }
        }

        private static OperationResult Rejected(string code)
        {
            return new OperationResult { ok = false, code = code };
        }

        public void Dispose()
        {
            disposed = true;
            packages.Finished -= Finished;
        }
    }
}
