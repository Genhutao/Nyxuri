pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import qs.commons
import "../commons/SpatialScene.js" as Scene

// Pure drawing surface. Hosts own motion and input. Idle scenes have no ticker,
// and the mesh belongs to the active consumer, never the shared module.
Item {
    id: root

    readonly property alias available: front.available
    // Submit both sheets in the same frame as the mesh, including the
    // last vector paint after the transient depth layer has been removed.
    property int renderStrategy: Canvas.Immediate

    property bool active: true
    property bool transparent: false
    property bool interactive: root.exposed && M3Motion.projecting
    property int kind: 0
    property real yaw: 26
    property real pitch: 23
    property real spin: 0
    property real zoom: 1
    property real perspective: root.exposed ? M3Motion.projection : M3Motion.perspective ? 1 : 0
    property real depth: Appearance.spatialDepth
    property real objectFocus: 0
    property real controlsFocus: 0
    property real dockFocus: 0
    property bool wifi: true
    property bool bluetooth: false
    property real brightness: 0.76
    property real volume: 0.47
    property int app: 2
    property real lift: 1

    readonly property bool exposed: root.active && root.visible && root.available
        && width > 0 && height > 0 && (!root.Window.window
            || (root.Window.window.visible && root.Window.window.visibility !== Window.Minimized))
    readonly property var pigments: ({
        primary: String(M3Tokens.color.m3primary),
        secondary: String(M3Tokens.color.m3secondary),
        tertiary: String(M3Tokens.color.m3tertiary),
        on_primary: String(M3Tokens.color.m3onPrimary),
        surface_container: String(M3Tokens.color.m3surfaceContainer),
        on_surface: String(M3Tokens.color.m3onSurface)
    })
    readonly property var pose: ({
        colors: root.pigments, transparent: root.transparent, kind: root.kind, interactive: root.interactive,
        yaw: root.yaw, pitch: root.pitch, spin: root.spin, zoom: root.zoom,
        perspective: root.perspective, depth: root.depth,
        objectFocus: root.objectFocus, controlsFocus: root.controlsFocus, dockFocus: root.dockFocus,
        wifi: root.wifi, bluetooth: root.bluetooth, brightness: root.brightness, volume: root.volume,
        app: root.app, lift: root.lift, corner: M3Tokens.cornerScale, border: M3Tokens.surfaceBorders
    })

    property var _scene: null
    property bool _shaderError: false
    readonly property var _frame: root.exposed && root._scene ? root._scene.prepare(width, height, root.pose) : null
    readonly property bool _accelerated: meshLayer.item !== null && !root._shaderError
    readonly property bool _rasterNeeded: !root._accelerated || !root.transparent || root.objectFocus !== 1
        || (root._frame?.mark?.coverage ?? 0) < 1

    function pick(x, y) {
        return root._scene ? root._scene.hitTest(x, y) : 0;
    }

    function levelAt(id, x, y) {
        return root._scene ? root._scene.levelAt(id, x, y) : -1;
    }

    function draw(sheet, pass) {
        if (!root._frame || !root._scene)
            return;
        const ctx = sheet.getContext("2d");
        ctx.clearRect(0, 0, sheet.width, sheet.height);
        root._scene.paintFrame(ctx, root._frame, pass);
    }

    function invalidate() {
        if (!root.exposed || !root._frame)
            return;
        if (root._rasterNeeded)
            front.requestPaint();
        if (back.item?.available)
            back.item.requestPaint();
    }

    onExposedChanged: {
        if (root.exposed)
            front.requestPaint();
        else
            root._scene = null;
    }
    on_FrameChanged: root.invalidate()
    on_AcceleratedChanged: root.invalidate()
    on_RasterNeededChanged: root.invalidate()

    // Use a second sheet only for the composite desktop. On a software
    // backend the first Canvas paints everything in a single pass.
    Loader {
        id: back

        anchors.fill: parent
        active: root._accelerated && !root.transparent
        sourceComponent: Canvas {
            id: ground

            renderStrategy: root.renderStrategy
            onAvailableChanged: if (available) requestPaint()
            onPaint: root.draw(ground, "back")
        }
    }

    // No timer. A transient mark sheds its mesh, depth attachment and
    // multisample layer when it becomes the single flat vector path.
    Loader {
        id: meshLayer

        anchors.fill: parent
        active: root.exposed && !root._shaderError && (root._frame?.mark?.coverage ?? 0) > 0.0001
            && GraphicsInfo.api !== GraphicsInfo.Unknown && GraphicsInfo.api !== GraphicsInfo.Null
            && GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.OpenVG
        opacity: root._frame?.mark ? root._frame.opacity * root._frame.mark.coverage : 0

        sourceComponent: ShaderEffect {
            id: material

            readonly property var scene: root._frame
            readonly property var curve: scene?.mark
            readonly property real shape: root.kind
            readonly property vector4d camera: scene ? Qt.vector4d(scene.camera.cx, scene.camera.cy,
                scene.camera.scale, scene.camera.lens) : Qt.vector4d(0, 0, 1, 0)
            readonly property vector4d anchor: curve ? Qt.vector4d(curve.center[0], curve.center[1],
                curve.center[2], curve.size) : Qt.vector4d(0, 0, 0, 0)
            readonly property vector4d angles: curve ? Qt.vector4d(curve.yaw, curve.pitch, curve.roll,
                scene.camera.projection) : Qt.vector4d(0, 0, 0, 0)
            readonly property color primary: M3Tokens.color.m3primary
            readonly property color cool: pigment(scene?.colors.cool)
            readonly property color warm: pigment(scene?.colors.warm)
            readonly property color deep: pigment(scene?.colors.deep)
            readonly property real pixelRatio: Math.min(Screen.devicePixelRatio || 1,
                Math.sqrt(1440000 / Math.max(1, width * height)))

            function pigment(rgb) {
                return rgb ? Qt.rgba(rgb[0] / 255, rgb[1] / 255, rgb[2] / 255, 1) : material.primary;
            }

            mesh: GridMesh {
                resolution: Math.min(material.width, material.height) < 96 ? Qt.size(64, 16) : Qt.size(144, 32)
            }
            vertexShader: Qt.resolvedUrl("shaders/qsb/spatial_sweep.vert.qsb")
            fragmentShader: Qt.resolvedUrl("shaders/qsb/spatial_sweep.frag.qsb")
            // Keep depth writes local to the opaque grid. Opacity and
            // transforms are applied to the resolved layer, never its faces.
            blending: false
            layer.enabled: true
            layer.samples: 4
            layer.smooth: true
            layer.textureSize: Qt.size(Math.max(1, Math.round(width * pixelRatio)),
                Math.max(1, Math.round(height * pixelRatio)))
            onStatusChanged: if (status === ShaderEffect.Error) root._shaderError = true
        }
    }

    Canvas {
        id: front

        anchors.fill: parent
        opacity: root._rasterNeeded ? 1 : 0
        renderStrategy: root.renderStrategy
        onPaint: {
            if (!root.exposed)
                return;
            if (!root._scene)
                root._scene = Scene.createSpatialScene();
            if (root._rasterNeeded)
                root.draw(front, root._accelerated ? "front" : "");
        }
    }
}
