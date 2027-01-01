import QtQuick
import QtQuick.Layouts
import ".."
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

FocusScope {
    id: root

    property var context: null
    readonly property var passwordShapeQueue: ["circle"]
    readonly property bool hasText: !!context && context.currentText.length > 0
    readonly property bool busy: !!context && context.unlockInProgress
    readonly property bool motion: M3Motion.detailActiveFor(root)
    readonly property bool travel: root.motion && M3Motion.travelEnabled
    readonly property bool compact: width < M3Tokens.dp(316)
    readonly property bool enterEnabled: hasText && !busy
    readonly property bool enterHovered: frameMouse.containsMouse && frameMouse.mouseX >= enterButton.x
    readonly property bool enterPressed: frameMouse.pressed && frameMouse.mouseX >= enterButton.x

    signal requestUnlock

    Layout.fillWidth: true
    Layout.preferredHeight: M3Tokens.lock.authHeight
    function forceAuthFocus() {
        capture.forceAuthFocus();
    }

    Connections {
        target: root.context
        ignoreUnknownSignals: true
        function onShouldReFocus() {
            capture.forceActiveFocus();
        }
    }

    Component.onCompleted: capture.forceActiveFocus()
    onActiveFocusChanged: {
        if (activeFocus)
            capture.forceActiveFocus();
    }

    Rectangle {
        id: inputFrame

        anchors.fill: parent
        color: M3Tokens.color.m3surfaceContainerHigh
        radius: height / 2

        M3.StateLayer {
            id: rippleEffect
            anchors.fill: parent
            color: M3Tokens.color.m3onSurface
            radius: inputFrame.radius
            pressed: frameMouse.pressed && !root.enterPressed
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.spacing.extraSmall
            spacing: root.compact ? M3Tokens.spacing.extraSmall : M3Tokens.lock.cardGap

            Item {
                Layout.preferredWidth: root.compact ? M3Tokens.size.controlXS : M3Tokens.size.touchTarget
                Layout.fillHeight: true
                visible: root.width >= M3Tokens.dp(218) || root.busy

                Item {
                    id: progressHost

                    anchors.centerIn: parent
                    width: M3Tokens.size.controlXS
                    height: width

                    Loader {
                        anchors.fill: parent
                        active: root.busy && root.visible
                        sourceComponent: M3.LoadingIndicator {
                            size: M3Tokens.size.controlXS
                            indicatorColor: M3Tokens.color.m3secondary
                            accessibleName: I18n.tr("Loading…")
                        }
                    }

                    Text {
                        id: lockIcon

                        anchors.centerIn: parent
                        text: "lock"
                        renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                        font.hintingPreference: Font.PreferNoHinting
                        color: M3Tokens.color.m3onSurface
                        font.family: Fonts.materialSymbolsRounded
                        font.pixelSize: M3Tokens.size.iconM
                        opacity: root.busy ? 0 : 1

                        Behavior on opacity {
                            enabled: root.motion
                            M3.EffectsAnim {
                                speed: M3Motion.fast
                            }
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                PasswordCapture {
                    id: capture
                    anchors.fill: parent
                    context: root.context
                    onKeyPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            placeholder.animateOnNextShow = false;
                            if (!root.busy)
                                root.requestUnlock();
                        }
                    }
                }

                Connections {
                    function onCurrentTextChanged() {
                        const length = root.context ? root.context.currentText.length : 0;
                        if (length === 0)
                            placeholder.animateOnNextShow = true;
                        while (dotsModel.count < length)
                            dotsModel.append({});
                        while (dotsModel.count > length)
                            dotsModel.remove(dotsModel.count - 1);
                    }

                    target: root.context
                    ignoreUnknownSignals: true
                }

                Text {
                    id: placeholder

                    property bool animateOnNextShow: true

                    anchors.centerIn: parent
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    minimumPixelSize: M3Tokens.type.baseline.labelSmall.size
                    fontSizeMode: Text.HorizontalFit
                    elide: Text.ElideRight
                    text: root.busy ? I18n.tr("Loading…") : I18n.tr("Enter password")
                    renderType: Fonts.renderType
                    font.hintingPreference: Fonts.hintingPreference
                    color: root.busy ? M3Tokens.color.m3secondary : M3Tokens.color.m3onSurfaceVariant
                    font.family: Fonts.numeric
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                    opacity: root.hasText ? 0 : 1
                    scale: root.hasText ? 1 - 0.04 * M3Motion.travelScale : 1

                    Behavior on opacity {
                        enabled: root.motion && placeholder.animateOnNextShow

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                        }
                    }

                    Behavior on scale {
                        enabled: root.travel
                        M3.SpatialAnim {
                            speed: M3Motion.fast
                        }
                    }
                }

                ListModel {
                    id: dotsModel
                }

                ListView {
                    id: dotsList

                    // Reserve fixed slots. Only visible dots animate. Changing the
                    // count no longer scans or resizes every preceding delegate.
                    readonly property real dotSize: M3Tokens.dp(17)
                    readonly property real naturalWidth: count * (dotSize + spacing)
                    anchors.centerIn: parent
                    width: Math.min(parent.width, naturalWidth)
                    height: Math.min(parent.height, dotSize * 1.6)
                    orientation: ListView.Horizontal
                    leftMargin: spacing / 2
                    rightMargin: spacing / 2
                    spacing: M3Tokens.lock.gapSmall
                    interactive: false
                    model: dotsModel
                    // ListView also updates contentX during delegate removal.
                    // Animate an independent target and let layout finish first.
                    property real tail: Math.max(0, naturalWidth - parent.width) - leftMargin
                    onTailChanged: Qt.callLater(dotsList.followTail)
                    onCountChanged: Qt.callLater(dotsList.followTail)
                    function followTail() {
                        dotsList.contentX = dotsList.tail;
                    }
                    cacheBuffer: Math.ceil(dotSize * 2)
                    Behavior on width {
                        enabled: root.travel
                        M3.SpatialAnim { speed: M3Motion.fast; schemeOverride: "standard" }
                    }
                    Behavior on tail {
                        enabled: root.travel
                        M3.SpatialAnim { speed: M3Motion.fast; schemeOverride: "standard" }
                    }

                    delegate: Item {
                        id: character
                        width: dotsList.dotSize
                        height: dotsList.height
                        ListView.onRemove: {
                            appear.stop();
                            if (root.motion) {
                                ListView.delayRemove = true;
                                disappear.start();
                            }
                        }
                        Rectangle {
                            id: characterShape
                            anchors.centerIn: parent
                            width: dotsList.dotSize * 0.8
                            height: width
                            radius: width / 2
                            color: M3Tokens.color.m3onSurface
                            Component.onCompleted: if (root.travel) appear.start()

                            M3.SpatialAnim {
                                id: appear
                                target: characterShape
                                property: "scale"
                                speed: M3Motion.fast
                                from: Math.max(0, 1 - M3Motion.travelScale)
                                to: 1
                            }
                            M3.EffectsAnim {
                                id: disappear
                                target: characterShape
                                property: "opacity"
                                speed: M3Motion.fast
                                to: 0
                                onFinished: character.ListView.delayRemove = false
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: enterButton

                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: implicitWidth + (root.compact ? 0 : M3Tokens.lock.outerPadding
                    * (root.enterPressed ? 1 + M3Motion.pressScale : root.hasText ? 1 : 0))
                implicitWidth: root.compact ? M3Tokens.size.controlS : enterIcon.implicitWidth + M3Tokens.lock.outerPadding * 2
                implicitHeight: Math.min(inputFrame.height - 2 * M3Tokens.spacing.extraSmall,
                    enterIcon.implicitHeight + M3Tokens.lock.gapMedium * 2)
                radius: root.hasText || root.enterPressed
                    ? M3Tokens.resolvedRadius(M3Tokens.lock.cardRadiusSmall, width, height)
                    : Math.min(implicitWidth, implicitHeight) / 2
                color: root.hasText ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerHighest

                M3.StateLayer {
                    anchors.fill: parent
                    radius: parent.radius
                    color: root.hasText ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                    hovered: root.enterHovered
                    pressed: root.enterPressed
                }

                Text {
                    id: enterIcon

                    anchors.centerIn: parent
                    text: "arrow_forward"
                    renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                    font.hintingPreference: Font.PreferNoHinting
                    color: root.hasText ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                    font.family: Fonts.materialSymbolsRounded
                    font.pixelSize: M3Tokens.size.iconM
                    font.weight: 500
                }

                Behavior on Layout.preferredWidth {
                    enabled: root.travel
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }

                Behavior on radius {
                    enabled: root.motion
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }

                Behavior on color {
                    enabled: root.motion
                    M3.ColorAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }

        MouseArea {
            id: frameMouse

            anchors.fill: parent
            z: 10
            hoverEnabled: true
            cursorShape: root.enterEnabled && mouseX >= enterButton.x ? Qt.PointingHandCursor : Qt.IBeamCursor
            onPressed: mouse => {
                if (!root.enterPressed)
                    rippleEffect.startRipple(mouse.x, mouse.y);
                capture.forceActiveFocus();
            }
            onClicked: mouse => {
                capture.forceActiveFocus();
                if (root.enterEnabled && mouse.x >= enterButton.x)
                    root.requestUnlock();
            }
        }
    }
}
