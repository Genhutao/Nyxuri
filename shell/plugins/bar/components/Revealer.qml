// Fork & Trim: end4-pC modules/common/widgets/Revealer.qml (GPL-3, see
// shell/LICENSE appendix end-4-dots-hyprland-GPL-3.0.txt). Recreation of the
// GTK revealer; takes exactly one child. The reveal axis and opacity share
// one reversible M3 spatial curve.
import QtQuick
import qs.commons
import qs.services
import qs.ui.m3 as M3

Item {
    id: root
    property bool reveal
    property bool vertical: false
    property bool motionAllowed: true
    // The revealer itself is still invisible when its first frame is
    // requested. Gate on its visible lane, including the inactive rail twin.
    readonly property bool animate: root.motionAllowed && !GlobalStates.screenLocked
        && M3Motion.travelEnabled && M3Motion.activeFor(root.parent)
    clip: true

    readonly property Item child: children.length > 0 ? children[0] : null
    readonly property real childWidth: child ? child.implicitWidth : 0
    readonly property real childHeight: child ? child.implicitHeight : 0

    // One clamped progress value for both layout and opacity. A spring
    // overshoot must never give the parent a negative track length.
    property real _progress: 0
    property bool _mounted: false
    readonly property real extent: Math.max(0, Math.min(1, _progress))
    implicitWidth: childWidth * (vertical ? 1 : extent)
    implicitHeight: childHeight * (vertical ? extent : 1)
    visible: reveal || extent > 0
    enabled: reveal
    opacity: extent

    function settle(): void {
        slide.stop();
        root._progress = root.reveal ? 1 : 0;
    }

    Component.onCompleted: {
        root._mounted = true;
        settle();
    }
    onAnimateChanged: if (root._mounted && !root.animate) settle()
    onVerticalChanged: if (root._mounted) settle()
    onRevealChanged: {
        if (!root._mounted)
            return;
        if (!root.animate) {
            settle();
            return;
        }
        slide.stop();
        slide.exiting = !root.reveal;
        slide.to = root.reveal ? 1 : 0;
        slide.start();
    }
    M3.SpatialAnim {
        id: slide
        target: root
        property: "_progress"
        speed: M3Motion.fast
        schemeOverride: "standard"
    }
}
