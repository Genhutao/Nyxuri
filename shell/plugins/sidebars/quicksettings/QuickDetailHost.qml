pragma ComponentBehavior: Bound

import QtQuick
import qs.ui

// The card handles opening and closing. Only navigation between two
// already visible details uses the camera, with a single shared seam.
PageDepth {
    id: root

    required property string requested
    required property var routes
    required property var components

    readonly property Item page: first.current ? first.page : second.page
    readonly property string route: root.pair.current
    readonly property bool ready: !!root.page && root.page.visible && root.page.enabled
    property var pair: ({ current: "", previous: "", leading: true })
    property bool mounted: false

    function commit() {
        if (!root.requested || root.requested === root.route)
            return;
        // Change both roles in a single assignment. Neither Loader ever
        // re-creates the outgoing page just to show its last few frames.
        root.pair = {
            current: root.requested,
            previous: root.mix < 1 ? root.route : "",
            leading: !root.pair.leading
        };
    }

    function navigate() {
        if (!root.mounted)
            return;
        if (!root.requested) {
            // Keep the final face for the shrinking card, without input.
            root.reset();
        } else if (!root.route) {
            root.commit();
        } else if (root.requested === root.route) {
            root.settle();
        } else {
            const direction = root.routes.indexOf(root.requested) - root.routes.indexOf(root.route);
            root.exchange(root.LayoutMirroring.enabled ? -direction : direction, root.commit);
        }
    }

    onRequestedChanged: root.navigate()
    onMixChanged: {
        if (root.mix === 1 && root.pair.previous)
            root.pair = { current: root.route, previous: "", leading: root.pair.leading };
    }
    Component.onCompleted: {
        root.mounted = true;
        root.navigate();
    }

    component DetailFace: PageSlice {
        id: face

        required property bool leading
        readonly property bool current: root.pair.leading === face.leading
        readonly property string name: root.pair.leading === face.leading ? root.pair.current : root.pair.previous
        readonly property Item page: loader.item

        anchors.fill: parent
        portion: face.current ? root.mix : 1 - root.mix
        fromEnd: face.current ? root.forward : !root.forward
        enabled: face.current && root.requested === face.name

        Loader {
            id: loader

            anchors.fill: parent
            sourceComponent: root.components[face.name] || null
        }
    }

    DetailFace { id: first; leading: true }
    DetailFace { id: second; leading: false }
}
