pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

M3.IconButton {
    id: root

    property string iconName: ""
    property string tooltipText: ""
    property bool active: false

    icon: root.iconName
    activeFocusOnTab: true
    accessibleName: root.tooltipText
    autoToggle: false
    checked: root.active
    variant: root.active ? "tonal" : "standard"

    PopupToolTip {
        extraVisibleCondition: root.hovered && root.tooltipText !== ""
        text: root.tooltipText
        textFormat: Text.PlainText
    }
}
