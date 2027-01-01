// Fork & Trim: iNiR's pinned-app panel, Nyxuri DockWindowMarks and bar menus.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import "../components"
import "../common"
import "PanelModel.js" as PanelModel

Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property bool atEnd: root.barAxes.position === "bottom" || root.barAxes.position === "right"
    readonly property real slotSize: root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes)
                                                  : PersonalizationConfig.resolvedBarHeight(root.barAxes)
    readonly property real cross: Math.max(18, root.slotSize - 2 * (root.widgetEntry?.overrides?.verticalInset ?? root.barAxes.capsuleVerticalInset ?? 4))
    readonly property real btnSize: Math.min(root.cross, Math.max(18, Math.round(root.slotSize * 0.78)))
    readonly property real iconSize: Math.min(root.btnSize - 4, Math.round(root.slotSize * 0.62 * BarScale.iconFor(root.widgetBar, root.widgetEntry)))
    readonly property real btnSpacing: M3Tokens.dp(2)
    readonly property real pitch: root.btnSize + root.btnSpacing
    readonly property bool presented: BarMotion.presented(root)
    readonly property bool consumesRightClick: true
    readonly property bool hasContent: root._workOrder.length + root.activeUnpinned.length > 0
    readonly property bool showSeparator: root._workOrder.length > 0 && root.activeUnpinned.length > 0
        && root._workOrder[root._workOrder.length - 1] !== "SEPARATOR"
    readonly property real extraGap: root.showSeparator ? M3Tokens.spacing.small : 0
    readonly property real primary: Math.max(0, (root._workOrder.length + root.activeUnpinned.length) * root.pitch - root.btnSpacing + root.extraGap)
    implicitWidth: root.hasContent ? (root.vertical ? root.btnSize : root.primary) : 0
    implicitHeight: root.hasContent ? (root.vertical ? root.primary : root.btnSize) : 0

    // Keep service-owned data on the root. All delegates consume the same
    // snapshot, so a focus change never rebuilds every button or its menu.
    readonly property var pinnedApps: DockPinned.pinned ?? []
    readonly property var runningWindows: CompositorDriver.windows ?? []
    readonly property var projection: PanelModel.project(root.runningWindows, root.pinnedApps, root.toplevelFor)
    readonly property var activeUnpinned: root.projection.unpinned
    readonly property var focusedWindow: CompositorDriver.focusedWindow
    readonly property int focusedWindowId: Number(root.focusedWindow?.id ?? -1)
    property var _cycle: null
    property var _recent: Object.create(null)

    function toplevelFor(window) {
        return {id:Number(window.id), title:String(window.title || ""), activated:!!window.isFocused, iconPath:String(window.iconPath || "")};
    }
    function appEntryFor(appId) {
        return root.projection.apps[PanelModel.appKey(appId)] ?? null;
    }
    function deskEntryFor(appId) {
        const id = String(appId || "");
        if (!id || id === "SEPARATOR")
            return null;
        return ApplicationService.findById(id) ?? (id.endsWith(".desktop") ? ApplicationService.findById(id.slice(0, -8)) : null);
    }
    function launchEntry(entry) {
        if (entry)
            ApplicationService.launchApplication(entry);
    }
    function launchDesktopAction(entry, action) {
        if (entry && action)
            ApplicationService.launchApplicationAction(entry.id, action.id);
    }
    function togglePin(appId) {
        DockPinned.toggle(String(appId || ""));
    }
    function focusApp(appId) {
        const entry = root.appEntryFor(appId);
        if (!entry?.toplevels.length) {
            root.launchEntry(root.deskEntryFor(appId));
            return;
        }
        const recent = entry.toplevels.find(window => window.id === root._recent[entry.key]);
        const target = PanelModel.cycleTarget(entry.key, entry.toplevels, root.focusedWindowId, recent, 1, root._cycle, Date.now());
        root._cycle = target && CompositorDriver.focusWindow(target.id) ? target : null;
    }

    function recordFocus(): void {
        const key = PanelModel.appKey(root.focusedWindow?.appId || root.focusedWindow?.app_id);
        if (!key || root.focusedWindowId < 0)
            return;
        root._recent[key] = root.focusedWindowId;
        if (root._cycle && (root._cycle.key !== key || root._cycle.id === root.focusedWindowId))
            root._cycle = null;
    }
    onFocusedWindowChanged: root.recordFocus()
    onProjectionChanged: {
        if (!root.projection || !root._recent)
            return;
        for (const key of Object.keys(root._recent))
            if (!root.projection.apps[key])
                delete root._recent[key];
    }
    function actionsFor(id) {
        const desk = root.deskEntryFor(id);
        const pinned = root.pinnedApps.includes(id);
        const entries = [{iconName:"open_in_new", monochromeIcon:true, text:I18n.tr("New window"), enabled:!!desk,
            action:() => root.launchEntry(desk)}];
        for (const action of desk?.actions ?? [])
            entries.push({iconName:action.icon ?? "", text:action.name, action:() => root.launchDesktopAction(desk, action)});
        const windows = root.appEntryFor(id)?.toplevels ?? [];
        if (windows.length > 1) {
            entries.push({type:"separator"});
            for (const window of windows) {
                entries.push({iconName:window.id === root.focusedWindowId ? "check" : "window", monochromeIcon:true,
                    text:window.title || desk?.name || id, action:() => CompositorDriver.focusWindow(window.id)});
            }
        }
        entries.push({type:"separator"});
        entries.push({iconName:pinned ? "keep_off" : "keep", monochromeIcon:true,
            text:pinned ? I18n.tr("Unpin from dock") : I18n.tr("Pin to dock"), action:() => root.togglePin(id)});
        if (windows.length) {
            entries.push({iconName:"close", monochromeIcon:true, destructive:true,
                text:windows.length > 1 ? I18n.tr("Close all windows") : I18n.tr("Close window"),
                action:() => {
                    for (const window of windows)
                        CompositorDriver.closeWindow(window.id);
                }});
        }
        return entries;
    }

    // Work on a private visual order. Only a completed drag that changed
    // the order writes to DockPinned. A concurrent IPC update always wins.
    property var _workOrder: root.pinnedApps.slice()
    property int activeDragVisualIndex: -1
    property int _dragSerial: 0
    property real _dragOffset: 0
    readonly property bool dragging: root.activeDragVisualIndex >= 0
    function cancelDrag(): void {
        ++root._dragSerial;
        root.activeDragVisualIndex = -1;
        root._dragOffset = 0;
        root._workOrder = root.pinnedApps.slice();
    }
    function finishDrag(serial): void {
        if (serial !== root._dragSerial || !root.dragging)
            return;
        root.activeDragVisualIndex = -1;
        root._dragOffset = 0;
        if (!root.presented || root.pinnedApps.length !== root._workOrder.length) {
            root.cancelDrag();
            return;
        }
        if (root._workOrder.some((id, i) => id !== root.pinnedApps[i]))
            DockPinned.setPinnedIds(root._workOrder.slice());
    }
    function moveDrag(point): void {
        if (!root.dragging)
            return;
        const local = root.mapFromItem(null, point);
        const pos = root.vertical ? local.y : local.x;
        const nearest = Math.max(0, Math.min(root._workOrder.length - 1, Math.floor((pos + root.btnSpacing / 2) / root.pitch)));
        if (nearest !== root.activeDragVisualIndex) {
            root._workOrder = PanelModel.reorder(root._workOrder, root.activeDragVisualIndex, nearest);
            root.activeDragVisualIndex = nearest;
        }
        root._dragOffset = Math.min(root.pitch / 2, Math.max(-root.pitch / 2, pos - nearest * root.pitch - root.btnSize / 2));
    }
    onPinnedAppsChanged: root.cancelDrag()
    onVerticalChanged: if (root.dragging) root.cancelDrag()
    onPresentedChanged: if (!presented && root.dragging) root.cancelDrag()

    function showMenu(button): void {
        if (!button || !root.presented || root.dragging)
            return;
        menu.active = false;
        menu.owner = button;
        menu.appId = button.appId;
        menu.active = true;
    }
    Loader {
        id: menu
        active: false
        property Item owner: null
        property string appId: ""
        readonly property bool valid: !!owner && owner.appId === appId
        onValidChanged: if (!valid) active = false
        sourceComponent: SysTrayMenu {
            widgetBar: root.widgetBar
            widgetEntry: root.widgetEntry
            trayItemMenuHandle: null
            localActions: root.actionsFor(menu.appId)
            anchor {
                window: root.QsWindow.window
                item: menu.owner
                gravity: root.vertical ? (root.atEnd ? Edges.Left : Edges.Right) : (root.atEnd ? Edges.Top : Edges.Bottom)
                edges: root.vertical ? (root.atEnd ? Edges.Left : Edges.Right) : (root.atEnd ? Edges.Top : Edges.Bottom)
                adjustment: root.vertical ? PopupAdjustment.SlideY : PopupAdjustment.SlideX
            }
            Component.onCompleted: open()
            onMenuClosed: menu.active = false
        }
    }

    component AppButton: BarAction {
        id: button

        required property string appId
        property bool picked: false
        readonly property bool separator: button.appId === "SEPARATOR"
        readonly property var desk: root.deskEntryFor(button.appId)
        readonly property var windows: root.appEntryFor(button.appId)?.toplevels ?? []
        readonly property int selected: button.windows.findIndex(window => CompositorDriver.available
            ? root.focusedWindowId === window.id : window.activated)
        readonly property real shift: button.picked ? root._dragOffset : 0
        property real lift: button.motionAllowed && !button.separator && !root.dragging && button.hovered
            ? M3Motion.travelScale * M3Tokens.dp(1) * (root.atEnd ? -1 : 1) : 0
        width: root.btnSize
        height: root.btnSize
        z: button.picked ? 1 : 0
        accessibleName: button.desk?.name || button.appId
        Accessible.ignored: button.separator
        buttons: button.separator ? Qt.NoButton : Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        activeFocusOnTab: !button.separator
        restingRadius: Appearance.rounding.small
        stateLayerColor: root.contentColor
        transform: Translate {
            x: root.vertical ? 0 : button.shift
            y: root.vertical ? button.shift : 0
        }
        onClicked: if (!button.separator && !root.dragging) root.focusApp(button.appId)
        onMiddlePressed: root.launchEntry(button.desk)
        onRightPressed: root.showMenu(button)
        Keys.onMenuPressed: root.showMenu(button)
        Behavior on lift {
            enabled: button.motionAllowed && M3Motion.travelEnabled
            M3.SpatialAnim { speed: M3Motion.fast }
        }

        Divider { visible: button.separator }
        ApplicationIcon {
            active: !button.separator
            visible: active
            anchors.centerIn: parent
            applicationId: button.appId
            desktopEntry: button.desk
            iconPath: button.windows[0]?.iconPath || ""
            ink: root.contentColor
            implicitSize: root.iconSize
            scale: button.picked ? 1 + 0.06 * M3Motion.travelScale : button.iconScale
            transform: Translate {
                x: root.vertical ? button.lift : 0
                y: root.vertical ? 0 : button.lift
            }
            Behavior on scale {
                enabled: button.motionAllowed
                M3.SpatialAnim { speed: M3Motion.fast; exiting: button.pressed }
            }
        }

        Row {
            id: marks
            readonly property real inset: Math.max(1, root.btnSpacing / 2)
            readonly property real edge: root.atEnd ? inset : root.btnSize - inset
            x: (root.vertical ? marks.edge : button.width / 2) - width / 2
            y: (root.vertical ? button.height / 2 : marks.edge) - height / 2
            rotation: root.vertical ? 90 : 0
            spacing: root.btnSpacing
            Repeater {
                model: Math.min(button.windows.length, 3)
                delegate: Rectangle {
                    required property int index
                    readonly property bool lit: Math.min(button.selected, 2) === index
                    width: Math.min(root.btnSize / 3, root.btnSpacing * (lit ? 3 : 1.5))
                    height: root.btnSpacing
                    radius: height / 2
                    color: lit ? M3Tokens.color.m3primary : Qt.alpha(root.contentColor, 0.6)
                    Behavior on width {
                        enabled: button.motionAllowed && M3Motion.travelEnabled
                        M3.SpatialAnim { speed: M3Motion.fast; schemeOverride: "standard" }
                    }
                    Behavior on color {
                        enabled: button.motionAllowed
                        M3.ColorAnim { speed: M3Motion.fast }
                    }
                }
            }
        }
    }

    component Divider: Rectangle {
        anchors.centerIn: parent
        width: root.vertical ? Math.round(root.btnSize * 0.6) : M3Tokens.size.divider
        height: root.vertical ? M3Tokens.size.divider : Math.round(root.btnSize * 0.6)
        color: root.contentColorOverridden ? Qt.alpha(root.contentColor, 0.45) : Appearance.colors.colOutlineVariant
    }

    Repeater {
        model: root._workOrder.length
        delegate: Item {
            id: slot
            required property int index
            width: root.btnSize
            height: root.btnSize
            x: root.vertical ? 0 : index * root.pitch
            y: root.vertical ? index * root.pitch : 0
            z: pinnedButton.picked ? 1 : 0
            AppButton {
                id: pinnedButton
                appId: root._workOrder[slot.index] ?? ""
                picked: slot.index === root.activeDragVisualIndex
            }
            DragHandler {
                target: null
                enabled: root.presented && root._workOrder.length > 1
                acceptedButtons: Qt.LeftButton
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                onActiveChanged: {
                    if (active) {
                        ++root._dragSerial;
                        root.activeDragVisualIndex = slot.index;
                        root.moveDrag(centroid.scenePosition);
                    } else {
                        Qt.callLater(root.finishDrag, root._dragSerial);
                    }
                }
                onCentroidChanged: if (active) root.moveDrag(centroid.scenePosition)
                onCanceled: root.cancelDrag()
            }
        }
    }
    Item {
        readonly property real offset: root._workOrder.length * root.pitch
        visible: root.showSeparator
        width: root.vertical ? root.btnSize : root.extraGap
        height: root.vertical ? root.extraGap : root.btnSize
        x: root.vertical ? 0 : offset
        y: root.vertical ? offset : 0
        Divider {}
    }
    Repeater {
        model: root.activeUnpinned.length
        delegate: AppButton {
            required property int index
            readonly property real offset: (root._workOrder.length + index) * root.pitch + root.extraGap
            appId: root.activeUnpinned[index]?.appId ?? ""
            x: root.vertical ? 0 : offset
            y: root.vertical ? offset : 0
        }
    }
}
