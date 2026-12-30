import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

// Connected category filter chips (hidden in staggered notes mode)
HorizontalFadeFlickable {
    id: root

    property var categories: []
    property string activeCategory: "all"
    readonly property bool overflows: width > 0 && categoryGroup.implicitWidth > width + 0.5
    readonly property real edgePadding: overflows ? fadeWidth : 0

    signal categorySelected(string value)

    function categoryDefinitions() {
        return [
            {
                value: "all",
                label: I18n.tr("All"),
                icon: "apps"
            },
            {
                value: "pinned",
                label: I18n.tr("Pinned"),
                icon: "keep"
            },
            {
                value: "text",
                label: I18n.tr("Text"),
                icon: "notes"
            },
            {
                value: "image",
                label: I18n.tr("Images"),
                icon: "image"
            },
            {
                value: "link",
                label: I18n.tr("Links"),
                icon: "link"
            },
            {
                value: "code",
                label: I18n.tr("Code"),
                icon: "code"
            },
            {
                value: "color",
                label: I18n.tr("Colors"),
                icon: "palette"
            },
            {
                value: "file",
                label: I18n.tr("Files"),
                icon: "description"
            }
        ];
    }

    Layout.fillWidth: true
    implicitHeight: categoryGroup.implicitHeight
    fadeWidth: 20
    contentWidth: categoryGroup.implicitWidth + edgePadding * 2
    contentHeight: categoryGroup.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    onCategoriesChanged: Qt.callLater(root.revealActive)
    onActiveCategoryChanged: Qt.callLater(root.revealActive)
    onWidthChanged: Qt.callLater(root.revealActive)
    onContentWidthChanged: Qt.callLater(root.revealActive)
    Component.onCompleted: Qt.callLater(root.revealActive)

    function revealActive() {
        const index = root.categories.findIndex(entry => entry.value === root.activeCategory);
        categoryGroup.selectedIndex = index;
        if (!root.overflows) {
            root.contentX = 0;
            return;
        }
        if (index >= 0)
            root.revealItem(categoryGroup.segmentItemAt(index), root.fadeWidth);
    }

    M3.ButtonGroup {
        id: categoryGroup
        x: root.edgePadding
        model: root.categories
        variant: "connected"
        selectionRequired: true
        size: "xs"
        onItemClicked: index => root.categorySelected(root.categories[index].value)
    }
}
