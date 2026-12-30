import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

ColumnLayout {
    id: root

    property string title: ""
    property string icon: ""
    property var extraOptions: []
    property int currentTab: 0
    property string moreAccessibleName: ""
    property bool menuOpenAbove: false
    property bool compact: false
    readonly property var primaryLabels: [I18n.tr("Conditions"), I18n.tr("Air quality"), I18n.tr("Wind")]
    readonly property string extraLabel: {
        for (let i = 0; i < root.extraOptions.length; ++i) {
            if (Number(root.extraOptions[i].value) === root.currentTab)
                return root.extraOptions[i].label;
        }
        return "";
    }

    signal tabSelected(int value)

    spacing: M3Tokens.dp(10)
    onCurrentTabChanged: {
        if (group)
            group.selectedIndex = root.currentTab >= 0 && root.currentTab <= 2 ? root.currentTab : -1;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            text: root.icon
            iconSize: M3Tokens.size.iconS
            color: M3Tokens.color.m3onSurfaceVariant
            Layout.alignment: Qt.AlignVCenter
        }

        M3.Label {
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            role: root.compact ? "titleMedium" : "titleLarge"
            emphasized: true
            text: root.title
            maximumLineCount: 1
            elide: Text.ElideRight
            color: M3Tokens.color.m3onSurface
        }

        M3.Label {
            visible: root.currentTab >= 3 || root.compact
            Layout.maximumWidth: M3Tokens.scaledSize(112)
            role: "labelMedium"
            emphasized: true
            text: root.currentTab >= 3 ? root.extraLabel : root.primaryLabels[root.currentTab] || ""
            maximumLineCount: 1
            elide: Text.ElideRight
            color: M3Tokens.color.m3primary
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.dp(10)

        M3.ButtonGroup {
            id: group
            variant: "connected"
            size: "xs"
            selectionMode: "single"
            selectionRequired: true
            selectedIndex: root.currentTab >= 0 && root.currentTab <= 2 ? root.currentTab : -1
            model: root.primaryLabels.map((label, index) => root.compact
                ? { "icon": ["cloud", "masks", "air"][index], "accessibleName": label }
                : { "text": label })
            onItemClicked: idx => root.tabSelected(idx)
        }

        Item {
            Layout.fillWidth: true
        }

        M3.IconButton {
            id: moreButton
            Layout.alignment: Qt.AlignVCenter
            size: "s"
            variant: (root.currentTab >= 3 || extraMenu.opened) ? "tonal" : "standard"
            toggleable: true
            autoToggle: false
            checked: root.currentTab >= 3 || extraMenu.opened
            icon: "more_horiz"
            accessibleName: root.moreAccessibleName
            onClicked: extraMenu.opened ? extraMenu.close() : extraMenu.open()

            WeatherMetricMenu {
                id: extraMenu
                anchorItem: moreButton
                selectedValue: root.currentTab
                openAbove: root.menuOpenAbove
                options: root.extraOptions
                onValueSelected: value => root.tabSelected(value)
            }
        }
    }
}
