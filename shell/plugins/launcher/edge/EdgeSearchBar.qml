pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

// Fork & Trim from references/caelestia/components/controls/SearchBar.qml
Item {
    id: root

    property string placeholderText: ""
    property alias text: input.text
    property string modeBadge: ""
    readonly property bool composing: input.preeditText.length > 0

    signal edited(string text)
    signal clearModeRequested
    signal keyRouted(var event)
    signal keyReleased(var event)

    function forceInputFocus(): void {
        input.forceActiveFocus();
    }

    function clear(): void {
        root.edited("");
        root.forceInputFocus();
    }

    readonly property int verticalPad: Math.round((M3Tokens.padding.medium + M3Tokens.padding.large) / 2)
    readonly property int leftPad: searchIcon.width + searchIcon.anchors.leftMargin + M3Tokens.spacing.medium + (modeChip.visible ? modeChip.width + M3Tokens.spacing.small : 0)
    readonly property int rightPad: clearIcon.visible ? clearIcon.width + clearIcon.anchors.rightMargin + M3Tokens.spacing.small : M3Tokens.padding.large

    implicitHeight: Math.max(M3Tokens.size.controlM, input.implicitHeight + verticalPad * 2)

    M3.Surface {
        id: bg
        anchors.fill: parent
        surfaceColor: M3Tokens.color.m3surfaceContainerHigh
        radius: height / 2

        M3.StateLayer {
            anchors.fill: parent
            radius: bg.radius
            hovered: bgMouse.containsMouse && !input.activeFocus
            pressed: bgMouse.pressed && !input.activeFocus
            color: M3Tokens.color.m3onSurface
        }

        MouseArea {
            id: bgMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onClicked: root.forceInputFocus()
        }
    }

    MaterialSymbol {
        id: searchIcon
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.large
        text: "search"
        iconSize: M3Tokens.size.iconS
        color: M3Tokens.color.m3primary
    }

    Rectangle {
        id: modeChip
        visible: root.modeBadge !== "" && root.width >= M3Tokens.dp(320)
        anchors.left: searchIcon.right
        anchors.leftMargin: M3Tokens.spacing.small
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: Math.min(root.width * 0.3, chipLabel.implicitWidth + M3Tokens.padding.large)
        implicitHeight: Math.max(M3Tokens.size.controlXS, chipLabel.implicitHeight + M3Tokens.padding.small)
        radius: height / 2
        color: M3Tokens.color.m3secondaryContainer

        M3.Label {
            id: chipLabel
            anchors.centerIn: parent
            width: Math.max(0, parent.width - M3Tokens.padding.large)
            elide: Text.ElideRight
            text: root.modeBadge
            role: "labelMedium"
            color: M3Tokens.color.m3onSecondaryContainer
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Return to previous context (Backspace)")
            Accessible.onPressAction: root.clearModeRequested()
            onClicked: root.clearModeRequested()
        }
    }

    M3.Label {
        id: placeholder
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.leftPad
        anchors.rightMargin: root.rightPad
        text: root.placeholderText
        color: M3Tokens.color.m3onSurfaceVariant
        role: "bodyMedium"
        elide: Text.ElideRight
        opacity: input.text.length > 0 || root.composing ? 0 : 1

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.normal
            }
        }
    }

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.leftPad
        anchors.rightMargin: root.rightPad
        color: M3Tokens.color.m3onSurface
        selectionColor: M3Tokens.color.m3primary
        selectedTextColor: M3Tokens.color.m3onPrimary
        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
        renderType: M3Tokens.font.renderType
        clip: true
        focus: true
        activeFocusOnTab: false
        selectByMouse: true
        Accessible.name: root.placeholderText
        Accessible.role: Accessible.EditableText
        Accessible.description: root.modeBadge
        onTextEdited: root.edited(text)
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => {
            if (root.composing)
                event.accepted = false;
            else
                root.keyRouted(event);
        }
        Keys.onReleased: event => root.keyReleased(event)
    }

    M3.IconButton {
        id: clearIcon
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: M3Tokens.padding.small
        icon: "close"
        accessibleName: I18n.tr("Clear")
        visible: input.text.length > 0 && !root.composing
        onClicked: root.clear()
        PopupToolTip {
            extraVisibleCondition: clearIcon.hovered
            text: clearIcon.accessibleName
        }
    }
}
