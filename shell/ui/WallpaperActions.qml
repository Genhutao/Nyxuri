pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

FocusScope {
    id: root

    property bool actionsEnabled: true
    property bool paletteEnabled: true
    property real topRadius: M3Tokens.corner(17)
    property real bottomRadius: topRadius
    property string fileTooltip: I18n.tr("Choose folder", "WallpaperPage")
    property string clearTooltip: I18n.tr("Clear wallpaper", "WallpaperPage")
    property bool _ignoreHover: false
    readonly property bool revealed: root.actionsEnabled && (root.activeFocus || (overlayHover.hovered && !root._ignoreHover))
    readonly property int inset: M3Tokens.spacing.extraSmall
    readonly property real slotWidth: Math.min(M3Tokens.size.touchTarget, Math.max(0, (root.width - 4 * root.inset) / 3))

    signal chooseFile
    signal chooseColor
    signal clearWallpaper

    function dismiss() {
        // A pointer parked over the preview must not immediately reopen it
        // after Escape or a tap outside the controls.
        _ignoreHover = overlayHover.hovered;
        focus = false;
    }

    enabled: root.actionsEnabled
    activeFocusOnTab: true
    onActiveFocusChanged: if (activeFocus) _ignoreHover = false
    Keys.onShortcutOverride: event => {
        if (event.key === Qt.Key_Escape && root.activeFocus)
            event.accepted = true;
    }
    Keys.onEscapePressed: event => {
        root.dismiss();
        event.accepted = true;
    }

    HoverHandler {
        id: overlayHover
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
        onHoveredChanged: if (!hovered) root._ignoreHover = false
    }

    // The first tap on a touch screen reveals the actions. Invisible controls
    // must never consume that tap, especially the destructive clear action.
    TapHandler {
        enabled: root.actionsEnabled && !root.revealed
        gesturePolicy: TapHandler.DragThreshold
        onTapped: root.forceActiveFocus(Qt.MouseFocusReason)
    }

    Rectangle {
        readonly property bool animate: M3Motion.detailActiveFor(root)
        property real fade: root.revealed ? 1 : 0

        anchors.fill: parent
        topLeftRadius: root.topRadius
        topRightRadius: root.topRadius
        bottomLeftRadius: root.bottomRadius
        bottomRightRadius: root.bottomRadius
        color: Qt.alpha(M3Tokens.color.m3scrim, 0.42)
        opacity: animate ? fade : root.revealed ? 1 : 0
        enabled: root.revealed

        Behavior on fade {
            enabled: M3Motion.detailActiveFor(root)
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }

        M3.Surface {
            anchors.centerIn: parent
            width: controls.width + 2 * root.inset
            height: controls.height + 2 * root.inset
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.extraLarge, width, height)
            tonalElevation: 4
            border.width: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
            border.color: M3Tokens.surfaceBorder("transparent")

            Row {
                id: controls
                anchors.centerIn: parent

                ActionSlot {
                    icon: "folder_open"
                    description: root.fileTooltip
                    initial: true
                    onTriggered: root.chooseFile()
                }
                ActionSlot {
                    icon: "palette"
                    description: root.paletteEnabled ? I18n.tr("Choose color", "WallpaperPage")
                        : I18n.tr("Color and gradient wallpapers require the Quickshell backend", "WallpaperPage")
                    available: root.paletteEnabled
                    onTriggered: root.chooseColor()
                }
                ActionSlot {
                    icon: "clear"
                    description: root.clearTooltip
                    onTriggered: root.clearWallpaper()
                }
            }
        }
    }

    component ActionSlot: Item {
        id: slot

        required property string icon
        required property string description
        property bool available: true
        property bool initial: false
        signal triggered

        width: root.slotWidth
        height: Math.min(M3Tokens.size.touchTarget, Math.max(0, root.height - 4 * root.inset))
        clip: width < M3Tokens.size.touchTarget || height < M3Tokens.size.touchTarget

        MouseArea {
            anchors.fill: parent
            enabled: !slot.available
            hoverEnabled: true
            cursorShape: Qt.ForbiddenCursor
        }

        M3.IconButton {
            anchors.centerIn: parent
            focus: slot.initial
            activeFocusOnTab: true
            icon: slot.icon
            size: Math.min(slot.width, slot.height) < M3Tokens.dp(40) ? "xs" : "s"
            accessibleName: slot.description
            enabled: slot.available
            onClicked: slot.triggered()
        }

        HoverHandler {
            id: slotHover
        }
        PopupToolTip {
            extraVisibleCondition: slotHover.hovered
            text: slot.description
            textFormat: Text.PlainText
        }
    }
}
