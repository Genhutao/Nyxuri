// Adapted from iNiR's AndroidQuickToggleButton. A wide tile has separate
// targets for the switch and the device list, including in the Tab chain.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    required property string iconName
    required property string title
    required property string subtitle
    required property bool toggled
    required property bool expanded
    required property bool available
    required property bool hasAltAction
    property bool busy: false

    readonly property bool split: expanded && hasAltAction
    readonly property bool selected: available && toggled
    readonly property real gap: M3Tokens.dp(2)
    readonly property color ink: selected ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
    readonly property color detailInk: selected ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurfaceVariant
    readonly property string summary: title + (subtitle ? " · " + subtitle : "")

    signal triggered
    signal altTriggered
    signal navigate(int dx, int dy)

    function focusMain() {
        if (main.enabled)
            main.forceActiveFocus(Qt.TabFocusReason);
        else if (detail.item)
            detail.item.forceActiveFocus(Qt.TabFocusReason);
        else
            return false;
        return true;
    }

    Part {
        id: main

        height: parent.height
        width: root.split ? M3Tokens.size.touchTarget : parent.width
        enabled: (root.available && !root.busy) || (!root.split && root.hasAltAction)
        details: !root.split && (!root.available || root.busy) && root.hasAltAction
        iconOnly: root.split || !root.expanded
    }

    Loader {
        id: detail

        active: root.split
        x: main.width + root.gap
        width: Math.max(0, parent.width - x)
        height: parent.height
        sourceComponent: Part {
            details: true
            iconOnly: false
        }
    }

    component Part: M3.ButtonSurface {
        id: part

        required property bool details
        required property bool iconOnly
        readonly property bool showSymbol: iconOnly || !details
        readonly property bool showChevron: !iconOnly && details && width >= M3Tokens.scaledSize(112)
        readonly property real outsideRadius: M3Tokens.resolvedRadius(
            pressed ? M3Tokens.shape.medium : root.selected ? M3Tokens.shape.large : M3Tokens.shape.full,
            width, height)
        readonly property real joint: M3Tokens.shape.extraSmall

        function activate(openDetails) {
            if (!part.enabled)
                return;
            if (openDetails && root.hasAltAction)
                root.altTriggered();
            else if (!openDetails && root.available && !root.busy)
                root.triggered();
        }

        activeFocusOnTab: enabled
        topLeftRadius: root.split && details ? joint : outsideRadius
        bottomLeftRadius: topLeftRadius
        topRightRadius: root.split && !details ? joint : outsideRadius
        bottomRightRadius: topRightRadius
        surfaceColor: root.selected ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerHigh
        stateLayerColor: root.ink
        pressed: pointer.pressed
        hovered: pointer.containsMouse
        focused: activeFocus
        Accessible.role: Accessible.Button
        Accessible.name: details ? I18n.tr("%1 details").arg(root.title) : root.title
        Accessible.description: root.subtitle
        Accessible.focusable: enabled
        Accessible.checkable: !details
        Accessible.checked: !details && root.selected
        Accessible.onPressAction: activate(details)

        Keys.onPressed: event => {
            const key = event.key;
            if (key === Qt.Key_Menu && root.hasAltAction)
                part.activate(true);
            else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space)
                part.activate(part.details || (root.hasAltAction && !!(event.modifiers & Qt.ShiftModifier)));
            else if (key === Qt.Key_Left || key === Qt.Key_Right)
                root.navigate(key === Qt.Key_Left ? -1 : 1, 0);
            else if (key === Qt.Key_Up || key === Qt.Key_Down)
                root.navigate(0, key === Qt.Key_Up ? -1 : 1);
            else
                return;
            event.accepted = true;
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: part.iconOnly ? 0 : part.details ? M3Tokens.padding.small : M3Tokens.padding.medium
            anchors.rightMargin: part.iconOnly ? 0 : (part.details && !part.showChevron ? M3Tokens.padding.small : M3Tokens.padding.medium)
            spacing: M3Tokens.spacing.extraSmall

            Item {
                visible: part.showSymbol
                Layout.fillWidth: part.iconOnly
                Layout.preferredHeight: M3Tokens.size.iconM
                Layout.preferredWidth: M3Tokens.size.iconM

                MaterialSymbol {
                    visible: !root.busy
                    anchors.centerIn: parent
                    text: root.iconName
                    iconSize: M3Tokens.size.iconM
                    fill: root.selected ? 1 : 0
                    animateFill: M3Motion.activeFor(root)
                    color: root.available ? root.ink : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)
                }

                Loader {
                    anchors.centerIn: parent
                    active: root.busy && part.showSymbol && root.visible
                    sourceComponent: M3.LoadingIndicator {
                        width: M3Tokens.size.iconM
                        height: width
                        running: true
                        accessibleName: root.title
                    }
                }
            }

            ColumnLayout {
                visible: !part.iconOnly
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.none

                M3.Label {
                    Layout.fillWidth: true
                    role: part.width < M3Tokens.scaledSize(100) ? "labelMedium" : "labelLarge"
                    emphasized: root.selected
                    text: root.title
                    color: root.ink
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                M3.Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    role: "bodySmall"
                    text: root.subtitle
                    textFormat: Text.PlainText
                    color: root.detailInk
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            MaterialSymbol {
                visible: part.showChevron
                text: "chevron_right"
                iconSize: M3Tokens.size.iconS
                color: root.detailInk
            }
        }

        MouseArea {
            id: pointer

            property bool held: false
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                held = false;
                part.startRipple(mouse.x, mouse.y);
            }
            onReleased: part.finishRipple()
            onCanceled: part.clearRipple()
            onPressAndHold: mouse => {
                if (mouse.button === Qt.LeftButton && root.hasAltAction) {
                    held = true;
                    part.activate(true);
                }
            }
            onClicked: mouse => {
                if (!held)
                    part.activate(part.details || mouse.button === Qt.RightButton);
            }
        }

        PopupToolTip {
            extraVisibleCondition: pointer.containsMouse
            text: root.summary + (root.hasAltAction && !part.details
                  ? I18n.tr("\nRight-click or press Shift+Enter for details") : "")
        }
    }
}
