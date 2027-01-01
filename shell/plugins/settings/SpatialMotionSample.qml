pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3

// A local, disposable gesture target. No notification, action or device is
// created. The entire sample, including its one-shot animations, is unloaded
// when switching layers.
Item {
    id: root

    property int kind: 0
    property real offset: 0
    property bool replayPending: false
    property bool showSymbol: false
    signal nextShape()
    readonly property bool open: reveal.open
    readonly property bool compact: width < Math.max(M3Tokens.dp(310), M3Tokens.scaledSize(328))
    readonly property bool shortLabels: width < M3Tokens.dp(280) + M3Tokens.scaledSize(248)
    readonly property bool narrow: width < M3Tokens.dp(218) + M3Tokens.scaledSize(95)
    readonly property bool available: M3Motion.detailActiveFor(root)
    readonly property bool canLift: root.available && M3Motion.perspective && M3Motion.spatialAmount > 0
    readonly property real progress: Math.min(1, Math.abs(offset) / Math.max(1, card.width))
    readonly property real threshold: Math.min(M3Tokens.dp(112), card.width * 0.32)
    readonly property real clarity: reveal.visualOpacity * (1 - root.progress * 0.62)
    readonly property bool defocus: root.available && M3Motion.defocusScale > 0
        && PersonalizationConfig.shellBlurEnabled && GraphicsInfo.api !== GraphicsInfo.Software
        && root.clarity > 0.01 && root.clarity < 0.98

    clip: true

    function moveTo(distance, closing) {
        glide.stop();
        if (!root.available || !M3Motion.travelEnabled || root.offset === distance) {
            if (!closing)
                root.offset = distance;
            return;
        }
        glide.exiting = closing;
        glide.from = root.offset;
        glide.to = distance;
        glide.start();
    }

    function show() {
        glide.stop();
        root.offset = 0;
        root.replayPending = false;
        reveal.open = true;
    }

    function toggle() {
        if (reveal.open) {
            root.replayPending = false;
            reveal.open = false;
        } else {
            root.show();
        }
    }

    function replay() {
        if (!root.available)
            return;
        if (reveal.open) {
            root.replayPending = true;
            reveal.open = false;
        } else {
            root.show();
        }
    }

    // Play in place, without first hiding the face or changing the global view.
    function lift() {
        if (!root.canLift)
            return;
        if (root.showSymbol)
            symbol.item?.play();
        else if (!reveal.open)
            root.show();
        else
            arrival.play();
    }

    function activate() {
        if (root.canLift)
            root.lift();
        else if (root.showSymbol)
            root.nextShape();
        else
            root.toggle();
    }

    onShowSymbolChanged: {
        glide.stop();
        root.offset = 0;
        root.replayPending = false;
        if (!root.showSymbol) {
            if (!reveal.open)
                root.show();
            else
                root.lift();
        }
    }

    function release(canceled) {
        if (canceled || Math.abs(root.offset) < root.threshold) {
            root.moveTo(0, false);
            return;
        }
        const sign = root.offset < 0 ? -1 : 1;
        root.moveTo(sign * (width + card.width) / 2, true);
        root.replayPending = false;
        reveal.open = false;
    }

    onAvailableChanged: {
        if (!root.available && glide) {
            glide.stop();
            if (!input.pressed)
                root.offset = 0;
        }
    }

    M3.SpatialAnim {
        id: glide
        target: root
        property: "offset"
        speed: M3Motion.fast
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.max(0, root.width - M3Tokens.padding.medium * 2)
        spacing: M3Tokens.spacing.large

        Item {
            visible: !root.showSymbol
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(M3Tokens.dp(96), content.implicitHeight + M3Tokens.padding.medium * 2)

            M3.Button {
                id: restore
                anchors.centerIn: parent
                visible: !reveal.presented
                variant: "tonal"
                icon: "replay"
                text: I18n.tr("Show again")
                onClicked: {
                    root.show();
                    card.forceActiveFocus(Qt.TabFocusReason);
                }
            }

            M3.RevealContainer {
                id: reveal

                anchors.centerIn: parent
                width: Math.min(parent.width, M3Tokens.dp(406))
                height: parent.height
                open: true
                originEdge: "bottom"
                entryTilt: 0
                slideDistance: M3Tokens.dp(24)
                onClosed: {
                    glide.stop();
                    root.offset = 0;
                    if (root.replayPending)
                        root.show();
                    else if (root.visible && card.hadFocus)
                        restore.forceActiveFocus(Qt.TabFocusReason);
                    card.hadFocus = false;
                }

                DepthTransition {
                    id: arrival
                    anchors.fill: parent
                    open: reveal.open
                    radius: card.radius
                    edge: "top"
                    pull: Math.min(0.55, root.progress)
                    transform: Translate { x: root.offset }

                    M3.Surface {
                        id: card

                        property bool hadFocus: false
                        anchors.fill: parent
                        tonalElevation: 4
                        radius: M3Tokens.shape.extraLarge
                        animateRadius: false
                        opacity: 1 - root.progress * 0.62
                        scale: input.pressed ? 1 - 0.045 * M3Motion.pressScale : 1
                        enabled: reveal.open
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: root.canLift ? I18n.tr("Lift and flatten") : I18n.tr("Slide left or right to dismiss")
                        Accessible.description: I18n.tr("Slide left or right to dismiss")
                        Accessible.onPressAction: root.activate()
                        Keys.onPressed: event => {
                            if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Enter
                                    && event.key !== Qt.Key_Return && event.key !== Qt.Key_Delete)
                                return;
                            event.accepted = true;
                            if (!event.isAutoRepeat)
                                event.key === Qt.Key_Delete ? root.toggle() : root.activate();
                        }
                        onActiveFocusChanged: {
                            if (activeFocus || reveal.open)
                                hadFocus = activeFocus;
                        }
                        transform: BoundaryFeedback { id: feedback; owner: card }
                        layer.enabled: root.defocus
                        layer.effect: TransitionBlur { progress: root.clarity }
                        Behavior on scale {
                            enabled: root.available && M3Motion.pressScale > 0
                            M3.SpatialAnim { speed: M3Motion.fast }
                        }

                        M3.StateLayer {
                            id: stateLayer

                            anchors.fill: parent
                            hovered: input.containsMouse
                            pressed: input.pressed
                            dragged: input.pressed && root.offset !== 0
                            focused: card.activeFocus
                        }

                        RowLayout {
                            id: content

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.margins: M3Tokens.padding.large
                            spacing: M3Tokens.spacing.medium

                            SpatialCanvas {
                                Layout.preferredWidth: M3Tokens.size.controlM
                                Layout.preferredHeight: M3Tokens.size.controlM
                                visible: !root.compact
                                transparent: true
                                objectFocus: 1
                                kind: root.kind
                                perspective: arrival.progress
                                interactive: arrival.lifted
                                zoom: 1.14
                            }
                            ColumnLayout {
                                Layout.minimumWidth: 0
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.extraSmall
                                M3.Label {
                                    Layout.fillWidth: true
                                    text: "Nyxuri"
                                    role: "titleMedium"
                                    emphasized: true
                                    elide: Text.ElideRight
                                }
                                M3.Label {
                                    Layout.fillWidth: true
                                    role: "bodySmall"
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    text: I18n.tr("Slide left or right to dismiss")
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }
                            MaterialSymbol {
                                visible: !root.compact
                                iconSize: M3Tokens.size.iconM
                                text: "swipe"
                                color: M3Tokens.color.m3primary
                            }
                        }

                        MouseArea {
                            id: input

                            property real origin: 0
                            property real initialOffset: 0
                            anchors.fill: parent
                            preventStealing: true
                            hoverEnabled: true
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            onPressed: mouse => {
                                glide.stop();
                                card.forceActiveFocus(Qt.MouseFocusReason);
                                initialOffset = root.offset;
                                origin = input.mapToItem(root, mouse.x, mouse.y).x;
                                stateLayer.startRipple(mouse.x, mouse.y);
                            }
                            onPositionChanged: mouse => {
                                if (!pressed)
                                    return;
                                const dx = input.mapToItem(root, mouse.x, mouse.y).x - origin;
                                root.offset = Math.max(-width, Math.min(width, initialOffset + dx));
                            }
                            onReleased: {
                                const tap = Math.abs(root.offset) < M3Tokens.spacing.small
                                    && Math.abs(initialOffset) < M3Tokens.spacing.small;
                                root.release(false);
                                if (tap)
                                    root.activate();
                            }
                            onCanceled: if (reveal.open) root.release(true)
                        }
                    }
                }
            }
        }

        // The very same path that forms the small flat icon can be inspected
        // up close. No bitmap crossfade, duplicate mesh or permanent ticker.
        Loader {
            id: symbol

            active: root.showSymbol && root.visible
            visible: root.showSymbol
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.max(0, Math.min(parent.width, root.height - actions.implicitHeight
                - parent.spacing - M3Tokens.padding.small * 2, M3Tokens.dp(340)))
            Layout.preferredHeight: Layout.preferredWidth

            sourceComponent: DepthTransition {
                id: volume

                open: true
                customGeometry: true
                pull: hand.pressed ? hand.pressure : 0
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: root.canLift ? I18n.tr("Lift and flatten") : I18n.tr("Next shape")
                Accessible.onPressAction: root.activate()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Space || event.key === Qt.Key_Enter) {
                        event.accepted = true;
                        if (!event.isAutoRepeat)
                            root.activate();
                    }
                }
                SpatialCanvas {
                    anchors.fill: parent
                    objectFocus: 1
                    kind: root.kind
                    perspective: volume.progress
                    yaw: hand.yaw
                    pitch: hand.pitch
                    zoom: 0.96 + volume.progress * 0.09
                    transparent: true
                    interactive: volume.lifted
                }
                M3.FocusIndicator {
                    active: volume.activeFocus && !hand.pointerFocus
                    radius: M3Tokens.shape.extraLarge
                    inset: true
                }
                MouseArea {
                    id: hand

                    property real yaw: 37
                    property real pitch: 19
                    property real startYaw: 0
                    property real startPitch: 0
                    property point origin
                    property real pressure: 0
                    property bool pointerFocus: false
                    anchors.fill: parent
                    preventStealing: root.canLift
                    cursorShape: !root.canLift ? Qt.PointingHandCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => {
                        pointerFocus = true;
                        volume.forceActiveFocus(Qt.MouseFocusReason);
                        origin = Qt.point(mouse.x, mouse.y);
                        startYaw = yaw;
                        startPitch = pitch;
                        pressure = 0;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed || !root.canLift)
                            return;
                        const dx = mouse.x - origin.x;
                        const dy = mouse.y - origin.y;
                        const distance = Math.hypot(dx, dy);
                        if (distance < M3Tokens.spacing.small && !pressure)
                            return;
                        pressure = Math.max(pressure, Math.min(1, distance / Math.max(1, width * 0.26)));
                        yaw = Math.max(-120, Math.min(120, startYaw + dx * 180 / Math.max(1, width)));
                        pitch = Math.max(-64, Math.min(64, startPitch + dy * 120 / Math.max(1, height)));
                    }
                    onReleased: {
                        if (!pressure)
                            root.activate();
                        pressure = 0;
                    }
                    onCanceled: pressure = 0
                }
                onActiveFocusChanged: if (!activeFocus) hand.pointerFocus = false
            }
        }

        RowLayout {
            id: actions
            Layout.alignment: Qt.AlignHCenter
            spacing: M3Tokens.spacing.small

            M3.Button {
                size: "xs"
                variant: "tonal"
                icon: root.showSymbol ? "notifications" : "deployed_code"
                text: root.shortLabels ? "" : (root.showSymbol ? I18n.tr("Card") : I18n.tr("Icon"))
                accessibleName: root.showSymbol ? I18n.tr("Try a card") : I18n.tr("Try an icon")
                onClicked: root.showSymbol = !root.showSymbol
            }
            M3.Button {
                variant: "outlined"
                size: "xs"
                icon: root.showSymbol ? "change_circle" : "vibration"
                text: (root.shortLabels && !root.showSymbol) || root.compact ? "" : accessibleName
                accessibleName: root.showSymbol ? I18n.tr("Next shape") : I18n.tr("Shake")
                enabled: root.showSymbol || (root.available && M3Motion.shakeScale > 0 && reveal.open)
                onClicked: {
                    if (root.showSymbol) {
                        root.nextShape();
                        root.lift();
                    } else {
                        feedback.play();
                    }
                }
            }
            M3.Button {
                visible: !root.showSymbol && !root.narrow
                variant: "tonal"
                size: "xs"
                icon: "replay"
                text: root.shortLabels ? "" : I18n.tr("Replay motion")
                accessibleName: I18n.tr("Replay motion")
                enabled: root.available && reveal.presented
                onClicked: root.replay()
            }
            M3.Button {
                variant: "filled"
                size: "xs"
                icon: root.narrow || !root.compact ? "view_in_ar" : ""
                text: root.narrow ? "" : "3D → 2D"
                accessibleName: I18n.tr("Lift and flatten")
                enabled: root.canLift
                onClicked: root.lift()
            }
        }
    }
}
