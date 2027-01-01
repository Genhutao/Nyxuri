import QtQuick
import qs.commons
import qs.services
import qs.ui

// Shared independent floating surface card used by detached multi-card sidebars.
// Visual language is the pre-shade-refresh detached card look: colLayer0Base fill,
// colLayer0Border hairline, extraLarge radius and a short vertical rise on reveal.
Item {
    id: root

    property bool active: true
    property bool onLeft: true
    property bool slideFromBelow: false
    property real revealProgress: 1
    property real spatialProgress: root.revealProgress
    property real effectsProgress: root.revealProgress
    property int staggerIndex: 0
    property real pull: 0
    property bool defocusEnabled: false
    property real uiScale: 1
    property real cardRadius: M3Tokens.shape.extraLarge
    property real borderWidth: 1
    property bool blurEnabled: true
    property color surfaceColor: Appearance.applyAlpha(Appearance.colors.colLayer0Base, PersonalizationConfig.sidebarOpacity >= 0 ? PersonalizationConfig.sidebarOpacity : PersonalizationConfig.shellBackgroundOpacity)

    default property alias content: contentSlot.data
    readonly property alias surfaceItem: surface
    readonly property alias blurItem: blurGeometryAnchor

    // Delay neighbors on the same clock. All of them still reach their final
    // values in the parent's last frame, including a reversal during exit.
    readonly property real lag: Math.min(0.27, Math.max(0, root.staggerIndex) * 0.09 * M3Motion.staggerScale)
    readonly property real animOpacity: Math.max(0, Math.min(1, (root.effectsProgress - root.lag) / (1 - root.lag)))
    readonly property real remaining: M3Motion.travelEnabled ? (1 - root.spatialProgress) / (1 - root.lag) : 0
    readonly property real animScale: 1 - 0.025 * root.remaining
    readonly property real animTranslateY: root.remaining * M3Tokens.dp(12) * (root.slideFromBelow ? 1 : -1)

    function containsPoint(hostItem, hostX, hostY) {
        if (!surface.visible || surface.width <= 0 || surface.height <= 0)
            return false;
        const pt = surface.mapFromItem(hostItem, hostX, hostY);
        return pt.x >= 0 && pt.x < surface.width && pt.y >= 0 && pt.y < surface.height;
    }

    visible: root.active && root.height > 0

    Item {
        id: blurGeometryAnchor

        readonly property real radius: root.cardRadius

        anchors.fill: parent
        opacity: root.blurEnabled && root.active && !relief.lifted && root.animOpacity >= 0.98
            && Math.abs(root.remaining) < 0.03 ? 1 : 0
    }

    DepthTransition {
        id: relief
        anchors.fill: parent
        open: false
        driven: M3Motion.revealDepth(root.animOpacity, root.pull)
        edge: root.onLeft ? "left" : "right"
        intensity: 0.96
        radius: root.cardRadius
        opacity: root.animOpacity
        scale: root.animScale
        transformOrigin: root.onLeft ? Item.TopLeft : Item.TopRight
        transform: Translate { y: root.animTranslateY }

        StyledRectangularShadow {
            target: surface
            opacity: surface.opacity
        }

        Rectangle {
            id: surface

            anchors.fill: parent
            radius: root.cardRadius
            antialiasing: true
            color: root.surfaceColor
            border.width: root.borderWidth
            border.color: M3Tokens.surfaceBorder(Appearance.colors.colLayer0Border)
            clip: true
            layer.enabled: root.defocusEnabled && root.active && root.visible
                && root.animOpacity > 0.01 && root.animOpacity < 0.98
                && M3Motion.defocusScale > 0 && GraphicsInfo.api !== GraphicsInfo.Software
            layer.effect: TransitionBlur { progress: root.animOpacity }

            Item {
                id: contentSlot

                width: root.uiScale > 0 ? parent.width / root.uiScale : parent.width
                height: root.uiScale > 0 ? parent.height / root.uiScale : parent.height
                scale: root.uiScale
                transformOrigin: Item.TopLeft
            }

            PointerRelief {
                anchors.fill: parent
                anchors.margins: M3Tokens.dp(3)
                radius: Math.max(0, surface.radius - anchors.margins)
                originEdge: relief.edge
                transition: relief.progress
                transfer: root.animOpacity
                tracking: root.active && !root.pull && root.animOpacity >= 0.98
            }
        }
    }
}
