// Local companion for Studio. The only document the WebView can display is
// the page compiled into this assembly. No HTTP listener or JS host objects.
using System;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

[assembly: AssemblyTitle("Nyxuri")]
[assembly: AssemblyProduct("Nyxuri")]
[assembly: AssemblyDescription("Nyxuri · Studio & Apps")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace Nyxuri.Windows
{
    internal static class Desktop
    {
        internal static bool Chinese
        {
            get { return CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh"; }
        }

        [STAThread]
        private static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            string start;
            bool portable;
            if (!Options(args, out start, out portable))
            {
                MessageBox.Show("Nyxuri.exe [--apps | --home | --store | --spatial | --motion] [--portable]", "Nyxuri");
                return;
            }
            try
            {
                var root = portable ? Application.StartupPath :
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
                if (String.IsNullOrEmpty(root)) throw new IOException();
                var data = portable ? Path.Combine(root, "Nyxuri-Data") : Path.Combine(root, "Nyxuri", "Windows");
                if (portable)
                {
                    var disk = new DriveInfo(Path.GetPathRoot(root)).DriveType;
                    if ((disk != DriveType.Fixed && disk != DriveType.Removable) ||
                        (Directory.Exists(data) && (File.GetAttributes(data) & FileAttributes.ReparsePoint) != 0))
                        throw new IOException();
                }
                using (var shell = new StudioWindow(data, start, portable))
                    Application.Run(shell);
            }
            catch (Exception error)
            {
                StartupError(error);
            }
        }

        internal static bool Options(string[] args, out string start, out bool portable)
        {
            start = "";
            portable = false;
            foreach (string arg in args)
            {
                if (arg == "--portable" && !portable) portable = true;
                else if (start == "" && (arg == "--store" || arg == "--home" || arg == "--apps" ||
                                         arg == "--spatial" || arg == "--motion"))
                    start = arg.Substring(2);
                else return false;
            }
            return true;
        }

        internal static void StartupError(Exception error)
        {
            string text = Chinese
                ? "无法打开 Nyxuri。请完整解压 Windows 包，检查 WebView2 运行时和本地数据目录的写入权限。"
                  + "\n\n也可以双击同目录的 Nyxuri-Studio.html 使用离线设计和程序目录。"
                : "Unable to open Nyxuri. Extract the entire Windows package and check the WebView2 Runtime and local data permissions."
                  + "\n\nOpen Nyxuri-Studio.html in the same folder for offline design and the app catalog.";
            MessageBox.Show(text + "\n\n" + error.GetType().Name, "Nyxuri", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }

        internal static byte[] Resource(string name)
        {
            using (var stream = typeof(Desktop).Assembly.GetManifestResourceStream(name))
            using (var buffer = new MemoryStream())
            {
                if (stream == null) throw new InvalidDataException(name);
                stream.CopyTo(buffer);
                return buffer.ToArray();
            }
        }
    }

    internal sealed class StudioWindow : Form
    {
        internal const string Address = "https://nyxuri.invalid/studio";
        private readonly byte[] html = Desktop.Resource("studio.html");
        private readonly string dataPath;
        private readonly string start;
        private readonly bool portable;
        private readonly Func<string, string> selectExport;
        private readonly WebView2 browser = new WebView2();
        private readonly Label loading = new Label();
        private const int QuickId = 0x4e59;
        private bool quickEnabled;
        private Bridge bridge;
        private bool ready;
        private bool disposed;
        internal CoreWebView2 Web { get { return browser.CoreWebView2; } }

        internal StudioWindow(string dataPath, string start, bool portable = false, Func<string, string> selectExport = null)
        {
            this.dataPath = dataPath;
            this.start = start;
            this.portable = portable;
            this.selectExport = selectExport ?? PickExport;
            Text = "Nyxuri" + (portable ? (Desktop.Chinese ? " · 便携模式" : " · Portable") : "");
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            AutoScaleMode = AutoScaleMode.Dpi;
            AutoScaleDimensions = new SizeF(96, 96);
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(245, 246, 250);
            MinimumSize = new Size(360, 360);
            var work = Screen.FromPoint(Cursor.Position).WorkingArea;
            using (Graphics g = CreateGraphics())
            {
                var scale = g.DpiX / 96;
                Size = new Size(Math.Min(work.Width, (int)(1350 * scale)),
                                Math.Min(work.Height, (int)(900 * scale)));
            }
            browser.Dock = DockStyle.Fill;
            browser.DefaultBackgroundColor = BackColor;
            Controls.Add(browser);
            loading.Dock = DockStyle.Fill;
            loading.Text = Desktop.Chinese ? "Nyxuri  ·  正在打开本机界面…" : "Nyxuri  ·  Opening the local interface…";
            loading.TextAlign = ContentAlignment.MiddleCenter;
            loading.ForeColor = Color.FromArgb(68, 75, 158);
            loading.Font = new Font("Segoe UI", 13, FontStyle.Regular);
            Controls.Add(loading);
            loading.BringToFront();
        }

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool RegisterHotKey(IntPtr window, int id, uint modifiers, uint key);
        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool UnregisterHotKey(IntPtr window, int id);

        // Opt-in, scoped to this window's lifetime. No hooks, background
        // service, startup registration or system keyboard settings.
        internal bool SetQuickKey(bool enabled)
        {
            if (enabled == quickEnabled) return quickEnabled;
            if (enabled) quickEnabled = RegisterHotKey(Handle, QuickId, 0x4003, (uint)Keys.Space);
            else if (UnregisterHotKey(Handle, QuickId)) quickEnabled = false;
            return quickEnabled;
        }

        protected override void WndProc(ref Message message)
        {
            if (message.Msg == 0x0312 && message.WParam.ToInt32() == QuickId &&
                quickEnabled && ready && Enabled && !disposed)
            {
                if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
                Activate();
                browser.Focus();
                Post(new { type = "quick" });
                return;
            }
            base.WndProc(ref message);
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            try { await Initialize(); }
            catch (Exception error)
            {
                if (disposed) return;
                Desktop.StartupError(error);
                Close();
            }
        }

        internal async Task Initialize()
        {
            Directory.CreateDirectory(dataPath);
            var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(dataPath, "WebView2"));
            if (disposed) return;
            await browser.EnsureCoreWebView2Async(env);
            if (disposed) return;
            CoreWebView2 web = Web;
            var s = web.Settings;
            s.AreHostObjectsAllowed = false;
            s.AreDefaultScriptDialogsEnabled = false;
            s.IsWebMessageEnabled = true;
            s.AreDevToolsEnabled = false;
            s.IsBuiltInErrorPageEnabled = false;
            s.IsStatusBarEnabled = false;
            s.IsPasswordAutosaveEnabled = false;
            s.IsGeneralAutofillEnabled = false;
            bridge = new Bridge(this, dataPath, start, Post, SetQuickKey);

            web.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All);
            web.WebResourceRequested += (sender, args) =>
            {
                bool page = args.ResourceContext == CoreWebView2WebResourceContext.Document &&
                    args.Request.Method == "GET" && args.Request.Uri == Address;
                args.Response = page
                    ? env.CreateWebResourceResponse(new MemoryStream(html, false), 200, "OK",
                        "Content-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\n" +
                        "X-Content-Type-Options: nosniff\r\nContent-Security-Policy: frame-ancestors 'none'")
                    : env.CreateWebResourceResponse(null, 403, "Forbidden", "Cache-Control: no-store");
            };
            web.NavigationStarting += (sender, args) =>
            {
                if (args.Uri != Address) args.Cancel = true;
                else ready = false;
            };
            web.FrameNavigationStarting += (sender, args) => args.Cancel = true;
            web.NavigationCompleted += (sender, args) =>
            {
                if (disposed) return;
                if (!args.IsSuccess)
                {
                    var status = args.WebErrorStatus;
                    if (!ready && status != CoreWebView2WebErrorStatus.OperationCanceled)
                        BeginInvoke(new Action(() =>
                        {
                            if (disposed || ready) return;
                            Desktop.StartupError(new IOException(status.ToString()));
                            Close();
                        }));
                    return;
                }
                if (web.Source != Address) return;
                ready = true;
                loading.Visible = false;
                Post(new { type = "ready", page = start, hotkey = quickEnabled, portable = portable });
                browser.Focus();
            };
            web.NewWindowRequested += (sender, args) => args.Handled = true;
            web.PermissionRequested += (sender, args) =>
            {
                // Chromium otherwise drops the second export from a page.
                // Every one still goes through CanExport and a native picker.
                bool export = ready && !disposed && web.Source == Address &&
                    (args.Uri == Address || args.Uri == "https://nyxuri.invalid/") &&
                    args.PermissionKind == CoreWebView2PermissionKind.MultipleAutomaticDownloads;
                args.SavesInProfile = false;
                args.State = export ? CoreWebView2PermissionState.Allow : CoreWebView2PermissionState.Deny;
            };
            // Exports originate inside Studio. Let the user choose a file each
            // time rather than creating files from browser-supplied paths.
            web.DownloadStarting += OnDownload;
            web.WebMessageReceived += (sender, args) =>
            {
                if (!ready || !Trusted(args.Source, web.Source)) return;
                string request = args.WebMessageAsJson;
                // Native dialogs must not re-enter the WebView event handler.
                BeginInvoke(new Action(() =>
                {
                    if (!disposed && ready && web.Source == Address) bridge.Receive(request);
                }));
            };
            web.ProcessFailed += (sender, args) =>
            {
                if (args.ProcessFailedKind != CoreWebView2ProcessFailedKind.RenderProcessExited || disposed) return;
                ready = false;
                BeginInvoke(new Action(() =>
                {
                    if (!disposed && MessageBox.Show(this,
                        Desktop.Chinese ? "窗口已经停止响应。重新打开吗？" : "The renderer stopped. Reload the window?",
                        "Nyxuri", MessageBoxButtons.RetryCancel, MessageBoxIcon.Warning) == DialogResult.Retry)
                        web.Navigate(Address);
                }));
            };
            web.Navigate(Address);
        }

        internal static bool Trusted(string source, string document)
        {
            return String.Equals(Address, source, StringComparison.Ordinal) &&
                   String.Equals(Address, document, StringComparison.Ordinal);
        }

        internal static bool CanExport(string uri, string name)
        {
            if (String.IsNullOrEmpty(uri) || String.IsNullOrEmpty(name)) return false;
            if (name == "nyxuri-vesper.webp" || name == "nyxuri-dawn.webp" || name == "nyxuri-valley.webp")
                return uri.StartsWith("data:image/webp;base64,", StringComparison.Ordinal)
                    || uri.StartsWith("blob:https://nyxuri.invalid/", StringComparison.Ordinal);
            if (!uri.StartsWith("blob:https://nyxuri.invalid/", StringComparison.Ordinal)) return false;
            return name == "Nyxuri-Desktop.zip" || name == "nyxuri-profile.json" || name == "80-studio.toml" ||
                   name == "Nyxuri-Style.json" || name == "Nyxuri-Apps.json" || name == "Nyxuri-Apps.txt" ||
                   name == "Nyxuri-Spatial.png";
        }

        internal static string ExportName(string uri, string suggested)
        {
            if (String.IsNullOrEmpty(suggested)) return null;
            // If Downloads already contains the file, WebView2 appends " (1)"
            // before raising DownloadStarting. The picker still gets a fixed
            // allowlisted name, never a browser-supplied destination.
            string name = Regex.Replace(suggested, @" \([1-9][0-9]{0,2}\)(?=\.[a-z]+\z)", "");
            return CanExport(uri, name) ? name : null;
        }

        private string PickExport(string name)
        {
            string ext = Path.GetExtension(name).ToLowerInvariant();
            using (var picker = new SaveFileDialog {
                FileName = name, Filter = ext + "|*" + ext, DefaultExt = ext.TrimStart('.'),
                AddExtension = true, OverwritePrompt = true, RestoreDirectory = true
            })
            {
                if (picker.ShowDialog(this) != DialogResult.OK) return null;
                if (String.Equals(ext, Path.GetExtension(picker.FileName), StringComparison.OrdinalIgnoreCase))
                    return picker.FileName;
                MessageBox.Show(this, Desktop.Chinese ? "请保留原来的文件扩展名。" : "Keep the original file extension.", "Nyxuri");
                return null;
            }
        }

        private void OnDownload(object sender, CoreWebView2DownloadStartingEventArgs args)
        {
            string name = ExportName(args.DownloadOperation.Uri, Path.GetFileName(args.ResultFilePath));
            if (disposed || !ready || Web.Source != Address || name == null)
            {
                args.Cancel = true;
                return;
            }
            var deferral = args.GetDeferral();
            args.Handled = true;
            BeginInvoke(new Action(() =>
            {
                try
                {
                    args.Cancel = true;
                    if (disposed) return;
                    var path = selectExport(name);
                    if (String.IsNullOrEmpty(path) || disposed) return;
                    args.ResultFilePath = path;
                    args.Cancel = false;
                }
                finally { deferral.Complete(); }
            }));
        }

        private void Post(object message)
        {
            if (disposed || !IsHandleCreated) return;
            if (InvokeRequired)
            {
                try { BeginInvoke(new Action<object>(Post), message); }
                catch (InvalidOperationException) { }
                return;
            }
            if (ready && Web.Source == Address) Web.PostWebMessageAsJson(Bridge.Serialize(message));
        }

        protected override void Dispose(bool disposing)
        {
            disposed = true;
            if (disposing && quickEnabled && IsHandleCreated) SetQuickKey(false);
            if (disposing && bridge != null) bridge.Dispose();
            base.Dispose(disposing);
        }
    }
}
