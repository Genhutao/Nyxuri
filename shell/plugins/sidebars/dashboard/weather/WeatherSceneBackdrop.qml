import QtQuick
import "WeatherSceneMath.js" as WeatherSceneMath

Item {
    id: root

    property var sceneColors
    property real scrollProgress: 0

    Rectangle {
        anchors.fill: parent
        opacity: Math.max(0.46, 0.96 - root.scrollProgress * 0.28)
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: root.sceneColors.top
            }
            GradientStop {
                position: 0.54
                color: root.sceneColors.mid
            }
            GradientStop {
                position: 1.0
                color: root.sceneColors.bottom
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        opacity: Math.max(0, 0.20 - root.scrollProgress * 0.08)
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: WeatherSceneMath.alphaColor(root.sceneColors.glow, 0.18)
            }
            GradientStop {
                position: 0.44
                color: WeatherSceneMath.alphaColor(root.sceneColors.glow, 0.04)
            }
            GradientStop {
                position: 1.0
                color: "transparent"
            }
        }
    }
}
