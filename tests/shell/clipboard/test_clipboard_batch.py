import importlib.util
import io
import json
import os
import subprocess
import sys
import unittest
from unittest.mock import patch

from tests.utils import SHELL_DIR, TempEnv

PLUGIN = SHELL_DIR / "plugins" / "clipboard"
SERVICES = SHELL_DIR / "services"
OPS = SHELL_DIR / "scripts" / "system" / "clipboard-ops.py"


def payload(*items, separator="\n"):
    return json.dumps({"items": items, "separator": separator}).encode()


class ClipboardBatchTests(unittest.TestCase):
    def setUp(self):
        self.ctx = self.enterContext(TempEnv())
        spec = importlib.util.spec_from_file_location("clipboard_ops", OPS)
        self.ops = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.ops)

    def prepare(self, data):
        stream = io.TextIOWrapper(io.BytesIO(data))
        output = io.TextIOWrapper(io.BytesIO())
        errors = io.StringIO()
        with patch.object(sys, "stdin", stream), patch.object(sys, "stdout", output), patch.object(sys, "stderr", errors):
            code = self.ops.main([str(OPS), "prepare-join"])
        self.assertEqual(errors.getvalue(), "")
        return code, output.buffer.getvalue()

    def test_reads_full_text_in_selection_order_preserving_whitespace(self):
        first = "  第一行\r\n" + "a" * 71000 + "\t"
        with patch.object(self.ops, "which", return_value="/test/cliphist"), patch.object(
            self.ops, "read_entry", side_effect=[first, "end\n"]
        ) as read:
            code, output = self.prepare(payload({"id": "17"}, {"text": " pin "}, {"id": "2"}, separator=", "))
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(output), first + ",  pin , end\n")
        self.assertEqual([call.args[:2] for call in read.call_args_list], [("/test/cliphist", "17"), ("/test/cliphist", "2")])
        self.assertEqual(read.call_args_list[0].args[2], read.call_args_list[1].args[2])

    def test_invalid_requests_do_not_start_decoding(self):
        invalid = [
            b"not-json", payload(), payload(*[{"text": str(i)} for i in range(33)]),
            payload({"id": "1"}, {"id": "1"}), payload({"text": "x" * 8001}),
            payload({"id": "4", "text": "extra"}), payload({"other": "3"}),
            payload({"id": "4"}, separator=";"), payload({"id": "4"}, separator="\r\n"),
        ]
        invalid.extend(payload({"id": "1"}, {"id": x}) for x in ["-1", "--", "2\n", "1; echo", 2, None, "pin:2", "６", "3" * 21])
        with patch.object(self.ops, "read_entry") as read:
            for raw in invalid:
                self.assertEqual(self.prepare(raw), (2, b""))
        read.assert_not_called()

    def test_failures_never_emit_partial_contents(self):
        raw = payload({"text": "private"}, {"id": "2"})
        for result, expected in [
            (OSError("private"), 4), (TimeoutError("private"), 6), (OverflowError(), 3),
            ("", 5), ("private\x00binary", 5), ("\x1b[2J", 5), (UnicodeError(), 5),
        ]:
            with patch.object(self.ops, "which", return_value="fake"), patch.object(self.ops, "read_entry", side_effect=[result]):
                self.assertEqual(self.prepare(raw), (expected, b""))
        with patch.object(self.ops, "which", return_value="fake"), patch.object(self.ops, "read_entry", return_value="x" * (256 * 1024)):
            self.assertEqual(self.prepare(payload(*[{"id": str(i)} for i in range(4)])), (3, b""))
        self.assertEqual(self.prepare(b"x" * (2 * 1024 * 1024 + 1)), (3, b""))
        self.assertEqual(self.prepare(payload({"text": "\ud800"})), (5, b""))
        self.assertEqual(self.prepare(payload({"text": "\x00"})), (5, b""))

    @unittest.skipUnless(sys.platform.startswith("linux"), "selector integration uses Linux pipes")
    def test_bounded_cliphist_pipe_argv_and_output(self):
        fake = self.ctx.home / "cliphist"
        fake.write_text(
            "#!" + sys.executable + "\n"
            "import sys\n"
            "assert len(sys.argv) == 3 and sys.argv[1] == 'decode'\n"
            "print('private', file=sys.stderr)\n"
            "value = {'1': b'payload', '2': b'\\xff', '3': b'x' * 300000}[sys.argv[2]]\n"
            "sys.stdout.buffer.write(value)\n", encoding="utf-8",
        )
        fake.chmod(0o700)
        for entry, expected in [("1", 0), ("2", 5), ("3", 3), ("4", 4)]:
            request = payload({"text": "private"}, {"id": entry})
            argv = [sys.executable, str(OPS), "prepare-join"]
            result = subprocess.run(argv, env={**os.environ, "PATH": str(self.ctx.home)}, input=request, capture_output=True, timeout=8)
            self.assertEqual(result.args, argv)
            self.assertEqual(result.returncode, expected)
            self.assertEqual(result.stderr, b"")
            self.assertEqual(result.stdout, b'"private\\npayload"' if expected == 0 else b"")

    def test_selection_never_uses_preview_or_exposes_text_in_command(self):
        scripts = [PLUGIN / "ClipboardSelection.js", SERVICES / "ClipboardActions.js"]
        source = "\n".join(path.read_text(encoding="utf-8").replace(".pragma library", "") for path in scripts)
        source += """
const byId = {
    "2": {id: "2", payloadKind: "text", preview: "clipped"},
    "8": {id: "8", payloadKind: "text"},
    "pin:x": {id: "pin:x", payloadKind: "text", isPin: true, preview: "short", searchText: "private full text"}
};
let ids = [];
for (const id of ["8", "2", "pin:x", "2"])
    ids = toggle(ids, byId[id]).ids;
const rejected = ["image", "binary", "file-list"].map(kind => toggle(ids, {id:"21", payloadKind:kind}).error);
const full = Array.from({length:32}, (_,i) => String(i+10));
const limit = toggle(full, byId["2"]).error;
const joined = JSON.parse(request(ids, byId, 0));
const separators = [1, 2].map(i => JSON.parse(request(ids, byId, i)).separator);
const plan = restoreJoinedPlan("/test/copy", "private full text");
const invalid = [request(ids, {}, 0), request(ids, byId, 3), request(["2","2"], byId, 0)];
const original = originals(ids, byId);
const kept = stillSelected(ids, byId, original);
byId["8"].rawLine = "8 new item";
const changed = stillSelected(ids, byId, original);
const missing = stillSelected(ids, {}, original);
console.log(JSON.stringify({ids, rejected, limit, joined, separators, plan, invalid, kept, changed, missing}));
"""
        result = subprocess.run(["node", "-"], input=source, text=True, encoding="utf-8", capture_output=True, check=True, timeout=10)
        self.assertEqual(result.args, ["node", "-"])
        data = json.loads(result.stdout)
        self.assertEqual(data["ids"], ["8", "pin:x"])
        self.assertEqual(data["rejected"], ["type"] * 3)
        self.assertEqual(data["limit"], "limit")
        self.assertTrue(data["kept"])
        self.assertFalse(data["changed"])
        self.assertFalse(data["missing"])
        self.assertEqual(data["invalid"], [""] * 3)
        self.assertEqual(data["joined"], {"items": [{"id": "8"}, {"text": "private full text"}], "separator": "\n"})
        self.assertEqual(data["separators"], [" ", ", "])
        self.assertEqual(data["plan"]["command"], ["/test/copy", "--type", "text/plain;charset=utf-8", "--skip-history"])
        self.assertEqual(data["plan"]["stdinPayload"], "private full text")
        self.assertTrue(data["plan"]["stdinEnabled"])

    def test_cancel_disposes_decoder_and_clears_stdin(self):
        source = (PLUGIN / "ClipboardBatchBackend.qml").read_text(encoding="utf-8")
        self.assertIn('command: ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "prepare-join"]', source)
        self.assertIn("root.item === job", source)
        self.assertIn("onContextActiveChanged: if (!contextActive) cancel()", source)
        self.assertIn("if (!active || !contextActive)", source)
        self.assertIn("process.running = false;", source)
        self.assertNotIn("clipboard-copy.sh", source)
        self.assertNotIn("console.", source)
        processes = (SERVICES / "ClipboardProcesses.qml").read_text(encoding="utf-8")
        self.assertRegex(processes, r'write\(_payload\);\s*_payload = "";')
        self.assertIn('actionProcess._payload = "";', processes)
        self.assertNotIn("_actionStdinPayload", (SERVICES / "ClipboardService.qml").read_text(encoding="utf-8"))
