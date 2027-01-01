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

    function dropCurrent() {
        const previous = currentLayer;
        currentLayer = null;
        if (previous) {
            previous.active = false;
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
        if (root.matches(currentLayer))
            return;
        const next = pageComponent.createObject(root, {
            route: root.route,
            navigationDepth: root.navigationDepth,
            header: root.headerComponent,
            searchAnchorOwner: root.owner || root.contextOwner()
        });
        if (!next)
            return;
        pendingLayer = next;
        next.load(source);
    }

    function flushPending() {
        if (!holdPresentation && pendingLayer && pendingLayer.loadedReady)
            present(pendingLayer);
    }

    onHoldPresentationChanged: flushPending()

    function present(nextLayer) {
        if (pendingLayer !== nextLayer || !root.matches(nextLayer))
            return;
        if (root.holdPresentation)
            return;
        const previous = currentLayer;
        // Peers fade in place; deeper routes and back navigation share an axis.
        // With animationsEnabled false the host swaps instantly — an owning
        // window can drive its own container-level transition instead.
        const direction = previous ? Math.sign(nextLayer.navigationDepth - previous.navigationDepth) : 0;
        const readingDirection = root.LayoutMirroring.enabled ? -1 : 1;
        nextLayer.enterOffset = direction * readingDirection * M3Tokens.dp(30);
        nextLayer.animate = previous !== null && root.animationsEnabled;
        currentLayer = nextLayer;
        pendingLayer = null;
        loaded();
        nextLayer.active = true;
        if (nextLayer.animate)
            nextLayer.arrive((direction || 1) * readingDirection);
        if (previous) {
            previous.exitOffset = -direction * readingDirection * M3Tokens.dp(30);
            previous.animate = root.animationsEnabled;
            if (previous.animate)
                previous.depart((direction || 1) * readingDirection);
            previous.retired = true;
            previous.active = false;
            if (!previous.visible)
                previous.destroy();
        }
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

        PageDepth {
            id: pageLayer

            strength: 0.82
            motionEnabled: root.presentationActive && pageLayer.animate

            required property string route
            required property int navigationDepth
            property string searchAnchorOwner: ""
            property bool active: false
            property bool animate: false
            property real enterOffset: 0
            property real exitOffset: 0
            property Component header
            property bool retired: false
            property bool loadedReady: false
            readonly property bool failed: loader.status === Loader.Error
            readonly property var page: loader.item
            readonly property url pageSource: loader.source

            function load(url) {
                loadedReady = false;
                loader.source = url;
            }

            // Animate visual properties only; page geometry stays fixed.
            width: root.width
            height: root.height
            enabled: active
            visible: active || opacity > 0
            opacity: active ? 1 : 0
            x: active ? 0 : (retired ? exitOffset : enterOffset)
            z: active ? 1 : 0

            Behavior on opacity {
                enabled: root.presentationActive && pageLayer.animate
                M3.EffectsAnim {
                    speed: M3Motion.normal
                }
            }

            Behavior on x {
                enabled: root.presentationActive && pageLayer.animate
                M3.SpatialAnim {
                    speed: M3Motion.normal
                }
            }
            onVisibleChanged: {
                if (retired && !visible)
                    destroy();
            }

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
