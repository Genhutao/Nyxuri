import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services

Item {
    id: root
    default property list<Item> items
    property real bigRadius: Appearance.rounding.normal
    property real smallRadius: Appearance.rounding.unsharpenmore
    property color bgcolor: Appearance.colors.colLayer1
    property real itemVerticalPadding: 24
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight

    // A missing interface field must not leave a blank tile behind. The
    // delegate owns the child, so inspecting inherited visible would loop.
    function atVisibleEnd(index: int, step: int): bool {
        for (let next = index + step; next >= 0 && next < root.items.length; next += step)
            if (root.items[next]?.hasValue !== false)
                return false;
        return true;
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        spacing: 2

        Repeater {
            model: root.items.length
            delegate: Rectangle {
                required property int index
                visible: root.items[index]?.hasValue !== false
                readonly property bool isFirst: root.atVisibleEnd(index, -1)
                readonly property bool isLast: root.atVisibleEnd(index, 1)
                Layout.fillWidth: true
                implicitHeight: (root.items[index]?.implicitHeight ?? 0) + root.itemVerticalPadding
                color: root.bgcolor
                topLeftRadius: isFirst ? root.bigRadius : root.smallRadius
                topRightRadius: isFirst ? root.bigRadius : root.smallRadius
                bottomLeftRadius: isLast ? root.bigRadius : root.smallRadius
                bottomRightRadius: isLast ? root.bigRadius : root.smallRadius

                Component.onCompleted: {
                    const child = root.items[index];
                    if (child) {
                        child.parent = contentArea;
                        child.Layout.fillWidth = true;
                    }
                }

                ColumnLayout {
                    id: contentArea
                    anchors {
                        fill: parent
                        margins: 8
                    }
                    spacing: 0
                }
            }
        }
    }
}
