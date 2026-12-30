using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Nyxuri.Windows
{
    // Private, local-only registrations. The browser never sees paths, supplies
    // arguments or imports these entries. Forgetting one only edits our index.
    internal sealed class PortablePrograms
    {
        private sealed class Entry
        {
            public string id { get; set; }
            public string file { get; set; }
            public long size { get; set; }
            public long modified { get; set; }
        }
        private const int Limit = 128;
        private readonly string index;
        private readonly Action<string> launch;
        private readonly object gate = new object();
        private List<Entry> entries;
        private bool unreadable;

        internal PortablePrograms(string root) : this(root, Run) { }
        internal PortablePrograms(string root, Action<string> launch)
        {
            index = Path.Combine(root, "programs.json");
            this.launch = launch;
            ReadIndex();
        }

        private void ReadIndex()
        {
            unreadable = false;
            entries = new List<Entry>();
            if (!File.Exists(index)) return;
            try
            {
                var info = new FileInfo(index);
                if (info.Length > 512 * 1024 || (info.Attributes & FileAttributes.ReparsePoint) != 0)
                    throw new InvalidDataException();
                var parsed = new JavaScriptSerializer { RecursionLimit = 6 }
                    .Deserialize<List<Entry>>(File.ReadAllText(index, new UTF8Encoding(false, true)));
                if (parsed == null || parsed.Count > Limit ||
                    parsed.Any(x => x == null || x.id == null || !Regex.IsMatch(x.id, @"\Aexe-[a-f0-9]{32}\z") ||
                               !ValidName(x.file) || x.size < 0 || x.modified < 0) ||
                    parsed.Select(x => x.id).Distinct().Count() != parsed.Count ||
                    parsed.Select(x => x.file).Distinct(StringComparer.OrdinalIgnoreCase).Count() != parsed.Count)
                    throw new InvalidDataException();
                entries = parsed;
            }
            catch (Exception) { unreadable = true; }
        }

        private static bool ValidName(string file)
        {
            if (String.IsNullOrEmpty(file) || file.Length > 259 ||
                !Regex.IsMatch(file, @"\A[A-Za-z]:\\[^:*?""<>|\x00-\x1f/]+\.exe\z", RegexOptions.IgnoreCase) ||
                Path.GetFullPath(file) != file) return false;
            return true;
        }

        // Don't traverse shortcuts, mapped network drives or links. A program
        // moved, replaced or updated on disk must be explicitly reselected.
        private static FileInfo Local(string file)
        {
            if (!ValidName(file)) return null;
            DriveType disk = new DriveInfo(Path.GetPathRoot(file)).DriveType;
            if (disk != DriveType.Fixed && disk != DriveType.Removable) return null;
            string path = Path.GetPathRoot(file);
            foreach (string part in file.Substring(path.Length).Split('\\'))
            {
                path = Path.Combine(path, part);
                if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0) return null;
            }
            var info = new FileInfo(file);
            return info.Exists ? info : null;
        }

        // Read only the signature, COFF flags and optional header magic. A
        // renamed text file, DOS stub or DLL is not a launchable Windows EXE.
        private static bool Executable(string path)
        {
            using (var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read))
            using (var reader = new BinaryReader(file))
            {
                if (file.Length < 90 || reader.ReadUInt16() != 0x5a4d) return false;
                file.Position = 0x3c;
                int header = reader.ReadInt32();
                if (header < 64 || header > file.Length - 26) return false;
                file.Position = header;
                if (reader.ReadUInt32() != 0x4550) return false;
                file.Position += 16;
                ushort size = reader.ReadUInt16();
                ushort flags = reader.ReadUInt16();
                if (size < 2 || file.Length - file.Position < size || (flags & 0x2002) != 0x0002)
                    return false;
                ushort magic = reader.ReadUInt16();
                return magic == 0x10b || magic == 0x20b;
            }
        }

        private static bool Matches(Entry e)
        {
            FileInfo info = Local(e.file);
            return info != null && info.Length == e.size && info.LastWriteTimeUtc.Ticks == e.modified;
        }

        // Serialize edits across windows. Reload under the lock, so an older
        // instance can never replace entries that were added in another one.
        private FileStream EditLock()
        {
            return new FileStream(index + ".lock", FileMode.CreateNew, FileAccess.Write,
                                  FileShare.None, 1, FileOptions.DeleteOnClose);
        }

        private void Save(List<Entry> next)
        {
            string temp = index + "." + Guid.NewGuid().ToString("N") + ".tmp";
            var output = new FileStream(temp, FileMode.CreateNew, FileAccess.Write);
            try
            {
                using (output)
                using (var writer = new StreamWriter(output, new UTF8Encoding(false)))
                    writer.Write(Bridge.Serialize(next));
                if (File.Exists(index)) File.Replace(temp, index, null);
                else File.Move(temp, index);
                entries = next;
            }
            finally { if (File.Exists(temp)) File.Delete(temp); }
        }

        private static OperationResult Result(string code)
        {
            return new OperationResult { code = code, ok = code == "added" || code == "forgotten" || code == "started" };
        }

        internal bool Unreadable { get { return unreadable; } }

        internal ProgramInfo[] Entries()
        {
            lock (gate)
            {
                ReadIndex();
                return entries.Select(x => new ProgramInfo {
                    id = x.id, name = Path.GetFileNameWithoutExtension(x.file), source = "portable",
                    folder = "", keywords = "portable exe"
                }).ToArray();
            }
        }

        internal OperationResult Add(string file)
        {
            FileInfo info;
            try
            {
                info = Local(file);
                if (info == null || !Executable(file)) return Result("invalid_file");
            }
            catch (Exception) { return Result("invalid_file"); }
            lock (gate)
            using (EditLock())
            {
                ReadIndex();
                if (unreadable) return Result("unreadable");
                var known = entries.Find(x => String.Equals(x.file, file, StringComparison.OrdinalIgnoreCase));
                if (known == null && entries.Count >= Limit) return Result("limit");
                var next = entries.Where(x => x != known).ToList();
                next.Add(new Entry {
                    id = known == null ? "exe-" + Guid.NewGuid().ToString("N") : known.id,
                    file = info.FullName, size = info.Length, modified = info.LastWriteTimeUtc.Ticks
                });
                Save(next);
                return Result("added");
            }
        }

        internal OperationResult Forget(string id)
        {
            lock (gate)
            using (EditLock())
            {
                ReadIndex();
                if (unreadable) return Result("unreadable");
                var next = entries.Where(x => x.id != id).ToList();
                if (next.Count == entries.Count) return Result("invalid_id");
                Save(next);
                return Result("forgotten");
            }
        }

        internal string Icon(string id)
        {
            Entry e;
            lock (gate) e = entries.Find(x => x.id == id);
            try { return e != null && Matches(e) ? BackendNative.Icon(e.file) : null; }
            catch (Exception) { return null; }
        }

        private static void Run(string path)
        {
            using (Process.Start(new ProcessStartInfo(path) {
                WorkingDirectory = Path.GetDirectoryName(path), UseShellExecute = false
            })) { }
        }

        internal OperationResult Launch(string id)
        {
            Entry e;
            lock (gate)
            {
                var shown = entries.Find(x => x.id == id);
                ReadIndex();
                e = entries.Find(x => x.id == id);
                if (shown == null || e == null || e.file != shown.file) return Result("invalid_id");
            }
            try { if (!Matches(e) || !Executable(e.file)) return Result("stale"); }
            catch (Exception) { return Result("stale"); }
            try
            {
                launch(e.file);
                return Result("started");
            }
            catch (Exception) { return Result("launch_failed"); }
        }
    }
}
