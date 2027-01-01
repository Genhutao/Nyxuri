import QtQuick
import QtTest
import qs.commons
import qs.services
import "host"
import "widgets"
import "common"

Window {
    id: win
    width: 520
    height: 360
    visible: true
    property string outputName: "A"
    property bool autoHideEnabled: false
    property bool mustShow: false
    property bool hideHold: false
    property real barVisualOpacity: 1
    property int edits: 0
    property string edge: "top"
    property string style: "end4"
    property bool shortcuts: true
    property bool sparse: false
    property bool apps: false
    readonly property bool rail: edge === "left" || edge === "right"
    readonly property var axes: ({position:edge, superReveal:shortcuts, scrollWrap:false})
    readonly property BarEdgeSlide slide: BarEdgeSlide {
        hidden: true
        available: !GlobalStates.screenLocked
        thickness: 32
        edge: win.edge
    }
    TestEvent { id: hand }
    Workspaces {
        id: workspaces
        widgetBar: win
        widgetEntry: ({overrides:{shown:3, style:win.style, hideEmpty:win.sparse, showAppIcons:win.apps}})
        x: 24
        y: 24
    }
    BarHoverPill {
        id: pill
        x: 224
        y: 32
        icon: "volume_up"
        text: "48%"
        vertical: win.rail
    }
    BarCapsule {
        id: group
        x: 280
        y: 144
        widgetName: "capsuleGroup"
        widgetEntry: ({uid:"group", members:[{uid:"a",widgetId:"one"}, {uid:"b",widgetId:"two"}]})
        vertical: win.rail
        onEditRequested: ++win.edits
    }
    function descendant(node, key) {
        if (node && key in node)
            return node;
        for (let item of node?.children ?? []) {
            const found = descendant(item, key);
            if (found)
                return found;
        }
        return null;
    }
    function use(index) {
        const list = [1, 2, 3, 4, 5, 6].map(idx =>
            ({output:"A", idx, isActive:idx === index, id:100 + idx, name:"Index " + idx}));
        list.push({output:"B", idx:1, id:201, isActive:true});
        CompositorDriver.workspaceList = list;
    }
    function move(item, x, y) {
        hand.mouseMove(item, x, y, 0, Qt.NoButton, Qt.NoModifier);
    }
    Component.onCompleted: {
        use(1);
        CompositorDriver.windows = [1, 2, 3, 6].map(idx => ({workspaceId:100 + idx, appId:"app" + idx}));
    }
    Timer {
        interval: 80
        running: true
        repeat: true
        property int step: 0
        property int frames: 0
        onTriggered: {
            ++step;
            const ws = workspaces;
            const highlight = descendant(group, "bounds");
            const pair = descendant(ws, "indexPair")?.indexPair;
            switch (step) {
            case 1:
                if (slide.offset !== -32 || slide.alpha || slide.transition.running || slide.atRest) return Qt.exit(40);
                slide.hidden = false;
                if (!slide.transition.running || slide.atRest) return Qt.exit(41);
                if (!ws.travel || ws.width !== 84 || ws.activeNumber !== 1 || ws.effects || !pair) return Qt.exit(10);
                if (ApplicationService.requests || !group.hasContent || !group.highlights) return Qt.exit(11);
                move(ws, 28, 12);
                if (ws.pointerIndex < 0.4 || ws.pointerIndex > 0.6 || !ws.pointerOver) return Qt.exit(12);
                hand.mousePress(ws, 36, 12, Qt.LeftButton, Qt.NoModifier, 0);
                if (!ws.containsPress || CompositorDriver.lastFocus !== 102) return Qt.exit(13);
                hand.mouseRelease(ws, 36, 12, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseClick(ws, 36, 12, Qt.RightButton, Qt.NoModifier, 0);
                if (CompositorDriver.overview !== 1) return Qt.exit(14);
                hand.mouseWheel(ws, 36, 12, Qt.NoButton, Qt.NoModifier, 0, 120, 0);
                hand.mouseWheel(ws, 36, 12, Qt.NoButton, Qt.NoModifier, 120, 0, 0);
                if (CompositorDriver.shifts !== 0) return Qt.exit(37);
                hand.mouseWheel(ws, 36, 12, Qt.NoButton, Qt.NoModifier, 0, -120, 0);
                if (CompositorDriver.shifts !== 1) return Qt.exit(38);
                move(pill, 6, 8);
                if (!pill.revealed) return Qt.exit(15);
                use(2);
                break;
            case 2:
                // A cold software scene can deliver the next timer event
                // before the first animation tick, especially on a busy VM.
                if (!pill.fraction && pill.revealed && ++frames < 15) {
                    --step;
                    return;
                }
                if (!pill.fraction) return Qt.exit(16);
                if (!pair || Math.abs(pair.idx1 - pair.idx2) > 0.65001) return Qt.exit(39);
                const active = descendant(ws, "indexPair").indicatorRectangle;
                if (Math.abs(active.roll) > 11 || active.roll * (pair.idx1 - pair.idx2) < 0) return Qt.exit(48);
                move(group, 14, group.height/2);
                if (pill.revealed || !highlight || !highlight.bounds) return Qt.exit(17);
                const first = highlight.bounds.start;
                const seam = group.width / 2;
                move(group, seam - 4, group.height/2);
                const offset = highlight.bounds.start;
                const pitch = highlight.inclination;
                if (pitch <= 0 || offset <= first) return Qt.exit(49);
                hand.mousePress(group, seam - 4, group.height/2, Qt.LeftButton, Qt.NoModifier, 0);
                if (Math.abs(highlight.bounds.start - offset) > 0.01 || Math.abs(highlight.inclination - pitch) > 0.01)
                    return Qt.exit(50);
                hand.mouseRelease(group, 0, 0, Qt.LeftButton, Qt.NoModifier, 0);
                move(group, seam + 4, group.height/2);
                if (highlight.inclination >= 0) return Qt.exit(51);
                Appearance.pointerTilt = 0;
                if (highlight.inclination || M3Motion.planeAngle(24, 1, 11) <= 0) return Qt.exit(53);
                Appearance.pointerTilt = 1;
                Appearance.reducedMotion = true;
                if (highlight.inclination || active.roll) return Qt.exit(52);
                Appearance.reducedMotion = false;
                move(group, group.width/2, group.height/2);
                const between = highlight.bounds.start;
                move(group, group.width-14, group.height/2);
                if (!(first < between && between < highlight.bounds.start)) return Qt.exit(18);
                hand.mouseClick(group, 14, group.height/2, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseClick(group, 14, group.height/2, Qt.RightButton, Qt.NoModifier, 0);
                if (CompositorDriver.taps !== 1 || win.edits !== 1) return Qt.exit(19);
                use(3); use(1); use(2);
                slide.hidden = true;
                slide.hidden = false;
                GlobalStates.screenLocked = true;
                if (slide.offset || slide.transition.running || slide.alpha !== 1) return Qt.exit(42);
                if (ws.travel || pill.fraction || pair.motion.running || pair.idx1 !== 1) return Qt.exit(20);
                GlobalStates.screenLocked = false;
                use(4);
                if (pair.idx1 || pair.idx2 || pair.motion.running || ws.getWorkspaceIdAt(0) !== 4) return Qt.exit(21);
                win.sparse = true;
                if (ws.activeNumber !== 4 || ws.getWorkspaceIdAt(ws.workspaceIndexInGroup) !== 4) return Qt.exit(22);
                slide.hidden = true;
                win.edge = "left";
                win.apps = true;
                break;
            case 3:
                if (slide.offset !== -32 || slide.transition.running || slide.alpha) return Qt.exit(43);
                if (!ws.vertical || ws.height !== 56 || !ApplicationService.requests) return Qt.exit(23);
                hand.mouseClick(ws, 12, 42, Qt.LeftButton, Qt.NoModifier, 0);
                if (CompositorDriver.lastFocus !== 106) return Qt.exit(24);
                move(group, group.width/2, 14);
                if (!highlight?.vertical || !highlight.bounds) return Qt.exit(25);
                GlobalStates.superDown = true;
                win.outputName = "B";
                if (ws.shownCount !== 1 || ws.getWorkspaceIdAt(0) !== 1 || ws.workspaceIndexInGroup) return Qt.exit(26);
                win.style = "pills";
                break;
            case 5:
                if (!ws.superPressAndHeld) {
                    // Allow delayed timer delivery on a shared CI machine.
                    --step;
                    return;
                }
                if (!ws.implicitHeight) return Qt.exit(27);
                win.shortcuts = false;
                if (ws.superPressAndHeld) return Qt.exit(28);
                win.outputName = "A";
                win.sparse = false;
                win.edge = "right";
                win.style = "gnome";
                break;
            case 6:
                if (slide.offset !== 32 || slide.transition.running) return Qt.exit(44);
                slide.thickness = 50;
                if (slide.offset !== 50) return Qt.exit(45);
                if (ws.height !== 64 || ws.width !== ws.barCapsuleCross) return Qt.exit(29);
                use(5);
                hand.mouseClick(ws, 12, 18, Qt.LeftButton, Qt.NoModifier, 0);
                if (CompositorDriver.lastFocus !== 104) return Qt.exit(30);
                win.style = "ticks";
                win.edge = "bottom";
                break;
            case 7:
                if (ws.width !== 48 || ws.vertical) return Qt.exit(31);
                win.style = "dots";
                break;
            case 8:
                if (ws.width !== 72) return Qt.exit(32);
                use(4);
                win.autoHideEnabled = true;
                if (ws.motionAllowed || pill.travel || group.highlights) return Qt.exit(33);
                win.mustShow = true;
                if (!ws.travel || !pill.travel || !group.highlights) return Qt.exit(34);
                Appearance.animationsEnabled = false;
                slide.hidden = false;
                if (slide.offset || slide.alpha !== 1 || slide.transition.running || !slide.atRest) return Qt.exit(46);
                slide.hidden = true;
                if (slide.offset !== 50 || slide.alpha || slide.transition.running || slide.atRest) return Qt.exit(47);
                move(pill, 8, 8);
                if (pill.fraction !== 1 || pill.travel || ws.travel) return Qt.exit(35);
                move(ws, 8, 8);
                if (pill.fraction || !ws.pointerOver) return Qt.exit(36);
                Appearance.uiFontScale = 1.5;
                const bar = {axes:{fontScale:1.2, iconScale:0.8}};
                const entry = {overrides:{fontScale:0.8, iconScale:1.25}};
                if (Math.abs(BarScale.fontFor(bar, entry) - 1.44) > 0.0001) return Qt.exit(48);
                if (BarScale.iconFor(bar, entry) !== 1) return Qt.exit(49);
                return Qt.exit(0);
            }
        }
    }
    Timer { running: true; interval: 7000; onTriggered: Qt.exit(99) }
}
