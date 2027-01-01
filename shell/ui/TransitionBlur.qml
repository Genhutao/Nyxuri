import QtQuick
import QtQuick.Effects
import qs.commons

// The layer owner gates this on render capability, preferences and the brief
// visible part of a transition. Keep blurMax constant so a gesture cannot
// trigger shader recompilation. Background blur stays with the compositor.
MultiEffect {
    id: root

    property real progress: 1
    readonly property real remaining: Math.max(0, Math.min(1, 1 - root.progress))

    blurEnabled: true
    blurMax: 8
    blur: Math.min(1, M3Motion.defocusScale * root.remaining)
}
