pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

// A miniature type specimen and control pair. The swatches use the existing
// scheme previews, generated once per wallpaper, with live semantic colors as
// a fallback. No thumbnail files, extra matugen jobs or wallpaper decodes.
M3.Surface {
    id: root

    required property var preset
    required property bool selected
    required property string title
    required property var preview
    readonly property var effects: root.preset.effects
    readonly property string description: I18n.tr("Density %1% · Text %2% · Corners %3%")
        .arg(Math.round(effects.shellDensityScale * 100))
        .arg(Math.round(effects.shellFontScale * 100))
        .arg(Math.round(effects.shellCornerRadiusScale * 100))
    readonly property bool mono: root.preset.id === "ink"
    readonly property bool soft: root.preset.id === "mist" || root.preset.id === "paper"
    readonly property color accent: root.tone("primary", root.mono ? M3Tokens.color.m3onSurface
        : root.preset.id === "bloom" ? M3Tokens.color.m3tertiary
        : root.soft ? M3Tokens.color.m3secondary : M3Tokens.color.m3primary)
    readonly property color ink: root.tone("on_primary", root.mono ? M3Tokens.color.m3surface
        : root.preset.id === "bloom" ? M3Tokens.color.m3onTertiary
        : root.soft ? M3Tokens.color.m3onSecondary : M3Tokens.color.m3onPrimary)
    readonly property color paper: root.tone("surface_container_low", M3Tokens.color.m3surfaceContainerLow)
    readonly property color background: root.tone("surface_container_high", M3Tokens.color.m3surfaceContainerHigh)
    readonly property color outline: root.tone("outline", M3Tokens.color.m3outline)
    readonly property real inset: M3Tokens.padding.small
    readonly property real captionHeight: Math.max(M3Tokens.dp(38), caption.implicitHeight + M3Tokens.padding.small)
    property bool pointerFocused: false
    readonly property bool keyboardFocus: activeFocus && !pointerFocused
    onActiveFocusChanged: if (!activeFocus) pointerFocused = false

    signal chosen
    signal navigate(int dx, int dy)

    function tone(role, fallback) {
        const value = root.preview?.[role];
        return typeof value === "string" && /^#[a-f0-9]{6}$/i.test(value) ? value : fallback;
    }

    function choose() {
        if (root.enabled && !root.selected)
            root.chosen();
    }

    implicitHeight: M3Tokens.dp(82) + root.captionHeight + root.inset
    radius: M3Tokens.resolvedRadius(M3Tokens.shape.largeIncreased, width, height)
    surfaceColor: root.selected ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainer
    border.width: root.selected ? M3Tokens.dp(2) : (M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0)
    border.color: root.selected ? M3Tokens.color.m3primary : M3Tokens.surfaceBorder("transparent")
    activeFocusOnTab: enabled
    Accessible.role: Accessible.RadioButton
    Accessible.name: root.title
    Accessible.description: root.description
    Accessible.checkable: true
    Accessible.checked: root.selected
    Accessible.focusable: root.enabled
    Accessible.onPressAction: root.choose()
    Keys.onPressed: event => {
        root.pointerFocused = false;
        if (event.modifiers !== Qt.NoModifier)
            return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (!event.isAutoRepeat)
                root.choose();
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            root.navigate(event.key === Qt.Key_Left ? -1 : 1, 0);
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            root.navigate(0, event.key === Qt.Key_Up ? -1 : 1);
        } else {
            return;
        }
        event.accepted = true;
    }

    Rectangle {
        id: plate

        // The swatch is a specimen. The caption, active ring, state layer
        // and the MouseArea stay on the original grid.
        transform: swatch.transforms
        anchors.fill: parent
        anchors.margins: root.inset
        anchors.bottomMargin: root.captionHeight
        color: root.background
        radius: M3Tokens.innerRadius(root.radius, root.inset)
        antialiasing: true
        Accessible.ignored: true

        M3.ArtworkPlane {
            id: swatch
            anchors.fill: parent
            radius: plate.radius
            maximum: 6
            z: 1
            permitted: root.enabled
            engaged: tileMouse.containsMouse
            contact: active ? Qt.point((tileMouse.mouseX - plate.x) / Math.max(1, width),
                (tileMouse.mouseY - plate.y) / Math.max(1, height)) : Qt.point(0.5, 0.5)
        }

        MaterialShapeCanvas {
            id: emblem

            anchors.verticalCenter: parent.verticalCenter
            x: Math.round((parent.width * 0.46 - width) / 2)
            implicitSize: Math.floor(Math.min(parent.width * 0.39, parent.height * 0.82))
            color: root.accent
            shape: {
                switch (root.preset.id) {
                case "bloom": return MaterialShapeCanvas.Shape.Flower;
                case "mist": return MaterialShapeCanvas.Shape.Puffy;
                case "grid": return MaterialShapeCanvas.Shape.PixelCircle;
                case "paper": return MaterialShapeCanvas.Shape.Arch;
                case "ink": return MaterialShapeCanvas.Shape.Diamond;
                default: return MaterialShapeCanvas.Shape.Cookie6Sided;
                }
            }
        }

        M3.Label {
            anchors.centerIn: emblem
            text: "Aa"
            role: "titleLarge"
            font.pixelSize: Math.round(emblem.width * 0.34 * root.effects.shellFontScale)
            font.weight: root.effects.shellStrongText ? Font.Bold : Font.Medium
            color: root.ink
            Accessible.ignored: true
        }

        Rectangle {
            id: controls

            readonly property real unit: Math.min(width / 88, plate.height / 82)
            readonly property real gap: Math.max(1, Math.round(unit * 5 * root.effects.shellDensityScale))
            readonly property real inset: Math.round(unit * 9 * root.effects.shellDensityScale)
            readonly property real barHeight: Math.round(unit * 12 * root.effects.shellDensityScale)

            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(parent.width * 0.46)
            width: Math.round(parent.width * 0.46)
            height: 2 * inset + barHeight * 2 + gap
            radius: Math.min(height / 2, Math.round(unit * 14 * root.effects.shellCornerRadiusScale))
            color: Qt.alpha(root.paper, root.effects.shellBackgroundOpacity)
            border.width: root.effects.shellGlobalBorderEnabled ? M3Tokens.size.divider : 0
            border.color: Qt.alpha(root.outline, root.effects.shellGlobalBorderOpacity)
            antialiasing: true

            Rectangle {
                x: controls.inset
                y: controls.inset
                width: Math.floor((controls.width - controls.inset * 2) * 0.42)
                height: controls.barHeight
                color: root.accent
                radius: Math.min(height / 2, controls.radius)
                antialiasing: true

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.rightMargin: Math.round(parent.height * 0.18)
                    width: Math.round(parent.height * 0.62)
                    height: width
                    radius: M3Tokens.shape.full
                    color: root.ink
                    antialiasing: true
                }
            }

            Rectangle {
                x: controls.inset
                y: controls.inset + controls.barHeight + controls.gap
                width: controls.width - controls.inset * 2
                height: controls.barHeight
                color: Qt.alpha(root.accent, 0.22)
                radius: Math.min(height / 2, controls.radius)
                antialiasing: true

                Rectangle {
                    width: Math.round(parent.width * 0.65)
                    height: parent.height
                    radius: parent.radius
                    color: root.accent
                    antialiasing: true
                }
            }
        }
    }

    RowLayout {
        id: caption

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: M3Tokens.padding.large
        anchors.rightMargin: M3Tokens.padding.large
        y: root.height - (root.captionHeight + height) / 2
        spacing: M3Tokens.spacing.small

        M3.Label {
            Layout.fillWidth: true
            text: root.title
            textFormat: Text.PlainText
            role: "labelLarge"
            emphasized: root.selected
            elide: Text.ElideRight
            color: root.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurface
            Accessible.ignored: true
        }

        MaterialSymbol {
            visible: root.selected
            text: "check_circle"
            iconSize: M3Tokens.size.iconS
            fill: 1
            color: M3Tokens.color.m3onPrimaryContainer
            Accessible.ignored: true
        }
    }

    M3.StateLayer {
        id: stateLayer
        anchors.fill: parent
        hovered: tileMouse.containsMouse
        pressed: tileMouse.pressed
        focused: root.keyboardFocus
        focusInset: true
        color: root.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurface
    }

    MouseArea {
        id: tileMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => {
            root.pointerFocused = true;
            root.forceActiveFocus(Qt.MouseFocusReason);
            stateLayer.startRipple(mouse.x, mouse.y);
        }
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: root.choose()
    }

    PopupToolTip {
        text: root.description
        extraVisibleCondition: tileMouse.containsMouse && !tileMouse.pressed
    }
}
