import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.services
import "cards"
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root

    property var context: null
    property real screenHeight: height
    readonly property real availableWidth: width
    readonly property real availableHeight: height
    readonly property bool veryCompact: availableHeight < M3Tokens.lock.veryCompactBreakpoint
    readonly property bool compact: availableHeight < M3Tokens.lock.compactBreakpoint
    readonly property bool spacious: availableHeight >= M3Tokens.lock.fetchExpandedBreakpoint
    readonly property real centerScale: Math.max(0.1, Math.min(1, root.screenHeight / 1440, root.availableHeight / 780))
    readonly property real centerWidth: Math.max(1, Math.min(availableWidth,
        Math.max(M3Tokens.dp(304), M3Tokens.lock.centerWidth * centerScale)))
    readonly property bool showDetails: availableWidth >= centerWidth + 2 * (M3Tokens.dp(234) + M3Tokens.lock.columnGap)
        && availableHeight >= M3Tokens.dp(390)
    readonly property real columnGap: Math.max(0, Math.min(M3Tokens.lock.columnGap, availableHeight * 0.058))
    readonly property real avatarSize: Math.min(root.centerWidth / 2, Math.max(0, availableHeight * 0.28))
    readonly property int clockHour24: clockTimer.now.getHours()
    readonly property int clockHour: UiPreferences.useTwelveHourClock ? ((clockHour24 + 11) % 12) + 1 : clockHour24

    function forceAuthFocus() {
        authCard.forceActiveFocus();
    }

    RowLayout {
        anchors.fill: parent
        spacing: M3Tokens.lock.columnGap

        ColumnLayout {
            visible: root.showDetails
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: M3Tokens.lock.cardGap

            WeatherCard {
                Layout.fillWidth: true
                radius: M3Tokens.lock.cardRadiusSmall
                topLeftRadius: M3Tokens.lock.cardRadius
                availableHeight: root.availableHeight
            }

            LockFetchCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                detailLevel: root.spacious ? 3 : root.compact ? (root.veryCompact ? 0 : 1) : 2
                radius: M3Tokens.lock.cardRadiusSmall
            }

            MediaCard {
                Layout.fillWidth: true
                compact: root.compact
                radius: M3Tokens.lock.cardRadiusSmall
                bottomLeftRadius: M3Tokens.lock.cardRadius
            }
        }

        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: root.centerWidth
            Layout.minimumWidth: 0
            Layout.maximumWidth: root.centerWidth
            Layout.fillHeight: true
            Layout.fillWidth: false
            spacing: root.columnGap

            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.preferredHeight: digits.implicitHeight * digits.scale
                Layout.minimumWidth: 0
                visible: root.availableHeight > M3Tokens.dp(196)
                RowLayout {
                    id: digits
                    anchors.centerIn: parent
                    scale: Math.min(1, root.centerWidth / Math.max(1, implicitWidth))
                    spacing: M3Tokens.lock.gapSmall

                    Text {
                        Layout.alignment: Qt.AlignVCenter
                        text: String(root.clockHour).padStart(2, "0")
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: Appearance.colors.colSecondary
                        font.family: Fonts.numeric
                        font.pixelSize: Math.floor(M3Tokens.lock.timeFontSize * root.centerScale)
                        font.bold: true
                    }

                    Text {
                        Layout.alignment: Qt.AlignVCenter
                        text: ":"
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: Appearance.colors.colPrimary
                        font.family: Fonts.numeric
                        font.pixelSize: Math.floor(M3Tokens.lock.timeFontSize * root.centerScale)
                        font.bold: true
                    }

                    Text {
                        Layout.alignment: Qt.AlignVCenter
                        text: Qt.formatTime(clockTimer.now, "mm")
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: Appearance.colors.colSecondary
                        font.family: Fonts.numeric
                        font.pixelSize: Math.floor(M3Tokens.lock.timeFontSize * root.centerScale)
                        font.bold: true
                    }

                    Text {
                        Layout.leftMargin: M3Tokens.lock.gapSmall
                        Layout.alignment: Qt.AlignVCenter
                        visible: UiPreferences.useTwelveHourClock
                        text: Qt.formatTime(clockTimer.now, "AP")
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: Appearance.colors.colPrimary
                        font.family: Fonts.numeric
                        font.pixelSize: Math.floor(M3Tokens.lock.timeSuffixFontSize * root.centerScale)
                        font.bold: true
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: root.centerWidth
                visible: root.availableHeight > M3Tokens.dp(235)
                Layout.topMargin: -root.columnGap
                text: Qt.formatDate(clockTimer.now, "dddd, d MMMM yyyy")
                horizontalAlignment: Text.AlignHCenter
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: M3Tokens.type.baseline.labelSmall.size
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                color: Appearance.colors.colTertiary
                font.family: Fonts.numeric
                font.pixelSize: Math.floor(M3Tokens.lock.dateFontSize * root.centerScale)
                font.bold: true
            }

            Item {
                visible: root.availableHeight >= M3Tokens.dp(280)
                Layout.preferredWidth: root.avatarSize
                Layout.preferredHeight: root.avatarSize
                Layout.topMargin: root.columnGap
                Layout.alignment: Qt.AlignHCenter

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Appearance.colors.colLayer2
                }

                Rectangle {
                    id: avatarMask

                    anchors.fill: parent
                    radius: width / 2
                    visible: false
                    color: "black"
                }

                Image {
                    id: fallbackAvatarImg

                    anchors.fill: parent
                    source: Paths.fileUrl(Paths.defaultAvatar)
                    sourceSize: Qt.size(width, height)
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                    cache: true
                }

                Image {
                    id: avatarImg

                    anchors.fill: parent
                    source: AvatarService.avatarUrl
                    sourceSize: Qt.size(width, height)
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                    cache: false
                }

                OpacityMask {
                    anchors.fill: parent
                    source: avatarImg.status === Image.Ready ? avatarImg : fallbackAvatarImg
                    maskSource: avatarMask
                }

                Text {
                    anchors.centerIn: parent
                    text: "person"
                    renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                    font.hintingPreference: Font.PreferNoHinting
                    visible: avatarImg.status !== Image.Ready && fallbackAvatarImg.status !== Image.Ready
                    color: Appearance.colors.colOnSurfaceVariant
                    font.family: Fonts.materialSymbolsRounded
                    font.pixelSize: parent.width * 0.45
                }
            }

            AuthCard {
                id: authCard

                Layout.preferredWidth: root.centerWidth * (root.showDetails ? 0.8 : 0.92)
                Layout.maximumWidth: root.centerWidth
                Layout.preferredHeight: M3Tokens.lock.authHeight
                Layout.alignment: Qt.AlignHCenter
                context: root.context
                onRequestUnlock: {
                    if (root.context)
                        root.context.tryUnlock();
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.topMargin: -Math.min(root.columnGap * 0.6, M3Tokens.lock.gapLarge)
                implicitHeight: Math.max(errorMessage.implicitHeight, stateMessage.implicitHeight, 18)

                Text {
                    id: errorMessage

                    renderType: Fonts.renderType
                    font.hintingPreference: Fonts.hintingPreference
                    property string msg: root.context && root.context.showFailure ? I18n.tr("Incorrect password. Try again.") : ""
                    property string pendingText: ""

                    function showText(newText) {
                        if (newText === text && opacity > 0) {
                            errorExitAnim.stop();
                            if (scale < 1)
                                errorAppearAnim.restart();
                            else
                                errorFlashAnim.restart();
                            return;
                        }
                        errorExitAnim.stop();
                        errorFlashAnim.stop();
                        if (opacity > 0 && text.length > 0) {
                            pendingText = newText;
                            errorSwapAnim.restart();
                            return;
                        }
                        text = newText;
                        errorAppearAnim.restart();
                    }

                    function hideText() {
                        pendingText = "";
                        errorAppearAnim.stop();
                        errorFlashAnim.stop();
                        errorSwapAnim.stop();
                        errorExitAnim.restart();
                    }

                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: ""
                    opacity: 0
                    scale: 0.7
                    color: Appearance.colors.colError
                    font.family: Fonts.numeric
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeight: 1.2
                    onMsgChanged: {
                        if (msg.length > 0)
                            showText(msg);
                        else
                            hideText();
                    }

                    ParallelAnimation {
                        id: errorAppearAnim

                        onFinished: errorFlashAnim.restart()

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: errorMessage
                            property: "scale"
                            to: 1
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorMessage
                            property: "opacity"
                            to: 1
                        }
                    }

                    SequentialAnimation {
                        id: errorSwapAnim

                        onFinished: errorFlashAnim.restart()

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: errorMessage
                                property: "scale"
                                to: 0.7
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: errorMessage
                                property: "opacity"
                                to: 0
                            }
                        }

                        ScriptAction {
                            script: {
                                errorMessage.text = errorMessage.pendingText;
                                errorMessage.pendingText = "";
                            }
                        }

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: errorMessage
                                property: "scale"
                                to: 1
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: errorMessage
                                property: "opacity"
                                to: 1
                            }
                        }
                    }

                    SequentialAnimation {
                        id: errorFlashAnim

                        loops: 2
                        onFinished: {
                            if (root.context && root.context.showFailure)
                                root.context.showFailure = false;
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorMessage
                            property: "opacity"
                            to: 0.3
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorMessage
                            property: "opacity"
                            to: 1
                        }
                    }

                    ParallelAnimation {
                        id: errorExitAnim

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: errorMessage
                            property: "scale"
                            to: 0.7
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.slow
                            target: errorMessage
                            property: "opacity"
                            to: 0
                        }
                    }
                }

                Text {
                    id: stateMessage
                    renderType: Fonts.renderType
                    font.hintingPreference: Fonts.hintingPreference
                    // Hide immediately on loss of trust, including any fading old text.
                    visible: KeyboardIndicators.available

                    property string msg: {
                        if (!KeyboardIndicators.available)
                            return "";
                        if (KeyboardIndicators.capsLock && KeyboardIndicators.numLock)
                            return I18n.tr("Caps Lock and Num Lock are on.");

                        if (KeyboardIndicators.capsLock)
                            return I18n.tr("Caps Lock is on.");

                        if (KeyboardIndicators.numLock)
                            return I18n.tr("Num Lock is on.");

                        return "";
                    }
                    property bool blocked: errorMessage.msg.length > 0
                    property bool shouldBeVisible: false
                    property string pendingText: ""

                    function refresh() {
                        if (blocked || msg.length === 0) {
                            hideText();
                            return;
                        }
                        showText(msg);
                    }

                    function showText(newText) {
                        shouldBeVisible = true;
                        stateExitAnim.stop();
                        if (newText === text && opacity > 0)
                            return;

                        if (opacity > 0 && text.length > 0) {
                            pendingText = newText;
                            stateSwapAnim.restart();
                            return;
                        }
                        text = newText;
                        stateEnterAnim.restart();
                    }

                    function hideText() {
                        shouldBeVisible = false;
                        pendingText = "";
                        stateEnterAnim.stop();
                        stateSwapAnim.stop();
                        stateExitAnim.restart();
                    }

                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: ""
                    opacity: 0
                    scale: 0.7
                    color: Appearance.colors.colOnSurfaceVariant
                    font.family: Fonts.numeric
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeight: 1.2
                    onMsgChanged: {
                        refresh();
                    }
                    onBlockedChanged: refresh()

                    ParallelAnimation {
                        id: stateEnterAnim

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: stateMessage
                            property: "scale"
                            to: 1
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: stateMessage
                            property: "opacity"
                            to: 1
                        }
                    }

                    SequentialAnimation {
                        id: stateSwapAnim

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: stateMessage
                                property: "scale"
                                to: 0.7
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: stateMessage
                                property: "opacity"
                                to: 0
                            }
                        }

                        ScriptAction {
                            script: {
                                stateMessage.text = stateMessage.pendingText;
                                stateMessage.pendingText = "";
                            }
                        }

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: stateMessage
                                property: "scale"
                                to: 1
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: stateMessage
                                property: "opacity"
                                to: 1
                            }
                        }
                    }

                    ParallelAnimation {
                        id: stateExitAnim

                        onFinished: {
                            if (!stateMessage.shouldBeVisible)
                                stateMessage.text = "";
                        }

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: stateMessage
                            property: "scale"
                            to: 0.7
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.slow
                            target: stateMessage
                            property: "opacity"
                            to: 0
                        }
                    }
                }

                Behavior on implicitHeight {
                    M3.SpatialAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }

        ColumnLayout {
            visible: root.showDetails
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: M3Tokens.lock.cardGap

            SystemGrid {
                Layout.fillWidth: true
                radius: M3Tokens.lock.cardRadiusSmall
                topRightRadius: M3Tokens.lock.cardRadius
            }

            NotificationCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                compact: root.compact
                veryCompact: root.veryCompact
                radius: M3Tokens.lock.cardRadiusSmall
                bottomRightRadius: M3Tokens.lock.cardRadius
            }
        }
    }

    Timer {
        id: clockTimer

        property date now: new Date()

        interval: 1000
        running: true
        repeat: true
        onTriggered: now = new Date()
    }

    Component.onDestruction: {
        clockTimer.stop();
    }
}
