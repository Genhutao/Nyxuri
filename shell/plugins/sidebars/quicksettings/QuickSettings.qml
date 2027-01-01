pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"

FocusScope {
    id: root

    property string roleId: "quicksettings"
    property var screen: null
    property bool foreground: false
    property bool editMode: false
    readonly property string defaultView: SidebarPolicy.defaultView(root.roleId)
    readonly property string activeView: WidgetState.sidebarView(root.roleId) || root.defaultView
    readonly property real outerPadding: M3Tokens.padding.large
    readonly property real headerHeight: Math.max(header.implicitHeight, M3Tokens.size.touchTarget)
    readonly property real chromeHeight: root.outerPadding * 2 + root.headerHeight + header.rowSpacing
    readonly property real desiredHeight: Math.ceil(root.chromeHeight + body.implicitHeight)
    readonly property bool readyForPresentation: quickPanel.status === Loader.Ready

    function applySubViewRequest(view, openSidebar) {
        WidgetState.setSidebarView(root.roleId, root.activeView === view ? root.defaultView : view);
        if (openSidebar)
            WidgetState.setSidebarOpen(root.roleId, true);
    }

    // Switching monitors can change the owner even while the panel stays open.
    readonly property string displayColorConsumerId: root.roleId + "." + String(root.screen ? root.screen.name : "default")
    property string registeredOwner: ""
    function syncDisplayColorConsumer() {
        const owner = root.foreground ? root.displayColorConsumerId : "";
        if (root.registeredOwner === owner)
            return;
        if (root.registeredOwner)
            DisplayColor.setConsumer(root.registeredOwner, false);
        root.registeredOwner = owner;
        if (owner)
            DisplayColor.setConsumer(owner, true);
    }

    function revealFocus() {
        if (!root.foreground || !root.Window.window || !scroll.contentOverflows)
            return;
        const target = root.Window.window.activeFocusItem;
        let ancestor = target;
        while (ancestor && ancestor !== scroll.contentItem)
            ancestor = ancestor.parent;
        if (!ancestor)
            return;
        const top = target.mapToItem(scroll.contentItem, 0, 0).y;
        const bottom = top + target.height;
        const inset = M3Tokens.spacing.small;
        const minY = Math.min(top - inset, bottom + inset - scroll.height);
        const maxY = top - inset;
        scroll.contentY = Math.max(0, Math.min(scroll.contentHeight - scroll.height,
                                 Math.min(maxY, Math.max(minY, scroll.contentY))));
    }

    Component.onCompleted: root.syncDisplayColorConsumer()
    Component.onDestruction: {
        if (root.registeredOwner)
            DisplayColor.setConsumer(root.registeredOwner, false);
    }
    onDisplayColorConsumerIdChanged: root.syncDisplayColorConsumer()
    onForegroundChanged: {
        root.syncDisplayColorConsumer();
        if (root.foreground)
            root.forceActiveFocus(Qt.OtherFocusReason);
    }
    onEditModeChanged: {
        if (root.editMode && root.activeView !== root.defaultView)
            WidgetState.setSidebarView(root.roleId, root.defaultView);
        scroll.contentY = 0;
        if (root.foreground)
            editButton.forceActiveFocus(Qt.TabFocusReason);
    }
    onActiveViewChanged: {
        if (root.activeView !== root.defaultView)
            root.editMode = false;
    }

    implicitHeight: desiredHeight

    Connections {
        target: root.foreground ? root.Window.window : null
        function onActiveFocusItemChanged() {
            Qt.callLater(root.revealFocus);
        }
    }

    Keys.onShortcutOverride: event => {
        if (root.editMode && event.key === Qt.Key_Escape)
            event.accepted = true;
    }
    Keys.onPressed: event => {
        if (!root.foreground)
            return;
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        if (event.key === Qt.Key_Escape && root.editMode)
            root.editMode = false;
        else if (ctrl && event.key === Qt.Key_E)
            root.editMode = !root.editMode;
        else if (ctrl && event.key === Qt.Key_Z && root.editMode)
            quickPanel.undo();
        else
            return;
        event.accepted = true;
    }

    GridLayout {
        id: header

        readonly property bool stacked: width < Math.max(M3Tokens.scaledSize(108), battery.visible ? battery.implicitWidth : 0)
            + projection.fullWidth + commands.implicitWidth + 2 * columnSpacing

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.outerPadding
        height: root.headerHeight
        columns: stacked ? 2 : 3
        // Keep the expanded 48dp hit areas separate, even at fractional density.
        columnSpacing: Math.max(M3Tokens.spacing.small, M3Tokens.size.touchTarget - editButton.implicitWidth)
        rowSpacing: Math.max(M3Tokens.spacing.small,
            (M3Tokens.size.touchTarget - M3Tokens.size.controlS) / 2 + M3Tokens.spacing.extraSmall)

        GridLayout {
            id: identity
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.columnSpan: header.stacked ? 2 : 1
            Layout.preferredWidth: header.stacked ? header.width
                : Math.max(0, header.width - commands.implicitWidth - projection.implicitWidth - 2 * header.columnSpacing)
            columnSpacing: M3Tokens.spacing.small
            rowSpacing: M3Tokens.spacing.extraSmall
            columns: battery.visible && width < title.implicitWidth + battery.implicitWidth + columnSpacing ? 1 : 2

            M3.Label {
                id: title

                Layout.fillWidth: true
                Layout.minimumWidth: 0
                role: identity.width < M3Tokens.scaledSize(156) ? "titleMedium" : "titleLarge"
                text: root.editMode ? I18n.tr("Edit tiles") : I18n.tr("Quick Settings")
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            M3.Surface {
                id: battery

                readonly property color ink: Battery.isCharging ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                visible: Battery.available && !root.editMode
                implicitWidth: level.implicitWidth + M3Tokens.padding.small * 2
                implicitHeight: Math.max(M3Tokens.size.controlXS, level.implicitHeight + M3Tokens.dp(4))
                radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                surfaceColor: Battery.isCharging ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh

                RowLayout {
                    id: level
                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.extraSmall

                    MaterialSymbol {
                        text: Battery.isCharging ? "battery_charging_full" : "battery_std"
                        iconSize: M3Tokens.size.iconXS
                        Layout.preferredWidth: renderedIconSize
                        Layout.preferredHeight: renderedIconSize
                        color: battery.ink
                    }

                    M3.Label {
                        role: "labelMedium"
                        text: Battery.percentageText
                        color: battery.ink
                    }
                }
            }
        }

        ProjectionButton {
            id: projection

            Layout.minimumWidth: implicitWidth
            Layout.alignment: Qt.AlignLeft
            availableWidth: header.width - commands.implicitWidth - header.columnSpacing
            // A detached detail card takes keyboard focus but leaves the header usable.
            operational: root.foreground || root.activeView !== root.defaultView
        }

        RowLayout {
            id: commands

            Layout.minimumWidth: implicitWidth
            Layout.alignment: Qt.AlignRight
            spacing: header.columnSpacing

            HeaderAction {
                visible: root.editMode
                enabled: quickPanel.canUndo
                icon: "undo"
                accessibleName: I18n.tr("Undo")
                onClicked: quickPanel.undo()
            }

            HeaderAction {
                visible: root.editMode
                icon: "restart_alt"
                accessibleName: I18n.tr("Reset")
                onClicked: quickPanel.reset()
            }

            HeaderAction {
                id: editButton

                enabled: QuickToggleConfig.storeReady
                icon: root.editMode ? "check" : "edit"
                variant: root.editMode ? "filled" : "standard"
                accessibleName: root.editMode ? I18n.tr("Done") : I18n.tr("Edit tiles")
                onClicked: root.editMode = !root.editMode
            }

            HeaderAction {
                visible: !root.editMode
                icon: "settings"
                variant: "tonal"
                accessibleName: I18n.tr("Settings")
                onClicked: {
                    WidgetState.closeAllPopups();
                    ActionGateway.requestSettingsOpen("", PersonalizationConfig.sidebarSide(root.roleId));
                }
            }

            HeaderAction {
                visible: !root.editMode
                icon: "power_settings_new"
                variant: "tonal"
                tone: "error"
                accessibleName: I18n.tr("Power")
                onClicked: ActionGateway.requestSessionOpen(root.screen)
            }
        }
    }

    component HeaderAction: M3.IconButton {
        id: action

        PopupToolTip {
            text: action.accessibleName
            extraVisibleCondition: action.hovered
        }
    }

    SidebarFlickable {
        id: scroll

        // Include the outside part of the focus ring in the scroll viewport.
        readonly property real focusInset: M3Tokens.size.focusRingOffset + M3Tokens.size.focusRingOuter + M3Tokens.size.focusRingInner
        readonly property real innerRadius: M3Tokens.innerRadius(M3Tokens.shape.extraLargeIncreased, root.outerPadding - focusInset)

        anchors.fill: parent
        anchors.margins: root.outerPadding - focusInset
        anchors.topMargin: root.chromeHeight - root.outerPadding - focusInset
        maskCornerRadius: contentOverflows ? innerRadius : 0
        maskTopCorners: true
        maskBottomCorners: true
        interactive: contentOverflows
        motionEnabled: M3Motion.activeFor(root)
        contentWidth: width
        contentHeight: body.implicitHeight + contentTopInset + focusInset * 2
                       + (body.implicitHeight + focusInset * 2 > height + 0.5 ? innerRadius : 0)
        onHeightChanged: Qt.callLater(root.revealFocus)

        ColumnLayout {
            id: body

            x: scroll.focusInset
            y: scroll.contentTopInset + scroll.focusInset
            width: scroll.width - scroll.focusInset * 2
            spacing: M3Tokens.spacing.large

            AndroidQuickPanel {
                id: quickPanel

                Layout.fillWidth: true
                editMode: root.editMode
                onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
            }

            Loader {
                Layout.fillWidth: true
                visible: active
                active: !root.editMode
                sourceComponent: QuickSliders {
                    screen: root.screen
                    foreground: root.foreground
                    onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
                }
            }
        }
    }
}
