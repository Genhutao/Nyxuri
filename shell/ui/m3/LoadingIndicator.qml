import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical LoadingIndicator (7-shape morph loop + dual
// rotation, 48dp container / 38dp active indicator, contained or uncontained).
// Reuses shell/ui/MaterialShapeCanvas.qml (AndroidX rounded-polygon JS port).
Item {
    id: root

    property bool running: true
    property bool contained: false
    property real size: M3Tokens.dp(48)
    property color containerColor: M3Tokens.color.m3primaryContainer
    property color indicatorColor: root.contained ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3primary
    property string accessibleName: "Loading"
    property int shapeIndex: 0

    readonly property real clampedSize: Math.max(M3Tokens.dp(16), Math.min(M3Tokens.dp(240), root.size))
    readonly property real activeSize: Math.round(root.clampedSize * (38 / 48))
    readonly property bool activeMotion: root.running && M3Motion.detailActiveFor(root)

    // Official 7-shape M3 Expressive loading morph sequence.
    readonly property var shapes: [
        MaterialShapeCanvas.Shape.SoftBurst,
        MaterialShapeCanvas.Shape.Cookie9Sided,
        MaterialShapeCanvas.Shape.Pentagon,
        MaterialShapeCanvas.Shape.Pill,
        MaterialShapeCanvas.Shape.Sunny,
        MaterialShapeCanvas.Shape.Cookie4Sided,
        MaterialShapeCanvas.Shape.Oval
    ]

    property real _stepRotation: 0
    property real _continuousRotation: 0
    property real _spinOrigin: 0
    property bool _ready: false

    implicitWidth: root.clampedSize
    implicitHeight: root.clampedSize

    Accessible.role: Accessible.ProgressBar
    Accessible.name: root.accessibleName

    function _enableAnimations() {
        root._ready = true;
    }
    Component.onCompleted: Qt.callLater(root._enableAnimations)

    Surface {
        anchors.fill: parent
        visible: root.contained
        radius: height / 2
        animateRadius: false
        surfaceColor: root.containerColor
    }

    // Keep the current angle across minimization or a motion-policy change.
    // A standalone animation can be stopped in flight without a trailing turn.
    onActiveMotionChanged: {
        if (!root.activeMotion && root._ready) {
            turn.stop();
            root._spinOrigin = root._continuousRotation % 360;
        }
    }

    SpatialAnim {
        id: turn
        target: root
        property: "_stepRotation"
        speed: M3Motion.slow
    }

    Item {
        id: shapeHost

        anchors.centerIn: parent
        width: root.activeSize
        height: root.activeSize
        rotation: root._continuousRotation + root._stepRotation

        MaterialShapeCanvas {
            id: shapeCanvas

            anchors.fill: parent
            implicitSize: root.activeSize
            shape: root.shapes[root.shapeIndex % root.shapes.length]
            animateMorph: root.activeMotion
            color: root.indicatorColor
            animation: SpatialAnim {
                speed: M3Motion.slow
            }
        }
    }

    Timer {
        id: morphTimer

        interval: Math.max(120, M3Motion.scaledDuration(M3Motion.loadingMorphInterval))
        repeat: true
        running: root._ready && root.activeMotion
        onTriggered: {
            root.shapeIndex = (root.shapeIndex + 1) % root.shapes.length;
            turn.stop();
            turn.from = root._stepRotation % 360;
            turn.to = turn.from + 60;
            turn.start();
        }
    }

    RotationAnimation on _continuousRotation {
        id: spinAnim

        running: root._ready && root.activeMotion
        from: root._spinOrigin
        to: root._spinOrigin + 360
        easing.type: Easing.Linear
        loops: Animation.Infinite
        duration: Math.max(400, M3Motion.scaledDuration(M3Motion.loadingRotationDuration))
    }
}
