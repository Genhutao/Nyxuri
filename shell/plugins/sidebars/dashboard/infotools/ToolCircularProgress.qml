import QtQuick
import QtQuick.Shapes
import qs.commons
import qs.ui.m3 as M3

Item {
    id: root

    property int implicitSize: 30
    property int lineWidth: 2
    property real value: 0
    property color primaryColor: M3Tokens.color.m3primary
    property color trackColor: M3Tokens.color.m3surfaceContainerHighest
    property real gapAngle: 6
    property bool enableAnimation: true

    property real degree: Math.max(0, Math.min(1, value)) * 360
    readonly property real trackSweep: degree <= 0 ? 360 : Math.max(0, 360 - degree - 2 * gapAngle)
    readonly property real centerX: width / 2
    readonly property real centerY: height / 2
    readonly property real arcRadius: Math.max(0, Math.min(width, height) / 2 - lineWidth)

    implicitWidth: implicitSize
    implicitHeight: implicitSize

    Behavior on degree {
        enabled: root.enableAnimation && M3Motion.activeFor(root)

        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.trackSweep > 0 ? root.trackColor : "transparent"
            strokeWidth: root.lineWidth
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"

            PathAngleArc {
                centerX: root.centerX
                centerY: root.centerY
                radiusX: root.arcRadius
                radiusY: root.arcRadius
                startAngle: -90 - root.gapAngle
                sweepAngle: -root.trackSweep
            }
        }

        ShapePath {
            strokeColor: root.degree > 0 ? root.primaryColor : "transparent"
            strokeWidth: root.lineWidth
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"

            PathAngleArc {
                centerX: root.centerX
                centerY: root.centerY
                radiusX: root.arcRadius
                radiusY: root.arcRadius
                startAngle: -90
                sweepAngle: root.degree
            }
        }
    }
}
