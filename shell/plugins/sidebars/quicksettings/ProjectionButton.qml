pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3

// The header owns this action, independently of the user's editable tile list.
M3.IconButton {
    id: root

    property bool operational: true
    property real availableWidth: fullWidth
    readonly property real fullWidth: M3Tokens.dp(48) + M3Tokens.scaledSize(24)
    readonly property bool showCaption: width >= M3Tokens.dp(38) + M3Tokens.scaledSize(20)
    readonly property bool editable: root.operational && PersonalizationConfig.ready
        && !ConfigService.loading && !ConfigService.degraded && !ConfigService.promotePending
    readonly property string currentLabel: checked ? "3D" : "2D"
    readonly property string actionLabel: !editable ? I18n.tr("Currently unavailable")
        : checked ? I18n.tr("Switch to 2D view") : I18n.tr("Switch to 3D view")
    readonly property color ink: !enabled ? Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)
        : checked ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurfaceVariant

    minWidth: Math.min(fullWidth, Math.max(M3Tokens.size.controlS, availableWidth))
    variant: "filled"
    toggleable: true
    autoToggle: false
    enabled: editable
    checked: PersonalizationConfig.shellSpatialView !== "flat"
    accessibleName: I18n.tr("Projection") + " · " + currentLabel
    Accessible.description: actionLabel

    onClicked: {
        if (root.enabled)
            PersonalizationConfig.setValue("shellSpatialView", root.checked ? "flat" : "perspective", true);
    }

    Row {
        anchors.centerIn: parent
        height: root.height
        spacing: M3Tokens.spacing.extraSmall

        // Rotate a unit cube in camera space. At zero projection all crossing
        // edges coincide, so the same paths form a single flat square.
        Shape {
            id: cube

            readonly property real angle: M3Motion.projection
            readonly property real depth: M3Motion.spatialAmount
            readonly property real yaw: angle * Math.PI / 6 + depth * Math.PI / 36
            readonly property real pitch: angle * 0.4 + depth * 0.065
            readonly property real sy: Math.sin(yaw)
            readonly property real cy: Math.cos(yaw)
            readonly property real sp: Math.sin(pitch)
            readonly property real cp: Math.cos(pitch)
            readonly property real line: Math.max(1, M3Tokens.densityScale * 1.5)
            readonly property real unit: (width / 2 - line) / Math.max(cy + sy, cp + (sy + cy) * sp)
            readonly property point a: vertex(-1, -1, -1)
            readonly property point b: vertex(1, -1, -1)
            readonly property point c: vertex(1, 1, -1)
            readonly property point d: vertex(1, 1, 1)
            readonly property point e: vertex(-1, 1, 1)
            readonly property point f: vertex(-1, -1, 1)
            readonly property point g: vertex(1, -1, 1)

            function vertex(x, y, z) {
                return Qt.point(width / 2 + unit * (x * cy - z * sy),
                    height / 2 + unit * (y * cp + (x * sy + z * cy) * sp));
            }

            width: M3Tokens.dp(22)
            height: width
            anchors.verticalCenter: parent.verticalCenter
            Accessible.ignored: true

            ShapePath {
                fillColor: Qt.alpha(root.ink, root.ink.a * 0.52)
                strokeWidth: -1
                startX: cube.f.x; startY: cube.f.y
                PathLine { x: cube.a.x; y: cube.a.y }
                PathLine { x: cube.b.x; y: cube.b.y }
                PathLine { x: cube.g.x; y: cube.g.y }
            }
            ShapePath {
                fillColor: Qt.alpha(root.ink, root.ink.a * 0.24)
                strokeWidth: -1
                startX: cube.g.x; startY: cube.g.y
                PathLine { x: cube.b.x; y: cube.b.y }
                PathLine { x: cube.c.x; y: cube.c.y }
                PathLine { x: cube.d.x; y: cube.d.y }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.ink
                strokeWidth: cube.line
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: cube.f.x; startY: cube.f.y
                PathLine { x: cube.a.x; y: cube.a.y }
                PathLine { x: cube.b.x; y: cube.b.y }
                PathLine { x: cube.c.x; y: cube.c.y }
                PathLine { x: cube.d.x; y: cube.d.y }
                PathLine { x: cube.e.x; y: cube.e.y }
                PathLine { x: cube.f.x; y: cube.f.y }
                PathLine { x: cube.g.x; y: cube.g.y }
                PathLine { x: cube.b.x; y: cube.b.y }
                PathMove { x: cube.g.x; y: cube.g.y }
                PathLine { x: cube.d.x; y: cube.d.y }
            }
        }

        M3.Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showCaption
            width: M3Tokens.scaledSize(22)
            height: root.height
            text: root.currentLabel
            role: "labelLarge"
            emphasized: true
            color: root.ink
            fontSizeMode: Text.Fit
            minimumPixelSize: 10
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            Accessible.ignored: true
        }
    }

    PopupToolTip {
        text: root.actionLabel
        textFormat: Text.PlainText
        extraVisibleCondition: root.hovered
    }
}
