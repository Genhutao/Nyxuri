using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

namespace Nyxuri.Windows
{
    // "winget list" is a human-readable table, not a stable JSON protocol.
    // Read the ID column only. An unfamiliar or incomplete table cannot prove
    // absence, and a package name that happens to contain an ID is irrelevant.
    internal static class BackendPackageTable
    {
        private static readonly Regex Escape = new Regex(@"\x1b\[[0-?]{0,64}[ -/]{0,8}[@-~]");
        private static readonly Regex Version = new Regex(@"\A[0-9A-Za-z][0-9A-Za-z ._()~,+-]{0,79}\z");
        private static readonly HashSet<string> IdHeaders = new HashSet<string>(
            new[] { "Id", "标识符", "識別碼", "識別子", "식별자", "Identifiant", "Identificador",
                    "Identificatore", "Kennung", "Identyfikator", "Идентификатор", "Kimlik" },
            StringComparer.OrdinalIgnoreCase);

        private static readonly HashSet<string> Versions = new HashSet<string>(
            new[] { "Version", "版本", "版本号", "バージョン", "버전", "Versión", "Versione",
                    "Versão", "Wersja", "Версия", "Sürüm", "Versie" }, StringComparer.OrdinalIgnoreCase);
        private static readonly HashSet<string> Sources = new HashSet<string>(
            new[] { "Source", "源", "来源", "來源", "ソース", "원본", "소스", "Quelle", "Origen", "Fonte",
                    "Origine", "Источник", "Źródło", "Kaynak", "Bron" }, StringComparer.OrdinalIgnoreCase);

        private static readonly HashSet<string> Available = new HashSet<string>(
            new[] { "Available", "可用", "可用版本", "可用的", "利用可能", "사용가능", "Verfügbar",
                    "Disponible", "Disponibile", "Disponível", "Доступно", "Dostępne", "Kullanılabilir",
                    "Beschikbaar" }, StringComparer.OrdinalIgnoreCase);
        private static readonly HashSet<string> Matches = new HashSet<string>(
            new[] { "Match", "匹配", "匹配项", "符合", "符合項目", "一致", "일치", "Übereinstimmung",
                    "Correspondance", "Coincidencia", "Corrispondenza", "Совпадение" }, StringComparer.OrdinalIgnoreCase);
        private static readonly Regex UnsafeCell = new Regex(@"[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\ufffd]");

        private static IEnumerable<string> Lines(string text)
        {
            using (var reader = new StringReader(text))
            {
                string raw;
                while ((raw = reader.ReadLine()) != null)
                {
                    if (raw.Length > 8192) { yield return "\ufffd"; continue; }
                    string line = Escape.Replace(raw, "").TrimEnd();
                    if (line.Length == 0) continue;
                    string trimmed = line.TrimStart(' ', '\b', '\t');
                    if (trimmed.Length == 0 || (trimmed.Length == 1 && @"-\|/".Contains(trimmed))) continue;
                    // Download progress bars are not diagnostics.
                    if (trimmed[0] >= 0x2580 && trimmed[0] <= 0x259f) continue;
                    yield return line;
                }
            }
        }

        internal static bool HasWarning(string stderr)
        {
            foreach (string line in Lines(stderr)) return true;
            return false;
        }

        // WinGet pads by display columns. Expand wide ideographs for indexing,
        // not for output. No part of a display name is exported from this parser.
        private static string Columns(string text)
        {
            var row = new StringBuilder(text.Length);
            for (int i = 0; i < text.Length; i++)
            {
                char c = text[i];
                row.Append(c);
                if ((c >= 0x1100 && c <= 0x115f) || c == 0x2329 || c == 0x232a ||
                    (c >= 0x2e80 && c <= 0xa4cf) || (c >= 0xac00 && c <= 0xd7a3) ||
                    (c >= 0xf900 && c <= 0xfaff) || (c >= 0xfe10 && c <= 0xfe19) ||
                    (c >= 0xfe30 && c <= 0xfe6f) || (c >= 0xff01 && c <= 0xff60) ||
                    (c >= 0xffe0 && c <= 0xffe6))
                    row.Append('\u200b');
            }
            return row.ToString();
        }

        private static int[] Header(string line, out bool hasSource, bool search = false)
        {
            hasSource = false;
            if (UnsafeCell.IsMatch(line)) return null;
            MatchCollection labels = Regex.Matches(Columns(line), @"\S+");
            int skip = labels.Count > 0 && labels[0].Value == "#" ? 1 : 0;
            int count = labels.Count - skip;
            if (count < 3 || count > 5 ||
                !IdHeaders.Contains(labels[skip + 1].Value.Replace("\u200b", "")) ||
                !Versions.Contains(labels[skip + 2].Value.Replace("\u200b", ""))) return null;
            hasSource = count >= 4 && Sources.Contains(labels[labels.Count - 1].Value.Replace("\u200b", ""));
            if (count == 5 && !hasSource) return null;
            if (count == (hasSource ? 5 : 4) &&
                !(search ? Matches : Available).Contains(labels[skip + 3].Value.Replace("\u200b", ""))) return null;
            int[] columns = new int[count];
            for (int i = 0; i < count; i++) columns[i] = labels[skip + i].Index;
            return columns;
        }

        private static string Field(string row, int[] columns, int index)
        {
            if (index >= columns.Length || columns[index] >= row.Length) return "";
            int end = index + 1 == columns.Length ? row.Length : Math.Min(row.Length, columns[index + 1]);
            return row.Substring(columns[index], end - columns[index]).Replace("\u200b", "").Trim();
        }

