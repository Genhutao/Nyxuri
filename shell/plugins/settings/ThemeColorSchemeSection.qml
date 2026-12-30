pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Color scheme section (Noctalia ColorsSubTab density on M3Tokens):
// - Live 4-dot generated palette preview + Extract action in top card
// - One or two columns for all schemes offered by PersonalizationConfig.
ColumnLayout {
    id: root

    readonly property var schemeDescriptions: ({
            "scheme-tonal-spot": I18n.tr("Balanced default pastel palette"),
            "scheme-vibrant": I18n.tr("High-chroma vivid accents"),
            "scheme-content": I18n.tr("Faithful to source wallpaper colors"),
            "scheme-expressive": I18n.tr("Playful rotated secondary hues"),
            "scheme-fidelity": I18n.tr("Matches wallpaper saturation closely"),
            "scheme-fruit-salad": I18n.tr("Two contrasting playful hues"),
            "scheme-monochrome": I18n.tr("Calm grayscale palette"),
            "scheme-neutral": I18n.tr("Subtle low-chroma surfaces"),
            "scheme-rainbow": I18n.tr("Distinct colorful accent pairing")
        })

    readonly property var paletteDots: [
        {
            "label": "Primary",
            "color": M3Tokens.color.m3primary
        },
        {
            "label": "Secondary",
            "color": M3Tokens.color.m3secondary
        },
        {
            "label": "Tertiary",
            "color": M3Tokens.color.m3tertiary
        },
        {
            "label": "Error",
            "color": M3Tokens.color.m3error
        }
    ]

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: ColorExtractionService.generationError !== ""
        tone: "error"
        message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError
    }

    PreferenceHeader {
        text: I18n.tr("Color scheme")
        showReset: PersonalizationConfig.matugenScheme !== "scheme-content"
        resetText: I18n.tr("Reset to default")
        onResetRequested: ThemeService.setMatugenScheme("scheme-content")
    }

    PreferenceGroup {
        ConnectedRect {
            id: wallpaperExtractCard

            Layout.fillWidth: true
            implicitHeight: Math.max(M3Tokens.dp(72), extractRow.implicitHeight + M3Tokens.padding.medium * 2)

            SettingsSearchAnchor {
                target: wallpaperExtractCard
                anchorId: "theme.section.matugen-extract"
            }

            GridLayout {
                id: extractRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: anchors.leftMargin
                columns: width < Math.max(M3Tokens.dp(480), M3Tokens.scaledSize(475)) ? 1 : 2
                columnSpacing: M3Tokens.spacing.medium
                rowSpacing: M3Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: M3Tokens.spacing.medium

                    MaterialSymbol {
                        visible: extractRow.columns > 1
                        text: "palette"
                        iconSize: M3Tokens.size.iconM
                        fill: 1
                        color: M3Tokens.color.m3primary
                        Accessible.ignored: true
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: M3Tokens.dp(2)

                        M3.Label {
                            Layout.fillWidth: true
                            text: I18n.tr("Extract M3 colors from wallpaper")
                            role: "bodyMedium"
                            wrapMode: Text.Wrap
                        }

                        M3.Label {
                            Layout.fillWidth: true
                            text: I18n.tr("Re-generate dynamic Material 3 palette from the active wallpaper")
                            role: "bodySmall"
                            color: M3Tokens.color.m3onSurfaceVariant
                            wrapMode: Text.Wrap
                        }
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    spacing: M3Tokens.spacing.medium

                    Row {
                        visible: extractRow.columns > 1 ||
                            implicitWidth + extractButton.implicitWidth + M3Tokens.spacing.medium <= extractRow.width
                        spacing: M3Tokens.spacing.extraSmall

                        Repeater {
                            model: root.paletteDots

                            delegate: Rectangle {
                                required property var modelData
                                width: M3Tokens.dp(14)
                                height: M3Tokens.dp(14)
                                radius: M3Tokens.shape.full
                                color: modelData.color
                                border.width: M3Tokens.size.divider
                                border.color: Qt.alpha(M3Tokens.color.m3outlineVariant, 0.7)
                                antialiasing: true
                            }
                        }
                    }

                    M3.Button {
                        id: extractButton

                        size: "s"
                        variant: "filled"
                        icon: ColorExtractionService.generating ? "sync" : "colorize"
                        text: ColorExtractionService.generating ? I18n.tr("Extracting...") : I18n.tr("Extract now")
                        enabled: !ColorExtractionService.generating
                        onClicked: ColorExtractionService.regenerateFromCurrentWallpaper()
                    }
                }
            }
        }

        ConnectedRect {
            id: schemeCard

            Layout.fillWidth: true
            implicitHeight: schemeGrid.implicitHeight + M3Tokens.padding.medium * 2

            SettingsSearchAnchor {
                target: schemeCard
                anchorId: "theme.section.matugen-color-scheme"
            }

            // Responsive 2-column scheme picker grid (fits all schemes cleanly).
            GridLayout {
                id: schemeGrid

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                columns: width < Math.max(M3Tokens.dp(460), M3Tokens.scaledSize(420)) ? 1 : 2
                uniformCellWidths: true
                columnSpacing: M3Tokens.spacing.small
                rowSpacing: M3Tokens.spacing.small

                Repeater {
                    model: PersonalizationConfig.matugenSchemes

                    delegate: M3.Surface {
                        id: schemeTile

                        required property var modelData
                        readonly property bool active: PersonalizationConfig.matugenScheme === modelData.value
                        readonly property string desc: root.schemeDescriptions[modelData.value] || ""

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        implicitHeight: Math.max(M3Tokens.dp(56), schemeLabels.implicitHeight + M3Tokens.padding.small * 2)
                        activeFocusOnTab: enabled
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: schemeTile.modelData.label
                        Accessible.description: schemeTile.desc
                        Accessible.checkable: true
                        Accessible.checked: schemeTile.active
                        Accessible.onPressAction: schemeTile.choose()
                        Keys.onPressed: event => {
                            if (event.modifiers === Qt.NoModifier &&
                                    [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                                if (!event.isAutoRepeat)
                                    schemeTile.choose();
                                event.accepted = true;
                            }
                        }

                        function choose() {
                            if (enabled && !active)
                                ThemeService.setMatugenScheme(schemeTile.modelData.value);
                        }

                        surfaceColor: active ? M3Tokens.color.m3secondaryContainer : M3Tokens.color.m3surfaceContainerHigh
                        radius: M3Tokens.shape.large
                        border.width: active ? M3Tokens.dp(1.5) : 0
                        border.color: active ? M3Tokens.color.m3primary : "transparent"

                        M3.StateLayer {
                            id: tileState
                            anchors.fill: parent
                            color: schemeTile.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                            hovered: tileMouse.containsMouse
                            pressed: tileMouse.pressed
                            focused: schemeTile.activeFocus
                            focusInset: true
                        }

                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => tileState.startRipple(mouse.x, mouse.y)
                            onReleased: tileState.finishRipple()
                            onCanceled: tileState.clearRipple()
                            onClicked: schemeTile.choose()
                        }

                        RowLayout {
                            id: schemeLabels

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: M3Tokens.padding.large
                            anchors.rightMargin: M3Tokens.padding.medium
                            spacing: M3Tokens.spacing.small

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: schemeTile.modelData.label
                                    color: schemeTile.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                    font.weight: schemeTile.active ? M3Tokens.type.emphasized.bodyMedium.weight : M3Tokens.type.baseline.bodyMedium.weight
                                    wrapMode: Text.Wrap
                                    Accessible.ignored: true
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    visible: schemeTile.desc.length > 0
                                    text: schemeTile.desc
                                    color: schemeTile.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    opacity: schemeTile.active ? 0.85 : 1
                                    wrapMode: Text.Wrap
                                    Accessible.ignored: true
                                }
                            }

                            MaterialSymbol {
                                visible: schemeTile.active
                                text: "check_circle"
                                iconSize: M3Tokens.size.iconS
                                fill: 1
                                color: M3Tokens.color.m3primary
                            }
                        }
                    }
                }
            }
        }
    }
}
