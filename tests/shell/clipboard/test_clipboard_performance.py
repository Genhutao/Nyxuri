import json
import subprocess
import unittest

from tests.utils import SHELL_DIR, TempEnv

PLUGIN = SHELL_DIR / "plugins" / "clipboard"


class ClipboardIndexTests(unittest.TestCase):
    def setUp(self):
        self.enterContext(TempEnv())

    def run_script(self, body):
        scripts = [SHELL_DIR / "services" / "ClipboardParser.js", PLUGIN / "ClipboardView.js", PLUGIN / "ClipboardMasonry.js"]
        source = "\n".join(p.read_text(encoding="utf-8").replace(".pragma library", "") for p in scripts)
        result = subprocess.run(["node", "-"], text=True, encoding="utf-8", input=source + "\n" + body,
                                capture_output=True, check=True, timeout=10)
        self.assertEqual(result.args, ["node", "-"])
        return json.loads(result.stdout)

    def test_index_reuses_rows_and_invalidates_changed_details(self):
        data = self.run_script("""
const base = {id:"20", payloadKind:"text", preview:"Alpha", searchText:"Alpha", files:[{name:"Plan.pdf"}], mimeType:"text/plain"};
const first = indexedRow(null, base, null, null);
const same = indexedRow(first, base, null, null);
const detailed = indexedRow(same, base, {searchText:"Alpha Beta \\u4e2d\\u6587"}, null);
const changed = indexedRow(detailed, {...base, preview:"Changed"}, null, null);
const rows = [detailed, {id:"21", payloadKind:"binary"}, {id:"22", payloadKind:"text", textSubtype:"link", preview:"https://beta.org"}];
let calls = 0;
const original = searchHaystack;
searchHaystack = item => { if (item === detailed) calls++; return original(item); };
const pick = (needle, category = "all") => filterEntries(rows,category,needle,entryCategory).map(r=>r.id);
const hits = [pick("beta PLAN"),pick('"Beta Alpha"'),pick('"Alpha Beta"'),pick("plain 中文"),pick("","text"),pick("","link"),pick("missing")];
console.log(JSON.stringify({same:first===same, updated:first!==detailed && changed!==detailed,
    invalidated:changed._indexText===null, clean:!("_indexText" in base),calls,hits,counts:categoryCounts(rows,entryCategory)}));
""")
        self.assertTrue(all(data[key] for key in ("same", "updated", "invalidated", "clean")))
        self.assertEqual(data["calls"], 1)
        self.assertEqual(data["hits"], [["20"], [], ["20"], ["20"], ["20"], ["22"], []])
        self.assertEqual(data["counts"]["text"], 1)
        self.assertEqual(data["counts"]["link"], 1)

    def test_masonry_window_covers_every_visible_card_without_rendering_the_list(self):
        data = self.run_script("""
const rows = Array.from({length:750}, (_,i)=>({id:String(i), payloadKind:i%7===0 ? "image" : "text", width:160,
   height:i%9===0 ? 600 : 96, preview:"line\\n".repeat(1+i%45)}));
const checks = [];
for (const width of [285,608,872,1310]) {
    const geometry = layout(rows,width,{body:20,header:64,gap:12,inset:8,minColumn:212});
    let valid = geometry.positions.length===750, peak=0, prevY=0;
    const bottoms = [0,0,0];
    for (const card of geometry.positions) {
        if (card.y < prevY || card.y < bottoms[card.col] || card.x<0 || card.x+card.w>width || card.h<=0) valid=false;
        prevY=card.y;
        bottoms[card.col] = card.y+card.h;
    }
    if (geometry.height < Math.max(...bottoms)) valid=false;
    for (let y=0; y<geometry.height; y+=97) {
        const h=510, step=Math.ceil(h/4);
        const r=range(geometry.positions,geometry.maxHeight,Math.floor(y/step)*step,h,step);
        peak=Math.max(peak,r.end-r.first);
        if (geometry.positions.some(p=>p.y<y+h && p.y+p.h>y && (p.index<r.first || p.index>=r.end))) valid=false;
    }
    checks.push({columns:geometry.columns,valid,peak});
}
console.log(JSON.stringify(checks));
""")
        self.assertEqual([row["columns"] for row in data], [1, 2, 3, 3])
        for row in data:
            self.assertTrue(row["valid"])
            self.assertLess(row["peak"], 40)

    def test_expensive_search_and_images_are_not_started_by_shield_or_binary_rows(self):
        window = (PLUGIN / "ClipboardWindow.qml").read_text(encoding="utf-8")
        self.assertIn('readonly property bool canRead: live && !concealed', window)
        self.assertIn("if (!root.canRead || !root.searchText.trim())", window)
        self.assertIn('entry.payloadKind === "text" && !entry.pinned', window)
        self.assertIn("searchInspect.stop()", window)
        self.assertIn("detailUpdates.stop()", window)
        self.assertIn("ClipboardService.cancelPendingInspections()", window)
        self.assertIn("root.discardRows()", window)
        self.assertIn("root._openingList && !root.keyboardNavActive", window)
        service = (SHELL_DIR / "services" / "ClipboardService.qml").read_text(encoding="utf-8")
        self.assertIn("root._inspectId === normalizedId && !root._discardInspect", service)
        self.assertRegex(service, r"if \(root\.historyHidden\) \{\s+root\.detailsById = \{\};")
        preview = (PLUGIN / "ClipboardPreviewPane.qml").read_text(encoding="utf-8")
        self.assertIn('baseEntry?.payloadKind === "binary"', preview)
        self.assertIn("if (!root.visible || ClipboardService.historyHidden)", preview)
        thumb = (PLUGIN / "ClipboardThumbnail.qml").read_text(encoding="utf-8")
        self.assertIn("visible && !ClipboardService.historyHidden", thumb)
        masonry = (PLUGIN / "ClipboardMasonryView.qml").read_text(encoding="utf-8")
        self.assertIn("model: slots", masonry)
        self.assertIn("Masonry.range(", masonry)
        self.assertNotIn("model: root.visibleEntries", masonry)