        private static string SafeVersion(string text)
        {
            return Version.IsMatch(text) && Regex.IsMatch(text, "[0-9]") ? text : null;
        }

        private static bool Cut(string value)
        {
            return value.EndsWith("…", StringComparison.Ordinal) || value.EndsWith("...", StringComparison.Ordinal);
        }

        private static bool Aligned(string row, int[] columns)
        {
            if (row.Length <= columns[2] || row[columns[1]] == ' ' || row[columns[2]] == ' ') return false;
            for (int i = 1; i < columns.Length; i++)
                if (columns[i] < row.Length && row[columns[i] - 1] != ' ') return false;
            return true;
        }

        internal static SearchSnapshot ParseSearch(string text)
        {
            var found = new List<SearchEntry>();
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var ambiguous = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            string header = null;
            int[] columns = null;
            bool hasSource = false, partial = false;
            int rows = 0;
            foreach (string line in Lines(text))
            {
                if (header == null) { header = line; continue; }
                if (columns == null)
                {
                    if (line.Length < 8 || line.Trim('-').Length != 0 ||
                        (columns = Header(header, out hasSource, true)) == null)
                        return new SearchSnapshot { code = "unsupported_output" };
                    continue;
                }
                // A count-limit notice does not invalidate earlier complete
                // rows. A clipped field, warning or foreign source is not a choice.
                if (++rows > 30) { partial = true; break; }
                string row = Columns(line);
                if (!Aligned(row, columns) || UnsafeCell.IsMatch(line) ||
                    line.Contains("…") || line.Contains("...") ||
                    (hasSource && Field(row, columns, columns.Length - 1) != "winget"))
                {
                    partial = true;
                    continue;
                }
                string name = Field(row, columns, 0);
                string id = Field(row, columns, 1);
                string version = SafeVersion(Field(row, columns, 2));
                if (name.Length == 0 || name.Length > 160 || version == null || !Packages.ValidId(id))
                {
                    partial = true;
                    continue;
                }
                if (!seen.Add(id))
                {
                    ambiguous.Add(id);
                    partial = true;
                    continue;
                }
                found.Add(new SearchEntry { name = name, packageId = id, version = version });
            }
            found.RemoveAll(item => ambiguous.Contains(item.packageId));
            return new SearchSnapshot {
                code = found.Count == 0 ? "unsupported_output" : partial ? "partial" : "ok",
                items = found.ToArray()
            };
        }

        internal static PackageSnapshot Parse(PackageSnapshot result, string text, bool warning = false)
        {
            var targets = new Dictionary<string, PackageInfo>(StringComparer.Ordinal);
            foreach (var item in result.items) targets.Add(item.id, item);
            var uncertain = new HashSet<string>(StringComparer.Ordinal);
            string header = null;
            int[] columns = null;
            bool hasSource = false, malformed = false;
            int records = 0;
            foreach (string line in Lines(text))
            {
                if (line.Length >= 8 && line.Trim('-').Length == 0)
                {
                    if (columns != null) { malformed = true; break; }
                    if (header == null || (columns = Header(header, out hasSource)) == null) break;
                    continue;
                }
                if (columns == null)
                {
                    // A source refresh may have failed even when WinGet fell
                    // back to a cache and returned a zero process exit code.
                    if (header != null) warning = true;
                    header = line;
                    continue;
                }

                string row = Columns(line);
                if (UnsafeCell.IsMatch(line) || !Aligned(row, columns)) { malformed = true; continue; }
                string id = Field(row, columns, 1);
                if (id.Length == 0) { malformed = true; continue; }
                records++;
                if (Cut(id))
                {
                    // A clipped ID cannot prove a match, even with a unique prefix.
                    string prefix = id.TrimEnd('…', '.');
                    foreach (string target in targets.Keys)
                        if (target.StartsWith(prefix, StringComparison.Ordinal)) uncertain.Add(target);
                    result.truncated = true;
                    continue;
                }

                PackageInfo item;
                if (!targets.TryGetValue(id, out item)) continue;
                if (hasSource && Field(row, columns, columns.Length - 1) != "winget")
                {
                    malformed = true;
                    continue;
                }
                string current = Field(row, columns, 2);
                string available = columns.Length == (hasSource ? 5 : 4) ? Field(row, columns, 3) : "";
                if (Cut(current) || Cut(available)) result.truncated = true;
                string installed = Cut(current) ? null : SafeVersion(current);
                string update = warning || Cut(available) ? null : SafeVersion(available);
                if (available.Length > 0 && update == null) malformed = true;

                if (item.state == "unknown")
                {
                    item.version = installed;
                    item.availableVersion = update;
                    item.state = update == null ? "installed" : "update";
                }
                else
                {
                    // Multiple versions may be installed side by side.
                    if (item.version != installed) item.version = null;
                    if (update != null)
                    {
                        if (item.state != "update") item.availableVersion = update;
                        else if (item.availableVersion != update) item.availableVersion = null;
                        item.state = "update";
                    }
                }
            }
            if (records == 0) result.code = "unsupported_output";
            else
            {
                if (malformed || warning || result.truncated) result.code = "partial";
                if (!malformed && !warning)
                    foreach (var item in result.items)
                        if (item.state == "unknown" && !uncertain.Contains(item.id)) item.state = "absent";
            }
            return result;
        }
    }
}
