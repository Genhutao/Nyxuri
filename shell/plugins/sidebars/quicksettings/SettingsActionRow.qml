pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

// A tile editor row has an explicit visibility action, plus keyboard and
// pointer equivalents for size and order. The action order stays fixed.
GridLayout {
    id: root

    required property string title
    required property string symbol
    required property bool inGrid
    required property bool wide
    required property bool canHide
    required property bool canMoveUp
    required property bool canMoveDown

    signal action(string name)
    signal navigate(int offset)

    function focusMain() {
        titleButton.forceActiveFocus(Qt.TabFocusReason);
    }

    columns: width < M3Tokens.size.touchTarget * 3 + M3Tokens.scaledSize(112) + M3Tokens.padding.large ? 1 : 2
    rowSpacing: M3Tokens.spacing.extraSmall
    columnSpacing: Math.max(M3Tokens.spacing.small, M3Tokens.size.touchTarget - M3Tokens.size.controlS)

    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            const offset = event.key === Qt.Key_Up ? -1 : 1;
            if (ctrl && root.inGrid)
                root.action(offset < 0 ? "up" : "down");
            else
                root.navigate(offset);
        } else if (event.key === Qt.Key_Delete && root.inGrid && root.canHide)
            root.action("visibility");
        else if (event.key === Qt.Key_Menu && root.inGrid)
            root.action("size");
        else
            return;
        event.accepted = true;
    }

    M3.ButtonSurface {
        id: titleButton

        readonly property bool canChange: !root.inGrid || root.canHide
        readonly property string hint: !canChange ? I18n.tr("Keep at least one tile")
            : (root.inGrid ? I18n.tr("Hide %1") : I18n.tr("Add %1")).arg(root.title)

        function activate() {
            if (canChange)
                root.action("visibility");
        }

        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(M3Tokens.size.touchTarget, M3Tokens.size.controlM)
        radius: M3Tokens.shape.large
        surfaceColor: root.inGrid ? M3Tokens.color.m3surfaceContainerHigh : M3Tokens.color.m3surfaceContainer
        stateLayerColor: M3Tokens.color.m3onSurface
        pressed: pointer.pressed
        hovered: pointer.containsMouse
        focused: activeFocus
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: hint
        Accessible.description: root.title
        Accessible.focusable: true
        Accessible.onPressAction: activate()
        Keys.onReturnPressed: activate()
        Keys.onEnterPressed: activate()
        Keys.onSpacePressed: activate()

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: M3Tokens.padding.small
            anchors.rightMargin: M3Tokens.padding.small
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                visible: titleButton.width >= M3Tokens.scaledSize(140)
                text: root.symbol
                color: M3Tokens.color.m3onSurfaceVariant
                iconSize: M3Tokens.size.iconS
            }

            M3.Label {
                Layout.fillWidth: true
                role: "labelLarge"
                text: root.title
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            MaterialSymbol {
                text: root.inGrid ? "remove_circle" : "add_circle"
                color: !titleButton.canChange ? M3Tokens.color.m3outline
                       : root.inGrid ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3primary
                iconSize: M3Tokens.size.iconS
            }
        }

        MouseArea {
            id: pointer

            property bool held: false
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: titleButton.canChange ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                held = false;
                titleButton.startRipple(mouse.x, mouse.y);
            }
            onReleased: titleButton.finishRipple()
            onCanceled: titleButton.clearRipple()
            onPressAndHold: mouse => {
                if (mouse.button === Qt.LeftButton && root.inGrid) {
                    held = true;
                    root.action("size");
                }
            }
            onClicked: mouse => {
                if (held)
                    return;
                if (mouse.button === Qt.LeftButton)
                    titleButton.activate();
                else if (root.inGrid)
                    root.action("size");
            }
            onWheel: wheel => {
                wheel.accepted = root.inGrid && wheel.angleDelta.y !== 0 && !!(wheel.modifiers & Qt.ControlModifier);
                if (wheel.accepted)
                    root.action(wheel.angleDelta.y > 0 ? "up" : "down");
            }
        }

        PopupToolTip {
            text: titleButton.hint
            extraVisibleCondition: pointer.containsMouse
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignRight
        spacing: root.columnSpacing
        visible: root.inGrid

        Action {
            toggleable: true
            autoToggle: false
            checked: root.wide
            variant: "tonal"
            icon: root.wide ? "close_fullscreen" : "open_in_full"
            accessibleName: (root.wide ? I18n.tr("Make %1 compact") : I18n.tr("Make %1 wide")).arg(root.title)
            onClicked: root.action("size")
        }

        Action {
            enabled: root.canMoveUp
            icon: "arrow_upward"
            accessibleName: I18n.tr("Move %1 up").arg(root.title)
            onClicked: root.action("up")
        }

        Action {
            enabled: root.canMoveDown
            icon: "arrow_downward"
            accessibleName: I18n.tr("Move %1 down").arg(root.title)
            onClicked: root.action("down")
        }
    }

    component Action: M3.IconButton {
        id: button

        PopupToolTip {
            text: button.accessibleName
            extraVisibleCondition: button.hovered
        }
    }
}
