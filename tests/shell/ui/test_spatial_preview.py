"""Production renderer, camera, gesture and history contracts in a temporary Qt tree."""
from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import unittest

from tests.shell._config_js import _module, run_config_js
from tests.shell.ui.test_m3e_controls import COMMONS_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


RENDER = r"""
const assert = require("node:assert/strict");
const colors = {
    primary:"#b9c7ff", secondary:"#e1dfef", on_primary:"#121e44",
    tertiary:"#fbceea", surface_container:"#172035", on_surface:"#fbf8ff"
};
const studio = Scene.createSpatialScene();
const independent = Scene.createSpatialScene();
const pose = {
    colors, yaw:26, pitch:23, spin:0, perspective:1, zoom:1, depth:1, corner:1,
    objectFocus:0, controlsFocus:0, dockFocus:0, wifi:true, bluetooth:false,
    brightness:.76, volume:.47, app:2, lift:1, kind:0, border:false
};
let stack = 0, faces = 0, strokes = 0, vertices = 0, runs = 0;
const inks = new Set();
const finite = (...v) => { assert.ok(v.every(Number.isFinite)); vertices++; };
const gradient = (...v) => { finite(...v); let previous = -1; return {
    addColorStop(offset, color) {
        assert.ok(offset >= 0 && offset <= 1);
        assert.ok(offset >= previous, "reflection stops must remain ordered at extreme camera angles");
        previous = offset;
        assert.ok(!/NaN|Infinity/.test(color));
    }
}; };
const ctx = {
    save() { stack++; }, restore() { assert.ok(stack-- > 0); },
    beginPath(){}, closePath(){}, clip(){},
    stroke(){ strokes++; inks.add(this.strokeStyle); },
    fill(){ faces++; inks.add(this.fillStyle); assert.ok(!/NaN|Infinity/.test(this.fillStyle)); },
    moveTo:finite, lineTo:finite, fillRect:finite, translate:finite, scale:finite,
    createLinearGradient:gradient, createRadialGradient:gradient
};
function draw(overrides, w=740, h=380) {
    faces = strokes = vertices = 0;
    inks.clear();
    const result = studio.render(ctx,w,h,{...pose,...overrides});
    assert.equal(stack,0);
    assert.ok(vertices && (faces || strokes));
    assert.equal(studio.hitTest(-9999,-9999),0);
    for (const hit of result) {
        assert.ok(hit.points.length > 3);
        for (const p of hit.points) finite(...p);
    }
    runs++;
    return result;
}
function pick(hit) {
    const mean = i=>hit.points.reduce((s,p)=>s+p[i],0) / hit.points.length;
    assert.equal(studio.hitTest(mean(0),mean(1)),hit.id);
}
for (const [w,h] of [[260,188],[810,380],[1920,1080]]) {
    for (const perspective of [0,.61,1]) {
        for (const yaw of [-54,26,54]) {
            const pitch = yaw > 30 ? -42 : 54;
            const aim = {perspective,yaw,pitch,depth:yaw===26 ? 0 : 1.5};
            const hits = draw({...aim,controlsFocus:1},w,h);
            assert.deepEqual(hits.map(x=>x.id), [2,10,11,12,13]);
            for (const hit of hits.slice(1)) {
                pick(hit);
                if (hit.id < 12) continue;
                const a=hit.start, b=hit.end;
                const da=1-a[2]*perspective/1520, db=1-b[2]*perspective/1520;
                for (const t of [0,.12,.47,.89,1]) {
                    const coordinate=i=>((1-t)*a[i]*da+t*b[i]*db)/((1-t)*da+t*db);
                    const actual=studio.levelAt(hit.id,coordinate(0),coordinate(1));
                    assert.ok(Math.abs(actual-t)<1e-7, [actual,t]);
                }
                assert.equal(studio.levelAt(hit.id,2*a[0]-b[0],2*a[1]-b[1]),0);
                assert.equal(studio.levelAt(hit.id,2*b[0]-a[0],2*b[1]-a[1]),1);
            }
            const dock=draw({...aim,dockFocus:1,app:4,corner:2,border:true},w,h);
            assert.deepEqual(dock.map(h=>h.id),[3,20,21,22,23,24,25]);
            dock.slice(1).forEach(pick);
            assert.equal(studio.levelAt(12,0,0),-1);
        }
    }
}
for (const kind of [0,1,2]) {
    const surface={kind,objectFocus:1,transparent:true};
    const full=draw(surface);
    assert.equal(full.length,1);
    pick(full[0]);
    const resting=faces;
    assert.ok(inks.size>40);
    draw({...surface,perspective:0,spin:-97});
    assert.equal(inks.size,1);
    assert.equal(faces+strokes,1, "flat icon is a single vector path");
    draw({...surface,perspective:.58,interactive:true});
    assert.ok(inks.size>20);
    const turning=faces;
    draw({...surface,perspective:.58,interactive:true},48,48);
    assert.ok(faces<turning, "small marks use a smaller mesh");
    draw({...surface,perspective:0,interactive:true},48,48);
    assert.equal(inks.size,1);
    assert.equal(faces+strokes,1);
    draw({...surface,interactive:true});
    assert.ok(faces < resting * .65, [faces,resting]);
    draw(surface);
    assert.equal(faces,resting);
    for (const spin of [-725,0,129,347]) {
        draw({kind,spin,depth:1.5,zoom:1.6,corner:0,objectFocus:.41,controlsFocus:.57});
    }
}
const all=draw({});
assert.deepEqual(all.map(h=>h.id),[1,2,3]);
independent.render(ctx,245,180,{...pose,controlsFocus:1});
all.forEach(pick);
assert.equal(independent.levelAt(13,20,32)>=0,true);
assert.equal(studio.levelAt(13,20,32),-1);
console.log(JSON.stringify({runs}));
"""


