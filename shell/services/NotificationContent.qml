import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

Item {
    id: root

    required property var manager
    property var notifications: root.manager.popupList
    property bool retainOnExit: false
    property bool swipeEnabled: false
    readonly property int rowSpacing: M3Tokens.dp(10)
    readonly property int actionHeight: Math.max(M3Tokens.dp(34), M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.lineHeight) + M3Tokens.spacing.extraSmall)
    // A view transition can report running after a delegate is removed in
    // flight. Only surviving rows determine when the blur region can return.
    readonly property bool inMotion: root.bannerShift !== 0 || list.moving || list.contentItem.children.some(item => item.rowMoving === true)
    // A single banner has its own face. Pulling one row in a stack must
    // never move the other notifications or their action targets.
    readonly property var singleRow: root.retainOnExit && root.swipeEnabled && root._display.length === 1
        ? list.contentItem.children.find(item => item.notificationId === root._display[0].notificationId) : null
    readonly property real pull: root.singleRow?.live ? Math.min(0.55, Math.abs(root.bannerShift) / Math.max(1, root.width)) : 0
    property real bannerShift: M3Motion.travelEnabled ? root.singleRow?.swipeOffset ?? 0 : 0
    Behavior on bannerShift {
        enabled: M3Motion.travelEnabled && !!root.singleRow && !root.singleRow.dragging
        M3.SpatialAnim { speed: M3Motion.fast; schemeOverride: "standard" }
    }
    property bool _ready: false
    property var _display: []

    // The retained frame contains only display values. Never hold an action,
    // its invoke closure, a timer or a native notification after removal.
    readonly property var _projection: root.notifications.map(row => ({
        notificationId: row.notificationId,
        summary: String(row.summary || ""),
        body: String(row.body || ""),
        appIcon: String(row.appIcon || ""),
        image: String(row.image || ""),
        urgency: row.urgency,
        popupStartedAt: Number(row.popupStartedAt || 0),
        popupExpiresAt: Number(row.popupExpiresAt || 0),
        labels: root.manager.normalActions(row).map(action => ({ text: String(action.text || "") }))
    }))

    function rowHeight(row) {
        if (!row)
            return 0;
        const actions = row.labels.length > 0;
        const text = M3Tokens.scaledSize(M3Tokens.type.emphasized.bodyMedium.lineHeight)
            + M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.lineHeight) * (actions ? 1 : 2);
        const rows = text + M3Tokens.dp(2) + (actions ? root.actionHeight + M3Tokens.dp(2) : 0);
        return Math.max(M3Tokens.dp(actions ? 104 : 64), rows + M3Tokens.spacing.extraSmall + M3Tokens.dp(2));
    }

    // Stable IDs keep a surviving row's image, progress and input identity
    // intact when its neighbours are added or removed. The service bounds the
    // popup stack to three rows.
    function syncRows() {
        const next = root._projection;
        if (!root._ready || (!next.length && root.retainOnExit))
            return;
        root._display = next;
        for (let i = rowIds.count - 1; i >= 0; --i) {
            if (!next.some(row => row.notificationId === rowIds.get(i).notificationId))
                rowIds.remove(i);
        }
        for (let i = 0; i < next.length; ++i) {
            const id = next[i].notificationId;
            let j = i;
            while (j < rowIds.count && rowIds.get(j).notificationId !== id)
                ++j;
            if (j === rowIds.count)
                rowIds.insert(i, { notificationId: id });
            else if (j !== i)
                rowIds.move(j, i, 1);
        }
    }

    ListModel { id: rowIds }
    Component.onCompleted: {
        root._ready = true;
        root.syncRows();
    }
    on_ProjectionChanged: root.syncRows()
    onRetainOnExitChanged: root.syncRows()

    readonly property var _layout: {
        const positions = {};
        let height = 0;
        for (const row of root._display) {
            if (height)
                height += root.rowSpacing;
            positions[row.notificationId] = height;
            height += root.rowHeight(row);
        }
        return { positions, height };
    }

    implicitHeight: root._layout.height
    visible: !UiPreferences.dndEnabled && (root.manager.hasNotifs || (root.retainOnExit && root._display.length > 0))

    StyledListView {
        id: list
        anchors.fill: parent
        model: rowIds
        spacing: root.rowSpacing
        clip: true
        interactive: root.implicitHeight > root.height && root.notifications.length > 0
        animateMovement: false
        animateAppearance: false
        showVerticalScrollBar: false
        add: null
        addDisplaced: null
        removeDisplaced: null
        moveDisplaced: null
        displaced: Transition {
            enabled: M3Motion.travelEnabled
            M3.SpatialAnim { property: "y"; speed: M3Motion.fast; schemeOverride: "standard" }
        }

        delegate: Item {
            id: delegateRoot

            required property int notificationId
            readonly property var modelData: root._display.find(row => row.notificationId === delegateRoot.notificationId)
            readonly property bool live: !!delegateRoot.modelData && root.notifications.some(row => row.notificationId === delegateRoot.notificationId)
            readonly property var normalActions: delegateRoot.live
                ? root.manager.normalActions(root.notifications.find(row => row.notificationId === delegateRoot.notificationId))
                : delegateRoot.modelData?.labels ?? []
            readonly property bool hasDefaultAction: delegateRoot.live
                && root.manager.defaultAction(root.notifications.find(row => row.notificationId === delegateRoot.notificationId)) !== null
            readonly property bool hasExpiry: delegateRoot.deadline > 0
            readonly property bool actionOverflows: actionFlick.width > 0 && actionRow.implicitWidth > actionFlick.width + 0.5
            property real expiryProgress: 0
            readonly property bool showProgress: delegateRoot.hasExpiry && M3Motion.detailEnabled
            readonly property bool runProgress: delegateRoot.live && delegateRoot.showProgress && delegateRoot.visible
            readonly property real deadline: delegateRoot.modelData?.popupExpiresAt ?? 0
            property real swipeOffset: 0
            property bool dragging: false
            readonly property real swipeFraction: Math.min(1, Math.abs(delegateRoot.swipeOffset) / Math.max(1, delegateRoot.width))
            readonly property bool rowMoving: root.retainOnExit && (delegateRoot.dragging || swipeTransform.x !== 0
                || card.opacity < 1 || delegateRoot.opacity < 1
                || Math.abs(delegateRoot.y - list.originY - root._layout.positions[delegateRoot.notificationId]) > 0.5)

            function sanitizedBody() {
                return (modelData ? modelData.body : "").replace(/<img\b[^>]*>/gi, "");
            }

            function restartProgress() {
                progressAnimation.stop();
                const row = delegateRoot.modelData;
                if (!row || !delegateRoot.runProgress || row.popupExpiresAt <= 0)
                    return;
                const total = Math.max(1, row.popupExpiresAt - row.popupStartedAt);
                const remaining = Math.max(0, row.popupExpiresAt - Date.now());
                delegateRoot.expiryProgress = Math.min(1, remaining / total);
                if (remaining > 0) {
                    progressAnimation.duration = remaining;
                    progressAnimation.start();
                }
            }

            width: ListView.view.width
            height: root.rowHeight(delegateRoot.modelData)
            // Another insertion can cancel a ListView add transition before
            // opacity reaches one. Give each new row its own bounded fade so
            // a displacement never leaves a surviving notification dimmed.
            property real entryAlpha: 1
            opacity: M3Motion.detailEnabled ? delegateRoot.entryAlpha : 1
            ListView.onAdd: {
                if (root.retainOnExit && root._display.length > 1 && M3Motion.detailEnabled)
                    enterRow.start();
            }
            M3.EffectsAnim {
                id: enterRow
                target: delegateRoot
                property: "entryAlpha"
                from: 0
                to: 1
                speed: M3Motion.fast
            }
            Component.onCompleted: restartProgress()
            onRunProgressChanged: restartProgress()
            onDeadlineChanged: restartProgress()
            transform: Translate {
                id: swipeTransform
                x: M3Motion.travelEnabled && root.singleRow !== delegateRoot ? delegateRoot.swipeOffset : 0
                Behavior on x {
                    enabled: !delegateRoot.dragging && M3Motion.travelEnabled
                    M3.SpatialAnim { speed: M3Motion.fast; schemeOverride: "standard" }
                }
            }

            NumberAnimation {
                id: progressAnimation
                target: delegateRoot
                property: "expiryProgress"
                to: 0
                easing.type: Easing.Linear
            }

            MouseArea {
                anchors.fill: card
                enabled: delegateRoot.live && (delegateRoot.hasDefaultAction || root.swipeEnabled)
                cursorShape: delegateRoot.dragging ? Qt.ClosedHandCursor : delegateRoot.hasDefaultAction ? Qt.PointingHandCursor : Qt.ArrowCursor
                property real origin: 0
                property bool moved: false
                onPressed: mouse => {
                    moved = false;
                    origin = mapToGlobal(mouse.x, mouse.y).x;
                }
                onPositionChanged: mouse => {
                    if (!pressed || !root.swipeEnabled)
                        return;
                    const dx = mapToGlobal(mouse.x, mouse.y).x - origin;
                    if (!moved && Math.abs(dx) < M3Tokens.spacing.small)
                        return;
                    moved = true;
                    delegateRoot.dragging = true;
                    delegateRoot.swipeOffset = Math.max(-width, Math.min(width, dx));
                }
                onReleased: {
                    delegateRoot.dragging = false;
                    if (moved && delegateRoot.live && delegateRoot.swipeFraction >= 0.35) {
                        root.manager.dismissPopup(delegateRoot.modelData.notificationId);
                    } else {
                        delegateRoot.swipeOffset = 0;
                    }
                }
                onCanceled: {
                    delegateRoot.dragging = false;
                    delegateRoot.swipeOffset = 0;
                }
                onClicked: {
                    if (!moved && delegateRoot.hasDefaultAction)
                        root.manager.invokeDefaultAction(delegateRoot.modelData.notificationId);
                }
            }

            RowLayout {
                id: card
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: progressTrack.top
                anchors.bottomMargin: M3Tokens.spacing.extraSmall
                spacing: M3Tokens.spacing.medium
                opacity: 1 - delegateRoot.swipeFraction * 0.6
                Behavior on opacity {
                    enabled: !delegateRoot.dragging && M3Motion.detailEnabled
                    M3.EffectsAnim { speed: M3Motion.fast }
                }

                NotificationVisual {
                    resolvedAppIcon: IconThemeService.resolveIcon(appIcon)
                    Layout.preferredWidth: M3Tokens.dp(44)
                    Layout.preferredHeight: M3Tokens.dp(44)
                    Layout.alignment: Qt.AlignTop
                    appIcon: delegateRoot.modelData ? delegateRoot.modelData.appIcon : ""
                    image: delegateRoot.modelData ? delegateRoot.modelData.image : ""
                    summary: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                    urgency: delegateRoot.modelData ? delegateRoot.modelData.urgency : ""
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    spacing: M3Tokens.dp(2)

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodyMedium"
                        emphasized: true
                        textFormat: Text.PlainText
                        text: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                        color: M3Tokens.color.m3onSurface
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        text: delegateRoot.sanitizedBody()
                        textFormat: Text.StyledText
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        color: M3Tokens.color.m3onSurfaceVariant
                        elide: Text.ElideRight
                        maximumLineCount: delegateRoot.normalActions.length > 0 ? 1 : 2
                        onLinkActivated: link => { if (delegateRoot.live) ApplicationService.openUrl(link); }
                    }

                    HorizontalFadeFlickable {
                        id: actionFlick
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.actionHeight
                        visible: delegateRoot.normalActions.length > 0
                        fadeWidth: M3Tokens.dp(20)
                        property real edgePadding: delegateRoot.actionOverflows ? fadeWidth : 0
                        contentWidth: actionRow.implicitWidth + edgePadding * 2
                        contentHeight: height
                        flickableDirection: Flickable.HorizontalFlick
                        boundsBehavior: Flickable.StopAtBounds
                        showVerticalScrollBar: false

                        RowLayout {
                            id: actionRow
                            x: actionFlick.edgePadding
                            height: parent.height
                            spacing: M3Tokens.dp(6)

                            Repeater {
                                model: delegateRoot.normalActions

                                M3.Button {
                                    id: actionButton
                                    required property var modelData
                                    size: "xs"
                                    variant: "text"
                                    enabled: delegateRoot.live
                                    text: actionButton.modelData.text
                                    accessibleName: actionButton.modelData.text
                                    onActiveFocusChanged: {
                                        if (activeFocus && !actionButton.pressed)
                                            actionFlick.revealItem(actionButton, actionFlick.fadeWidth);
                                    }
                                    onClicked: root.manager.invokeAction(actionButton.modelData)
                                }
                            }
                        }
                    }
                }

                M3.IconButton {
                    Layout.alignment: Qt.AlignTop
                    enabled: delegateRoot.live
                    size: "s"
                    variant: "standard"
                    icon: "close"
                    accessibleName: I18n.tr("Close")
                    onClicked: root.manager.dismissPopup(delegateRoot.modelData.notificationId)
                }
            }

            Rectangle {
                id: progressTrack
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: delegateRoot.showProgress ? M3Tokens.dp(2) : 0
                radius: M3Tokens.dp(1)
                color: M3Tokens.color.m3surfaceContainerHigh
                visible: delegateRoot.showProgress

                Rectangle {
                    width: parent.width * delegateRoot.expiryProgress
                    height: parent.height
                    radius: parent.radius
                    color: M3Tokens.color.m3primary
                }
            }
        }
    }
}
