// Shell and AppModel interop used by the Windows library. No external helpers.
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;

namespace Nyxuri.Windows
{
    internal static class BackendNative
    {
        internal const string AppsFolder = @"shell:::{4234d49b-0245-4df3-b780-3893943456e1}";

        private static void Release(object value)
        {
            if (value != null && Marshal.IsComObject(value))
                Marshal.ReleaseComObject(value);
        }

        [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"),
         InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IShellItem
        {
            void BindToHandler(IntPtr context, ref Guid handler, ref Guid iid, out IEnumShellItems items);
            void GetParent(out IShellItem parent);
            void GetDisplayName(uint kind, [MarshalAs(UnmanagedType.LPWStr)] out string name);
            void GetAttributes(uint mask, out uint attributes);
        }

        [ComImport, Guid("70629033-E363-4A28-A567-0DB78006E6D7"),
         InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IEnumShellItems
        {
            [PreserveSig] int Next(uint count, out IShellItem item, out uint fetched);
        }

        [DllImport("shell32.dll", ExactSpelling = true)]
        private static extern int SHGetKnownFolderItem(ref Guid folderId, uint flags, IntPtr token,
                                                       ref Guid iid, out IShellItem item);

        internal static bool ReadStore(Action<string, string> add)
        {
            Guid apps = new Guid("1E87508D-89C2-42F0-8A7E-645A0F50CA58");
            Guid handler = new Guid("94F60519-2850-4924-AA5A-D15E84868039"); // BHID_EnumItems
            Guid sid = typeof(IShellItem).GUID, eid = typeof(IEnumShellItems).GUID;
            IShellItem folder = null;
            IEnumShellItems items = null;
            try
            {
                Marshal.ThrowExceptionForHR(SHGetKnownFolderItem(ref apps, 0, IntPtr.Zero, ref sid, out folder));
                folder.BindToHandler(IntPtr.Zero, ref handler, ref eid, out items);
                for (int i = 0; i < 4096; i++)
                {
                    IShellItem item;
                    uint fetched;
                    int hr = items.Next(1, out item, out fetched);
                    Marshal.ThrowExceptionForHR(hr);
                    if (fetched == 0) return false;
                    try
                    {
                        string id, name;
                        item.GetDisplayName(0x80018001, out id); // SIGDN_PARENTRELATIVEPARSING
                        if (!Programs.IsStoreId(id)) continue;
                        uint attributes;
                        item.GetAttributes(0x80000, out attributes); // SFGAO_HIDDEN
                        if ((attributes & 0x80000) != 0) continue;
                        item.GetDisplayName(0, out name);
                        add(id, name);
                    }
                    catch (COMException) { } // An entry can vanish during enumeration.
                    finally { Release(item); }
                }
                return true;
            }
            finally { Release(items); Release(folder); }
        }

        [ComImport, Guid("000214F9-0000-0000-C000-000000000046"),
         InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IShellLinkW
        {
            [PreserveSig] int GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder value,
                                      int size, IntPtr findData, uint flags);
            void GetIDList(out IntPtr id);
            void SetIDList(IntPtr id);
            void GetDescription(IntPtr value, int size);
            void SetDescription(IntPtr value);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder value, int size);
            void SetWorkingDirectory(IntPtr value);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder value, int size);
            void SetArguments(IntPtr value);
            void GetHotkey(out short key);
            void SetHotkey(short key);
            void GetShowCmd(out int mode);
            void SetShowCmd(int mode);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int size,
                                 out int index);
        }

        // SLGP_RAWPATH avoids resolving, repairing or launching a shortcut.
        internal static bool ReadShortcut(string path, out string target, out string arguments,
                                          out string workingDirectory, out string iconFile)
        {
            target = arguments = workingDirectory = iconFile = null;
            object obj = Activator.CreateInstance(Type.GetTypeFromCLSID(
                new Guid("00021401-0000-0000-C000-000000000046"), true));
            try
            {
                ((IPersistFile)obj).Load(path, 0);
                IShellLinkW link = (IShellLinkW)obj;
                StringBuilder value = new StringBuilder(4096);
                if (link.GetPath(value, value.Capacity, IntPtr.Zero, 4) != 0 || value.Length == 0)
                    return false;
                target = Environment.ExpandEnvironmentVariables(value.ToString());
                value.Length = 0;
                link.GetArguments(value, value.Capacity);
                if (value.Length >= value.Capacity - 1)
                    return false;
                arguments = value.ToString();
                value.Length = 0;
                link.GetWorkingDirectory(value, value.Capacity);
                workingDirectory = Environment.ExpandEnvironmentVariables(value.ToString());
                value.Length = 0;
                int iconIndex;
                link.GetIconLocation(value, value.Capacity, out iconIndex);
                iconFile = Environment.ExpandEnvironmentVariables(value.ToString());
                return true;
            }
            finally { Release(obj); }
        }

        [ComImport, Guid("2E941141-7F97-4756-BA1D-9DECDE894A3D"),
         InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IApplicationActivationManager
        {
            void ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string appId,
                                     [MarshalAs(UnmanagedType.LPWStr)] string arguments,
                                     uint flags, out uint processId);
        }

        internal static ProcessStartInfo ShortcutRequest(string path)
        {
            return new ProcessStartInfo(path) { Verb = "open", UseShellExecute = true };
        }

