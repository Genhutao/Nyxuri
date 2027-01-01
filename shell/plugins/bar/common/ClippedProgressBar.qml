// Fork & Trim: end4-pC modules/common/widgets/ClippedProgressBar.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import qs.commons
import qs.ui
import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects

/**
 * A progress bar with both ends rounded and text acts as clipping like OneUI 7's battery indicator.
 */
ProgressBar {
    id: root
    property bool vertical: false
    property real valueBarWidth: 30
    property real valueBarHeight: 18
    property color highlightColor: Appearance?.colors.colOnSecondaryContainer ?? "#685496"
    property color trackColor: ColorUtils.transparentize(highlightColor, 0.5) ?? "#F1D3F9"
    property alias radius: contentItem.radius
    property string text
    property bool showTip: true
    property real tipWidth: 2
    property real tipHeight: 10
    // ShaderEffect masks have no output on Qt's software renderer.
    // Keep the live text and draw the fill below it on the CPU path.
    readonly property bool useMask: root.GraphicsInfo.api !== GraphicsInfo.Software

    default property Item textMask: Item {
        width: valueBarWidth
        height: valueBarHeight
        StyledText {
            anchors.centerIn: parent
            font: root.font
            text: root.text
        }
    }

    text: Math.round(value * 100)
    font {
        pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
        weight: text.length > 2 ? Font.Medium : Font.DemiBold
    }

    background: Item {
        implicitHeight: valueBarHeight
        implicitWidth: valueBarWidth + (root.showTip ? root.tipWidth + 1 : 0)
    }

    contentItem: Item {
        id: contentItem
        anchors.fill: parent
        property alias radius: mainRect.radius
        visible: !root.useMask

        Rectangle {
            id: mainRect
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
            }
            width: root.valueBarWidth
            radius: 6
            color: root.useMask ? root.trackColor : ColorUtils.transparentize(root.highlightColor, 0.87)

            Rectangle {
                id: progressFill
                anchors {
                    top: root.useMask ? parent.top : undefined
                    bottom: parent.bottom
                    left: parent.left
                    right: undefined
                }
                width: parent.width * root.visualPosition
                height: root.useMask ? parent.height : 2
                states: State {
                    name: "vertical"
                    when: root.vertical
                    AnchorChanges {
                        target: progressFill
                        anchors {
                            top: undefined
                            bottom: parent.bottom
                            left: parent.left
                            right: parent.right
                        }
                    }
                    PropertyChanges {
                        target: progressFill
                        width: parent.width
                        height: parent.height * root.visualPosition
                    }
                }
                radius: Appearance.rounding.unsharpen
                color: root.highlightColor
            }
        }

        // Tiny box
        Rectangle {
            id: batteryTip
            visible: root.showTip
            anchors {
                left: mainRect.right
                leftMargin: 1
                verticalCenter: parent.verticalCenter
            }
            width: root.tipWidth
            height: root.tipHeight
            radius: 1
            color: root.trackColor

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: root.highlightColor
                visible: root.visualPosition > 0.95
            }
        }
    }

    OpacityMask {
        id: roundingMask
        visible: false
        anchors.fill: parent
        source: root.useMask ? contentItem : null
        maskSource: Item {
            width: contentItem.width
            height: contentItem.height
            Rectangle {
                width: root.valueBarWidth
                height: root.valueBarHeight
                radius: contentItem.radius
            }
            Rectangle {
                visible: root.showTip
                anchors {
                    left: parent.left
                    leftMargin: root.valueBarWidth + 1
                    verticalCenter: parent.verticalCenter
                }
                width: root.tipWidth
                height: root.tipHeight
                radius: 1
            }
        }
    }

    OpacityMask {
        visible: root.useMask
        anchors.fill: parent
        source: root.useMask ? roundingMask : null
        invert: true
        maskSource: root.textMask
    }
}
