import QtQuick
import qs.commons
import qs.ui
import "shapes/Morph.js" as Morph
import qs.ui.m3 as M3

Canvas {
    id: root
    property color color: "#685496"
    property var roundedPolygon: null
    property bool polygonIsNormalized: true
    property real borderWidth: 0
    property color borderColor: color
    property bool debug: false
    property real xOffset: 0
    property real yOffset: 0

    // Internals: size
    property var bounds: roundedPolygon.calculateBounds()
    implicitWidth: bounds[2] - bounds[0]
    implicitHeight: bounds[3] - bounds[1]

    // Internals: anim
    property var prevRoundedPolygon: null
    property double progress: 1
    property var morph: null
    property bool animateMorph: true
    property Animation animation: M3.SpatialAnim {
        speed: M3Motion.normal
    }

    onAnimateMorphChanged: {
        morphBehavior.enabled = root.animateMorph;
        if (!root.animateMorph && root.morph) {
            // Disabling a Behavior alone only affects future changes.
            // Write its endpoint while disabled to stop the running morph.
            root.morph = null;
            root.progress = 1;
            root.requestPaint();
        }
    }

    onRoundedPolygonChanged: {
        // Initial and static shapes already own their cubic paths. Building
        // a morph to the very same polygon needlessly measures both paths
        // and repaints an unchanged icon for every spring frame.
        const previous = root.prevRoundedPolygon;
        root.prevRoundedPolygon = root.roundedPolygon;
        if (!root.animateMorph || !previous || !root.roundedPolygon || previous === root.roundedPolygon) {
            root.morph = null;
            root.requestPaint();
            return;
        }
        root.morph = new Morph.Morph(previous, root.roundedPolygon);
        morphBehavior.enabled = false;
        root.progress = 0;
        morphBehavior.enabled = true;
        root.progress = 1;
    }

    Behavior on progress {
        id: morphBehavior
        animation: root.animation
    }

    onProgressChanged: requestPaint()
    onColorChanged: requestPaint()
    onBorderWidthChanged: requestPaint()
    onBorderColorChanged: requestPaint()
    onDebugChanged: requestPaint()
    onXOffsetChanged: requestPaint()
    onYOffsetChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d");
        ctx.fillStyle = root.color;
        ctx.clearRect(0, 0, width, height);
        if (!root.roundedPolygon)
            return;
        const cubics = root.morph ? root.morph.asCubics(root.progress) : root.roundedPolygon.cubics;
        if (cubics.length === 0)
            return;
        const size = Math.min(root.width, root.height);

        ctx.save();
        if (root.polygonIsNormalized) {
            ctx.scale(size, size);
        }
        ctx.translate(root.xOffset, root.yOffset);

        ctx.beginPath();
        ctx.moveTo(cubics[0].anchor0X, cubics[0].anchor0Y);
        for (const cubic of cubics) {
            ctx.bezierCurveTo(cubic.control0X, cubic.control0Y, cubic.control1X, cubic.control1Y, cubic.anchor1X, cubic.anchor1Y);
        }
        ctx.closePath();
        ctx.fill();

        if (root.borderWidth > 0) {
            ctx.strokeStyle = root.borderColor;
            ctx.lineWidth = root.borderWidth;
            ctx.stroke();
        }

        if (root.debug) {
            const points = [];
            for (let i = 0; i < cubics.length; ++i) {
                const c = cubics[i];
                if (i === 0)
                    points.push({
                        x: c.anchor0X,
                        y: c.anchor0Y
                    });
                points.push({
                    x: c.anchor1X,
                    y: c.anchor1Y
                });
            }

            let radius = 2;

            ctx.fillStyle = "red";
            for (const p of points) {
                ctx.beginPath();
                ctx.arc(p.x, p.y, radius, 0, Math.PI * 2);
                ctx.fill();
            }
        }

        ctx.restore();
    }
}
