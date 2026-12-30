"""Exercise the control center's actual sizing, editing and input code."""
from __future__ import annotations

import json
import shutil
import subprocess
import unittest

from tests.shell.sidebars.test_sidebars_m3 import QUICKSETTINGS, SHELL, _fn_source
from tests.utils import TempEnv


@unittest.skipUnless(shutil.which("node"), "Node is required for QML JavaScript tests")
class QuickSettingsLayoutTest(unittest.TestCase):
    def setUp(self):
        self.env = self.enterContext(TempEnv())

    def run_js(self, script):
        source = (QUICKSETTINGS / "QuickSettingsLayout.js").read_text(encoding="utf-8")
        result = subprocess.run(
            ["node", "-"],
            input=source + "\n" + script,
            text=True,
            encoding="utf-8",
            capture_output=True,
            cwd=self.env.home,
            timeout=20,
        )
        self.assertEqual(result.args, ["node", "-"])
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_grid_keeps_every_order_and_span_in_bounds(self):
        result = self.run_js("""
const assert = require("node:assert/strict");
let count = 0;
for (const width of [248, 288, 319, 388, 401, 608]) {
  for (const scale of [0.75, 1, 1.5]) {
    for (let mask = 0; mask < 256; mask++) {
      const toggles = Array.from({length: 8}, (_, i) => ({ size: 1 + ((mask >> i) & 1) }));
      const cells = tiles(toggles, width, 8, 56, 60 + 76 * scale);
      assert.equal(cells.length, toggles.length);
      for (let i = 0; i < cells.length; i++) {
        const cell = cells[i];
        assert.ok(cell.x >= 0 && cell.width >= 48 && cell.x + cell.width <= width);
        if (i > 0) {
          const last = cells[i - 1];
          if (last.row === cell.row) {
            assert.equal(last.x + last.width + 8, cell.x);
            assert.equal(neighbor(cells, i, -1, 0), i - 1);
          } else {
            assert.equal(cell.x, 0);
            assert.equal(cell.y - last.y, 64);
            assert.equal(neighbor(cells, i, -1, 0), -1);
          }
        }
        if (cell.row > 0)
          assert.equal(cells[neighbor(cells, i, 0, -1)].row, cell.row - 1);
        if (cell.row < cells[cells.length - 1].row)
          assert.equal(cells[neighbor(cells, i, 0, 1)].row, cell.row + 1);
      }
      ++count;
    }
  }
}
console.log(JSON.stringify([count,tiles([], 200, 8, 56, 140)]));
""")
        self.assertEqual(result, [4608, []])

    def test_short_outputs_give_detail_priority_and_keep_back_accessible(self):
        result = self.run_js("""
const assert = require("node:assert/strict");
for (const natural of [144, 452, 680, 1250]) {
  for (const detail of [0, 240, 460, 5000]) {
    for (let available = 0; available <= 1400; available += 7) {
      const {primary,secondary} = stack(available, natural, detail, 12, 144, 240);
      assert.ok(primary >= 0 && primary <= natural && secondary >= 0);
      const used = primary + secondary + (primary && secondary ? 12 : 0);
      assert.ok(used <= available);
      if (detail > 0) {
        assert.ok(secondary >= Math.min(available, 240));
        assert.ok(primary === 0 || primary >= 144);
      } else {
        assert.equal(secondary, 0);
        assert.equal(primary, Math.min(available, natural));
      }
    }
  }
}
console.log(JSON.stringify([stack(300,452,380,12,144,240),stack(940,452,300,12,144,240)]));
""")
        self.assertEqual(result, [{"primary": 0, "secondary": 300}, {"primary": 452, "secondary": 300}])

    def test_dimming_and_backlight_round_trip_and_clamp(self):
        result = self.run_js("""
const assert = require("node:assert/strict");
for (const limit of [0, 0.25, 0.9]) {
  for (let i = 0; i <= 1000; i++) {
    const ratio = i / 1000;
    const levels = brightnessLevels(ratio, limit, 0.3);
    if (ratio < 0.3)
      assert.equal(levels.hardware, 0);
    else
      assert.equal(levels.dimming, 1);
    const back = brightnessPosition(levels.hardware, levels.dimming, limit, 0.3);
    assert.ok(Math.abs(back - ratio) < 1e-9);
  }
}
console.log(JSON.stringify([-1,0.3,1.25].map(v=>brightnessLevels(v,0.25,0.3))));
""")
        self.assertEqual(result, [
            {"hardware": 0, "dimming": 0.25},
            {"hardware": 0, "dimming": 1},
            {"hardware": 1, "dimming": 1},
        ])

    def test_editor_undo_restores_exact_sequence_and_limits_history(self):
        config = QUICKSETTINGS / "QuickToggleConfig.qml"
        panel = QUICKSETTINGS / "AndroidQuickPanel.qml"
        functions = ("defaultToggles", "normalizeToggles", "indexOfType", "refreshBindings",
                     "toggleEnabled", "toggleSize", "move", "resetDefaults", "restore")
        script = "\n".join(_fn_source(config, name) for name in functions)
        script += "\n" + _fn_source(panel, "change") + "\n" + _fn_source(panel, "undoLastChange")
        script += """
const assert = require("node:assert/strict");
const Qt = {callLater: (fn, type) => fn(type)};
const list = {history: [], changing: false, get canUndo(){return !!this.history.length;},
              focusType: type => {list.focus = type;}};
const root = {toggles:defaultToggles(),availableTypes:defaultToggles().map(item=>item.type),
              save:()=>{root.saved=JSON.stringify(root.toggles);}};
const QuickToggleConfig = root;
"""
        script += "Object.assign(root, {" + ",".join(functions) + "});\n"
        script += """
assert.deepEqual(root.normalizeToggles([]),defaultToggles());
assert.deepEqual(root.normalizeToggles([{type:"unknown"}]),defaultToggles());
change("up","network");
assert.equal(list.history.length,0);
change("down","network");
change("size","network");
change("visibility","network");
assert.equal(root.indexOfType("network"),-1);
undoLastChange();
assert.equal(root.indexOfType("network"),1);
assert.equal(root.toggles[1].size,1);
undoLastChange();
assert.equal(root.toggles[1].size,2);
undoLastChange();
assert.equal(root.saved,JSON.stringify(defaultToggles()));
for(let i=0;i<50;i++) change("size","audio");
assert.equal(list.history.length,20);
change("reset","");
undoLastChange();
console.log(JSON.stringify([list.history.length, list.focus, list.changing]));
"""
        self.assertEqual(self.run_js(script), [19, "audio", False])

    def test_brightness_requires_a_valid_sample_including_zero(self):
        service = SHELL / "services/BrightnessService.qml"
        script = "\n".join(_fn_source(service, key) for key in (
            "sampleForRange", "parseBacklight", "parseDdcBrightness", "applyBacklight",
            "normalizeConnectorName", "isPanel",
        ))
        result = self.run_js(script + r"""
const assert = require("node:assert/strict");
const root = {sampleForRange, normalizeConnectorName, brightnessChanged() { changes++; }};
const backlightState = {available: false, maxBrightness: 1200, brightness: 0};
let changes = 0, brightness = 0, rawMaxBrightness = 0, hasReading = false;
let useBacklight = false;
assert.deepEqual(["card0-eDP-1", "LVDS-1", "DSI-2", "DP-1", "HDMI-A-1"].map(isPanel),
                 [true, true, true, false, false]);
for (const text of ["", "missing", ",backlight,12,0,20", "kbd,leds,1,50%,2",
                     "p,backlight,NaN,0,200", "p,backlight,2a,0,20", "p,backlight,9,0,1",
                     "p,backlight,1,0,0", "p,backlight,-2,0,100", "p,backlight,,0,100"])
    assert.equal(parseBacklight(text), null);
for (const text of ["", "No monitor detected", "VCP 10 C 10 0", "VCP 10 C 10 5",
                     "VCP 10 C x 30", "VCP 12 C 40 80", "VCP 10 NC 1 80"])
    assert.equal(parseDdcBrightness(text), null);
assert.deepEqual(parseBacklight("intel,backlight,0,0%,1200\n"), {device:"intel", value:0, max:1200});
assert.deepEqual(parseBacklight("acpi,backlight,220,0,440"), {device:"acpi", value:0.5, max:440});
assert.deepEqual(parseDdcBrightness("VCP 10 C 0 250"), {max:250, value:0});
assert.deepEqual(parseDdcBrightness("VCP 10 C  135  180\n"), {max:180, value:0.75});
applyBacklight();
assert.equal(hasReading, false);
backlightState.available = true;
applyBacklight();
assert.equal(hasReading, false);
useBacklight = true;
applyBacklight();
assert.equal(hasReading, true);
assert.equal(brightness, 0);
backlightState.brightness = 0.7;
applyBacklight();
backlightState.available = false;
applyBacklight();
assert.equal(hasReading, false);
backlightState.available = true;
backlightState.brightness = 0.8;
applyBacklight();
console.log(JSON.stringify([hasReading, brightness, rawMaxBrightness, changes]));
""")
        self.assertEqual(result, [True, 0.8, 1200, 1])

    def test_unavailable_or_removed_display_cannot_write_or_dim(self):
        service = SHELL / "services/BrightnessService.qml"
        script = "\n".join(_fn_source(service, key) for key in (
            "setBrightnessForScreen", "syncBrightness", "backlightCommand",
        ))
        script += "\n" + _fn_source(QUICKSETTINGS / "QuickSliders.qml", "applyBrightness")
        result = self.run_js(script + """
const assert = require("node:assert/strict");
const writes = [];
const setProcess = {exec(args) {writes.push(args);}};
const monitor = {available: false, setBrightness(v) {brightness = v; syncBrightness();}};
const backlightState = {deviceName:"intel"};
const root = {screen:"target", monitors:[monitor], brightnessValue:0.55, backlightCommand,
    get brightnessAvailable() {return !!this.getMonitorForScreen(this.screen)?.available;},
    getMonitorForScreen(screen) {return screen === "target" ? monitor : null;},
    brightnessLevels(position) {return brightnessLevels(position, 0.25, 0.3);}};
const BrightnessService = {setBrightnessForScreen};
const DisplayColor = {dimming:1, setDimming(d){this.dimming = d;}};
let brightness = 0.55, isDdc = false, busNum = "4", rawMaxBrightness = 200;
const available = true;
applyBrightness(0.1);
setBrightnessForScreen("target",0.7,false);
assert.equal(DisplayColor.dimming,1);
assert.equal(writes.length,0);
monitor.available = true;
setBrightnessForScreen("removed",0.85,false);
applyBrightness(NaN);
assert.equal(writes.length,0);
applyBrightness(0.65);
isDdc = true;
setBrightnessForScreen("target",0.75,false);
root.monitors = [];
syncBrightness();
console.log(JSON.stringify(writes));
""")
        self.assertEqual(result, [
            ["brightnessctl", "--class", "backlight", "--device", "intel", "s", "50%", "--quiet"],
            ["ddcutil", "-b", "4", "setvcp", "10", "150"],
        ])

    def test_position_tracking_only_runs_for_a_visible_expanded_player(self):
        code = _fn_source(QUICKSETTINGS / "MediaPlayerCard.qml", "updatePositionTracking")
        events = self.run_js(code + """
const events = [];
let trackingPosition = false;
const MediaService = {
  acquirePositionTracking(){ events.push("start"); },
  releasePositionTracking(){ events.push("stop"); }
};
const root = {activeTracking:false, hasPlayer:true, expanded:true};
updatePositionTracking();
root.activeTracking = true;
updatePositionTracking();
updatePositionTracking();
root.expanded = false;
updatePositionTracking();
root.hasPlayer = false;
updatePositionTracking();
root.expanded = true;
updatePositionTracking();
root.hasPlayer = true;
updatePositionTracking();
root.activeTracking = false;
updatePositionTracking();
updatePositionTracking();
console.log(JSON.stringify(events));
""")
        self.assertEqual(events, ["start", "stop", "start", "stop"])
