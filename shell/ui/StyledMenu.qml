import QtQuick
import QtQuick.Controls
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Menu {
    id: root

    popupType: Popup.Item
    readonly property real preferredWidth: Math.max(M3Tokens.dp(240), M3Tokens.scaledSize(216))
    readonly property real collapsedScale: 1 - 0.06 * M3Motion.travelScale
    width: parent && parent.Window.window
        ? Math.min(preferredWidth, Math.max(0, parent.Window.window.width - 2 * margins)) : preferredWidth
    padding: M3Tokens.padding.small
    margins: M3Tokens.spacing.small
    overlap: 0
    modal: false
    dim: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    background: Rectangle {
        radius: M3Tokens.shape.medium
        color: M3Tokens.color.m3surfaceContainerHigh
        border.width: M3Tokens.size.divider
        border.color: M3Tokens.surfaceBorder(M3Tokens.color.m3outlineVariant)
    }

    enter: Transition {
        ParallelAnimation {
            M3.EffectsAnim {
                property: "opacity"
                from: 0
                to: 1
                speed: M3Motion.fast
            }
            M3.SpatialAnim {
                property: "scale"
                from: root.collapsedScale
                to: 1
                speed: M3Motion.fast
            }
        }
    }
    exit: Transition {
        ParallelAnimation {
            M3.EffectsAnim {
                property: "opacity"
                from: 1
                to: 0
                speed: M3Motion.fast
            }
            M3.SpatialAnim {
                property: "scale"
                from: 1
                to: root.collapsedScale
                speed: M3Motion.fast
                exiting: true
            }
        }
    }
}
