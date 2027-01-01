pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    required property SpatialBackend backend
    readonly property bool expanded: largeView.visible
    readonly property bool compact: frame.width < Math.max(M3Tokens.dp(665), M3Tokens.scaledSize(735))
    readonly property bool tiny: frame.width < Math.max(M3Tokens.dp(328), M3Tokens.scaledSize(300))
    readonly property real canvasHeight: Math.max(M3Tokens.dp(205), Math.min(M3Tokens.dp(360), width * 0.49))
    readonly property var layers: [
        {label: I18n.tr("Overview"), icon: "desktop_windows"},
        {label: I18n.tr("Sculpture"), icon: "deployed_code"},
        {label: I18n.tr("Quick settings"), icon: "tune"},
        {label: I18n.tr("Dock"), icon: "dock_to_bottom"},
        {label: I18n.tr("Motion preview"), icon: "touch_app"}
    ]

    implicitHeight: root.canvasHeight + bar.implicitHeight + layerBar.implicitHeight
        + M3Tokens.padding.small * 2 + M3Tokens.spacing.extraSmall * 2

    function closeChildWindows() {
        stage.finish();
        largeView.close();
    }

    function toggleSize() {
        if (largeView.visible)
            largeView.close();
        else
            largeView.open();
    }

    component Action: M3.IconButton {
        id: action
        size: root.tiny ? "xs" : "s"
        widthVariant: root.tiny ? "narrow" : "default"
        PopupToolTip {
            text: action.accessibleName
            extraVisibleCondition: action.hovered
        }
    }

    // One scene, one mesh cache. Moving the item into the overlay preserves
    // camera and in-scene samples without leaving a second canvas underneath.
    Popup {
        id: largeView

        parent: Overlay.overlay
        x: 0
        y: 0
        width: parent ? parent.width : 0
        height: parent ? parent.height : 0
        padding: 0
        modal: true
        dim: false
        focus: true
        closePolicy: Popup.CloseOnEscape
        background: null
        onOpened: stage.forceActiveFocus(Qt.TabFocusReason)
        onClosed: {
            if (root.visible)
                sizeButton.forceActiveFocus(Qt.TabFocusReason);
        }
    }

    M3.Surface {
        id: frame

        parent: root.expanded ? largeView.contentItem : root
        anchors.fill: parent
        radius: root.expanded ? 0 : M3Tokens.shape.extraLarge
        tonalElevation: 1
        animateRadius: false
        border.color: M3Tokens.surfaceBorder(Qt.alpha(M3Tokens.color.m3outlineVariant, 0.48))
        border.width: root.expanded ? 0 : M3Tokens.size.divider
        Keys.onPressed: event => stage.handleShortcut(event)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.small
            spacing: M3Tokens.spacing.extraSmall

            RowLayout {
                id: bar

                Layout.fillWidth: true
                spacing: root.tiny ? 0 : M3Tokens.spacing.extraSmall

                M3.ButtonGroup {
                    id: mode

                    variant: "connected"
                    size: "xs"
                    selectionRequired: true
                    enabled: root.backend.editable
                    model: [
                        {label: "2D", icon: root.compact ? "" : "crop_square"},
                        {label: "3D", icon: root.compact ? "" : "view_in_ar"}
                    ]
                    onItemClicked: i => {
                        stage.finish();
                        root.backend.change("shellSpatialView", i === 0 ? "flat" : "perspective");
                    }
                    Binding {
                        target: mode
                        property: "selectedIndex"
                        value: stage.perspective ? 1 : 0
                    }
                }

                Item { Layout.fillWidth: true }

                M3.Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    horizontalAlignment: Text.AlignHCenter
                    visible: !root.compact
                    elide: Text.ElideRight
                    role: "labelLarge"
                    text: stage.hint
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                Item { Layout.fillWidth: true }

                Action {
                    visible: stage.canAnimate
                    icon: stage.running ? "stop" : "play_arrow"
                    accessibleName: stage.running ? I18n.tr("Stop preview") : I18n.tr("Replay motion")
                    onClicked: stage.running ? stage.finish() : stage.play()
                }
                Action {
                    visible: !stage.sampling
                    icon: "center_focus_strong"
                    accessibleName: I18n.tr("Reset camera")
                    onClicked: stage.resetView()
                }
                Action {
                    id: sizeButton
                    variant: "tonal"
                    icon: root.expanded ? "fullscreen_exit" : "fullscreen"
                    accessibleName: root.expanded ? I18n.tr("Exit enlarged view") : I18n.tr("Enlarge preview")
                    onClicked: root.toggleSize()
                }
            }

            SpatialStage {
                id: stage

                // A single shaded well, below the live scene and its focus ring.
                Rectangle {
                    anchors.fill: parent
                    z: -1
                    radius: M3Tokens.innerRadius(frame.radius, M3Tokens.padding.small)
                    antialiasing: true
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.alpha(M3Tokens.color.m3primary, 0.075) }
                        GradientStop { position: 0.58; color: Qt.alpha(M3Tokens.color.m3surface, 0.32) }
                        GradientStop { position: 1; color: Qt.alpha(M3Tokens.color.m3tertiary, 0.055) }
                    }
                    border.width: M3Tokens.size.divider
                    border.color: M3Tokens.surfaceBorder(Qt.alpha(M3Tokens.color.m3outlineVariant, 0.32))
                }

                adjustingDepth: root.backend.previewKey === "shellSpatialDepth"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
                onExpandRequested: root.toggleSize()
            }

            RowLayout {
                id: layerBar

                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                Item { Layout.fillWidth: true }

                M3.ButtonGroup {
                    id: selector

                    variant: "connected"
                    size: root.tiny ? "xs" : "s"
                    selectionRequired: true
                    model: root.layers.map(row => ({
                        label: root.compact ? "" : row.label,
                        accessibleName: row.label, icon: row.icon
                    }))
                    onItemClicked: i => stage.select(i)
                    Binding {
                        target: selector
                        property: "selectedIndex"
                        value: stage.layerIndex
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }
    }
}
