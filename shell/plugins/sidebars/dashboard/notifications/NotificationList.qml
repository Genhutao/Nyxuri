import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.commons.i18n

// Empty inboxes skip the list, its viewport texture and all delegates.
FocusScope {
    id: root

    property bool collapsed: false
    property bool foreground: true
    readonly property int count: NotificationService.list.length
    readonly property bool empty: count === 0
    readonly property Item firstFocusItem: empty ? emptyAction : dndBtn
    readonly property string muteAction: NotificationService.silent ? I18n.tr("Unmute notifications") : I18n.tr("Mute notifications")
    readonly property real desiredContentHeight: root.empty
        ? M3Tokens.dp(240)
        : Math.max(M3Tokens.dp(180), utilityRow.implicitHeight + M3Tokens.spacing.small + (stack.item?.contentHeight ?? 0) + M3Tokens.dp(16))

    implicitHeight: desiredContentHeight

    function focusPrimary() {
        if (root.foreground && root.firstFocusItem)
            root.firstFocusItem.forceActiveFocus(Qt.TabFocusReason);
    }

    onEmptyChanged: {
        if (activeFocus)
            Qt.callLater(root.focusPrimary);
    }

    Timer {
        id: copiedTimer
        interval: 1500
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: M3Tokens.spacing.small

        RowLayout {
            id: utilityRow
            visible: !root.empty
            Layout.fillWidth: true
            Layout.preferredHeight: M3Tokens.dp(36)
            spacing: M3Tokens.spacing.extraSmall

            M3.Label {
                Layout.fillWidth: true
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                text: copiedTimer.running ? I18n.tr("Copied") : I18n.tr("%n notification(s)", root.count)
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            M3.IconButton {
                id: dndBtn
                size: "xs"
                variant: NotificationService.silent ? "filled" : "standard"
                toggleable: true
                autoToggle: false
                checked: NotificationService.silent
                icon: NotificationService.silent ? "notifications_paused" : "notifications"
                accessibleName: root.muteAction
                onClicked: NotificationService.setSilent(!NotificationService.silent)
                KeyNavigation.down: stack.item

                PopupToolTip {
                    text: root.muteAction
                    extraVisibleCondition: dndBtn.hovered
                }
            }

            M3.Button {
                size: "xs"
                variant: "text"
                text: I18n.tr("Clear all")
                KeyNavigation.down: stack.item
                onClicked: NotificationService.discardAllNotifications()
            }
        }

        Loader {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: root.foreground && !root.collapsed && !root.empty
            visible: active
            sourceComponent: NotificationListView {
                id: listView
                clip: true
                onCopied: copiedTimer.restart()
                onFocusHeader: root.focusPrimary()
                footer: Item {
                    width: 1
                    height: listView.popup ? 0 : 16
                }
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: listView.width
                        height: listView.height
                        color: "white"
                        antialiasing: true
                        topLeftRadius: 20
                        topRightRadius: 20
                        bottomLeftRadius: 20
                        bottomRightRadius: 20
                    }
                }
                popup: false
            }
        }
    }

    ColumnLayout {
        id: emptyState
        anchors.centerIn: parent
        width: parent.width
        visible: !root.collapsed && root.empty
        spacing: M3Tokens.spacing.medium

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.max(M3Tokens.dp(56), Math.min(M3Tokens.dp(96), root.height * 0.2))
            Layout.preferredHeight: Layout.preferredWidth
            visible: root.height > M3Tokens.dp(210)

            MaterialShapeCanvas {
                anchors.fill: parent
                shape: MaterialShapeCanvas.Shape.Cookie9Sided
                implicitSize: parent.width
                color: M3Tokens.color.m3secondaryContainer
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: NotificationService.silent ? "notifications_paused" : "notifications_none"
                iconSize: Math.round(parent.width * 0.4)
                color: M3Tokens.color.m3onSecondaryContainer
            }
        }

        M3.Label {
            Layout.fillWidth: true
            role: "titleMedium"
            emphasized: true
            text: !NotificationService.historyReady ? I18n.tr("Loading…")
                : NotificationService.silent ? I18n.tr("Notifications muted") : I18n.tr("All caught up")
            horizontalAlignment: Text.AlignHCenter
            color: M3Tokens.color.m3onSurface
            wrapMode: Text.Wrap
        }

        M3.Label {
            Layout.fillWidth: true
            visible: NotificationService.historyReady && root.height > M3Tokens.dp(142)
            role: "bodyMedium"
            text: NotificationService.silent
                ? I18n.tr("New notifications arrive silently")
                : I18n.tr("New notifications will appear here")
            horizontalAlignment: Text.AlignHCenter
            color: M3Tokens.color.m3onSurfaceVariant
            wrapMode: Text.Wrap
        }

        M3.Button {
            id: emptyAction
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: M3Tokens.spacing.small
            size: "s"
            variant: "tonal"
            icon: NotificationService.silent ? "notifications_active" : "notifications_paused"
            text: root.muteAction
            onClicked: NotificationService.setSilent(!NotificationService.silent)
        }
    }
}
