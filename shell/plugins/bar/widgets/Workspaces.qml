// Fork & Trim: end4-pC modules/ii/bar/Workspaces.qml (+ WorkspaceModel Niri paths)
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Trimmed for Nyxuri (B9.6):
//   - Niri only. end4's WorkspaceModel Hyprland paths are replaced by an
//     inline projection on CompositorDriver; the model interface end4
//     consumers rely on (shownCount, occupied[], getWorkspaceIdAt,
//     fakeWorkspace, biggestWindow[]) is shared with WorkspacesAlt.qml.
//   - Hyprland special workspaces have no Niri counterpart: the special
//     workspace pill and the specialBlur blur layers are dropped.
//   - AppIcon (Kirigami.Icon) is not available; app icons resolve through
//     ApplicationIcon with verified theme names and a local symbol fallback.
//   - WM.switchWorkspace/Relative map to CompositorDriver verbs; right-click
//     toggles the compositor overview via CompositorDriver.toggleOverview(),
//     right press-and-hold still opens the group style editor.
//   - Config keys live in PersonalizationConfig (shown/style/showAppIcons/
//     alwaysShowNumbers/indicatorStyle, and since B9.7 the numberMap preset);
//   - end4's useNerdFont number-font branch is dropped (no iconNerd token).

pragma ComponentBehavior: Bound
import qs.commons
import qs.services
import qs.ui
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import "../common"
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "../../../services/BarDefaults.js" as BarDefaults
import "../common/BarStyle.js" as BarStyle
import qs.ui.m3 as M3
import "WorkspaceSlots.js" as WorkspaceSlots

