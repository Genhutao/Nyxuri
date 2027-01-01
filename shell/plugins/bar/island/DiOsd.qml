// Fork & Trim: end4-pC modules/ii/bar/DiOsd.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// B8.4 trim: the OSD producer now lives in DynamicIsland, which defines
// osdKind/osdValueText; this face only renders. The root is an Item so the
// click overlay is not a layout child (anchors inside RowLayout are undefined
// behavior and Qt warns at runtime).

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import "../common"
import "../components"

Item {
    id: diOsdRoot

    required property Item di
    property real turn: 0
    anchors.fill: parent

    readonly property bool volume: di.osdKind === "volume"
    readonly property bool hasLevel: volume || di.osdKind === "brightness"
    readonly property bool muted: volume && VolumeService.sinkMuted
    readonly property real level: volume ? VolumeService.sinkVolume : hasLevel ? di.osdBrightnessValue() : 0
    readonly property string valueText: di.osdValueText()
    readonly property string displayText: {
        if (!di.vertical || di.osdKind !== "keyboard")
            return valueText;
        if (KeyboardIndicators.popupKind === "layout")
            return KeyboardLayoutService.codeFor(valueText) || valueText;
        if (KeyboardIndicators.popupKind === "caps" || KeyboardIndicators.popupKind === "num")
            return KeyboardIndicators.popupActive ? I18n.tr("On") : I18n.tr("Off");
        return valueText;
    }
    readonly property bool motionAllowed: di.motionAllowed && M3Motion.detailActiveFor(diOsdRoot)
    readonly property int boundary: !hasLevel || muted ? 0 : level >= 1 ? 1 : level <= 0 ? -1 : 0
    readonly property real tilt: boundary * feedback.x

    Accessible.role: volume ? Accessible.Button : Accessible.StaticText
    Accessible.name: volume ? I18n.tr("Volume") + " " + (muted ? I18n.tr("Muted") : valueText + "%")
        : hasLevel ? I18n.tr("Brightness") + " " + valueText + "%"
        : I18n.tr("Keyboard indicators") + " " + valueText
    Accessible.checkable: volume
    Accessible.checked: muted
    Accessible.onPressAction: toggleMute()

    function toggleMute(): void {
        if (volume && enabled && !GlobalStates.screenLocked && VolumeService.sink?.audio)
            VolumeService.toggleSinkMute();
    }

    MouseArea {
        id: hit
        anchors.fill: parent
        enabled: diOsdRoot.volume && !GlobalStates.screenLocked
        cursorShape: Qt.PointingHandCursor
        onClicked: diOsdRoot.toggleMute()
    }

    // Respond once when the real level reaches an endpoint. Texture, text,
    // capsule and hit target stay put. Moving away cancels the rebound.
    Component.onCompleted: feedback.play()
    onBoundaryChanged: if (feedback && boundary !== 0 && motionAllowed) Qt.callLater(feedback.play)

    BoundaryFeedback {
        id: feedback
        owner: diOsdRoot
        active: diOsdRoot.motionAllowed && diOsdRoot.boundary !== 0
    }

    component Emblem: MaterialShapeWrappedMaterialSymbol {
        id: emblem
        Layout.alignment: Qt.AlignCenter
        wrappedShape: MaterialShapeCanvas.Shape.Cookie12Sided
        color: diOsdRoot.muted ? M3Tokens.color.m3secondaryContainer : M3Tokens.color.m3primary
        colSymbol: diOsdRoot.muted ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onPrimary
        text: di.iconForProviderId("osd")
        fill: 1
        padding: Math.min(M3Tokens.spacing.extraSmall, M3Tokens.spacingRaw.extraSmall)
        readonly property real limit: di.vertical
            ? Math.min(di.railCrossSize - M3Tokens.spacingRaw.extraSmall, M3Tokens.spacingRaw.extraLarge)
            : Math.min(di.pillHeight, M3Tokens.spacingRaw.extraLargeIncreased)
        readonly property real requested: (di.isMaterial ? M3Tokens.size.iconS : M3Tokens.spacing.large) * BarScale.iconFor(di.widgetBar, di.widgetEntry)
        iconSize: Math.max(1, Math.round(Math.min(limit - 2 * padding,
            Math.max(M3Tokens.type.baseline.labelMedium.size, requested))))
        rotation: diOsdRoot.tilt
        transform: Rotation {
            origin.x: emblem.width / 2
            origin.y: emblem.height / 2
            axis.x: di.vertical ? -1 : 0
            axis.y: di.vertical ? 0 : 1
            axis.z: 0
            angle: M3Motion.planeAngle(emblem.width, diOsdRoot.turn, 12)
        }
        scale: hit.pressed && diOsdRoot.motionAllowed ? 1 - M3Motion.pressScale * 0.08 : 1
        Behavior on scale {
            enabled: diOsdRoot.motionAllowed && M3Motion.pressScale > 0
            M3.SpatialAnim { speed: M3Motion.fast }
        }
    }

    component Readout: M3.Label {
        Layout.alignment: Qt.AlignCenter
        text: diOsdRoot.displayText
        textFormat: Text.PlainText
        role: di.isMaterial ? "bodyLarge" : "bodyMedium"
        font.family: BarScale.fontFamilyFor(di.widgetBar, di.widgetEntry)
        font.weight: BarScale.fontWeightFor(di.widgetBar, di.widgetEntry, Font.Medium)
        readonly property real limit: di.vertical ? M3Tokens.type.baseline.bodyLarge.size
            : Math.min(di.pillHeight * 0.74, M3Tokens.type.baseline.titleLarge.size)
        font.pixelSize: Math.round(Math.max(M3Tokens.type.baseline.labelSmall.size,
            Math.min(limit,
                M3Tokens.type.baseline[role].size * BarScale.fontFor(di.widgetBar, di.widgetEntry))))
        font.features: ({"tnum": 1})
        fontSizeMode: Text.Fit
        minimumPixelSize: Math.min(font.pixelSize, M3Tokens.type.baseline.labelSmall.size)
        maximumLineCount: 1
        elide: Text.ElideRight
        horizontalAlignment: di.vertical ? Text.AlignHCenter : Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        color: Appearance.colors.colOnLayer0
    }

    component Meter: OsdLevel {
        Layout.alignment: Qt.AlignCenter
        Layout.fillWidth: true
        level: diOsdRoot.level
        accent: diOsdRoot.muted ? M3Tokens.color.m3outline : M3Tokens.color.m3primary
        motionAllowed: diOsdRoot.motionAllowed
        visible: diOsdRoot.hasLevel
    }

    // Exactly one symbol canvas. A rail flip rebuilds this small face only;
    // the provider and its existing hide timer stay alive.
    Loader {
        anchors {
            fill: parent
            leftMargin: di.isMaterial ? 0 : 4
            rightMargin: 10
        }
        visible: !di.vertical
        active: !di.vertical
        sourceComponent: RowLayout {
            spacing: Math.min(M3Tokens.spacing.small, M3Tokens.spacingRaw.small)
            Emblem {}
            Meter {}
            Readout {
                Layout.fillWidth: !diOsdRoot.hasLevel
                // Keep the track steady through 9 → 10 → 100.
                Layout.preferredWidth: diOsdRoot.hasLevel ? Math.ceil(font.pixelSize * 2) : implicitWidth
                Layout.maximumWidth: diOsdRoot.hasLevel ? M3Tokens.size.controlS : Number.POSITIVE_INFINITY
            }
        }
    }

    Loader {
        anchors.centerIn: parent
        width: Math.max(0, parent.width - M3Tokens.spacingRaw.extraSmall)
        visible: di.vertical
        active: di.vertical
        sourceComponent: ColumnLayout {
            spacing: Math.min(M3Tokens.spacing.extraSmall, M3Tokens.spacingRaw.extraSmall)
            Emblem {}
            Meter {
                Layout.maximumWidth: Math.max(0, di.railCrossSize - M3Tokens.spacingRaw.small)
                Layout.maximumHeight: M3Tokens.spacingRaw.small
            }
            Readout { Layout.fillWidth: true }
        }
    }
}
