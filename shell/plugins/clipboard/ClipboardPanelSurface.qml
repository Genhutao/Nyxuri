pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.services
import qs.ui

// A single stationary hit area for all clipboard layouts. The separate
// compositor blur anchor in the window never follows this decoration.
Rectangle {
    id: panel
    required property Item reveal
    required property bool concealed
    required property string layoutMode
    required property string category

    radius: M3Tokens.shape.extraLarge
    antialiasing: true
    color: Appearance.applyAlpha(M3Tokens.color.m3surfaceContainerLow, PersonalizationConfig.spotlightOpacity >= 0 ? PersonalizationConfig.spotlightOpacity : PersonalizationConfig.shellBackgroundOpacity)
    border.width: M3Tokens.size.divider
    border.color: M3Tokens.surfaceBorder(M3Tokens.color.m3outlineVariant)
    clip: true

    function cue(edge) {
        if (!panel.concealed && panel.reveal?.settled) {
            light.originEdge = edge;
            light.arrive();
        }
    }
    onLayoutModeChanged: cue("right")
    onCategoryChanged: cue("top")

    PointerRelief {
        id: light
        anchors.fill: parent
        anchors.margins: M3Tokens.dp(3)
        visible: !panel.concealed
        z: 1
        radius: Math.max(0, panel.radius - anchors.margins)
        reveal: panel.reveal
    }
}
