pragma ComponentBehavior: Bound

import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import "../common"

// The panel uses the same popup for local application actions and D-Bus
// tray menus. Only the tray source can create submenus or offer tray pins.
PopupWindow {
    id: root

    required property QsMenuHandle trayItemMenuHandle
    property var localActions: null
    property var widgetBar: null
    property var widgetEntry: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    readonly property bool barVertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property bool local: root.localActions !== null
    readonly property int depth: stackView.depth
    property string trayItemId: ""
    property bool opened: false
    property bool menuOpen: false
    property bool registeredContextMenu: false
    property int direction: 0
    property real padding: Appearance.sizes.elevationMargin

    signal menuClosed()
    signal menuOpened(qsWindow: var)

    color: "transparent"
    grabFocus: CompositorDriver.available
    implicitWidth: Math.min(Math.max(1, (root.screen?.width || 800) - M3Tokens.spacing.medium),
        popupBackground.implicitWidth + root.padding * 2)
    implicitHeight: Math.min(Math.max(1, (root.screen?.height || 600) * 0.8),
        popupBackground.implicitHeight + root.padding * 2)
    mask: Region { item: root.menuOpen ? popupBackground : null }

    function open(): void {
        if (root.menuOpen || GlobalStates.screenLocked)
            return;
        root.direction = 0;
        root.opened = true;
        root.menuOpen = true;
        root.visible = true;
        if (!root.registeredContextMenu) {
            ++GlobalStates.activeContextMenuCount;
            root.registeredContextMenu = true;
        }
        root.menuOpened(root);
        Qt.callLater(root.focusMenu);
    }

    function focusMenu(): void {
        if (root.menuOpen && stackView.currentItem)
            stackView.currentItem.forceActiveFocus(Qt.PopupFocusReason);
    }

    function releaseRegistration(): void {
        if (!root.registeredContextMenu)
            return;
        root.registeredContextMenu = false;
        GlobalStates.activeContextMenuCount = Math.max(0, GlobalStates.activeContextMenuCount - 1);
    }

    function finishClose(): void {
        if (!root.opened)
            return;
        root.opened = false;
        root.menuOpen = false;
        root.releaseRegistration();
        if (stackView.depth > 1)
            stackView.pop(null, StackView.Immediate);
        root.menuClosed();
    }

    function close(): void {
        if (!root.menuOpen)
            return;
        root.menuOpen = false;
        if (!M3Motion.enabled || !menuReveal.presented || GlobalStates.screenLocked)
            root.visible = false;
    }

    function back(): void {
        if (!root.menuOpen || stackView.depth <= 1)
            return;
        root.direction = -1;
        stackView.pop(StackView.Immediate);
    }

    function push(handle): void {
        if (!handle || !root.menuOpen || root.local)
            return;
        root.direction = 1;
        stackView.push(subMenuComponent, {handle, isSubMenu:true}, StackView.Immediate);
    }

    onVisibleChanged: if (!visible) root.finishClose()
    onTrayItemMenuHandleChanged: if (root.opened && !root.local && !trayItemMenuHandle) root.close()
    Component.onDestruction: root.releaseRegistration()

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked)
                root.visible = false;
        }
    }

    PanelWindow {
        screen: root.screen
        visible: root.visible && root.menuOpen && CompositorDriver.available
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:m3TrayMenuBackdrop"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.menuOpen
        acceptedButtons: Qt.BackButton | Qt.RightButton
        onPressed: root.back()

        M3.RevealContainer {
            id: menuReveal
            anchors.fill: parent
            anchors.margins: root.padding
            open: root.menuOpen
            originEdge: root.barAxes.position
            revealMode: "grow"
            speed: M3Motion.fast
            collapsedScale: 0.96
            onClosed: if (!root.menuOpen) root.visible = false

            StyledRectangularShadow {
                target: popupBackground
            }

            Rectangle {
                id: popupBackground
                readonly property real padding: M3Tokens.padding.extraSmall
                readonly property real innerRadius: Math.max(0, radius - padding)
                anchors.fill: parent
                color: Appearance.colors.colLayer0
                radius: Appearance.rounding.windowRounding
                border.width: M3Tokens.size.divider
                border.color: Appearance.colors.colLayer0Border
                clip: true
                implicitWidth: (stackView.currentItem?.implicitWidth ?? 0) + popupBackground.padding * 2
                implicitHeight: (stackView.currentItem?.implicitHeight ?? 0) + popupBackground.padding * 2

                PointerRelief {
                    anchors.fill: parent
                    anchors.margins: M3Tokens.dp(3)
                    z: 1
                    radius: Math.max(0, popupBackground.radius - anchors.margins)
                    reveal: menuReveal
                }

                StackView {
                    id: stackView
                    anchors {
                        fill: parent
                        margins: popupBackground.padding
                    }
                    clip: true
                    layer.enabled: menuReveal.presented && popupBackground.innerRadius > 0 && GraphicsInfo.api !== GraphicsInfo.Software
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: stackView.width
                            height: stackView.height
                            radius: Math.max(0, popupBackground.radius - popupBackground.padding)
                            color: "white"
                            antialiasing: true
                        }
                    }
                    initialItem: SubMenu { handle: root.trayItemMenuHandle }
                }
            }
        }
    }

    // Only the new page travels. Stack operations are immediate so rapid
    // back/forward input never targets an outgoing page or queues commands.
    component SubMenu: FocusScope {
        id: submenu

        required property QsMenuHandle handle
        property bool isSubMenu: false
        property real arrival: 1
        property int direction: 0
        readonly property bool animated: root.menuOpen && BarMotion.detailFor(submenu)
        readonly property var entries: root.local ? root.localActions : (menuOpener.children?.values ?? [])
        readonly property bool iconColumn: submenu.entries.some(entry => !!(root.local ? entry?.iconName : entry?.icon))
        readonly property bool specialColumn: !root.local && submenu.entries.some(entry => entry?.buttonType !== QsMenuButtonType.None)
        implicitWidth: Math.max(M3Tokens.dp(208), Math.min(M3Tokens.dp(380), column.implicitWidth))
        implicitHeight: column.implicitHeight
        enabled: root.menuOpen && stackView.currentItem === submenu
        opacity: 0.52 + 0.48 * arrival
        transform: Translate {
            x: submenu.direction * (1 - submenu.arrival) * M3Tokens.spacing.medium * M3Motion.travelScale
        }

        StackView.onActivated: {
            submenu.direction = root.direction;
            if (submenu.animated && submenu.direction !== 0)
                pageIn.restart();
            Qt.callLater(root.focusMenu);
        }
        onAnimatedChanged: {
            if (!animated && pageIn) {
                pageIn.stop();
                arrival = 1;
            }
        }
        M3.EffectsAnim {
            id: pageIn
            target: submenu
            property: "arrival"
            from: 0
            to: 1
            speed: M3Motion.fast
        }

        QsMenuOpener {
            id: menuOpener
            menu: submenu.handle
        }

        function reveal(item): void {
            if (item.y < viewport.contentY)
                viewport.contentY = Math.max(0, item.y);
            else if (item.y + item.height > viewport.contentY + viewport.height)
                viewport.contentY = Math.max(0, item.y + item.height - viewport.height);
        }

        function moveFocus(step, edge): void {
            const choices = [];
            for (const item of column.children) {
                if (item.visible && item.selectable && item.enabled)
                    choices.push(item);
            }
            if (!choices.length)
                return;
            let index = edge ? -1 : choices.findIndex(row => row.activeFocus);
            if (index < 0)
                index = step < 0 ? choices.length - 1 : 0;
            else
                index = (index + step + choices.length) % choices.length;
            choices[index].forceActiveFocus(Qt.TabFocusReason);
        }

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Escape:
                root.close();
                break;
            case Qt.Key_Left:
            case Qt.Key_Backspace:
                root.back();
                break;
            case Qt.Key_Right:
                for (const row of column.children)
                    if (row.activeFocus && row.hasSubmenu) {
                        row.invoke();
                        break;
                    }
                break;
            case Qt.Key_Home:
            case Qt.Key_End:
            case Qt.Key_Up:
            case Qt.Key_Down:
                submenu.moveFocus(event.key === Qt.Key_Up || event.key === Qt.Key_End ? -1 : 1,
                    event.key === Qt.Key_Home || event.key === Qt.Key_End);
                break;
            default:
                return;
            }
            event.accepted = true;
        }

        StyledFlickable {
            id: viewport
            anchors.fill: parent
            contentWidth: width
            contentHeight: column.implicitHeight
            interactive: contentOverflows
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: column
                width: Math.max(0, viewport.width - (viewport.contentOverflows ? M3Tokens.spacing.small : 0))
                spacing: 0

                SysTrayMenuEntry {
                    visible: submenu.isSubMenu
                    widgetBar: root.widgetBar
                    widgetEntry: root.widgetEntry
                    restingRadius: popupBackground.innerRadius
                    localAction: ({text:I18n.tr("Back"), iconName:"chevron_left", monochromeIcon:true, back:true,
                        action: () => root.back()})
                    onActiveFocusChanged: if (activeFocus) submenu.reveal(this)
                }
                SysTrayMenuEntry {
                    id: pinEntry
                    visible: !root.local && !submenu.isSubMenu && root.trayItemId.length > 0
                    widgetBar: root.widgetBar
                    widgetEntry: root.widgetEntry
                    restingRadius: popupBackground.innerRadius
                    localAction: ({text:TrayService.isPinned(root.trayItemId) ? I18n.tr("Unpin") : I18n.tr("Pin"),
                        iconName:"push_pin", monochromeIcon:true, action:() => TrayService.togglePin(root.trayItemId)})
                    onDismiss: root.close()
                    onActiveFocusChanged: if (activeFocus) submenu.reveal(this)
                }
                Rectangle {
                    visible: submenu.isSubMenu || pinEntry.visible
                    Layout.fillWidth: true
                    implicitHeight: M3Tokens.size.divider
                    color: M3Tokens.color.m3outlineVariant
                    Layout.topMargin: M3Tokens.spacing.extraSmall
                    Layout.bottomMargin: M3Tokens.spacing.extraSmall
                }
                Repeater {
                    model: root.local ? root.localActions : menuOpener.children
                    delegate: SysTrayMenuEntry {
                        required property var modelData
                        forceIconColumn: submenu.iconColumn
                        forceSpecialInteractionColumn: submenu.specialColumn
                        menuEntry: root.local ? null : modelData
                        localAction: root.local ? modelData : null
                        widgetBar: root.widgetBar
                        widgetEntry: root.widgetEntry
                        restingRadius: popupBackground.innerRadius
                        onDismiss: root.close()
                        onOpenSubmenu: handle => root.push(handle)
                        onActiveFocusChanged: if (activeFocus) submenu.reveal(this)
                    }
                }
            }
        }
    }

    Component {
        id: subMenuComponent
        SubMenu {}
    }
}
