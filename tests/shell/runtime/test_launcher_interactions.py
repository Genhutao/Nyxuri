"""Production launcher JS and handlers, with explicit doubles for Qt signals."""

import json
import re
import shutil
import subprocess
import sys
import unittest
from unittest.mock import patch

from tests.shell.runtime.test_launcher_lifecycle import block, function
from tests.utils import SHELL_DIR, TempEnv

LAUNCHER = SHELL_DIR / "plugins" / "launcher"


def source(name):
    return (LAUNCHER / name).read_text(encoding="utf-8")


@unittest.skipUnless(shutil.which("node"), "Node required for launcher JS behavior tests")
class TestLauncherInteractions(unittest.TestCase):
    def setUp(self):
        self.env = self.enterContext(TempEnv())

    def run_js(self, steps):
        script = "const assert = require('node:assert/strict'), vm = require('node:vm');\n"
        for name, path, imports in (
            ("Session", "SpotlightSession.js", ""),
            ("Commands", "../../commons/SpotlightCommands.js", "I18n: {tr: s => s}"),
            ("Edge", "edge/EdgeRoute.js", "Commands, Session"),
            ("Calculator", "Calculator.js", ""),
        ):
            js = re.sub(r"^\.(?:pragma|import).*\n", "", source(path), flags=re.M)
            script += f"const {name} = vm.createContext({{{imports}}});\n"
            script += f"vm.runInContext({json.dumps(js)}, {name});\n"
        script += steps + "\nconsole.log('ok');"
        with patch("subprocess.run", wraps=subprocess.run) as run:
            out = subprocess.run(["node", "-"], input=script, text=True, encoding="utf-8",
                                 capture_output=True, timeout=15, cwd=self.env.home)
        run.assert_called_once_with(["node", "-"], input=script, text=True, encoding="utf-8",
                                    capture_output=True, timeout=15, cwd=self.env.home)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(out.stdout.strip(), "ok")

    def test_commands_share_escaped_prefixes_and_never_search_command_names(self):
        self.run_js(r"""
for (const [input, expected, query] of [
    ['/web Hello world', 'web', 'Hello world'], ['/search', 'web', ''],
    ['/files   code.js', 'files', 'code.js'], ['>clipboard', 'commands', 'clipboard'],
    ['/find-settings 字体', 'settings', '字体'], ['/actions', 'actions', ''],
    ['/wallpapers lakes', 'wallpapers', 'lakes'], ['=6×7', 'calculator', '6×7'],
    ['/calc 3-4', 'calculator', '3-4'], ['\\=literal', 'apps', '=literal'],
    ['\\/slash', 'apps', '/slash'], ['\\>name', 'apps', '>name']
]) {
    const route = Edge.route('apps', input);
    assert.equal(route.mode, expected); assert.equal(route.query, query);
}
assert.equal(Edge.route('web', '/files private').mode, 'web');
assert.equal(Edge.route('apps', '/light extra').arguments, 'extra');
const entry = Commands.exact('calc');
assert.equal(Commands.title(entry), 'Calculator');
assert.equal(Commands.match('calc', true)[0], entry);
const state = Session.input(Session.create("search"), "editor", false, "apps:editor");
const tool = Session.enterTool(state, entry.value, '1+2', false);
assert.equal(tool.tool, 'calculator');
assert.equal(Session.pop(tool).selectionId, 'apps:editor');
assert.equal(Session.pop(tool).query, 'editor');
""")

    def test_calculator_only_sends_bounded_arithmetic_and_checks_backend_response(self):
        backend = str(SHELL_DIR / "scripts" / "system" / "nyxuri-shell-backend.py")
        args = [sys.executable, backend, "tool", "calculator", "--expression=6*(7-2)"]
        with patch("subprocess.run", wraps=subprocess.run) as run:
            reply = subprocess.run(args, capture_output=True, text=True, timeout=15, cwd=self.env.home)
        run.assert_called_once_with(args, capture_output=True, text=True, timeout=15, cwd=self.env.home)
        self.assertEqual(reply.returncode, 0, reply.stderr)
        self.run_js(f"const output = {json.dumps(reply.stdout)};\n" + r"""
const input = Calculator.expression(' 6×(7−2) ');
assert.equal(input, '6*(7-2)');
assert.equal(Calculator.expression('9÷2'), '9/2');
const argv = Array.from(Calculator.command('/path with spaces/nyxuri', input));
assert.deepEqual(argv, ['/path with spaces/nyxuri', 'tool', 'calculator', '--expression=6*(7-2)']);
for (const text of ['', '1'.repeat(257), 'abc', '1;echo', 'a.b', '1\n2', 'https://example.test'])
    assert.equal(Calculator.command('backend', text).length, 0);
assert.equal(Calculator.result(output, input, 0).answer, '30');
assert.equal(Calculator.result(output, '1+1', 0).answer, undefined);
assert.equal(Calculator.result(output, input, 1).answer, undefined);
assert.equal(Calculator.result('broken', input, 0).answer, undefined);
const body = JSON.parse(output);
body.answer = 'NaN';
assert.equal(Calculator.result(JSON.stringify(body), input, 0).answer, undefined);
body.ok = false; body.error = {code: 'invalid_expression'};
assert.equal(Calculator.result(JSON.stringify(body), input, 1).invalid, true);
""")

    def test_calculator_cancels_debounce_and_rejects_late_or_timed_out_completion(self):
        qml = source("CalculatorBackend.qml")
        task = qml.split("id: request", 1)[1]
        timeout_handler = block(task, "onTriggered:")
        teardown = block(task, "Component.onDestruction:")
        self.run_js("""
let active = true, argv = [], starts = 0, stops = 0;
const debounce = {stop() {stops++}, restart() {starts++}};
const timeout = {stop() {stops++}};
const root = {active:true, requested:true, expression:'1+2', answer:'3', item:{input:'1+2'}};
const request = {failure:''}, process = {running:true};
const I18n = {tr: s => s}, Quickshell = {clipboardText: ''};
let failure = '', input = '1+2', answer = '', item = root.item;
let requested = true, expression = input, collected = true, exited = true, exitCode = 0;
const output = {text: JSON.stringify({schemaVersion:1, command:'tool.calculator',
    expression:'1+2', state:'valid', ok:true, answer:'3'})};
""" + "\n".join(function(qml, name) for name in ("schedule", "copyResult", "complete"))
            + "\nfunction expire() " + timeout_handler + "\nfunction destroy() " + teardown + """
schedule(); assert.equal(active, false); assert.equal(starts, 0);
argv = Calculator.command('backend', input); schedule(); assert.equal(starts, 1);
root.expression = '1+3'; complete(); assert.equal(answer, '');
root.expression = '1+2'; root.active = false; complete(); assert.equal(answer, '');
root.active = true; expire(); assert.equal(process.running, false); assert.ok(request.failure);
failure = request.failure; complete(); assert.equal(answer, '');
failure = ''; complete(); assert.equal(answer, '3');
requested = false; assert.equal(copyResult(0), false);
requested = true; expression = '1+4'; assert.equal(copyResult(0), false);
expression = '1+2'; assert.equal(copyResult(0), true); assert.equal(Quickshell.clipboardText, '3');
process.running = true; destroy(); assert.equal(process.running, false); assert.equal(stops, 4);
""")

    def test_alt_shortcuts_ignore_ime_repeat_and_out_of_range_and_preserve_ctrl_modes(self):
        window = source("LauncherWindow.qml")
        self.run_js("""
const Qt = {NoModifier:0, ControlModifier:1, AltModifier:2, ShiftModifier:4, KeypadModifier:8};
for (const [idx, name] of '0123456789'.split('').entries()) Qt['Key_' + name] = 30 + idx;
for (const [idx, name] of ['Control','Alt','Tab','Backtab','Escape','Left','Right','Up','Down',
     'Return','Enter','K','C','Backspace','PageUp','PageDown'].entries()) Qt['Key_' + name] = 50 + idx;
const activations = [], modes = [], pages = [], copied = [];
const searchBar = {inputComposing:false}, LauncherState = {externalDragActive:false};
const resultsPanel = {pageSize:6}, session = {slashDraft:false};
const fileProvider = {copyPath:idx=>copied.push(idx)};
const root = {mode:'search', modeRailExpanded:false, activeResults:[{},{}], windowPhase:'open',
  setLocalMode:mode=>modes.push(mode), setRailExpanded() {}, selectResult(i) {this.selectedResultIndex=i; return true;},
  activateSelected() {activations.push(this.selectedResultIndex);}, moveSelectionByOffset:n=>pages.push(n)};
""" + function(window, "activateResult") + "\n" + function(window, "handleKey") + """
root.activateResult = activateResult;
function key(name, modifiers, repeat=false) {
    const e = {key:Qt["Key_" + name], modifiers:modifiers, isAutoRepeat:repeat};
    handleKey(e,true); return e.accepted;
}
key('1',1); key('2',1); key('3',1); assert.deepEqual(modes,['apps','wallpapers','files']);
searchBar.inputComposing=true; assert.equal(key('1',2), false); searchBar.inputComposing=false;
key('1',2,true); key('9',2); root.queryUpdating=true; key('1',2); root.queryUpdating=false;
key('2',2); assert.deepEqual(activations,[1]);
key('PageUp',0); key('PageDown',0); assert.deepEqual(pages,[-6,6]);
root.mode='files'; key('C',5); assert.deepEqual(copied,[1]);
""")
