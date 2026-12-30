import QtQuick
import qs.commons
import qs.services
import "clock"
import qs.ui.m3 as M3

Item {
    id: root

    readonly property real referenceWidth: 220
    readonly property real referenceHeight: 42
    readonly property real previewScale: Math.max(0.01, Math.min(width / referenceWidth, height / referenceHeight))
    property string edge: "top"
    readonly property int h0: clockContent.h0
    readonly property int h1: clockContent.h1
    readonly property int m0: clockContent.m0
    readonly property int m1: clockContent.m1
    readonly property string periodLead: clockContent.periodLead

    implicitHeight: 42
    implicitWidth: 220

    function digitColor(id) {
        return clockContent.horizontalDigitColor(id);
    }

    M3.Surface {
        id: surface

        anchors.fill: parent
        radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
        surfaceColor: BlurService.backgroundColor(Appearance.colors.colLayer0)
        elevation: 1

        Item {
            id: scaledClockContent

            width: root.referenceWidth
            height: root.referenceHeight
            anchors.centerIn: parent
            scale: root.previewScale

            ClockContent {
                id: clockContent

                anchors.fill: parent
                edge: root.edge
                crossSize: root.referenceHeight
                widthLimit: root.referenceWidth - M3Tokens.padding.large * 2
                surfaceColor: surface.surfaceColor
            }
        }
    }
}
