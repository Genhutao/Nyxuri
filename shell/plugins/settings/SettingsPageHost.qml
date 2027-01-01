pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    property url source
    property string route: ""
    property string owner: ""
    property int navigationDepth: 0
    property bool presentationActive: false
    property bool animationsEnabled: true
    property bool vertical: false
    property var retiringLayer: null
    readonly property real turnProgress: surface.signedProgress
    readonly property real turnMix: surface.mix
    property bool asynchronous: true
    property bool holdPresentation: false
    property Component headerComponent: null
    readonly property var item: currentLayer ? currentLayer.page : null
    readonly property bool ready: pendingLayer === null && root.matches(currentLayer)
    readonly property bool failed: root.matches(pendingLayer) && pendingLayer.failed
    property var currentLayer: null
    property var pendingLayer: null

    signal loaded

    function contextOwner() {
        for (let item = root.parent; item; item = item.parent) {
            if ("searchAnchorOwner" in item && String(item.searchAnchorOwner) !== "")
                return String(item.searchAnchorOwner);
        }
        return "";
    }

    // Schema routes share a URL. A URL alone cannot identify the owner or
    // the controls that must be constructed in this page's anchor context.
    function matches(layer) {
        return !!layer && layer.pageSource === root.source && layer.route === root.route
            && layer.searchAnchorOwner === (root.owner || root.contextOwner());
    }

    function releaseRetiring() {
        const old = root.retiringLayer;
        root.retiringLayer = null;
        if (old)
            old.destroy();
    }

    function dropCurrent() {
        surface.settle();
        root.releaseRetiring();
        const previous = currentLayer;
        currentLayer = null;
        if (previous) {
            previous.destroy();
        }
    }

    function retry() {
        if (!root.failed)
            return;
        pendingLayer.destroy();
        pendingLayer = null;
        root.loadPage();
    }

    function loadPage() {
        if (root.matches(pendingLayer))
            return;
        if (pendingLayer) {
            pendingLayer.destroy();
            pendingLayer = null;
        }
        if (!source.toString().length) {
            dropCurrent();
            return;
        }
        if (root.matches(currentLayer)) {
            surface.settle();
            return;
        }
        const next = pageComponent.createObject(stage, {
            route: root.route,
            navigationDepth: root.navigationDepth,
            header: root.headerComponent,
            searchAnchorOwner: root.owner || root.contextOwner()
        });
        if (!next)
            return;
        pendingLayer = next;
        if (root.asynchronous && currentLayer && !root.holdPresentation)
            surface.prepare(root.directionFor(next));
        next.load(source);
    }

    function flushPending() {
        if (!holdPresentation && pendingLayer && pendingLayer.loadedReady)
            present(pendingLayer);
    }

    onHoldPresentationChanged: flushPending()

    function directionFor(nextLayer) {
        const delta = nextLayer.navigationDepth - currentLayer.navigationDepth;
        const reading = !root.vertical && root.LayoutMirroring.enabled ? -1 : 1;
        return (Math.sign(delta) || 1) * reading;
    }

    function present(nextLayer) {
        if (!nextLayer || pendingLayer !== nextLayer || !root.matches(nextLayer) || root.holdPresentation)
            return;
        const previous = currentLayer;
        if (!previous || !surface.canTurn) {
            root.commitPage(nextLayer);
            return;
        }
        // Continue from the live lead-in only when the destination is ready.
        surface.exchange(root.directionFor(nextLayer), () => root.commitPage(nextLayer));
    }

    function commitPage(nextLayer) {
        // Another request may have replaced the object captured at takeoff.
        if (!nextLayer || pendingLayer !== nextLayer || !root.matches(nextLayer) || root.holdPresentation)
            return;
        root.releaseRetiring();
        const previous = currentLayer;
        if (previous && surface.mix < 1)
            root.retiringLayer = previous;
        currentLayer = nextLayer;
        pendingLayer = null;
        if (previous && !root.retiringLayer)
            previous.destroy();
        loaded();
    }

    onRouteChanged: Qt.callLater(root.loadPage)
    onOwnerChanged: Qt.callLater(root.loadPage)
    onFailedChanged: {
        if (failed)
            root.dropCurrent();
    }
    onSourceChanged: {
        if (!root.animationsEnabled || !root.source.toString().length)
            root.loadPage();
        else
            Qt.callLater(root.loadPage);
    }
    clip: true

    PageDepth {
        id: surface
        anchors.fill: parent
        vertical: root.vertical
        strength: root.vertical ? 1 : 0.82
        motionEnabled: root.presentationActive && root.animationsEnabled
        onMixChanged: if (mix === 1) root.releaseRetiring()

        Item {
            id: stage
            anchors.fill: parent
        }
    }

    Loader {
        active: root.failed
        anchors.centerIn: parent
        width: parent.width
        sourceComponent: ColumnLayout {
            spacing: M3Tokens.spacing.medium

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                iconSize: M3Tokens.size.iconL
                text: "error"
                color: M3Tokens.color.m3onSurfaceVariant
            }

            StyledText {
                Layout.fillWidth: true
                text: I18n.tr("This settings page could not be loaded")
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                color: M3Tokens.color.m3onSurface
                wrapMode: Text.Wrap
            }

            M3.Button {
                Layout.alignment: Qt.AlignHCenter
                icon: "refresh"
                text: I18n.tr("Retry")
                variant: "tonal"
                onClicked: root.retry()
            }
        }
    }

    Component {
        id: pageComponent

        PageSlice {
            id: pageLayer

            required property string route
            required property int navigationDepth
            property string searchAnchorOwner: ""
            readonly property bool active: root.currentLayer === pageLayer
            readonly property bool retired: root.retiringLayer === pageLayer
            property Component header
            property bool loadedReady: false
            readonly property bool failed: loader.status === Loader.Error
            readonly property var page: loader.item
            readonly property url pageSource: loader.source

            function load(url) {
                loadedReady = false;
                loader.source = url;
            }

            anchors.fill: parent
            enabled: active && root.ready
            visible: active || retired
            fromEnd: retired ? !surface.forward : surface.forward
            vertical: root.vertical
            portion: active ? (root.retiringLayer ? surface.mix : 1) : (retired ? 1 - surface.mix : 0)
            z: active ? 1 : 0

            Loader {
                id: headerLoader

                readonly property string route: pageLayer.route
                width: parent.width
                sourceComponent: pageLayer.header
            }

            Loader {
                id: loader

                anchors.fill: parent
                anchors.topMargin: headerLoader.height
                asynchronous: root.asynchronous
                onLoaded: {
                    // Schema pages (S0-3b) receive their route id by injection;
                    // panel pages ignore the property entirely.
                    if (item && item.settingsRoute !== undefined)
                        item.settingsRoute = pageLayer.route;
                    pageLayer.loadedReady = true;
                    root.present(pageLayer);
                }
            }
        }
    }
}
