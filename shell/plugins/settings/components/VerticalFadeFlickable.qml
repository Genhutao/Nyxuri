pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Vertical flickable whose content fades out at the top and bottom edges
// (Caelestia VerticalFadeFlickable). Two narrow bands matching the navigation
// surface keep the rows visible even on Qt's software renderer, without
// rendering the entire viewport and a mask into offscreen textures.
StyledListView {
    id: root

    readonly property real fadeHeight: Math.min(root.height * 0.2, M3Tokens.padding.large)
    property color edgeColor: M3Tokens.color.m3surfaceContainerLow

    property real topFadeOpacity: fadeShouldBeActive(true) ? 0 : 1
    property real bottomFadeOpacity: fadeShouldBeActive(false) ? 0 : 1

    function fadeShouldBeActive(isStart: bool): bool {
        // When content is smaller than flickable size, hide fade when rebound starts
        if (contentHeight + topMargin + bottomMargin < height && rebound && rebound.running && ((isStart ? verticalOvershoot > 0 : verticalOvershoot < 0)))
            return false;

        if (isStart)
            return visibleArea.yPosition > 0;
        return visibleArea.yPosition + visibleArea.heightRatio < 1;
    }

    flickableDirection: Flickable.VerticalFlick
    showVerticalScrollBar: false

    Rectangle {
        parent: root
        anchors.top: parent.top
        width: root.width
        height: root.fadeHeight
        z: 1
        opacity: 1 - root.topFadeOpacity
        visible: opacity > 0
        gradient: Gradient {
            GradientStop { position: 0; color: root.edgeColor }
            GradientStop { position: 1; color: Qt.alpha(root.edgeColor, 0) }
        }
    }

    Rectangle {
        parent: root
        anchors.bottom: parent.bottom
        width: root.width
        height: root.fadeHeight
        z: 1
        opacity: 1 - root.bottomFadeOpacity
        visible: opacity > 0
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(root.edgeColor, 0) }
            GradientStop { position: 1; color: root.edgeColor }
        }
    }

    Behavior on topFadeOpacity {
        M3.EffectsAnim {
            speed: M3Motion.slow
        }
    }

    Behavior on bottomFadeOpacity {
        M3.EffectsAnim {
            speed: M3Motion.slow
        }
    }
}
