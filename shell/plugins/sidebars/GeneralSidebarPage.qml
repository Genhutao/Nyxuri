pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Sidebars page (M3 Expressive × Noctalia density): 3 orthogonal sub-tabs:
// Sidebars (includes relocated Hot corners) | Desktop Cards | Clock & Monitor.
// Zero legacy imports, zero NexusStyle, consumer leases active only on view.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("sidebar")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property string activeTab: "sidebars"

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Sidebars"),
            "icon": "side_navigation",
            "value": "sidebars"
        },
        {
            "label": I18n.tr("Desktop Cards"),
            "icon": "widgets",
            "value": "cards"
        },
        {
            "label": I18n.tr("Clock & Monitor"),
            "icon": "schedule",
            "value": "clock"
        }
    ]

    readonly property int activeTabIndex: {
        for (let i = 0; i < root.tabOptions.length; ++i) {
            if (root.tabOptions[i].value === root.activeTab)
                return i;
        }
        return 0;
    }

    // Keep the selected clock face and its toggle reachable on a narrow
    // settings page even when the user's text scale is larger than density.
    readonly property FontMetrics tabFont: FontMetrics {
        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.size)
        font.weight: M3Tokens.type.baseline.labelLarge.weight
        font.letterSpacing: M3Tokens.type.baseline.labelLarge.tracking
    }
    readonly property real labelWidth: root.tabOptions.reduce((sum, tab) =>
        sum + Math.max(M3Tokens.size.touchTarget, Math.ceil(tabFont.advanceWidth(tab.label))
            + M3Tokens.dp(32)) + M3Tokens.dp(2), M3Tokens.spacing.small)
    readonly property bool iconTabs: root.labelWidth > pageColumn.width
    readonly property bool labelTabs: !root.iconTabs && root.labelWidth + root.tabOptions.length * M3Tokens.dp(28) > pageColumn.width
    readonly property var visibleTabs: root.tabOptions.map(tab => ({
        label: root.iconTabs ? "" : tab.label,
        accessibleName: tab.label,
        icon: root.labelTabs ? "" : tab.icon
    }))

    function showTab(tab) {
        const valid = tab === "cards" || tab === "clock" ? tab : "sidebars";
        if (root.activeTab === valid)
            return;
        root.activeTab = valid;
        root.flickable.contentY = root.flickable.originY;
    }

    function revealFocus() {
        const focused = root.Window.window?.activeFocusItem;
        const flick = root.flickable;
        if (!root.presentationActive || !focused || !focused.visible || flick.dragging)
            return;
        for (let item = focused; item; item = item.parent) {
            if (item !== flick.contentItem)
                continue;
            const inset = M3Tokens.padding.small;
            const top = focused.mapToItem(flick.contentItem, 0, 0).y;
            const bottom = top + focused.height;
            if (top < flick.contentY + inset)
                flick.contentY = Math.max(flick.originY - flick.topMargin, top - inset);
            else if (bottom > flick.contentY + flick.height - inset)
                flick.contentY = Math.min(flick.originY + flick.contentHeight + flick.bottomMargin - flick.height, bottom + inset - flick.height);
            break;
        }
    }

    function tabForAnchor(anchorId) {
        if (anchorId === "sidebar.section.desktop-card-layout" || anchorId === "sidebar.section.system-cards")
            return "cards";
        if (anchorId === "sidebar.section.clock-style")
            return "clock";
        return "sidebars";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("sidebar.section.") === 0 || id === "account.section.hot-corners")
            root.showTab(root.tabForAnchor(id));
    }

    function openSearchPath(path, serial) {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        root.showTab(root.tabForAnchor(id));
        return "ready";
    }

    onPresentationActiveChanged: SystemMonitorService.setConsumerModules("general-sidebar-settings", root.presentationActive ? ["gpu", "disk"] : [])
    Component.onCompleted: {
        root.syncTabFromSearch();
        SystemMonitorService.setConsumerModules("general-sidebar-settings", root.presentationActive ? ["gpu", "disk"] : []);
    }
    Component.onDestruction: SystemMonitorService.clearConsumer("general-sidebar-settings")

    Item {
        id: contentRoot

        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        Connections {
            target: SettingsSearch
            function onSearchTargetChanged() {
                root.syncTabFromSearch();
            }
        }

        Connections {
            target: root.Window.window
            function onActiveFocusItemChanged() {
                root.revealFocus();
            }
        }

        ColumnLayout {
            id: pageColumn

            anchors.left: parent.left
            anchors.leftMargin: Math.max(0, (contentRoot.width - root.cappedWidth) / 2)
            anchors.top: parent.top
            width: Math.max(0, Math.min(root.cappedWidth, contentRoot.width - M3Tokens.spacing.medium))
            spacing: M3Tokens.spacing.medium

            M3.ButtonGroup {
                id: sidebarTabBar

                Layout.topMargin: M3Tokens.padding.extraSmall
                Layout.alignment: Qt.AlignLeft
                variant: "connected"
                size: "s"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                model: root.visibleTabs
                onItemClicked: idx => root.showTab(String(root.tabOptions[idx].value))

                Binding {
                    target: sidebarTabBar
                    property: "selectedIndex"
                    value: root.activeTabIndex
                }
            }

            SidebarAppearanceSection {
                visible: root.activeTab === "sidebars"
            }

            SidebarDesktopCardsSection {
                visible: root.activeTab === "cards"
            }

            SidebarClockMonitorSection {
                visible: root.activeTab === "clock"
                presentationActive: root.presentationActive
            }
        }
    }
}
