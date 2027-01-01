pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Floating translucent frosted-glass shelf background.
Rectangle {
    id: root

    property real dockHeight: 68
    property string edge: "bottom"
    readonly property bool vertical: root.edge === "left" || root.edge === "right"
    property bool nativeBlurActive: false
    property real contact: 0
    property real engagement: 0
    readonly property real reflection: root.visible && root.engagement > 0 && M3Motion.detailActiveFor(root)
        ? Math.min(1, root.engagement * M3Motion.spatialAmount) : 0

    radius: M3Tokens.resolvedRadius(M3Tokens.corner(Math.min(Math.round(dockHeight * 0.36), 24)), width, height)
    color: Qt.alpha(M3Tokens.color.m3surfaceContainerLow, nativeBlurActive ? 0.64 : 0.9)
    border.width: M3Tokens.size.divider
    border.color: M3Tokens.surfaceBorder(Qt.alpha(M3Tokens.color.m3onSurface, 0.14))

    Behavior on radius {
        enabled: M3Motion.detailActiveFor(root)
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }
    Behavior on color {
        enabled: M3Motion.activeFor(root)
        M3.ColorAnim {
            speed: M3Motion.fast
        }
    }
    Behavior on border.color {
        enabled: M3Motion.activeFor(root)
        M3.ColorAnim {
            speed: M3Motion.fast
        }
    }

    StyledRectangularShadow {
        target: root
        visible: root.visible
    }

    // Crisp specular top/inner rim for floating glass shelf depth
    Rectangle {
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 1
            leftMargin: root.radius * 0.55
            rightMargin: root.radius * 0.55
        }
        height: 1
        color: Qt.alpha(M3Tokens.color.m3onSurface, 0.14)
    }

    // Reuse the lens sample and its envelope. Only a live reflection needs
    // a gradient. Keep the bright line inside the straight inner rim.
    Loader {
        anchors.fill: parent
        active: root.reflection > 0
        opacity: root.reflection
        sourceComponent: Item {
            id: light
            readonly property real extent: root.vertical ? root.height : root.width
            readonly property real span: Math.min(root.dockHeight * 1.6, extent)
            readonly property real start: Math.max(0, Math.min(extent - span, root.contact - span / 2))

            Rectangle {
                x: root.vertical ? 0 : light.start
                y: root.vertical ? light.start : 0
                width: root.vertical ? root.width : light.span
                height: root.vertical ? light.span : root.height
                radius: root.radius
                gradient: Gradient {
                    orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(M3Tokens.color.m3primary, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(M3Tokens.color.m3primary, 0.16) }
                    GradientStop { position: 1; color: Qt.alpha(M3Tokens.color.m3primary, 0) }
                }
            }
            Rectangle {
                readonly property real length: Math.min(root.dockHeight, Math.max(0, light.extent - 2 * root.radius))
                readonly property real along: Math.max(root.radius, Math.min(light.extent - root.radius - length,
                    root.contact - length / 2))
                width: root.vertical ? M3Tokens.size.divider : length
                height: root.vertical ? length : M3Tokens.size.divider
                x: !root.vertical ? along : root.edge === "left" ? root.width - width : 0
                y: root.vertical ? along : root.edge === "top" ? root.height - height : 0
                gradient: Gradient {
                    orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(M3Tokens.color.m3primary, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(M3Tokens.color.m3primary, 0.9) }
                    GradientStop { position: 1; color: Qt.alpha(M3Tokens.color.m3primary, 0) }
                }
            }
        }
    }
}
