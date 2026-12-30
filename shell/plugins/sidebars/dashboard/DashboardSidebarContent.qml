import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy

// Seamless M3 Expressive Primary Tabs for Dashboard sidebar
// (Inbox | Tools | Weather), driven by SidebarPolicy.views.
// Shares the parent container surface directly (no detached capsule track):
//   - Full-width 1dp bottom hairline divider
//   - 3dp top-rounded sliding underline active indicator
//   - Optional overlayMode smoothly adapts ink/divider over Weather sky canvas
//   - Safe top/side insets keep rounded hover state layers clear of 32/28dp outer corners
// Passively appends cached weather temperature when available (zero lease).
Item {
    id: root

    property string roleId: "dashboard"
    property string screenName: ""
    property bool foreground: false
    property Item bodyFocusTarget: null
    property bool overlayMode: false
    property color overlayInk: M3Tokens.color.m3primary
    property color overlayInkMuted: M3Tokens.color.m3onSurfaceVariant
    property real topSafeInset: M3Tokens.dp(8)
    property real sideSafeInset: M3Tokens.dp(12)

    readonly property string activeView: WidgetState.sidebarView(root.roleId) || SidebarPolicy.defaultView(root.roleId)
    readonly property string passiveTempLabel: WeatherService.hasValidData && Number.isFinite(WeatherService.currentTemperatureC)
        ? " " + Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + "°" : ""
    // Keep delegates and keyboard focus stable when the weather cache or locale changes.
    readonly property var tabs: SidebarPolicy.views(root.roleId)
    readonly property int currentIndex: Math.max(0, tabs.findIndex(tab => tab.id === root.activeView))

    readonly property color activeInkColor: root.overlayMode ? root.overlayInk : M3Tokens.color.m3primary
    readonly property color inactiveInkColor: root.overlayMode ? root.overlayInkMuted : M3Tokens.color.m3onSurfaceVariant
    readonly property color dividerColor: root.overlayMode ? Qt.alpha(root.overlayInk, 0.16) : Qt.alpha(M3Tokens.color.m3outlineVariant, 0.55)

    readonly property real tabCount: Math.max(1, root.tabs.length)
    readonly property real tabsWidth: Math.max(0, root.width - root.sideSafeInset * 2)
    readonly property real segmentWidth: Math.max(0, root.tabsWidth / root.tabCount)
    readonly property real indicatorInset: M3Tokens.dp(12)
    readonly property real targetLeft: root.sideSafeInset + root.currentIndex * root.segmentWidth + root.indicatorInset
    readonly property real targetRight: Math.max(root.targetLeft + M3Tokens.dp(24), root.sideSafeInset + (root.currentIndex + 1) * root.segmentWidth - root.indicatorInset)
    property real leftEdge: root.targetLeft
    property real rightEdge: root.targetRight
    property bool _ready: false

    implicitHeight: M3Tokens.dp(56)
    enabled: root.foreground
    Accessible.role: Accessible.PageTabList

    function selectTab(index, moveFocus) {
        if (!root.foreground || !root.tabs.length)
            return;
        const target = (index + root.tabs.length) % root.tabs.length;
        if (root.currentIndex !== target)
            WidgetState.setSidebarView(root.roleId, root.tabs[target].id);
        const button = tabButtons.itemAt(target);
        if (moveFocus && button)
            button.forceActiveFocus(Qt.TabFocusReason);
    }

    Component.onCompleted: Qt.callLater(() => {
        if (root)
            root._ready = true;
    })

    Behavior on leftEdge {
        enabled: root._ready && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: root.targetLeft < root.leftEdge ? "standard" : ""
        }
    }

    Behavior on rightEdge {
        enabled: root._ready && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: root.targetRight > root.rightEdge ? "standard" : ""
        }
    }

    // Full-width bottom hairline divider separating tabs from content
    Rectangle {
        id: bottomDivider
        z: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: root.dividerColor

        Behavior on color {
            enabled: root._ready && M3Motion.activeFor(root)
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }
    }

    // M3 Primary Tabs sliding 3dp top-rounded underline active indicator
    Rectangle {
        id: activeIndicator
        z: 2
        x: Math.min(root.leftEdge, root.rightEdge)
        y: root.height - bottomDivider.height - height
        width: Math.max(M3Tokens.dp(24), Math.abs(root.rightEdge - root.leftEdge))
        height: M3Tokens.dp(3)
        topLeftRadius: M3Tokens.dp(3)
        topRightRadius: M3Tokens.dp(3)
        bottomLeftRadius: 0
        bottomRightRadius: 0
        color: root.activeInkColor

        Behavior on color {
            enabled: root._ready && M3Motion.activeFor(root)
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }
    }

    Row {
        z: 3
        x: root.sideSafeInset
        y: root.topSafeInset
        width: root.tabsWidth
        height: Math.max(0, root.height - root.topSafeInset - bottomDivider.height)

        Repeater {
            id: tabButtons
            model: root.tabs

            delegate: Item {
                id: tabButton
                required property int index
                required property var modelData
                readonly property bool active: root.activeView === modelData.id
                readonly property string label: modelData.id === "info" ? I18n.tr("Inbox") : I18n.tr(modelData.label)
                readonly property string fullLabel: label + (modelData.id === "weather" ? root.passiveTempLabel : "")
                readonly property bool iconOnly: width < M3Tokens.scaledSize(68)
                readonly property bool spacious: width >= M3Tokens.scaledSize(116)

                width: root.segmentWidth
                height: parent.height
                activeFocusOnTab: active || activeFocus
                Accessible.role: Accessible.PageTab
                Accessible.name: fullLabel
                Accessible.focusable: root.foreground
                Accessible.selected: active
                Accessible.onPressAction: root.selectTab(index, true)
                KeyNavigation.tab: active ? root.bodyFocusTarget : null
                Keys.onLeftPressed: root.selectTab(index - 1, true)
                Keys.onRightPressed: root.selectTab(index + 1, true)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                        root.selectTab(event.key === Qt.Key_Home ? 0 : root.tabs.length - 1, true);
                        event.accepted = true;
                    }
                }
                Keys.onReturnPressed: root.selectTab(index, true)
                Keys.onEnterPressed: root.selectTab(index, true)
                Keys.onSpacePressed: root.selectTab(index, true)
                Keys.onDownPressed: {
                    if (root.bodyFocusTarget)
                        root.bodyFocusTarget.forceActiveFocus(Qt.TabFocusReason);
                }

                M3.StateLayer {
                    id: stateLayer
                    anchors.fill: parent
                    radius: M3Tokens.shape.medium
                    hovered: tabHover.containsMouse
                    focused: tabButton.activeFocus
                    focusInset: true
                    pressed: tabHover.pressed
                    color: tabButton.active ? root.activeInkColor : root.inactiveInkColor
                }

                RowLayout {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, Math.max(0, tabButton.width - M3Tokens.padding.small))
                    spacing: M3Tokens.dp(6)

                    MaterialSymbol {
                        visible: tabButton.iconOnly || tabButton.width >= M3Tokens.scaledSize(96)
                        Layout.alignment: Qt.AlignVCenter
                        text: tabButton.modelData.icon
                        iconSize: M3Tokens.size.iconXS
                        fill: tabButton.active ? 1 : 0
                        animateFill: M3Motion.enabled
                        color: tabButton.active ? root.activeInkColor : root.inactiveInkColor

                        Behavior on color {
                            enabled: root._ready && M3Motion.activeFor(root)
                            M3.ColorAnim {
                                speed: M3Motion.fast
                            }
                        }
                    }

                    M3.Label {
                        visible: !tabButton.iconOnly
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        role: "labelLarge"
                        emphasized: tabButton.active
                        text: tabButton.spacious ? tabButton.fullLabel : tabButton.label
                        color: tabButton.active ? root.activeInkColor : root.inactiveInkColor
                        elide: Text.ElideRight
                        maximumLineCount: 1

                        Behavior on color {
                            enabled: root._ready && M3Motion.activeFor(root)
                            M3.ColorAnim {
                                speed: M3Motion.fast
                            }
                        }
                    }
                }

                MouseArea {
                    id: tabHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
                    onReleased: stateLayer.finishRipple()
                    onCanceled: stateLayer.clearRipple()
                    onClicked: root.selectTab(tabButton.index, tabButton.activeFocus)
                }

                PopupToolTip {
                    text: tabButton.fullLabel
                    extraVisibleCondition: tabHover.containsMouse && !tabButton.spacious
                }
            }
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (!event.angleDelta.y)
                return;
            const delta = event.angleDelta.y < 0 ? 1 : -1;
            root.selectTab(root.currentIndex + delta, tabButtons.itemAt(root.currentIndex)?.activeFocus ?? false);
        }
    }
}
