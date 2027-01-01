// Fork & Trim: noctalia-legacy-v4 Modules/Bar/Extras/BarPill*.qml
// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.services
import qs.ui.m3 as M3

// Pure expandable content host (icon slot + smoothly clipped text region).
// Outer capsule fill, border, 1:1 circular geometry, and StateLayer hover live
// exclusively in BarCapsule — never paint a second competing capsuleBg here.
Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property bool vertical: false
    property string icon: ""
    property real iconFill: 0
    property string text: ""
    property string suffix: ""
    property string tooltipText: ""

    property string displayMode: "onhover"
    property bool autoHide: false
    property bool oppositeDirection: false
    property string iconPosition: ""
    property bool rotateText: false
    property bool hovered: false
    property bool pressed: false

    property color iconColor: Appearance.colors.colOnLayer1
    property color textColor: Appearance.colors.colOnLayer1

    property real customRadius: -1
    property real capsuleHeight: BarScale.capsuleCross(root.widgetBar, root.widgetEntry, root.vertical)
    property real iconSize: Math.min(root.capsuleHeight, M3Tokens.dp(18) * BarScale.iconFor(root.widgetBar, root.widgetEntry))
    property real fontPixelSize: Math.min(BarScale.textLimit(root.capsuleHeight, 1), M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry))
    property string fontFamily: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
    property int fontWeight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)

    readonly property bool forceOpen: root.displayMode === "always"
    readonly property bool forceClose: root.displayMode === "alwaysHide"
    readonly property bool collapseToIcon: root.forceClose && !root.forceOpen
    readonly property bool hasIcon: root.icon !== ""
    readonly property bool hasText: root.text !== ""

    property bool showPill: false
    readonly property bool revealed: root.hasText && !root.forceClose && (root.forceOpen || root.showPill)
    readonly property bool circularWhenCompact: root.fraction === 0 && root.hasIcon

    default property alias badgeOverlay: iconOverlaySlot.data

    // One reversible reveal for either orientation. Polling a new label
    // changes the measured length without restarting a second animation.
    readonly property bool travel: BarMotion.travelFor(root)
    property bool _ready: false
    property real _progress: 0
    readonly property real fraction: Math.min(1, Math.max(0, root._progress))
    readonly property real animTextW: Math.round(Math.ceil(labelText.implicitWidth) * root.fraction)
    readonly property real animTextH: Math.round(Math.ceil(root.rotateText ? labelText.implicitWidth : labelText.implicitHeight) * root.fraction)
    readonly property real innerGap: root.hasIcon ? Math.min(4, Math.round((root.vertical ? root.animTextH : root.animTextW) * 0.5)) : 0
    function updateReveal(animate: bool): void {
        reveal.stop();
        const target = root.revealed ? 1 : 0;
        if (!animate || !root.hasText || root._progress === target) {
            root._progress = target;
            return;
        }
        reveal.to = target;
        reveal.start();
    }
    Component.onCompleted: {
        updateReveal(false);
        root._ready = true;
    }
    onRevealedChanged: if (root._ready) updateReveal(root.travel)
    onTravelChanged: if (root._ready && !root.travel) updateReveal(false)
    M3.SpatialAnim {
        id: reveal
        target: root
        property: "_progress"
        speed: M3Motion.fast
        exiting: !root.revealed
        schemeOverride: "standard"
    }

    readonly property real iconW: root.hasIcon ? Math.ceil(Math.max(root.iconSize, iconSymbol.implicitWidth)) : 0
    readonly property real iconH: root.hasIcon ? Math.ceil(Math.max(root.iconSize, iconSymbol.implicitHeight)) : 0
    readonly property bool iconAtStart: (root.iconPosition === "left" || root.iconPosition === "right") ? (root.iconPosition === "left") : !root.oppositeDirection

    onAutoHideChanged: {
        if (root.autoHide && root.revealed && !root.forceOpen && !root.hovered)
            hideTimer.restart();
        else
            hideTimer.stop();
    }
    onTextChanged: {
        if (root.autoHide && root.hasText && !root.forceOpen && !root.forceClose && !root.hovered) {
            root.showPill = true;
            hideTimer.restart();
        }
    }
    onHoveredChanged: {
        if (root.displayMode === "onhover")
            root.showPill = root.hovered;
        if (root.hovered)
            hideTimer.stop();
        else if (root.autoHide && root.revealed && !root.forceOpen)
            hideTimer.restart();
    }

    implicitWidth: {
        if (root.vertical)
            return Math.max(root.iconW, root.animTextW > 0 && !root.rotateText ? Math.min(root.capsuleHeight, Math.ceil(labelText.implicitWidth)) : root.iconW);
        if (!root.hasIcon)
            return root.animTextW;
        return root.iconW + (root.animTextW > 0 ? (root.innerGap + root.animTextW) : 0);
    }

    implicitHeight: {
        if (!root.vertical)
            return Math.max(root.iconH, root.hasText && root.animTextW > 0 ? Math.ceil(labelText.implicitHeight) : 0);
        if (!root.hasIcon)
            return root.animTextH;
        return root.iconH + (root.animTextH > 0 ? (root.innerGap + root.animTextH) : 0);
    }

    Timer {
        id: hideTimer
        interval: 2500
        onTriggered: {
            if (!root.hovered && root.displayMode !== "always")
                root.showPill = false;
        }
    }

    Item {
        id: iconHolder
        visible: root.hasIcon
        width: root.iconW
        height: root.iconH
        x: root.vertical ? Math.round((parent.width - width) / 2) : (root.iconAtStart ? 0 : Math.max(0, parent.width - width))
        y: root.vertical ? (root.iconAtStart ? 0 : Math.max(0, parent.height - height)) : Math.round((parent.height - height) / 2)

        MaterialSymbol {
            id: iconSymbol
            anchors.centerIn: parent
            text: root.icon
            iconSize: root.iconSize
            fill: root.iconFill
            color: root.iconColor
            scale: root.pressed && BarMotion.detailFor(root) ? 1 - 0.07 * M3Motion.pressScale : 1
            Behavior on scale {
                enabled: BarMotion.detailFor(root) && M3Motion.pressScale > 0
                M3.SpatialAnim { speed: M3Motion.fast; exiting: root.pressed }
            }
        }

        Item {
            id: iconOverlaySlot
            anchors.fill: parent
        }
    }

    Item {
        id: textClip
        clip: true
        width: root.vertical ? parent.width : root.animTextW
        height: root.vertical ? root.animTextH : parent.height
        x: root.vertical ? 0 : (root.iconAtStart ? (root.hasIcon ? iconHolder.width + root.innerGap : 0) : 0)
        y: root.vertical ? (root.iconAtStart ? (root.hasIcon ? iconHolder.height + root.innerGap : 0) : 0) : 0
        opacity: root.fraction

        StyledText {
            id: labelText
            x: root.vertical ? Math.round((parent.width - width) / 2) : (root.iconAtStart ? 0 : Math.round(parent.width - width))
            y: root.vertical && !root.rotateText ? (root.iconAtStart ? 0 : Math.round(parent.height - height)) : Math.round((parent.height - height) / 2)
            rotation: root.vertical && root.rotateText ? 90 : 0
            text: root.text + root.suffix
            textFormat: Text.PlainText
            maximumLineCount: 1
            width: root.vertical && !root.rotateText ? Math.min(implicitWidth, parent.width) : implicitWidth
            fontSizeMode: root.vertical && !root.rotateText ? Text.HorizontalFit : Text.FixedSize
            minimumPixelSize: Math.min(font.pixelSize, 9)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.pixelSize: root.fontPixelSize
            font.family: root.fontFamily
            font.weight: root.fontWeight
            color: root.textColor
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        onEntered: root.hovered = true
        onExited: root.hovered = false
    }

    PopupToolTip {
        text: root.tooltipText
        extraVisibleCondition: root.hovered && root.tooltipText !== "" && (!root.revealed || root.tooltipText !== (root.text + root.suffix))
    }
}
