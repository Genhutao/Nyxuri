pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Directional feedback for a refused action, not a loop. A long wheel burst
// cannot restart an unfinished response. The owner controls the visual target.
Translate {
    id: root

    required property Item owner
    property bool active: true
    readonly property bool available: root.active && M3Motion.shakeScale > 0
        && M3Motion.detailActiveFor(root.owner)
    readonly property real amplitude: M3Tokens.dp(4) * M3Motion.shakeScale
    readonly property bool running: pulse.running

    function play() {
        if (root.available && !pulse.running)
            pulse.start();
    }

    onAvailableChanged: {
        if (!root.available && root.pulse) {
            pulse.stop();
            root.x = 0;
        }
    }

    component Step: M3.SpatialAnim {
        target: root
        property: "x"
        speed: M3Motion.fast
        schemeOverride: "standard"
        duration: M3Motion.scaledDuration(M3Motion.shakeStepDuration)
    }

    property SequentialAnimation pulse: SequentialAnimation {
        Step { to: root.amplitude }
        Step { to: -root.amplitude * 0.72 }
        Step { to: root.amplitude * 0.36 }
        Step { to: 0 }
    }
}