        internal static void Activate(string value, bool packaged)
        {
            if (!packaged)
            {
                // Use the installed shortcut as-is, including its working directory.
                using (Process process = Process.Start(ShortcutRequest(value))) { }
                return;
            }

            object manager = Activator.CreateInstance(Type.GetTypeFromCLSID(
                new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C"), true));
            try
            {
                uint processId;
                ((IApplicationActivationManager)manager).ActivateApplication(value, null, 2, out processId);
            }
            finally { Release(manager); }
        }

        [ComImport, Guid("BCC18B79-BA16-442F-80C4-8A59C30C463B"),
         InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IShellItemImageFactory
        {
            void GetImage(Size size, uint flags, out IntPtr bitmap);
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern int SHCreateItemFromParsingName(string path, IntPtr context, ref Guid iid,
            [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory item);

        [StructLayout(LayoutKind.Sequential)]
        private struct BitmapHeader
        {
            public int Size, Width, Height;
            public ushort Planes, BitCount;
            public int Compression, ImageSize, XResolution, YResolution, Used, Important;
        }

        [DllImport("gdi32.dll")]
        private static extern int GetDIBits(IntPtr dc, IntPtr bitmap, uint start, uint count,
                                             [Out] byte[] bits, ref BitmapHeader header, uint usage);
        [DllImport("gdi32.dll")]
        private static extern IntPtr CreateCompatibleDC(IntPtr dc);
        [DllImport("gdi32.dll")]
        private static extern bool DeleteDC(IntPtr dc);
        [DllImport("gdi32.dll")]
        private static extern bool DeleteObject(IntPtr obj);

        // GDI+ FromHbitmap typically discards the alpha channel. Read the DIB
        // directly so dark themes do not acquire black squares behind app icons.
        internal static string Icon(string parsingName)
        {
            const int pixels = 64;
            Guid iid = typeof(IShellItemImageFactory).GUID;
            IShellItemImageFactory factory = null;
            IntPtr handle = IntPtr.Zero;
            IntPtr dc = IntPtr.Zero;
            try
            {
                if (SHCreateItemFromParsingName(parsingName, IntPtr.Zero, ref iid, out factory) != 0)
                    return null;
                factory.GetImage(new Size(pixels, pixels), 0x104, out handle); // ICONONLY | SCALEUP
                if (handle == IntPtr.Zero || (dc = CreateCompatibleDC(IntPtr.Zero)) == IntPtr.Zero)
                    return null;
                BitmapHeader header = new BitmapHeader { Size = Marshal.SizeOf(typeof(BitmapHeader)) };
                if (GetDIBits(dc, handle, 0, 0, null, ref header, 0) == 0)
                    return null;
                int width = header.Width, height = Math.Abs(header.Height);
                if (width < 1 || height < 1 || width > 256 || height > 256)
                    return null;
                header = new BitmapHeader { Size = header.Size, Width = width, Height = -height,
                                            Planes = 1, BitCount = 32 };
                byte[] data = new byte[width * height * 4];
                if (GetDIBits(dc, handle, 0, (uint)height, data, ref header, 0) != height)
                    return null;
                bool hasAlpha = false;
                for (int i = 3; i < data.Length; i += 4)
                    if (data[i] != 0) { hasAlpha = true; break; }
                if (!hasAlpha)
                    for (int i = 3; i < data.Length; i += 4) data[i] = 255;

                using (var image = new Bitmap(width, height, PixelFormat.Format32bppPArgb))
                using (var output = new Bitmap(pixels, pixels, PixelFormat.Format32bppPArgb))
                using (var stream = new MemoryStream())
                {
                    var bounds = new Rectangle(0, 0, width, height);
                    var bits = image.LockBits(bounds, ImageLockMode.WriteOnly, image.PixelFormat);
                    try { Marshal.Copy(data, 0, bits.Scan0, data.Length); }
                    finally { image.UnlockBits(bits); }
                    double scale = (double)pixels / Math.Max(width, height);
                    int w = (int)Math.Round(width * scale), h = (int)Math.Round(height * scale);
                    using (var canvas = Graphics.FromImage(output))
                    {
                        canvas.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        canvas.DrawImage(image, (pixels - w) / 2, (pixels - h) / 2, w, h);
                    }
                    output.Save(stream, ImageFormat.Png);
                    return "data:image/png;base64," + Convert.ToBase64String(stream.ToArray());
                }
            }
            finally
            {
                if (handle != IntPtr.Zero) DeleteObject(handle);
                if (dc != IntPtr.Zero) DeleteDC(dc);
                Release(factory);
            }
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern int GetPackagesByPackageFamily(string family, ref uint count,
            [Out] IntPtr[] names, ref uint characters, IntPtr buffer);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern int GetPackagePathByFullName(string name, ref uint length, StringBuilder path);

        // Only trust App Installer's registered package. Never resolve "winget"
        // relative to the current directory, PATH, or a user-writable alias.
        internal static string WinGetPath()
        {
            const string family = "Microsoft.DesktopAppInstaller_8wekyb3d8bbwe";
            uint count = 0, chars = 0;
            int result = GetPackagesByPackageFamily(family, ref count, null, ref chars, IntPtr.Zero);
            if (result != 122 || count == 0 || count > 64 || chars == 0 || chars > 32768)
                return null;
            var names = new IntPtr[count];
            IntPtr buffer = Marshal.AllocHGlobal((int)chars * 2);
            try
            {
                if (GetPackagesByPackageFamily(family, ref count, names, ref chars, buffer) != 0)
                    return null;
                for (int i = 0; i < count; i++)
                {
                    string name = Marshal.PtrToStringUni(names[i]);
                    uint length = 32768;
                    var root = new StringBuilder((int)length);
                    if (GetPackagePathByFullName(name, ref length, root) != 0)
                        continue;
                    string path = Path.Combine(root.ToString(), "winget.exe");
                    if (File.Exists(path)) return path;
                }
                return null;
            }
            finally { Marshal.FreeHGlobal(buffer); }
        }
    }
}
