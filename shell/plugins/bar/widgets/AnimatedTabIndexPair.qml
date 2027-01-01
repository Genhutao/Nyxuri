// Fork & Trim: iNiR modules/common/models/AnimatedTabIndexPair.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons
import qs.ui.m3 as M3

// The head reaches its destination before the tail. Cap the stretch so
// a burst never paints a selection across several unrelated workspaces.
QtObject {
    id: root

    required property real index
    required property bool animated
    required property string page
    property real _lead: 0
    property real _tail: 0
    property bool _ready: false
    property bool _resetting: false
    property string _lastPage: ""
    readonly property real stretch: Math.min(0.65, 0.48 * M3Motion.travelScale)
    readonly property real idx1: root.animated ? root._lead : root.index
    readonly property real idx2: root.animated
        ? root._lead + Math.max(-root.stretch, Math.min(root.stretch, root._tail - root._lead)) : root.index

    function settle(): void {
        motion.stop();
        root._lead = root._tail = root.index;
        root._lastPage = root.page;
    }
    Component.onCompleted: {
        settle();
        root._ready = true;
    }
    onAnimatedChanged: if (root._ready) settle()
    function finishReset(): void {
        root._resetting = false;
    }
    onPageChanged: {
        if (root._ready) {
            root._resetting = true;
            settle();
            Qt.callLater(root.finishReset);
        }
    }
    onIndexChanged: {
        if (!root._ready)
            return;
        if (!root.animated || root._resetting || root.page !== root._lastPage || Math.abs(root.index - root._lead) > 2) {
            settle();
            return;
        }
        motion.stop();
        lead.to = root.index;
        tail.to = root.index;
        motion.start();
    }

    property ParallelAnimation motion: ParallelAnimation {
        M3.SpatialAnim {
            id: lead
            target: root
            property: "_lead"
            speed: M3Motion.fast
            schemeOverride: "standard"
            duration: M3Motion.scaledDuration(M3Motion.effectsSpec(M3Motion.fast).duration)
        }
        M3.SpatialAnim {
            id: tail
            target: root
            property: "_tail"
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }
}
