import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import M3Shapes
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    required property string iconName
    required property string valueText
    required property string supportingText
    required property real level
    property bool valueAvailable: true
    property string accessibilityName: ""
    property int shapeId: MaterialShape.Cookie4Sided
    property color shapeColor: Appearance.colors.colPrimaryContainer
    property color liquidColor: Appearance.applyAlpha(Appearance.colors.colPrimary, 0.62)
    property color contentColor: Appearance.colors.colOnPrimaryContainer
    readonly property real targetLevel: root.valueAvailable ? Math.max(0, Math.min(1, root.level)) : 0
    property real animatedLevel: targetLevel
    readonly property bool useEffects: GraphicsInfo.api !== GraphicsInfo.Software
    readonly property bool animateFill: valueAvailable && M3Motion.detailActiveFor(root)
    readonly property real displayLevel: animateFill ? Math.max(0, Math.min(1, animatedLevel)) : targetLevel
    // Check both sides of the waterline once per palette, not on every frame.
    readonly property color mixedLiquid: Qt.alpha(Appearance.mix(liquidColor, shapeColor, liquidColor.a), 1)
    readonly property color ink: ColorUtils.meetsWcagAA(contentColor, mixedLiquid)
        ? ColorUtils.ensureReadable(contentColor, shapeColor)
        : ColorUtils.ensureReadable(contentColor, shapeColor, 7)
    readonly property color visibleLiquid: ColorUtils.readableAccentInk(mixedLiquid, ink, 4.5, shapeColor)
    readonly property string metricFontFamily: Fonts.expressive
    readonly property var metricFontAxes: Fonts.bundledFamilyAvailable && Fonts.expressive === Fonts.bundledFamilyName ? ({
            "ROND": 25,
            "wdth": 62
        }) : ({})

    Accessible.name: root.accessibilityName

    Behavior on animatedLevel {
        enabled: root.animateFill
        M3.SpatialAnim {
            speed: M3Motion.slow
            schemeOverride: "standard"
        }
    }

    Item {
        id: shapeFrame

        anchors.centerIn: parent
        width: Math.max(72, Math.min(parent.width, parent.height) - Appearance.spacing.small)
        height: width

        MaterialShape {
            anchors.fill: parent
            shape: root.shapeId
            color: root.shapeColor
        }

        MaterialShape {
            id: vesselMask

            anchors.fill: parent
            shape: root.shapeId
            color: "white"
            visible: false
            layer.enabled: root.useEffects
        }

        // The software scene graph cannot apply shader masks. Reveal the
        // same silhouette from below, keeping the value readable at rest.
        Item {
            visible: !root.useEffects && root.displayLevel > 0
            anchors.bottom: parent.bottom
            width: parent.width
            height: parent.height * root.displayLevel
            clip: true

            MaterialShape {
                anchors.bottom: parent.bottom
                width: shapeFrame.width
                height: shapeFrame.height
                shape: root.shapeId
                color: root.visibleLiquid
            }
        }

        Item {
            anchors.fill: parent
            visible: root.useEffects
            layer.enabled: root.useEffects
            layer.effect: OpacityMask {
                maskSource: vesselMask
            }

            Shape {
                id: liquidFill

                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: Math.min(parent.height + 8, parent.height * root.displayLevel + 8)
                visible: root.displayLevel > 0
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    id: liquidPath

                    strokeWidth: 0
                    fillColor: root.visibleLiquid
                    startX: 0
                    startY: 4

                    PathSvg {
                        path: {
                            const width = shapeFrame.width;
                            const height = Math.max(8, liquidFill.height);
                            const amplitude = Math.min(3.5, shapeFrame.height * 0.035);
                            const waveLength = width / 4;
                            const half = waveLength / 2;
                            let result = "M 0," + amplitude + " ";
                            for (let index = 0; index < 4; index += 1) {
                                const x = index * waveLength;
                                result += "Q " + (x + half / 2) + ",0 " + (x + half) + "," + amplitude + " ";
                                result += "Q " + (x + half + half / 2) + "," + (amplitude * 2) + " " + (x + waveLength) + "," + amplitude + " ";
                            }
                            return result + "L " + width + "," + height + " L 0," + height + " Z";
                        }
                    }
                }
            }
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: Math.min(M3Tokens.spacing.small, shapeFrame.width * 0.07)
            }
            spacing: 0

            Item {
                Layout.fillHeight: true
            }

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: renderedIconSize
                Layout.preferredHeight: renderedIconSize
                text: root.iconName
                color: root.ink
                iconSize: Math.min(M3Tokens.dp(28), shapeFrame.width * 0.2)
                fill: 1
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: Math.min(shapeFrame.height * 0.33, M3Tokens.scaledSize(38))
                fontSizeMode: Text.Fit
                minimumPixelSize: 10
                verticalAlignment: Text.AlignVCenter
                text: root.valueText
                color: root.ink
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                font {
                    family: root.metricFontFamily
                    pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.headlineMedium.size)
                    weight: Font.DemiBold
                    variableAxes: root.metricFontAxes
                }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: Math.min(shapeFrame.height * 0.18, M3Tokens.scaledSize(17))
                fontSizeMode: Text.Fit
                minimumPixelSize: 10
                verticalAlignment: Text.AlignVCenter
                text: root.supportingText
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                color: root.ink
                font.family: Fonts.expressive
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
            }

            Item {
                Layout.fillHeight: true
            }
        }
    }
}
