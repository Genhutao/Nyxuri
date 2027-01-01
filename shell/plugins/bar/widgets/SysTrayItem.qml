pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import Qt5Compat.GraphicalEffects
import qs.services
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import "../common"
import "../host/BarPalette.js" as BarPalette

MouseArea {
    id: root
    required property SystemTrayItem item
    property var widgetBar: null
    property var widgetEntry: null
    property real iconScale: 1.0
    readonly property real effectiveScale: Math.min(BarScale.capsuleCross(root.widgetBar, root.widgetEntry, root.barVertical) / 20,
        BarScale.iconFor(root.widgetBar, root.widgetEntry) * Math.max(0.6, Math.min(1.4, Number(root.iconScale) || 1.0)))
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    readonly property bool barVertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property bool barAtEnd: root.barAxes.position === "bottom" || root.barAxes.position === "right"
    property bool targetMenuOpen: false
    readonly property bool motionAllowed: BarMotion.detailFor(root)
    readonly property bool highlighted: root.containsMouse || root.targetMenuOpen
    // Injected by the SysTray delegates (D4b entry axes).
    property bool tintIcon: true
    property color iconTintColor: BarPalette.pillInk("tray", M3Tokens.color, ColorUtils)
    property bool showItemId: false

    signal menuOpened(qsWindow: var)
    signal menuClosed

    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.item?.title || root.item?.id || ""
    Accessible.onPressAction: if (BarMotion.presented(root)) root.item.activate()
    function toggleMenu(): void {
        if (!root.item?.hasMenu || !BarMotion.presented(root))
            return;
        if (menu.active && menu.item) {
            if (menu.item.menuOpen)
                menu.item.close();
            else
                menu.item.open();
        } else {
            menu.active = true;
        }
    }
    Keys.onPressed: event => {
        if (!BarMotion.presented(root))
            return;
        if (event.key === Qt.Key_Menu) {
            if (!event.isAutoRepeat)
                root.toggleMenu();
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (!event.isAutoRepeat)
                root.item.activate();
        } else {
            return;
        }
        event.accepted = true;
    }
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    implicitWidth: Math.round(20 * root.effectiveScale)
    implicitHeight: Math.round(20 * root.effectiveScale)
    onPressed: event => {
        if (!BarMotion.presented(root))
            return;
        switch (event.button) {
        case Qt.LeftButton:
            item.activate();
            break;
        case Qt.RightButton:
            root.toggleMenu();
            break;
        }
        event.accepted = true;
    }
    onEntered: {
        tooltip.text = TrayService.getTooltipForItem(root.item, root.showItemId);
    }

    Loader {
        id: menu
        active: false
        sourceComponent: SysTrayMenu {
            Component.onCompleted: this.open()
            widgetBar: root.widgetBar
            widgetEntry: root.widgetEntry
            trayItemMenuHandle: root.item.menu
            trayItemId: root.item.id
            anchor {
                window: root.QsWindow.window
                item: root
                gravity: root.barVertical ? (root.barAtEnd ? Edges.Left : Edges.Right) : (root.barAtEnd ? Edges.Top : Edges.Bottom)
                edges: root.barVertical ? (root.barAtEnd ? Edges.Left : Edges.Right) : (root.barAtEnd ? Edges.Top : Edges.Bottom)
                adjustment: root.barVertical ? PopupAdjustment.SlideY : PopupAdjustment.SlideX
            }
            onMenuOpened: window => {
                root.targetMenuOpen = true;
                root.menuOpened(window);
            }
            onMenuClosed: {
                root.targetMenuOpen = false;
                root.menuClosed();
                menu.active = false;
            }
        }
    }

    M3.StateLayer {
        anchors.fill: parent
        radius: width / 2
        focused: root.activeFocus
        hovered: root.highlighted
        pressed: root.containsPress
        rippleEnabled: root.motionAllowed
        color: root.iconTintColor
    }

    Item {
        anchors.fill: parent
        scale: !root.motionAllowed ? 1 : root.containsPress ? 1 - 0.08 * M3Motion.pressScale
            : root.highlighted ? 1 + 0.06 * M3Motion.travelScale : 1
        Behavior on scale {
            enabled: root.motionAllowed
            M3.SpatialAnim { speed: M3Motion.fast; exiting: root.containsPress }
        }

        IconImage {
            id: trayIcon
            source: TrayService.getSafeIcon(root.item)
            anchors.centerIn: parent
            width: Math.round(18 * root.effectiveScale)
            height: Math.round(18 * root.effectiveScale)
        }
        Loader {
            active: root.tintIcon && root.GraphicsInfo.api !== GraphicsInfo.Software && BarMotion.presented(root)
            anchors.fill: trayIcon
            sourceComponent: Item {
                Desaturate {
                    id: desaturatedIcon
                    visible: false
                    anchors.fill: parent
                    source: trayIcon
                    desaturation: 0.8
                }
                ColorOverlay {
                    anchors.fill: desaturatedIcon
                    source: desaturatedIcon
                    color: ColorUtils.transparentize(root.iconTintColor, 0.9)
                }
            }
        }
    }

    PopupToolTip {
        id: tooltip
        extraVisibleCondition: root.containsMouse && !root.targetMenuOpen
        alternativeVisibleCondition: extraVisibleCondition
        anchorEdges: root.barVertical ? (root.barAtEnd ? Edges.Left : Edges.Right) : (root.barAtEnd ? Edges.Top : Edges.Bottom)
    }
}
