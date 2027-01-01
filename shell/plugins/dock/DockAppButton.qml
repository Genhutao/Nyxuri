pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n
import "."

DockButton {
    id: root

    property var appToplevel
    property var appListRoot
    property real slotPitch: slotSize
    property real proximity: 0
    property real lensOffset: 0
    property string dockPosition: DockService.position
    readonly property string popupEdge: root.dockPosition
    readonly property bool vertical: dockPosition === "left" || dockPosition === "right"
    readonly property real iconSize: DockService.renderedIconSize
    readonly property bool isSeparator: !!appToplevel?.isSeparator
    readonly property string appKey: String(appToplevel?.key ?? "")
    readonly property var toplevels: appListRoot?.toplevelsByKey?.[appKey] ?? DockService.toplevelsByKey[appKey] ?? []
    readonly property bool hasWindows: toplevels.length > 0
    readonly property bool pending: !isSeparator && DockService.pendingFor(appKey)
    readonly property int focusedWindowIndex: {
        const focusedId = DockService.focusedWindowId;
        return focusedId < 0 ? -1 : toplevels.findIndex(win => Number(win?.id ?? -1) === focusedId);
    }
    readonly property bool appIsActive: focusedWindowIndex >= 0

    readonly property bool floatStyle: DockService.style === "float"
    readonly property bool panelStyle: DockService.style === "panel"
    readonly property bool pillStyle: DockService.style === "pill"
    readonly property real separatorSize: Math.max(M3Tokens.size.iconS, DockService.dockHeight - M3Tokens.padding.extraLarge)
    readonly property real slotSize: DockService.slotSize
    implicitWidth: isSeparator ? (vertical ? separatorSize : M3Tokens.spacing.small) : slotSize
    implicitHeight: isSeparator ? (vertical ? M3Tokens.spacing.small : separatorSize) : slotSize

    enabled: !isSeparator
    auxiliaryButtons: true
    Accessible.ignored: isSeparator
    Accessible.selected: appIsActive
    accessibleName: String(root.appToplevel?.name ?? "")
    buttonRadius: panelStyle ? M3Tokens.shape.small : M3Tokens.shape.medium
    buttonColor: !appIsActive || floatStyle ? "transparent" : pillStyle
        ? Qt.alpha(M3Tokens.color.m3surfaceContainerHigh, 0.82)
        : Qt.alpha(M3Tokens.color.m3primary, 0.14)
    stroke: pillStyle && appIsActive ? M3Tokens.surfaceBorder(Qt.alpha(M3Tokens.color.m3primary, 0.45)) : "transparent"

    onButtonHoveredChanged: {
        if (root.isSeparator || !root.appListRoot)
            return;
        if (buttonHovered) {
            if (appListRoot.contextMenuOpen && appListRoot.contextMenuSourceButton !== root)
                appListRoot.closeContextMenu(false);
            appListRoot.lastHoveredButton = root;
            appListRoot.buttonHovered = true;
        } else if (appListRoot.lastHoveredButton === root) {
            appListRoot.buttonHovered = false;
        }
    }

    Loader {
        active: root.isSeparator
        anchors.centerIn: parent
        sourceComponent: Rectangle {
            width: root.vertical ? root.separatorSize : M3Tokens.size.divider
            height: root.vertical ? M3Tokens.size.divider : root.separatorSize
            color: M3Tokens.color.m3outlineVariant
        }
    }

    function cycleWindows(step) {
        if (root.hasWindows)
            DockService.cycleWindow(root.appKey, step);
    }

    function activatePrimary() {
        if (appListRoot?.contextMenuOpen)
            appListRoot.closeContextMenu(true);

        if (appListRoot?._suppressNextClick) {
            appListRoot._suppressNextClick = false;
            return;
        }
        if (toplevels.length === 0) {
            DockService.launch(root.appKey);
            return;
        }
        cycleWindows(1);
    }

    function buildContextMenuModel() {
        const desktopId = String(root.appToplevel?.desktopId ?? "");
        const actions = desktopId ? DockService.desktopActions(desktopId) : [];
        const model = [];

        if (desktopId.length > 0 || root.appToplevel?.pinned) {
            model.push({
                iconName: root.appToplevel?.pinned ? "keep_off" : "keep",
                text: root.appToplevel?.pinned ? I18n.tr("Unpin from Dock") : I18n.tr("Pin to Dock"),
                monochromeIcon: true,
                action: () => DockService.togglePin(root.appKey)
            });
        }

        // Open windows listed right inside context menu (Noctalia style)
        if (root.hasWindows) {
            if (model.length > 0)
                model.push({
                    type: "separator"
                });
            for (const win of root.toplevels) {
                const winId = win.id;
                const isFocused = Number(winId) === DockService.focusedWindowId;
                model.push({
                    iconName: isFocused ? "radio_button_checked" : "window",
                    text: String(win.title || root.appToplevel?.name || I18n.tr("Window")),
                    monochromeIcon: true,
                    active: isFocused,
                    action: () => DockService.focusWindow(winId),
                    closeAction: () => DockService.closeWindow(winId)
                });
            }
        }

        if (actions.length > 0) {
            if (model.length > 0)
                model.push({
                    type: "separator"
                });
            for (const act of actions) {
                model.push({
                    iconName: act.icon ? String(act.icon) : "play_arrow",
                    text: String(act.name),
                    monochromeIcon: !act.icon,
                    action: () => DockService.launchDesktopAction(desktopId, act.id)
                });
            }
        }

        if (desktopId.length > 0) {
            if (model.length > 0)
                model.push({
                    type: "separator"
                });
            model.push({
                applicationId: desktopId,
                iconName: root.appToplevel?.icon || "",
                fallbackSymbol: root.appToplevel?.symbol || "",
                text: String(root.appToplevel?.name || desktopId),
                monochromeIcon: false,
                action: () => DockService.launch(root.appKey)
            });
        }

        if (root.hasWindows) {
            model.push({
                type: "separator"
            });
            model.push({
                iconName: "close",
                text: root.toplevels.length > 1 ? I18n.tr("Close all windows") : I18n.tr("Close window"),
                monochromeIcon: true,
                destructive: true,
                action: () => DockService.closeAllWindows(root.appKey)
            });
        }

        return model;
    }

    function showContextMenu() {
        if (root.appListRoot)
            root.appListRoot.requestContextMenu(root, root.buildContextMenuModel());
    }

    Component.onDestruction: {
        if (root.appListRoot && root.appListRoot.contextMenuSourceButton === root)
            root.appListRoot.closeContextMenu(true);
        if (root.appListRoot && root.appListRoot.lastHoveredButton === root)
            root.appListRoot.buttonHovered = false;
        if (root.appListRoot && root.appListRoot.pressTarget === root) {
            root.appListRoot.unprime(root);
            if (root.appListRoot.dragActive)
                root.appListRoot.cancelDrag();
        }
    }

    onClicked: root.activatePrimary()
    onAuxiliaryPressed: button => {
        if (button === Qt.RightButton) {
            root.showContextMenu();
        } else if (button === Qt.MiddleButton) {
            if (root.appListRoot?.contextMenuOpen)
                root.appListRoot.closeContextMenu(true);
            DockService.launch(root.appKey);
        }
    }
    Keys.onMenuPressed: event => {
        event.accepted = true;
        root.showContextMenu();
    }

    WheelHandler {
        enabled: root.toplevels.length > 1 && !root.isSeparator
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real _accumulated: 0
        onWheel: event => {
            if (root.appListRoot?.contextMenuOpen)
                root.appListRoot.closeContextMenu(true);
            _accumulated += event.angleDelta.y;
            const steps = Math.trunc(_accumulated / 120);
            if (steps) {
                _accumulated -= steps * 120;
                root.cycleWindows(-steps);
            }
        }
    }

    PopupToolTip {
        // The icon grows from its outside edge. Reserve the full excursion
        // beyond the fixed slot once, so the tip never chases the pointer.
        readonly property real lensMargin: Math.max(0, Math.ceil(root.iconSize * (iconLoader.item?.peakGain ?? 0)
            - (root.slotSize - root.iconSize) / 2))
        horizontalMargin: horizontalPadding + (root.vertical ? lensMargin : 0)
        verticalMargin: verticalPadding + (root.vertical ? 0 : lensMargin)
        text: String(root.appToplevel?.name ?? "")
        textFormat: Text.PlainText
        visible: root.enabled && !(root.appListRoot?.dragActive ?? false) && !(root.appListRoot?.contextMenuOpen ?? false)
        alternativeVisibleCondition: root.buttonHovered && !root.isSeparator
        extraVisibleCondition: false
    }

    Loader {
        id: iconLoader
        active: !root.isSeparator
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize

        sourceComponent: DockIconMotion {
            edge: root.dockPosition
            floating: root.floatStyle
            hovered: root.buttonHovered
            pressed: root.down
            dragging: root.dragging
            slotPitch: root.slotPitch
            proximity: root.proximity
            lensOffset: root.lensOffset
            pageTurn: root.dragging ? 0 : root.appListRoot?.pageTurn ?? 0
            opacity: root.appIsActive || root.buttonHovered ? 1 : root.hasWindows ? 0.92 : 0.82

            Behavior on opacity {
                enabled: M3Motion.activeFor(root)
                M3.EffectsAnim { speed: M3Motion.fast }
            }

            ApplicationIcon {
                anchors.fill: parent
                applicationId: root.appToplevel?.desktopId ?? ""
                iconPath: root.appToplevel?.icon ?? ""
                fallbackSymbol: root.appToplevel?.symbol || ""
                sourceScale: root.floatStyle ? 1.5 : 1
            }
        }
    }

    Loader {
        anchors.fill: parent
        active: !root.isSeparator && (root.hasWindows || root.pending)
        sourceComponent: DockWindowMarks {
            edge: root.dockPosition
            panel: root.panelStyle
            appIsActive: root.appIsActive
            windowCount: root.toplevels.length
            focusedWindowIndex: root.focusedWindowIndex
            smartIndicator: DockService.smartIndicator
            showAllDots: DockService.showAllWindowDots
            pending: root.pending
        }
    }
}
