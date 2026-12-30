pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

// Unified M3 Expressive Tools workspace for Dashboard sidebar.
// Renders a single flush M3 Secondary Tabs strip directly under Primary Tabs:
//   Planner (Calendar + To-do) | Pomodoro | Stopwatch
// Persists directly to InfoDrawerState.selectedTab (0 | 1 | 2).
Item {
    id: root

    property bool active: false
    property bool presentationActive: true
    readonly property int tabIndex: InfoDrawerState.selectedTab
    readonly property Item firstFocusItem: secondaryButtons.count > root.tabIndex ? secondaryButtons.itemAt(root.tabIndex) : null
    readonly property var tabs: [
        { "id": 0, "label": I18n.tr("Planner") },
        { "id": 1, "label": I18n.tr("Pomodoro") },
        { "id": 2, "label": I18n.tr("Stopwatch") }
    ]
    readonly property real segmentWidth: Math.max(0, secondaryTabBar.width / Math.max(1, root.tabs.length))
    readonly property real indicatorInset: M3Tokens.dp(16)
    readonly property real targetLeft: root.tabIndex * root.segmentWidth + root.indicatorInset
    readonly property real targetRight: Math.max(root.targetLeft + M3Tokens.dp(24), (root.tabIndex + 1) * root.segmentWidth - root.indicatorInset)
    property real leftEdge: root.targetLeft
    property real rightEdge: root.targetRight
    property bool _ready: false

    function setTabIndex(index, moveFocus = false) {
        const target = (index + root.tabs.length) % root.tabs.length;
        InfoDrawerState.setSelectedTab(target);
        if (moveFocus)
            secondaryButtons.itemAt(target)?.forceActiveFocus(Qt.TabFocusReason);
    }

    focus: active

    Keys.onPressed: event => {
        if (root.tabIndex === 0 && event.key === Qt.Key_N && event.modifiers === Qt.NoModifier && todoCard.item && !todoCard.item.showAddDialog) {
            todoCard.item.showAddDialog = true;
            event.accepted = true;
        }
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Single flush M3 Secondary Tabs row
        Item {
            id: secondaryTabBar
            Accessible.role: Accessible.PageTabList
            Layout.fillWidth: true
            Layout.preferredHeight: M3Tokens.dp(40)

            Rectangle {
                id: secondaryDivider
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.alpha(M3Tokens.color.m3outlineVariant, 0.4)
            }

            Rectangle {
                id: secondaryIndicator
                z: 1
                x: Math.min(root.leftEdge, root.rightEdge)
                y: parent.height - secondaryDivider.height - height
                width: Math.max(M3Tokens.dp(24), Math.abs(root.rightEdge - root.leftEdge))
                height: M3Tokens.dp(2)
                topLeftRadius: M3Tokens.dp(2)
                topRightRadius: M3Tokens.dp(2)
                bottomLeftRadius: 0
                bottomRightRadius: 0
                color: M3Tokens.color.m3primary
            }

            Row {
                z: 2
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: secondaryDivider.top

                Repeater {
                    id: secondaryButtons
                    model: root.tabs

                    delegate: Item {
                        id: secTab
                        required property var modelData
                        readonly property bool selected: root.tabIndex === modelData.id

                        width: root.segmentWidth
                        height: parent.height
                        activeFocusOnTab: selected || activeFocus
                        Accessible.role: Accessible.PageTab
                        Accessible.name: modelData.label
                        Accessible.selected: selected
                        Accessible.focusable: root.active
                        Accessible.onPressAction: root.setTabIndex(modelData.id, true)
                        Keys.onLeftPressed: root.setTabIndex(modelData.id - 1, true)
                        Keys.onRightPressed: root.setTabIndex(modelData.id + 1, true)
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                                root.setTabIndex(event.key === Qt.Key_Home ? 0 : root.tabs.length - 1, true);
                                event.accepted = true;
                            }
                        }

                        M3.StateLayer {
                            id: secState
                            anchors.fill: parent
                            radius: M3Tokens.shape.medium
                            hovered: secMouse.containsMouse
                            focused: secTab.activeFocus
                            focusInset: true
                            pressed: secMouse.pressed
                            color: secTab.selected ? M3Tokens.color.m3onSurface : M3Tokens.color.m3onSurfaceVariant
                        }

                        M3.Label {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, Math.max(0, secTab.width - M3Tokens.padding.small))
                            role: "labelLarge"
                            emphasized: secTab.selected
                            text: secTab.modelData.label
                            color: secTab.selected ? M3Tokens.color.m3onSurface : M3Tokens.color.m3onSurfaceVariant
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            maximumLineCount: 1

                            Behavior on color {
                                enabled: root._ready && M3Motion.activeFor(root)
                                M3.ColorAnim {
                                    speed: M3Motion.fast
                                }
                            }
                        }

                        MouseArea {
                            id: secMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => secState.startRipple(mouse.x, mouse.y)
                            onReleased: secState.finishRipple()
                            onCanceled: secState.clearRipple()
                            onClicked: root.setTabIndex(secTab.modelData.id)
                        }
                    }
                }
            }
        }

        // --- Planner mode: Calendar + To-do unified vertical stack ---
        StyledFlickable {
            id: planner
            visible: root.tabIndex === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: M3Tokens.padding.medium
            Layout.leftMargin: M3Tokens.padding.large
            Layout.rightMargin: M3Tokens.padding.large
            Layout.bottomMargin: M3Tokens.padding.large
            clip: true
            contentWidth: width
            contentHeight: taskSurface.y + taskSurface.height
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            function revealTasks() {
                contentY = Math.max(0, contentHeight - height);
            }

            M3.Surface {
                id: calendarSurface
                width: planner.width
                implicitHeight: calendarCard.item ? (calendarCard.item.implicitHeight + M3Tokens.padding.small * 2) : M3Tokens.dp(272)
                radius: M3Tokens.shape.large
                animateRadius: false
                surfaceColor: M3Tokens.color.m3surfaceContainerHigh

                Loader {
                    id: calendarCard
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.small
                    active: root.tabIndex === 0
                    asynchronous: true
                    sourceComponent: calendarComponent
                    onActiveFocusChanged: {
                        if (activeFocus)
                            planner.contentY = 0;
                    }
                }
            }

            M3.Surface {
                id: taskSurface
                y: calendarSurface.height + M3Tokens.spacing.medium
                width: planner.width
                height: Math.max(M3Tokens.dp(236), planner.height - y)
                radius: M3Tokens.shape.large
                animateRadius: false
                surfaceColor: M3Tokens.color.m3surfaceContainerHigh

                Loader {
                    id: todoCard
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.medium
                    active: root.tabIndex === 0
                    sourceComponent: todoComponent
                    onActiveFocusChanged: {
                        if (activeFocus)
                            planner.revealTasks();
                    }
                }
            }
        }

        // --- Timer mode: Pomodoro (1) or Stopwatch (2) ---
        Loader {
            id: timerLoader
            visible: root.tabIndex === 1 || root.tabIndex === 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: M3Tokens.padding.large
            Layout.leftMargin: M3Tokens.padding.large
            Layout.rightMargin: M3Tokens.padding.large
            Layout.bottomMargin: M3Tokens.padding.large
            active: root.tabIndex === 1 || root.tabIndex === 2
            sourceComponent: timerComponent
        }
    }

    Component {
        id: calendarComponent
        CalendarWidget {
            compact: true
            wheelEnabled: !planner.interactive
        }
    }

    Component {
        id: todoComponent
        TodoWidget {
            onShowAddDialogChanged: {
                if (showAddDialog)
                    planner.revealTasks();
            }
        }
    }

    Component {
        id: timerComponent
        TimerWidget {
            currentTab: root.tabIndex === 2 ? 1 : 0
            presentationActive: root.presentationActive
            shortcutsEnabled: root.active && root.tabIndex !== 0
            tabFocused: root.firstFocusItem?.activeFocus ?? false
            onTabChangeRequested: idx => root.setTabIndex(idx === 1 ? 2 : 1)
        }
    }
}
