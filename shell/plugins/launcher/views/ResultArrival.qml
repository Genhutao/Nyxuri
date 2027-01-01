pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui.m3 as M3

// One four-band entrance per route. A late result, a scroll or a new query
// never animates a recycled delegate. The hit grid itself stays fixed.
Item {
    id: root

    required property string route
    required property bool hasResults
    required property string query
    property bool fromBottom: false
    readonly property bool permitted: M3Motion.detailEnabled && M3Motion.travelScale > 0 && M3Motion.activeFor(root)
    readonly property bool running: entrance.running
    readonly property real depth: root.running && !root.query && (root.route === "apps" || root.route === "app-grid")
        ? Math.min(1, M3Motion.spatialAmount) : 0

    property bool _complete: false
    property bool _armed: true
    property real _distance: 0
    property real _first: 0
    property real _second: 0
    property real _third: 0
    property real _last: 0

    function progress(row) {
        if (!root.running)
            return 0;
        if (row <= 0)
            return root._first;
        if (row === 1)
            return root._second;
        return row === 2 ? root._third : root._last;
    }

    function offset(row) {
        return root.progress(row) * root._distance * (row <= 0 ? 0.5 : row === 1 ? 0.75 : 1);
    }

    // Use the four existing tracks for both layouts. Hold the pitched face
    // through the panel's first translucent frames, then land tangent to the
    // flat plane. A change of projection crossfades the two paths in place.
    function fold(row) {
        if (!root.depth || row < 0 || row > 3)
            return 0;
        const phase = Math.min(1, Math.max(0, root.progress(row) * 2.3));
        return phase * phase * (3 - 2 * phase) * root.depth;
    }

    function slide(row) {
        return !root.running || root.depth >= 0.5 ? 0 : root.offset(row) * (1 - 2 * root.depth);
    }

    function settle() {
        entrance.stop();
        root._first = root._second = root._third = root._last = 0;
    }

    function present() {
        if (!root._complete || !root._armed || !root.route || !root.visible || !root.hasResults)
            return;
        root._armed = false;
        if (!root.permitted)
            return;
        root._distance = (root.fromBottom ? 1 : -1) * M3Motion.travelScale * M3Tokens.spacing.small;
        root._first = root._second = root._third = root._last = 1;
        entrance.start();
    }

    Component.onCompleted: {
        root._complete = true;
        root.present();
    }
    onRouteChanged: {
        root.settle();
        root._armed = true;
        root.present();
    }
    onVisibleChanged: visible ? root.present() : root.settle()
    onHasResultsChanged: hasResults ? root.present() : root.settle()
    onQueryChanged: if (root.running) root.settle()
    onPermittedChanged: if (!permitted) root.settle()

    component Band: SequentialAnimation {
        id: band
        required property int order
        required property string channel

        PauseAnimation {
            duration: M3Motion.staggerDelay(band.order)
        }
        M3.SpatialAnim {
            target: root
            property: band.channel
            speed: M3Motion.fast
            schemeOverride: "standard"
            to: 0
        }
    }

    ParallelAnimation {
        id: entrance
        Band { order: 0; channel: "_first" }
        Band { order: 1; channel: "_second" }
        Band { order: 2; channel: "_third" }
        Band { order: 3; channel: "_last" }
    }
}
