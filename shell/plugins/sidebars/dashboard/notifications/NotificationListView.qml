import QtQuick
import QtQuick.Controls
import Quickshell
import qs.services
import qs.ui
import qs.commons.i18n
import "InboxNavigation.js" as Inbox

StyledListView {
    id: root

    property bool popup: false
    property int dragIndex: -1
    property real dragDistance: 0

    signal copied()
    signal focusHeader()

    activeFocusOnTab: !popup
    keyNavigationEnabled: false
    Accessible.role: Accessible.List
    Accessible.name: I18n.tr("Notifications")
    Accessible.description: I18n.tr("Use arrow keys to browse, Enter to open, Delete to dismiss and Ctrl+C to copy")

    function revealCurrent() {
        if (root.popup || !root.activeFocus || !root.currentItem)
            return;
        const target = root.currentItem.focusTarget();
        if (!target)
            return;
        const top = target.mapToItem(root.contentItem, 0, 0).y;
        const next = Inbox.revealOffset(root.originY, root.contentY, root.height, root.contentHeight, top, target.height);
        if (Math.abs(next - root.contentY) > 0.5)
            root.contentY = next;
    }

    function move(delta) {
        if (root.currentItem && root.currentItem.moveMessage(delta))
            return;
        const next = root.currentIndex + delta;
        if (next < 0) {
            root.focusHeader();
            return;
        }
        if (next < root.count) {
            root.currentIndex = next;
            if (root.currentItem)
                root.currentItem.selectEdge(delta < 0);
        }
    }

    function dismissSelected() {
        const selected = root.currentItem?.selectedMessage;
        if (!selected)
            return;
        const previous = root.currentIndex;
        NotificationService.discardNotification(selected.notificationId);
        if (root.count && root.currentIndex < 0)
            root.currentIndex = Math.min(previous, root.count - 1);
    }

    onActiveFocusChanged: {
        if (!popup && activeFocus) {
            if (currentIndex < 0 && count)
                currentIndex = 0;
            Qt.callLater(root.revealCurrent);
        }
    }

    Keys.onPressed: event => {
        if (root.popup || !root.currentItem)
            return;
        const group = root.currentItem;
        if (event.matches(StandardKey.Copy)) {
            const selected = group.selectedMessage;
            if (selected) {
                Quickshell.clipboardText = selected.body || selected.summary || "";
                root.copied();
            }
        } else if (event.modifiers !== Qt.NoModifier) {
            return;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            root.move(event.key === Qt.Key_Up ? -1 : 1);
            if (root.activeFocus)
                root.currentItem?.forceActiveFocus(Qt.TabFocusReason);
        } else if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            const last = event.key === Qt.Key_End;
            root.currentIndex = last ? root.count - 1 : 0;
            root.currentItem?.selectEdge(last);
            root.currentItem?.forceActiveFocus(Qt.TabFocusReason);
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Space) {
            if (!event.isAutoRepeat && (event.key === Qt.Key_Space || group.expanded !== (event.key === Qt.Key_Right)))
                group.toggleExpanded();
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat)
                group.openSelected();
        } else if (event.key === Qt.Key_Delete) {
            if (!event.isAutoRepeat)
                root.dismissSelected();
        } else {
            return;
        }
        event.accepted = true;
        Qt.callLater(root.revealCurrent);
    }

    function resetDrag() {
        root.dragIndex = -1;
        root.dragDistance = 0;
    }

    spacing: 3
    animateMovement: false

    remove: Transition {}

    model: ScriptModel {
        values: root.popup ? NotificationService.popupAppNameList : NotificationService.appNameList
    }

    delegate: NotificationGroup {
        required property int index
        required property var modelData

        delegateIndex: index
        keyboardCurrent: !root.popup && root.activeFocus && ListView.isCurrentItem
        firstInList: index === 0
        lastInList: ListView.view ? (index === ListView.view.count - 1) : true
        dragHost: root
        popup: root.popup
        width: root.width
        notificationGroup: root.popup ? NotificationService.popupGroupsByAppName[modelData] : NotificationService.groupsByAppName[modelData]
    }
}