def make_preview_probe(home: Path) -> tuple[Path, Path]:
    imports = home / "imports"
    qs = imports / "qs"
    svc = qs / "services"
    for src in [
        *("commons/" + name for name in COMMONS_FILES),
        "commons/SpatialScene.js", "commons/SidebarPolicy.js", "commons/i18n/Languages.js",
        "services/config/SchemaDefs.js", "services/config/ConfigSchema.js",
        "ui/BoundaryFeedback.qml", "ui/SpatialCanvas.qml", "ui/TransitionBlur.qml", "ui/MaterialSymbol.qml",
        "ui/DepthTransition.qml",
        "plugins/settings/SpatialStage.qml", "plugins/settings/SpatialMotionSample.qml",
        "plugins/settings/SpatialBackend.qml", "plugins/settings/SpatialValues.js",
        "plugins/sidebars/common/SidebarGrip.qml",
        *("ui/m3/" + name + ".qml" for name in
          ("Label", "Surface", "Elevation", "SpatialAnim", "EffectsAnim", "ColorAnim", "RevealContainer",
           "StateLayer", "FocusIndicator", "Button", "ButtonSurface", "MorphSurface")),
    ]:
        (qs / src).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SHELL_DIR / src, qs / src)

    def singleton(dest, body):
        dest.write_text("pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n", encoding="utf-8")

    qu = imports / "Quickshell"
    qu.mkdir()
    (qu / "Singleton.qml").write_text(
        "import QtQuick\nQtObject { default property list<QtObject> data }", encoding="utf-8"
    )
    singleton(qs / "commons/i18n/I18n.qml", "function tr(key) { return key; }")
    singleton(svc / "ConfigService.qml", """
        property bool degraded: false
        property bool loading: false
        property bool promotePending: false
        property var userBase: ({ effects: { shellTravelScale: 0.75 } })
    """)
    singleton(svc / "PersonalizationConfig.qml", """
        id: root
        property bool ready: true
        property bool shellBlurEnabled: true
        property string shellDetailMotion: "subtle"
        property string shellSpatialView: "perspective"
        property real shellSpatialDepth: 1
        property real shellPointerTilt: 1
        property real shellTravelScale: 1
        property real shellPressScale: 1
        property real shellStaggerScale: 1
        property real shellShakeScale: 1
        property real shellDefocusScale: 1
        property real shellStateLayerScale: 1
        property real shellFocusWidth: 2
        property int saves: 0
        function save() { ++saves; }
        function setValue(key,value,persist) {
            root[key]=value;
            if (persist)
                save();
        }
    """)
    for folder in (qu, qs / "commons", qs / "commons/i18n", qs / "ui", qs / "ui/m3", svc,
                   qs / "plugins/settings", qs / "plugins/sidebars/common"):
        name = ".".join(folder.relative_to(imports).parts)
        _write_qmldir(folder, name, list(folder.glob("*.qml")))
    probe = home / "spatial.qml"
    probe.write_text(PROBE, encoding="utf-8")
    return imports, probe


