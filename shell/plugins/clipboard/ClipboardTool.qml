import QtQuick
import qs.ui
import qs.ui.m3 as M3

M3.IconButton {
    id: root

    size: "xs"
    autoToggle: false

    PopupToolTip {
        extraVisibleCondition: root.hovered && root.visible && root.enabled
        text: root.accessibleName
    }
}
