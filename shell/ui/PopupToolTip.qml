pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    property string text: ""
    property int textFormat: Text.AutoText
    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false
    property real horizontalPadding: M3Tokens.dp(10)
    property real verticalPadding: M3Tokens.dp(5)
    property real horizontalMargin: horizontalPadding
    property real verticalMargin: verticalPadding
    readonly property string contextualEdge: findContextEdge(root.parent)
    property var anchorEdges: edgeToAnchor(contextualEdge)
    property var anchorGravity: anchorEdges
    property font font

    font {
        family: Fonts.ui
        pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
        hintingPreference: Fonts.hintingPreference
        weight: Math.max(Fonts.uiWeight, M3Tokens.type.baseline.labelMedium.weight)
        kerning: true
    }

    function findContextEdge(item) {
        let current = item;
        while (current !== null && current !== undefined) {
            if (current.popupEdge !== undefined)
                return current.popupEdge;
            current = current.parent;
        }
        return "top";
    }

    function edgeToAnchor(edge) {
        switch (edge) {
        case "bottom":
            return Edges.Top;
        case "left":
            return Edges.Right;
        case "right":
            return Edges.Left;
        default:
            return Edges.Bottom;
        }
    }

    readonly property var anchorWindow: root.QsWindow.window
    readonly property bool anchorWindowReady: root.anchorWindow !== null && root.anchorWindow !== undefined && root.anchorWindow.backingWindowVisible
    readonly property bool usingFallback: fallbackLoader.item ? fallbackLoader.item.visible : false
    // Visibility is intentionally based on the direct anchor only. Walking
    // the QML parent hierarchy from a binding makes the tooltip's Loader and
    // its Controls/layout ancestors depend on one another.
    readonly property bool eligible: root.visible && root.text.length > 0 && !!root.parent
    readonly property bool internalVisibleCondition: root.eligible && ((extraVisibleCondition && (root.parent.hovered === undefined || root.parent.hovered)) || alternativeVisibleCondition)
    readonly property var popupWindow: tooltipLoader.item

    function updateAnchor() {
        if (tooltipLoader.item)
            tooltipLoader.item.anchor.updateAnchor();
    }

    // Loader.active cannot read its own item or a change of reveal phase
    // during destruction will feed back into the binding. Keep the lease in
    // the loader and let the closing visual release it after signal delivery.
    component HoverLoader: Loader {
        id: host

        required property bool attached
        property bool retained: false
        active: attached && root.eligible && (root.internalVisibleCondition
            || (M3Motion.detailEnabled && retained))
        onLoaded: retained = true
        onActiveChanged: {
            if (!active)
                retained = false;
        }
        function release() {
            if (!root.internalVisibleCondition)
                host.retained = false;
        }
    }

    HoverLoader {
        id: tooltipLoader

        anchors.fill: parent
        // Keep exactly the currently visible instance for an interruptible
        // hover-out. A lost window, hidden anchor or empty text drops it now.
        attached: root.anchorWindowReady

        sourceComponent: PopupWindow {
            id: tooltipWindow

            readonly property alias tooltipContentItem: tooltipContent

            visible: true
            color: "transparent"
            implicitWidth: tooltipContent.implicitWidth + root.horizontalMargin * 2
            implicitHeight: tooltipContent.implicitHeight + root.verticalMargin * 2

            anchor {
                window: root.anchorWindow
                item: root.parent
                edges: root.anchorEdges
                gravity: root.anchorGravity
            }

            mask: Region {
                item: null
            }

            TooltipContent {
                id: tooltipContent
                nativeGlass: Appearance.compositorBlurEnabled && Appearance.backgroundOpacity < 1

                x: root.horizontalMargin
                y: root.verticalMargin
                text: root.text
                textFormat: root.textFormat
                open: root.internalVisibleCondition
                originEdge: root.contextualEdge
                onClosed: Qt.callLater(tooltipLoader.release)
                horizontalPadding: root.horizontalPadding
                verticalPadding: root.verticalPadding
                font: root.font
            }

            CompositorBlurRegion {
                targetWindow: tooltipWindow
                backgroundItem: tooltipContent.blurBackgroundItem
                blurEnabled: tooltipContent.settled && tooltipContent.nativeGlass
            }
        }
    }

    HoverLoader {
        id: fallbackLoader

        attached: !root.anchorWindow && !!root.Window.window && root.Window.window.visible
        sourceComponent: Component {
            ToolTip {
                id: fallbackTooltip

                visible: true
                delay: 0
                padding: 0
                background: null
                enter: null
                exit: null

                contentItem: TooltipContent {
                    text: root.text
                    textFormat: root.textFormat
                    open: root.internalVisibleCondition
                    originEdge: "bottom"
                    onClosed: Qt.callLater(fallbackLoader.release)
                    horizontalPadding: root.horizontalPadding
                    verticalPadding: root.verticalPadding
                    font: root.font
                }
            }
        }
    }

    component TooltipContent: M3.RevealContainer {
        id: contentRoot

        property bool nativeGlass: false
        property int textFormat: Text.AutoText
        required property string text
        required property real horizontalPadding
        required property real verticalPadding
        property alias font: tooltipText.font
        readonly property alias blurBackgroundItem: backgroundRectangle
        readonly property real textLimit: Math.min(Math.max(M3Tokens.dp(340), M3Tokens.scaledSize(300)),
            Math.max(1, (Screen.width > 0 ? Screen.width : M3Tokens.dp(420)) - 4 * horizontalPadding))

        speed: M3Motion.fast
        animateOnMount: M3Motion.detailEnabled
        slideDistance: M3Tokens.spacing.extraSmall
        implicitWidth: Math.ceil(Math.min(contentRoot.textLimit, tooltipText.implicitWidth)) + contentRoot.horizontalPadding * 2
        implicitHeight: tooltipText.implicitHeight + contentRoot.verticalPadding * 2
        width: implicitWidth
        height: implicitHeight

        Rectangle {
            id: backgroundRectangle

            anchors.fill: parent
            // Keep an inverse surface legible even over a bright wallpaper.
            color: Appearance.applyAlpha(Appearance.colors.colTooltip,
                contentRoot.nativeGlass ? Math.max(0.88, Appearance.backgroundOpacity) : 1)
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.medium, width, height)
            antialiasing: true
            border.width: M3Tokens.size.divider
            border.color: M3Tokens.surfaceBorder(Qt.alpha(Appearance.colors.colOnTooltip,
                contentRoot.nativeGlass ? 0.19 : 0.08))

            Text {
                id: tooltipText

                anchors.centerIn: parent
                width: Math.max(1, contentRoot.width - contentRoot.horizontalPadding * 2)
                text: contentRoot.text
                textFormat: contentRoot.textFormat
                renderType: Fonts.renderType !== undefined ? Fonts.renderType : Text.NativeRendering
                color: Appearance.colors.colOnTooltip
                wrapMode: Text.Wrap
                maximumLineCount: 6
                elide: Text.ElideRight
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                font.hintingPreference: Fonts.hintingPreference
            }
        }
    }
}
