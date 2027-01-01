pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import "../common"

// Update the text synchronously so fast track changes cannot queue stale
// title/artist transitions. The layout and hit region never move.
StyledText {
    id: root
    property bool presented: true
    readonly property bool motionAllowed: root.presented && BarMotion.detailFor(root)
    property bool _ready: false
    property real _arrival: 1

    textFormat: Text.PlainText
    maximumLineCount: 1
    elide: Text.ElideRight
    opacity: 0.56 + 0.44 * root._arrival
    transform: Translate {
        y: (1 - root._arrival) * M3Tokens.spacing.extraSmall * M3Motion.travelScale
    }

    Component.onCompleted: root._ready = true
    onTextChanged: {
        if (root._ready && root.motionAllowed && root.text)
            enter.restart();
    }
    onMotionAllowedChanged: {
        if (root._ready && !root.motionAllowed) {
            enter.stop();
            root._arrival = 1;
        }
    }
    M3.EffectsAnim {
        id: enter
        target: root
        property: "_arrival"
        speed: M3Motion.fast
        from: 0
        to: 1
    }
}