PROBE = r"""import QtQuick
import QtQuick.Window
import qs.commons
import qs.services
import qs.ui
import qs.plugins.settings
import qs.plugins.sidebars.common

Window {
    id: win
    visible: true
    width: 720
    height: 616
    property int closedCount: 0
    property int passes: 0
    property int polls: 0

    SpatialBackend { id: backend }
    SpatialStage { id: stage; width: 508; height: 320 }
    Item { id: sheet; x: 40; y: 350; width: 300; height: 180 }
    SidebarGrip {
        id: grip
        sheet: sheet
        exposure: 1
        presented: true
        operational: true
        onLeft: true
        onDismissRequested: win.closedCount++
    }
    SpatialMotionSample { id: sample; width: 294; height: 255; y: 345; x: 395 }
    Item {
        id: owner
        width: 32; height: 32
        transform: BoundaryFeedback { id: feedback; owner: owner }
    }
    function check(ok, label) {
        if (!ok)
            throw new Error(label);
        ++passes;
    }
    function history() {
        const p=PersonalizationConfig;
        check(backend.editable && !backend.canUndo && !backend.canRedo, "clean state");
        check(backend.declared.shellTravelScale===0.75, "configured base");
        for (let i=0; i<33; ++i)
            check(backend.change("shellTravelScale",i/32,false), "preview");
        check(p.saves===0 && !backend.canUndo, "no gesture writes");
        backend.change("shellTravelScale",1,true);
        check(!backend.canUndo, "return to start is not a history entry");
        const n=p.saves;
        backend.change("shellFocusWidth",2.5,false);
        backend.change("shellFocusWidth",2.7,false);
        backend.finishPreview();
        check(p.saves===n+1 && backend.canUndo, "commit final preview once");
        const before=backend.serialize();
        const candidate=backend.parse('{"shellSpatialView":"flat","shellShakeScale":0.12}');
        check(backend.changes(candidate).length===2 && backend.apply(candidate), "two keys one action");
        check(p.saves===n+2 && p.shellFocusWidth===2.7, "single save and preserve");
        check(!backend.apply(candidate) && p.saves===n+2, "no duplicate write");
        backend.step(false);
        check(backend.serialize()===before && backend.canRedo, "undo");
        backend.step(true);
        check(p.shellSpatialView==="flat" && !backend.canRedo, "redo");
        p.shellSpatialView="perspective";
        check(!backend.canUndo, "foreign changes are not undone");
        backend.change("shellTravelScale",0.75);
        check(backend.past.length===1, "history restarted");
        backend.change("shellPressScale",0.45,false);
        p.setValue("shellSpatialView","flat",true);
        backend.change("shellPressScale",0.42,false);
        backend.finishPreview();
        check(backend.past.length===1, "external projection starts a new history during drag");
        backend.step(false);
        check(p.shellSpatialView==="flat" && p.shellPressScale===1, "undo only the dragged axis");
        backend.step(true);
        check(p.shellSpatialView==="flat" && p.shellPressScale===0.42, "redo retains external projection");
        backend.change("shellFocusWidth",3.2,false);
        p.setValue("shellSpatialView","perspective",true);
        backend.change("shellFocusWidth",3.6,true);
        backend.step(false);
        check(p.shellSpatialView==="perspective" && p.shellFocusWidth===2.7, "release also merges external changes");
        for (let k=0;k<28;++k)
            backend.change("shellTravelScale",k/25);
        check(backend.past.length===16, "bounded history");
        backend.change("shellPressScale",0.5,false);
        const count=p.saves;
        ConfigService.loading=true;
        check(!backend.editable && !backend.preview, "reload cancels drag");
        check(!backend.apply(candidate) && !backend.change("shellTravelScale",1), "read only");
        ConfigService.loading=false;
        ConfigService.degraded=true;
        check(!backend.editable && p.saves===count, "degraded");
        ConfigService.degraded=false;
        ConfigService.promotePending=true;
        check(!backend.editable && p.saves===count, "promotion");
        ConfigService.promotePending=false;
        check(!backend.parse('{"shellTravelScale":"1"}'), "reject invalid");
        check(!backend.parse('{"shellTravelScale":0.4,"shellTravelScale":1}'), "duplicate change");
        check(!backend.parse('{"effects":{"shellPressScale":0,"shellPressScal\\u0065":1}}'), "escaped duplicate");
    }
    function gestures() {
        check(grip.threshold===96 && grip.x===340, "left hit strip");
        grip.distance=76;
        check(grip.offset===-76, "left follows");
        grip.release(false);
        check(!grip.dismissing && !closedCount, "short drag");
        grip.distance=130;
        grip.release(true);
        check(!grip.dismissing && !closedCount, "canceled");
        grip.onLeft=false;
        check(!grip.distance && grip.x===40-grip.width, "side reset");
        grip.distance=100;
        check(grip.offset===100 && grip.strength<1, "right follows");
        grip.release(false);
        check(grip.dismissing && closedCount===1, "one request");
        grip.release(false);
        check(closedCount===1, "no double request");
        grip.presented=false;
        check(!grip.distance && !grip.dismissing, "no residual movement");
        feedback.play();
        check(feedback.running, "shake starts");
        owner.visible=false;
        check(!feedback.running && feedback.x===0, "shake stops when hidden");
        owner.visible=true;
        stage.select(1);
        stage.turn(45,-6,0,0,14);
        check(stage.spin===59 && stage.pitch===6, "independent orbit");
        stage.advance();
        check(stage.sculptureKind===1, "change shape");
        stage.select(2);
        stage.activate(10,0,0);
        stage.activate(11,0,0);
        check(!stage.previewWifi && stage.previewBluetooth, "local toggles");
        stage.select(3);
        stage.activate(24,0,0);
        check(stage.chosenApp===4, "dock hit");
        stage.resetView();
        check(stage.spin===0 && stage.zoom===1 && stage.pitch===23, "reset view");
        stage.play();
        check(stage.running, "opening");
        Appearance.spatialView="flat";
        check(!stage.running && stage.transitioning, "flatten interrupts opening");
        Appearance.reducedMotion=true;
        check(!stage.transitioning && stage.projection===0 && !stage.canOrbit, "snap flat");
        stage.turn(-20,10,0,0,0);
        check(stage.yaw===26, "no reorientation in flat");
        Appearance.spatialView="perspective";
        check(!stage.transitioning && stage.projection===1, "snap 3D");
        sample.offset=80;
        sample.release(true);
        check(sample.offset===0 && sample.open && !sample.defocus, "canceled sample");
        sample.offset=-130;
        sample.release(false);
        check(!sample.open, "dismissed sample");
        sample.show();
        check(sample.open && !sample.offset, "reset sample");
        const saves=PersonalizationConfig.saves;
        sample.showSymbol=true;
        check(!sample.canLift, "a symbol must not override reduced motion");
        sample.activate();
        sample.showSymbol=false;
        sample.toggle();
        check(!sample.open, "card cannot be dismissed");
        sample.showSymbol=true;
        sample.showSymbol=false;
        check(sample.open && !sample.offset, "switching to a dismissed card with reduced motion");
        check(PersonalizationConfig.saves===saves, "local sample wrote preferences");
        stage.select(4);
        check(stage.sampling && !stage.canAnimate, "motion pad");
        stage.select(0);
        Appearance.reducedMotion=false;
        stage.select(1);
        check(stage.transitioning, "enter object");
        stage.visible=false;
        check(!stage.transitioning, "hidden stops transition");
        stage.visible=true;
    }
    Timer {
        running: true
        interval: 50
        repeat: true
        onTriggered: {
            if (++win.polls>95)
                Qt.exit(4);
            const surface=stage.children[0];
            if (!surface._scene)
                return;
            stop();
            try {
                win.check(surface.pick(-1,-1)===0,"drawn");
                win.history();
                win.gestures();
                win.check(!surface._scene, "hidden releases hit map");
                win.check(win.passes>70, "all checks");
                Qt.exit(0);
            } catch (e) {
                console.error(String(e));
                Qt.exit(2);
            }
        }
    }
}
"""


class SpatialPreview(unittest.TestCase):
    def test_renderer_hits_roundtrip_and_moving_mesh(self):
        result = run_config_js(self, _module("Scene", "commons/SpatialScene.js", "createSpatialScene") + RENDER)
        self.assertEqual(result["runs"], 88)

    @unittest.skipUnless(QML_RUNNER.is_file(), "requires the optional Qt 6 QML runner")
    def test_projection_history_and_surface_gestures(self):
        with TempEnv() as env:
            imports, probe = make_preview_probe(env.home)
            cmd = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, capture_output=True, text=True, timeout=20,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QML_IMPORT_PATH": str(imports), "QT_ASSUME_STDERR_HAS_CONSOLE": "1"},
            )
            self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(imports), str(probe)])
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            for warning in ("Binding loop", "Cannot assign", "Unable to assign", "TypeError",
                            "ReferenceError", "Error:", "Cannot read"):
                self.assertNotIn(warning, output)
