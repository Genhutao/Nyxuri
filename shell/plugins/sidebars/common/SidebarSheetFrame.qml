import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3

// Unified toggleable outer card frame (M3 Side Sheet) shared by Control Center
// and Dashboard sidebars.
//   - framed == true  : single 32dp rounded side sheet with 16dp padding
//                       (optical concentric inner radius = 16dp) and a single
//                       compositor blur anchor. Dark mode uses
//                       m3surfaceContainerLowest so bright pills pop cleanly.
//   - framed == false : transparent borderless shell so child blocks float
//                       independently over the wallpaper with their own blur.
Item {
    id: root

    property bool active: true
    property bool presentDepth: false
    property real pull: 0
    readonly property bool lifted: relief.lifted
    property bool framed: PersonalizationConfig.sidebarFramed
    property string originEdge: "right" // "left" | "right" | "top" | "bottom"
    property real revealProgress: 1
    property real spatialProgress: root.revealProgress
    property real effectsProgress: root.revealProgress
    property real uiScale: 1
    property bool blurEnabled: true
    property bool shadowEnabled: true
    property int elevationLevel: 1
    property real sheetRadius: M3Tokens.shape.extraLargeIncreased
    property real contentPadding: root.framed ? M3Tokens.padding.large : 0
    property bool clipContent: root.framed

    default property alias content: contentSlot.data
    readonly property alias surfaceItem: sheetSurface
    readonly property alias blurItem: blurGeometryAnchor

    readonly property real resolvedOpacity: {
        const cfg = PersonalizationConfig.sidebarOpacity >= 0
            ? PersonalizationConfig.sidebarOpacity
            : PersonalizationConfig.shellBackgroundOpacity;
        return Math.max(0, Math.min(1, cfg));
    }

    readonly property real localEffects: Math.max(0, Math.min(1, root.effectsProgress))
    readonly property real localSpatial: M3Motion.travelEnabled ? root.spatialProgress : 1
    readonly property real animScale: 0.96 + 0.04 * root.localSpatial
    readonly property real animTranslateX: {
        if (!M3Motion.travelEnabled)
            return 0;
        const dist = M3Tokens.dp(8);
        if (root.originEdge === "right")
            return (1 - root.localSpatial) * dist;
        if (root.originEdge === "left")
            return -(1 - root.localSpatial) * dist;
        return 0;
    }
    readonly property real animTranslateY: {
        if (!M3Motion.travelEnabled)
            return 0;
        const dist = M3Tokens.dp(8);
        if (root.originEdge === "bottom")
            return (1 - root.localSpatial) * dist;
        if (root.originEdge === "top")
            return -(1 - root.localSpatial) * dist;
        return 0;
    }

    function containsPoint(hostItem, hostX, hostY) {
        if (!root.visible || width <= 0 || height <= 0)
            return false;
        const pt = sheetSurface.mapFromItem(hostItem, hostX, hostY);
        return pt.x >= 0 && pt.x < width && pt.y >= 0 && pt.y < height;
    }

    visible: root.active && root.height > 0

    Item {
        id: blurGeometryAnchor

        readonly property real radius: root.sheetRadius

        anchors.fill: parent
        opacity: root.framed && root.blurEnabled && root.active && !relief.lifted && root.width > 0 && root.height > 0
            && root.localEffects >= 0.98 && Math.abs(1 - root.localSpatial) < 0.03 ? 1 : 0
    }

    DepthTransition {
        id: relief

        anchors.fill: parent
        // The panel owns the clock, including reversals during dismissal.
        // Switching the target must never restart a separate entrance.
        open: false
        driven: M3Motion.revealDepth(root.localEffects, root.pull)
        fullPage: true
        edge: root.originEdge
        radius: root.framed ? root.sheetRadius : M3Tokens.shape.extraLarge
        intensity: 0.86
        opacity: root.localEffects
        scale: root.animScale
        readonly property real settle: {
            if (!root.presentDepth || root.localEffects <= 0.5 || root.pull || !M3Motion.shakeScale || progress <= 0 || progress >= 0.32)
                return 0;
            const u = progress / 0.32;
            return Math.sin(3 * Math.PI * u) * Math.sin(Math.PI * u) * M3Tokens.dp(1.5)
                * M3Motion.shakeScale * Math.min(1, M3Motion.spatialAmount);
        }
        transformOrigin: root.originEdge === "left" ? Item.TopLeft : (root.originEdge === "right" ? Item.TopRight : Item.Top)
        transform: Translate {
            x: root.animTranslateX + (root.originEdge === "top" ? relief.settle : 0)
            y: root.animTranslateY + (root.originEdge === "top" ? 0 : relief.settle)
        }

        M3.Elevation {
            anchors.fill: sheetSurface
            visible: root.framed && root.shadowEnabled
            level: (root.framed && root.shadowEnabled) ? root.elevationLevel : 0
            radius: sheetSurface.radius
            opacity: sheetSurface.opacity
        }

        M3.Surface {
            id: sheetSurface

            anchors.fill: parent
            radius: root.framed ? root.sheetRadius : 0
            antialiasing: true
            tonalElevation: root.framed ? 1 : 0
            surfaceColor: root.framed ? Qt.alpha(Appearance.m3colors.darkmode ? M3Tokens.color.m3surfaceContainerLowest : M3Tokens.color.m3surfaceContainerLow, root.resolvedOpacity) : "transparent"
            animateRadius: false
            animateColor: M3Motion.activeFor(root)
            colorAnimSpeed: M3Motion.fast
            border.width: root.framed ? 1 : 0
            border.color: root.framed ? M3Tokens.surfaceBorder(Qt.alpha(M3Tokens.color.m3outlineVariant, 0.25)) : "transparent"
            clip: root.clipContent

            Item {
                id: contentSlot

                readonly property real pad: root.contentPadding
                x: pad
                y: pad
                width: Math.max(0, (parent.width - pad * 2) / (root.uiScale > 0 ? root.uiScale : 1))
                height: Math.max(0, (parent.height - pad * 2) / (root.uiScale > 0 ? root.uiScale : 1))
                scale: root.uiScale
                transformOrigin: Item.TopLeft
            }

            PointerRelief {
                anchors.fill: parent
                anchors.margins: M3Tokens.dp(3)
                visible: root.framed
                radius: Math.max(0, sheetSurface.radius - anchors.margins)
                originEdge: relief.edge
                transition: relief.progress
                transfer: root.localEffects
                tracking: root.active && !root.pull && root.localEffects >= 0.98
            }
        }
    }
}