ButtonMouseArea {
    id: root
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    signal styleEditorRequested

    // ---- D4b entry axes (option() fallback, never flat storage) ----
    property var widgetEntry: null
    readonly property bool showAppIcons: BarWidgetDefaults.option("workspaces", root.widgetEntry, "showAppIcons")
    readonly property bool alwaysShowNumbers: BarWidgetDefaults.option("workspaces", root.widgetEntry, "alwaysShowNumbers")
    readonly property bool hideEmpty: BarWidgetDefaults.option("workspaces", root.widgetEntry, "hideEmpty")
    readonly property bool invertScroll: BarWidgetDefaults.option("workspaces", root.widgetEntry, "invertScroll")
    readonly property bool monochromeIcons: BarWidgetDefaults.option("workspaces", root.widgetEntry, "monochromeIcons")
    readonly property string indicatorStyle: BarWidgetDefaults.option("workspaces", root.widgetEntry, "indicatorStyle")
    readonly property var numberMap: BarWidgetDefaults.workspaceNumberMap(BarWidgetDefaults.option("workspaces", root.widgetEntry, "numberStyle"))
    readonly property string labelMode: BarWidgetDefaults.option("workspaces", root.widgetEntry, "labelMode")
    readonly property bool labelsOnlyWhenOccupied: BarWidgetDefaults.option("workspaces", root.widgetEntry, "labelsOnlyWhenOccupied") === true
    readonly property real pillSize: BarWidgetDefaults.option("workspaces", root.widgetEntry, "pillSize")
    readonly property real activePillSize: BarWidgetDefaults.option("workspaces", root.widgetEntry, "activePillSize")
    readonly property real inactivePillSize: BarWidgetDefaults.option("workspaces", root.widgetEntry, "inactivePillSize")
    readonly property real configuredIconScale: BarWidgetDefaults.option("workspaces", root.widgetEntry, "iconScale")
    readonly property bool followFocusedScreen: BarWidgetDefaults.option("workspaces", root.widgetEntry, "followFocusedScreen")
    // State colors: active = the trailing/active pill, occupied = occupied slots.
    readonly property string activeColorMode: BarWidgetDefaults.option("workspaces", root.widgetEntry, "activeColorMode")
    readonly property color activeIndicatorColor: {
        if (root.activeColorMode === "custom")
            return BarWidgetDefaults.option("workspaces", root.widgetEntry, "activeCustomColor");
        return Appearance.colors.colPrimary;
    }
    readonly property string occupiedColorMode: BarWidgetDefaults.option("workspaces", root.widgetEntry, "occupiedColorMode")
    readonly property color occupiedContentColor: {
        if (root.occupiedColorMode === "custom")
            return BarWidgetDefaults.option("workspaces", root.widgetEntry, "occupiedCustomColor");
        return Appearance.colors.colOnSecondaryContainer;
    }
    readonly property string emptyColorMode: BarWidgetDefaults.option("workspaces", root.widgetEntry, "emptyColorMode")
    readonly property color emptyCustomColor: BarWidgetDefaults.option("workspaces", root.widgetEntry, "emptyCustomColor")
    readonly property bool consumesRightClick: true

    // ---- Data plane: end4 WorkspaceModel interface, Niri projection ----
    readonly property string monitorName: {
        if (root.followFocusedScreen) {
            const focusedWs = (CompositorDriver.workspaceList ?? []).find(w => w && w.isFocused);
            if (focusedWs && focusedWs.output)
                return String(focusedWs.output);
        }
        return root.QsWindow.window?.screen?.name ?? "";
    }

    // Fixed slot budget with group paging: pages stay stable (1-10,
    // 11-20, …) on the budget so the active workspace always lands inside
    // the visible group. The visible tail itself is dynamic — see shownCount.
    readonly property int shownBudget: Math.max(1, BarWidgetDefaults.option("workspaces", root.widgetEntry, "shown"))

    readonly property var workspaceIndex: WorkspaceSlots.forOutput(CompositorDriver.workspaceList, root.monitorName)
    readonly property var preferredWindows: WorkspaceSlots.byWorkspace(CompositorDriver.windows)
    readonly property int activeNumber: root.workspaceIndex.active

    // Niri has no Hyprland-style "fake workspace": an active-but-empty
    // workspace is simply not occupied, so the sentinel never matches.
    readonly property int fakeWorkspace: -9999

    // Highest workspace index that exists on this output (niri keeps empty
    // workspaces around — live `niri msg -j workspaces` shows empty trailing
    // indices persisting — so the existing list already carries the tail).
    readonly property int existingMaxIdx: root.workspaceIndex.last

    readonly property int group: Math.floor((root.activeNumber - 1) / root.shownBudget)

    readonly property var visibleWorkspaceIds: root.hideEmpty
        ? WorkspaceSlots.occupiedPage(root.workspaceIndex, root.preferredWindows, root.shownBudget) : []

    function getWorkspaceIdAt(index) {
        if (root.hideEmpty)
            return root.visibleWorkspaceIds[index] ?? root.activeNumber;
        return root.group * root.shownBudget + index + 1;
    }

    // Slot count follows the iNiR original's dynamicCount semantics
    // (references/iNiR/modules/ii/bar/Workspaces.qml:176-183): on Niri the
    // bar shows exactly the workspaces that exist on this output, empty ones
    // included — niri persists them, so the tail is real and stable while
    // you move between workspaces. end4's fixed grid was Hyprland's
    // pre-created address space and grew seven fictional slots live; the
    // budget only caps the page (and drives paging) instead.
    readonly property int shownCount: root.hideEmpty ? Math.max(1, root.visibleWorkspaceIds.length) : Math.max(1, Math.min(root.shownBudget, root.existingMaxIdx - root.group * root.shownBudget))

    function workspaceForNumber(number): var {
        return root.workspaceIndex.entries[number] ?? null;
    }

    readonly property var biggestWindow: {
        const out = new Array(root.shownCount);
        for (let i = 0; i < root.shownCount; i++) {
            const ws = root.workspaceForNumber(root.getWorkspaceIdAt(i));
            out[i] = ws ? root.preferredWindows[ws.id] ?? null : null;
        }
        return out;
    }
    readonly property var occupied: root.biggestWindow.map(win => !!win)
    readonly property bool motionAllowed: BarMotion.detailFor(root)
    readonly property bool travel: root.motionAllowed && M3Motion.travelEnabled
    readonly property bool pointerOver: root.containsMouse && root.barAxes.hoverHighlight !== false && BarMotion.presented(root)
    readonly property bool effects: !root.altStyle && root.GraphicsInfo.api !== GraphicsInfo.Software && BarMotion.presented(root)
    readonly property color activeInk: ColorUtils.ensureReadable(Appearance.colors.colOnPrimary, root.activeIndicatorColor, 4.5)
    readonly property string pageKey: root.monitorName + "/" + root.vertical + "/" + root.style + "/"
        + (root.hideEmpty ? root.visibleWorkspaceIds.join(",") : root.group + "/" + root.shownCount)

    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    // ---- end4 visual skeleton ----
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    property bool superPressAndHeld: false // Relevant modifications at bottom of file

    property real workspaceButtonWidth: 28
    property real activeWorkspaceMargin: 2
    property real activeWorkspaceSize: Math.min(root.barCapsuleCross, workspaceButtonWidth - activeWorkspaceMargin * 2)
    property real workspaceIconSize: workspaceButtonWidth * 0.69
    property real workspaceIconSizeShrinked: workspaceButtonWidth * 0.55
    property real workspaceIconOpacityShrinked: 1
    property real workspaceIconMarginShrinked: -4
    property int workspaceIndexInGroup: root.hideEmpty ? Math.max(0, root.visibleWorkspaceIds.indexOf(root.activeNumber)) : ((root.activeNumber - 1) % root.shownBudget)
    readonly property string rawStyle: BarWidgetDefaults.option("workspaces", root.widgetEntry, "style")
    readonly property string style: root.rawStyle === "default" ? "end4" : root.rawStyle
    readonly property bool altStyle: root.style !== "end4"
    readonly property real slotLength: root.style === "gnome" ? 16 : root.style === "dots" ? 24 : root.style === "ticks" ? 16 : root.workspaceButtonWidth
    readonly property real barCapsuleCross: Math.max(18, root.barThickness - ((root.widgetEntry?.overrides?.verticalInset ?? root.barAxes.capsuleVerticalInset ?? 4) * 2))

    Layout.alignment: vertical ? Qt.AlignHCenter : Qt.AlignVCenter
    Layout.fillWidth: vertical
    Layout.fillHeight: !vertical
    readonly property real barThickness: vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : PersonalizationConfig.resolvedBarHeight(root.barAxes)
    implicitWidth: vertical ? root.barCapsuleCross : (altStyle ? (altLoader.item?.implicitWidth ?? 0) : occupiedIndicators.implicitWidth)
    implicitHeight: vertical ? (altStyle ? (altLoader.item?.implicitHeight ?? 0) : occupiedIndicators.implicitHeight) : root.barCapsuleCross

    // Interactions
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    readonly property int hoverIndex: indexAt(root.mouseX, root.mouseY)
    function indexAt(x: real, y: real): int {
        const position = root.vertical ? y : x;
        const slot = root.altStyle && altLoader.item
            ? altLoader.item.indexAt(position) : Math.floor(position / root.slotLength);
        return Math.min(root.shownCount - 1, Math.max(0, slot));
    }

    // Smoothly pass the highlight to the neighboring slot, with no
    // spring chasing every mouse sample. Hit testing always uses hoverIndex.
    readonly property real pointerIndex: {
        if (!root.travel || root.altStyle)
            return root.hoverIndex;
        const position = (root.vertical ? root.mouseY : root.mouseX) / root.workspaceButtonWidth - 0.5;
        const start = Math.floor(position);
        const unit = position - start;
        const eased = start + unit * unit * (3 - 2 * unit);
        return Math.max(0, Math.min(root.shownCount - 1, eased));
    }

    function switchWorkspaceToHovered(mouse) {
        const number = root.getWorkspaceIdAt(mouse ? root.indexAt(mouse.x, mouse.y) : root.hoverIndex);
        const ws = root.workspaceForNumber(number);
        if (ws)
            CompositorDriver.focusWorkspaceById(ws.id);
        else
            CompositorDriver.focusWorkspaceOnOutput(root.monitorName, number);
    }
    function switchWorkspaceRelative(direction) {
        if (direction === "next")
            CompositorDriver.focusWorkspaceDown();
        else
            CompositorDriver.focusWorkspaceUp();
    }
    onPressed: mouse => {
        if (mouse.button == Qt.LeftButton)
            switchWorkspaceToHovered(mouse);
    }
    onClicked: mouse => {
        if (mouse.button == Qt.RightButton)
            CompositorDriver.toggleOverview();
    }
    onWheel: event => {
        if (!event.angleDelta.y) {
            event.accepted = false;
            return;
        }
        const up = event.angleDelta.y > 0;
        const goNext = root.invertScroll ? up : !up;
        if (root.barAxes.scrollWrap === false) {
            const idxs = root.workspaceIndex.numbers;
            if (idxs.length && (goNext ? root.activeNumber >= root.existingMaxIdx : root.activeNumber <= idxs[0]))
                return;
        }
        switchWorkspaceRelative(goNext ? "next" : "prev");
    }

    Loader {
        id: altLoader
        active: root.altStyle
        anchors.centerIn: parent
        sourceComponent: WorkspacesAlt {
            host: root
            model: root
        }
    }

    // Indications
    Item {
        id: regularWorkspaces
        anchors.fill: parent
        visible: !root.altStyle

        /////////////////// Occupied indicators ///////////////////
        // Join adjacent occupied cells at their shared edge. Geometry is
        // exact on both axes and needs no offscreen mask or shader passes.
        WorkspaceLayout {
            id: occupiedIndicators
            z: 1

            Repeater {
                model: root.altStyle ? 0 : root.shownCount
                delegate: WorkspaceItem {
                    id: wsBg
                    readonly property bool currentOccupied: !!root.occupied[index]
                    readonly property bool previousOccupied: index > 0 && !!root.occupied[index - 1]
                    readonly property bool nextOccupied: index + 1 < root.shownCount && !!root.occupied[index + 1]
                    Rectangle {
                        anchors.centerIn: parent
                        width: root.vertical ? Math.min(root.workspaceButtonWidth, parent.width) : parent.width
                        height: root.vertical ? parent.height : Math.min(root.workspaceButtonWidth, parent.height)
                        readonly property real cap: Math.min(width, height) / 2
                        readonly property real startCap: wsBg.previousOccupied ? 0 : cap
                        readonly property real endCap: wsBg.nextOccupied ? 0 : cap
                        topLeftRadius: startCap
                        topRightRadius: root.vertical ? startCap : endCap
                        bottomLeftRadius: root.vertical ? endCap : startCap
                        bottomRightRadius: endCap
                        color: ColorUtils.transparentize(Appearance.m3colors.m3secondaryContainer, 0.4)
                        opacity: wsBg.currentOccupied ? 1 : 0
                        Behavior on opacity {
                            enabled: root.motionAllowed
                            M3.EffectsAnim { speed: M3Motion.fast }
                        }
                    }
                }
            }
        }

        /////////////////// Active indicator ///////////////////
        TrailingIndicator {
            id: activeIndicator
            anchors.fill: parent
            z: 2

            index: root.workspaceIndexInGroup
            // Software has no colorizer. Change ink when the rolling
            // indicator reaches a glyph, not when the compositor reports
            // the target and the glyph is still on its previous surface.
            function covers(slot) {
                const center = (slot + 0.5) * root.workspaceButtonWidth;
                return center >= indicatorRectangle.indicatorPosition
                    && center <= indicatorRectangle.indicatorPosition + indicatorRectangle.indicatorLength;
            }
        }

        /////////////////// Hover ///////////////////
        M3.StateLayer {
            id: interactionIndicator
            readonly property real offset: root.pointerIndex * root.workspaceButtonWidth + (root.workspaceButtonWidth - width) / 2
            x: root.vertical ? (parent.width - width) / 2 : offset
            y: root.vertical ? offset : (parent.height - height) / 2
            width: root.activeWorkspaceSize
            height: width
            z: 3
            radius: width / 2
            hovered: root.pointerOver
            pressed: root.containsPress
            rippleEnabled: root.motionAllowed
            color: root.activeIndicatorColor
            property real contact: root.travel && root.pointerOver
                ? 2 * ((root.vertical ? root.mouseY : root.mouseX) / root.workspaceButtonWidth - root.pointerIndex - 0.5) : 0
            Behavior on contact {
                enabled: !root.pointerOver && root.travel && M3Motion.pointerAmount > 0
                M3.EffectsAnim { speed: M3Motion.fast }
            }
            transform: Rotation {
                origin.x: interactionIndicator.width / 2
                origin.y: interactionIndicator.height / 2
                axis.x: root.vertical ? -1 : 0
                axis.y: root.vertical ? 0 : 1
                axis.z: 0
                angle: M3Motion.planeAngle(root.activeWorkspaceSize, interactionIndicator.contact, 9, M3Motion.pointerAmount)
            }
        }

        /////////////////// Numbers ///////////////////
        WorkspaceLayout {
            id: numbersGrid
            z: 4
            layer.enabled: root.effects

            Repeater {
                model: root.altStyle ? 0 : root.shownCount
                delegate: NumberWorkspaceItem {}
            }
        }
        Loader {
            z: 5
            active: root.effects
            anchors.fill: numbersGrid
            sourceComponent: Colorizer {
                colorizationColor: root.activeInk
                sourceColor: Appearance.colors.colOnSecondaryContainer
                source: activeIndicator
                maskEnabled: true
                maskSource: numbersGrid
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }

        /////////////////// App icons ///////////////////
        WorkspaceLayout {
            id: appsGrid
            z: 6

            Repeater {
                model: !root.altStyle && root.showAppIcons ? root.shownCount : 0
                delegate: WorkspaceItem {
                    id: wsApp
                    property var biggestWindow: root.biggestWindow[index]

                    ApplicationIcon {
                        id: appIcon
                        property real cornerMargin: (!root.superPressAndHeld && root.showAppIcons && wsApp.biggestWindow) ? (root.workspaceButtonWidth - root.workspaceIconSize) / 2 : root.workspaceIconMarginShrinked
                        anchors {
                            bottom: parent.bottom
                            right: parent.right
                            bottomMargin: (parent.implicitHeight - root.workspaceButtonWidth) / 2 + cornerMargin
                            rightMargin: (parent.implicitWidth - root.workspaceButtonWidth) / 2 + cornerMargin
                        }

                        active: !!wsApp.biggestWindow
                        visible: !root.effects && active
                        scale: !root.effects && root.superPressAndHeld ? root.workspaceIconSizeShrinked / root.workspaceIconSize : 1

                        applicationId: wsApp.biggestWindow?.appId ?? wsApp.biggestWindow?.app_id ?? ""
                        iconPath: wsApp.biggestWindow?.iconPath ?? ""
                        ink: (!root.effects ? activeIndicator.covers(wsApp.index) : wsApp.index === root.workspaceIndexInGroup)
                            ? root.activeInk : root.contentColor
                        implicitSize: Math.round(root.workspaceIconSize / 2) * 2

                        Behavior on opacity {
                            enabled: root.motionAllowed
                            M3.EffectsAnim {
                                speed: M3Motion.fast
                            }
                        }
                        Behavior on cornerMargin {
                            enabled: root.travel
                            M3.SpatialAnim {
                                speed: M3Motion.fast
                            }
                        }
                    }

                    Circle {
                        id: iconMask
                        visible: false
                        layer.enabled: colorizer.active
                        diameter: appIcon.implicitSize
                    }

                    Loader { // Somehow putting this multieffect in a loader prevents it from not showing up
                        id: colorizer
                        active: root.effects && appIcon.active
                        anchors.fill: appIcon
                        sourceComponent: Colorizer {
                            implicitWidth: appIcon.implicitWidth
                            implicitHeight: appIcon.implicitHeight
                            colorizationColor: Appearance.m3colors.darkmode ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnPrimary
                            colorization: root.monochromeIcons ? 0.8 : 0.5
                            brightness: 0
                            source: appIcon

                            opacity: !root.showAppIcons ? 0 : (wsApp.biggestWindow && !root.superPressAndHeld && root.showAppIcons) ? 1 : wsApp.biggestWindow ? root.workspaceIconOpacityShrinked : 0
                            visible: opacity > 0
                            scale: ((!root.superPressAndHeld && root.showAppIcons) ? root.workspaceIconSize : root.workspaceIconSizeShrinked) / root.workspaceIconSize

                            Behavior on opacity {
                                enabled: root.motionAllowed
                                M3.EffectsAnim {
                                    speed: M3Motion.fast
                                }
                            }
                            Behavior on scale {
                                enabled: root.travel
                                M3.SpatialAnim {
                                    speed: M3Motion.fast
                                }
                            }

                            maskEnabled: true
                            maskSource: iconMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                        }
                    }
                }
            }
        }
    }

    /////////////////// Super key press handling ///////////////////
    Timer {
        id: superPressAndHeldTimer
        // D4h: the toggle moved to the owning bar entry's superReveal axis
        // (per-bar truth); the delay is the shared internal constant.
        interval: BarDefaults.SUPER_REVEAL_DELAY_MS
        repeat: false
        onTriggered: {
            root.superPressAndHeld = true;
        }
    }
    readonly property bool showShortcuts: {
        if (root.barAxes.superReveal !== true)
            return false;
        return GlobalStates.superDown && BarMotion.presented(root);
    }
    onShowShortcutsChanged: {
        if (showShortcuts) {
            superPressAndHeldTimer.restart();
        } else {
            superPressAndHeldTimer.stop();
            root.superPressAndHeld = false;
        }
    }

    component WorkspaceLayout: Item {
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        implicitWidth: root.vertical ? root.barCapsuleCross : root.workspaceButtonWidth * root.shownCount
        implicitHeight: root.vertical ? root.workspaceButtonWidth * root.shownCount : root.barCapsuleCross
    }

    component WorkspaceItem: Item {
        required property int index
        readonly property int wsId: root.getWorkspaceIdAt(index)
        x: root.vertical ? 0 : index * root.workspaceButtonWidth
        y: root.vertical ? index * root.workspaceButtonWidth : 0
        implicitWidth: root.vertical ? root.barCapsuleCross : root.workspaceButtonWidth
        implicitHeight: root.vertical ? root.workspaceButtonWidth : root.barCapsuleCross
    }

    component NumberWorkspaceItem: WorkspaceItem {
        id: wsNum
        property bool hasBiggestWindow: !!root.biggestWindow[index]
        property color contentColor: {
            if (!root.effects && activeIndicator.covers(wsNum.index))
                return root.activeInk;
            const occupied = root.occupied[wsNum.index] && wsId !== root.fakeWorkspace;
            if (occupied && root.occupiedColorMode !== "none")
                return root.occupiedContentColor;
            return Qt.alpha(root.contentColorOverridden ? root.contentColor : Appearance.colors.colOnLayer1, 0.65);
        }
        property bool showingNumbers: {
            if (root.superPressAndHeld)
                return true;
            if (root.labelMode === "none")
                return false;
            if (root.alwaysShowNumbers && (!root.showAppIcons || !wsNum.hasBiggestWindow))
                return true;
            return false;
        }

        FadeLoader {
            fade: root.motionAllowed
            shown: !wsNum.showingNumbers
            anchors.centerIn: parent
            Loader {
                anchors.centerIn: parent
                sourceComponent: root.indicatorStyle === "icon" ? iconComponent : dotComponent

                Component {
                    id: dotComponent
                    Circle {
                        anchors.centerIn: parent
                        diameter: root.workspaceButtonWidth * 0.18
                        color: wsNum.contentColor
                    }
                }

                Component {
                    id: iconComponent
                    MaterialSymbol {
                        anchors.centerIn: parent
                        iconSize: root.workspaceButtonWidth * 0.50 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                        color: wsNum.contentColor
                        text: {
                            switch (wsNum.wsId) {
                            case 1:
                                return "code";
                            case 2:
                                return "public";
                            case 3:
                                return "music_note";
                            case 4:
                                return "edit_square";
                            case 5:
                                return "image";
                            case 6:
                                return "forum";
                            case 7:
                                return "browser_updated";
                            case 8:
                                return "finance_mode";
                            case 9:
                                return "monitor";
                            case 10:
                                return "analytics";
                            default:
                                return "circle";
                            }
                        }
                    }
                }
            }
        }
        FadeLoader {
            fade: root.motionAllowed
            shown: wsNum.showingNumbers
            anchors.centerIn: parent
            StyledText {
                anchors.centerIn: parent
                readonly property real basePixelSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                readonly property real shrinkSteps: text.length > 1 && text !== "10" ? Math.min(2, text.length - 1) : 0
                font.pixelSize: Math.max(8, basePixelSize - shrinkSteps * 2)
                font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
                font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
                color: wsNum.contentColor
                textFormat: Text.PlainText
                width: Math.max(1, root.activeWorkspaceSize - M3Tokens.size.divider * 2)
                maximumLineCount: 1
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                height: root.barCapsuleCross
                fontSizeMode: Text.Fit
                minimumPixelSize: Math.min(font.pixelSize, M3Tokens.type.baseline.labelSmall.size)
                text: {
                    const num = String(root.numberMap[wsNum.wsId - 1] || wsNum.wsId);
                    if (root.labelMode === "none" && !root.superPressAndHeld)
                        return "";
                    if (root.labelMode === "name") {
                        const ws = root.workspaceForNumber(wsNum.wsId);
                        return ws && ws.name ? String(ws.name) : num;
                    }
                    if (root.labelMode === "index+name") {
                        const ws = root.workspaceForNumber(wsNum.wsId);
                        return ws && ws.name ? (num + " " + String(ws.name)) : num;
                    }
                    return num;
                }
            }
        }
    }

    component TrailingIndicator: Item {
        id: trailingIndicator
        anchors.fill: parent
        required property int index
        property alias indicatorRectangle: indicatorRect
        property alias color: indicatorRect.color

        property var indexPair: AnimatedTabIndexPair {
            id: idxPair
            index: trailingIndicator.index
            page: root.pageKey
            animated: root.travel && !root.altStyle
        }

        StyledRectangle {
            id: indicatorRect

            property real indicatorPosition: Math.min(idxPair.idx1, idxPair.idx2) * root.workspaceButtonWidth
                + (root.workspaceButtonWidth - root.activeWorkspaceSize) / 2
            property real indicatorLength: Math.abs(idxPair.idx1 - idxPair.idx2) * root.workspaceButtonWidth + root.activeWorkspaceSize
            property real indicatorThickness: root.activeWorkspaceSize
            // Drive the leading bevel from the two live spring positions.
            // Direction follows their separation through reversals instead
            // of jumping to the last requested workspace index.
            readonly property real roll: root.travel && !root.altStyle
                ? M3Motion.planeAngle(indicatorLength, (idxPair.idx1 - idxPair.idx2) / Math.max(0.01, idxPair.stretch), 11) : 0
            transform: Rotation {
                origin.x: indicatorRect.width / 2
                origin.y: indicatorRect.height / 2
                axis.x: root.vertical ? -1 : 0
                axis.y: root.vertical ? 0 : 1
                axis.z: 0
                angle: root.effects ? indicatorRect.roll : 0
            }
            readonly property Gradient bevel: Gradient {
                orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                GradientStop {
                    position: 0
                    color: ColorUtils.mix(root.activeInk, indicatorRect.color, Math.max(0, -indicatorRect.roll) / 110)
                }
                GradientStop { position: 0.5; color: indicatorRect.color }
                GradientStop {
                    position: 1
                    color: ColorUtils.mix(root.activeInk, indicatorRect.color, Math.max(0, indicatorRect.roll) / 110)
                }
            }
            gradient: roll ? bevel : null

            contentLayer: StyledRectangle.ContentLayer.Group
            radius: indicatorThickness / 2
            // D4b state color: the active pill follows the entry's
            // activeColorMode (theme = the primary role).
            color: root.activeIndicatorColor

            x: root.vertical ? (parent.width - width) / 2 : indicatorPosition
            y: root.vertical ? indicatorPosition : (parent.height - height) / 2
            implicitWidth: root.vertical ? indicatorThickness : indicatorLength
            implicitHeight: root.vertical ? indicatorLength : indicatorThickness
        }
    }
}
