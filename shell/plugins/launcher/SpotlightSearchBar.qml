import QtQuick
import qs.services
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root

    required property SpotlightStyle style
    signal modeRailRequested
    required property string mode
    required property bool modeRailExpanded
    required property int modeFocusIndex
    required property real railProgress
    required property real webProgress

    property alias text: searchInput.text
    property alias cursorPosition: searchInput.cursorPosition
    readonly property bool hasSelection: searchInput.selectionStart !== searchInput.selectionEnd
    property var pillEntries: []
    property var displayedPills: []
    property string pillError: ""
    property real errorStrength: 0
    function flashError() {
        errorPulse.restart();
    }
    onPillErrorChanged: if (!pillError.length) {
        errorPulse.stop();
        errorStrength = 0;
    }
    SequentialAnimation {
        id: errorPulse
        M3.EffectsAnim {
            speed: M3Motion.fast
            target: root
            property: "errorStrength"
            from: 0
            to: 1
        }
        PauseAnimation {
            duration: M3Motion.spatialSpec(M3Motion.normal).duration
        }
        M3.EffectsAnim {
            speed: M3Motion.fast
            target: root
            property: "errorStrength"
            to: 0
        }
    }
    readonly property real pillWidth: Math.min(M3Tokens.dp(220), Math.max(0, root.mainWidth - M3Tokens.dp(168)), pillLabel.implicitWidth + pillLabel.anchors.leftMargin + pillLabel.anchors.rightMargin)
    signal pillClosed
    property string pillSignature: ""
    signal pillTransitionRequested(real target)
    function commitPills() {
        displayedPills = pillEntries;
    }
    onPillEntriesChanged: {
        const signature = pillEntries.map(entry => entry ? entry.id : "").join("|");
        if (signature === pillSignature)
            return;
        pillSignature = signature;
        if (!displayedPills.length || webProgress === 0) {
            commitPills();
            pillTransitionRequested(pillEntries.length ? 1 : 0);
        } else
            pillTransitionRequested(0);
    }
    onWebProgressChanged: {
        if (webProgress === 0 && !pillEntries.length)
            displayedPills = [];
    }
    property real requestedMainWidth: style.searchWidth
    readonly property real buttonDiameter: Math.min(style.modeButtonDiameter, Math.max(M3Tokens.size.controlXS, (requestedMainWidth - M3Tokens.dp(140)) / style.modeButtonCount - style.modeButtonGap))
    readonly property real expandedMainWidth: Math.max(0, requestedMainWidth - style.modeButtonCount * (buttonDiameter + style.modeButtonGap))
    readonly property real stableMainLeft: (width - requestedMainWidth) / 2
    readonly property real mainCenterX: morphSurface.mainCenterX
    readonly property real mainWidth: morphSurface.mainWidth
    readonly property real mainLeft: stableMainLeft
    readonly property real mainRight: mainLeft + mainWidth
    readonly property real webEngineProgress: style.smoothstep((webProgress - 0.36) / 0.44)
    readonly property real webTextProgress: style.smoothstep((webProgress - 0.5) / 0.5)
    readonly property real pressDepth: pressDepthForProgress(webProgress)
    readonly property real pressScaleX: pressScaleXForProgress(webProgress)
    readonly property real pressScaleY: pressScaleYForProgress(webProgress)
    readonly property real pressShadowBlur: shadowBlurForProgress(webProgress)
    readonly property real pressShadowVerticalOffset: shadowVerticalOffsetForProgress(webProgress)
    readonly property bool inputActiveFocus: searchInput.activeFocus
    readonly property var blurRegionItems: morphSurface.blurRegionItems

    // Qt also treats cursor/format-only input-method attributes as composing.
    // Fcitx5's Wayland commit can leave those attributes after preedit is empty;
    // only pending text should suspend Spotlight's key routing.
    readonly property bool inputComposing: searchInput.preeditText.length > 0
    signal releasedKey(var event)
    signal routedKey(var event)
    signal modeClicked(int index)
    signal searchRequested

    height: style.searchHeight + style.effectBleed * 2

    transform: Scale {
        origin.x: root.width / 2
        origin.y: root.height / 2
        xScale: root.pressScaleX
        yScale: root.pressScaleY
    }

    function pressDepthForProgress(progress) {
        if (progress <= 0.25)
            return style.smoothstep(progress / 0.25);
        if (progress <= 0.62)
            return 1 - style.smoothstep((progress - 0.25) / 0.37);
        return 0;
    }

    function pressScaleXForProgress(progress) {
        return 1 - 0.015 * pressDepthForProgress(progress);
    }

    function pressScaleYForProgress(progress) {
        return 1 - 0.055 * pressDepthForProgress(progress);
    }

    function shadowBlurForProgress(progress) {
        return style.shadowBlur * (1 - 0.28 * pressDepthForProgress(progress));
    }

    function shadowVerticalOffsetForProgress(progress) {
        return style.shadowVerticalOffset - 3 * pressDepthForProgress(progress);
    }

    function selectText(start, end) {
        searchInput.select(start, end);
    }

    function focusInput() {
        searchInput.forceActiveFocus();
    }

    function buttonCenterX(index) {
        return morphSurface.buttonCenterX(index);
    }

    function iconProgress(index) {
        return morphSurface.iconProgress(index);
    }

    SpotlightModeMorphSurface {
        id: morphSurface

        anchors.fill: parent
        railProgress: root.railProgress
        mainLeft: root.stableMainLeft
        collapsedMainWidth: root.requestedMainWidth
        expandedMainWidth: root.expandedMainWidth
        shapeCenterY: height / 2
        shapeHeight: root.style.searchHeight
        buttonDiameter: root.buttonDiameter
        buttonGap: root.style.modeButtonGap
        blurEdgeInset: root.style.blurEdgeInset
        surfaceColor: root.style.surfaceColor
        shadowColor: root.style.shadowColor
        shadowBlur: root.pressShadowBlur
        shadowVerticalOffset: root.pressShadowVerticalOffset
    }

    Item {
        id: mainContent

        x: root.mainLeft
        y: root.style.effectBleed
        width: root.mainWidth
        height: root.style.searchHeight
        clip: true

        MaterialSymbol {
            id: searchIcon

            x: root.style.searchHorizontalPadding
            anchors.verticalCenter: parent.verticalCenter
            width: root.style.searchIconSize
            height: width
            text: root.mode === "commands" ? "terminal" : root.mode === "calculator" ? "calculate" : root.mode === "apps" ? "grid_view" : root.mode === "files" ? "draft" : root.mode === "wallpapers" ? "image" : root.mode === "web" ? "travel_explore" : "search"
            iconSize: root.style.searchIconSize
            color: M3Tokens.color.m3primary
        }
        MouseArea {
            id: returnSearchMouse
            x: searchIcon.x - M3Tokens.padding.small
            y: searchIcon.y - M3Tokens.padding.small
            width: searchIcon.width + M3Tokens.padding.large
            height: searchIcon.height + M3Tokens.padding.large
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Search (Ctrl+0)")
            onClicked: root.searchRequested()
            Accessible.onPressAction: root.searchRequested()
            PopupToolTip {
                extraVisibleCondition: returnSearchMouse.containsMouse
                text: I18n.tr("Search (Ctrl+0)")
            }
        }

        Rectangle {
            id: enginePill

            x: searchIcon.x + searchIcon.width + M3Tokens.spacing.medium
            anchors.verticalCenter: parent.verticalCenter
            width: root.pillWidth * root.webEngineProgress
            height: root.style.enginePillHeight
            radius: height / 2
            color: M3Tokens.color.m3secondaryContainer
            opacity: root.webEngineProgress
            scale: 0.92 + 0.08 * root.webEngineProgress
            clip: true

            M3.Label {
                id: pillLabel
                anchors.left: parent.left
                anchors.leftMargin: M3Tokens.padding.medium
                anchors.right: parent.right
                anchors.rightMargin: M3Tokens.size.controlXS
                anchors.verticalCenter: parent.verticalCenter
                text: root.displayedPills.map(entry => entry && entry.value === "web" ? SpotlightSearchService.searchEngineName : SpotlightCatalog.commandTitle(entry)).join(" · ")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: M3Tokens.color.m3onSecondaryContainer
                role: "bodyMedium"
                emphasized: true
                opacity: root.webEngineProgress
            }
        }

        MouseArea {
            id: pillClose
            x: enginePill.x + Math.max(0, enginePill.width - width)
            y: enginePill.y
            width: M3Tokens.size.controlXS
            height: enginePill.height
            enabled: root.pillEntries.length > 0
            visible: root.webEngineProgress > 0.01 && enginePill.width >= width
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Return to previous context (Backspace)")
            onClicked: {
                root.pillClosed();
                root.focusInput();
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: "close"
                iconSize: M3Tokens.size.iconXS
                color: M3Tokens.color.m3onSecondaryContainer
                opacity: root.webEngineProgress
            }
            PopupToolTip {
                extraVisibleCondition: pillClose.containsMouse
                text: I18n.tr("Return to previous context (Backspace)")
            }
        }

        M3.IconButton {
            id: trailing
            anchors.right: parent.right
            anchors.rightMargin: M3Tokens.padding.small
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool hasQuery: searchInput.text.length > 0
            visible: root.mainWidth >= M3Tokens.dp(228) && !root.modeRailExpanded && !root.inputComposing
            icon: hasQuery ? "close" : "tune"
            accessibleName: hasQuery ? I18n.tr("Clear") : I18n.tr("Tab to show and cycle modes")
            onClicked: {
                if (hasQuery)
                    searchInput.clear();
                else
                    root.modeRailRequested();
                root.focusInput();
            }
            PopupToolTip {
                extraVisibleCondition: trailing.hovered
                text: trailing.accessibleName
            }
        }

        M3.Label {
            id: shortcuts
            anchors.right: trailing.left
            anchors.rightMargin: M3Tokens.padding.small
            anchors.verticalCenter: parent.verticalCenter
            visible: trailing.visible && !trailing.hasQuery && root.mode === "search" && root.mainWidth > Math.max(M3Tokens.dp(420), M3Tokens.scaledSize(390)) + implicitWidth
            text: I18n.tr("/ Commands   ·   Tab Modes")
            role: "labelMedium"
            color: M3Tokens.color.m3onSurfaceVariant
        }

        Item {
            id: inputArea

            x: searchIcon.x + searchIcon.width + M3Tokens.spacing.medium + (root.pillWidth + M3Tokens.spacing.small) * root.webTextProgress
            width: Math.max(0, (shortcuts.visible ? shortcuts.x - M3Tokens.spacing.medium : trailing.visible ? trailing.x - M3Tokens.spacing.small : parent.width - root.style.searchHorizontalPadding) - x)
            height: parent.height
            readonly property bool compact: width < M3Tokens.scaledSize(335)

            M3.Label {
                anchors.fill: parent
                text: {
                    if (root.mode === "commands")
                        return I18n.tr("Search commands");
                    if (root.mode === "search")
                        return inputArea.compact ? I18n.tr("Search") : I18n.tr("Search apps, settings and more");
                    if (root.mode === "files")
                        return I18n.tr("Search files and folders");
                    if (root.mode === "wallpapers")
                        return I18n.tr("Search wallpapers");
                    return I18n.tr("Search apps");
                }
                color: M3Tokens.color.m3onSurfaceVariant
                role: inputArea.compact ? "bodyLarge" : "titleLarge"
                verticalAlignment: Text.AlignVCenter
                opacity: searchInput.text.length === 0 && !root.inputComposing ? 1 - root.webTextProgress : 0
                elide: Text.ElideRight
            }

            M3.Label {
                anchors.fill: parent
                text: root.mode === "calculator" ? I18n.tr("Enter a supported expression") : root.mode === "settings" ? I18n.tr("Search settings") : root.mode === "actions" ? I18n.tr("Search actions") : root.mode === "web" ? I18n.tr("Search the web") : I18n.tr("Search")
                color: M3Tokens.color.m3onSurfaceVariant
                role: inputArea.compact ? "bodyLarge" : "titleLarge"
                verticalAlignment: Text.AlignVCenter
                opacity: searchInput.text.length === 0 && !root.inputComposing ? root.webTextProgress : 0
                elide: Text.ElideRight
            }

            TextInput {
                id: searchInput
                enabled: visible

                anchors.fill: parent
                color: Qt.tint(M3Tokens.color.m3onSurface, Appearance.applyAlpha(M3Tokens.color.m3error, root.errorStrength))
                selectionColor: M3Tokens.color.m3primary
                selectedTextColor: M3Tokens.color.m3onPrimary
                renderType: M3Tokens.font.renderType
                font.family: M3Tokens.font.ui
                font.pixelSize: M3Tokens.scaledSize(inputArea.compact ? M3Tokens.type.baseline.bodyLarge.size : M3Tokens.type.baseline.titleLarge.size)
                font.hintingPreference: M3Tokens.font.hintingPreference
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true
                clip: true
                focus: true
                activeFocusOnTab: false

                Accessible.name: root.mode === "web" ? I18n.tr("Web search") : I18n.tr("Spotlight search")
                Accessible.role: Accessible.EditableText
                Accessible.description: root.pillError || I18n.tr("Tab to show and cycle modes")
                HoverHandler {
                    id: inputHover
                }
                PopupToolTip {
                    extraVisibleCondition: inputHover.hovered && root.pillError.length > 0
                    text: root.pillError
                }

                Keys.priority: Keys.BeforeItem
                Keys.onPressed: event => root.routedKey(event)
                Keys.onReleased: event => root.releasedKey(event)
            }
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.LeftButton
            propagateComposedEvents: true
            onPressed: mouse => {
                root.focusInput();
                mouse.accepted = false;
            }
        }
    }

    Repeater {
        model: [
            {
                icon: "grid_view",
                label: I18n.tr("Apps")
            },
            {
                icon: "image",
                label: I18n.tr("Wallpaper")
            },
            {
                icon: "draft",
                label: I18n.tr("Files")
            }
        ]

        delegate: Item {
            id: modeButton

            required property int index
            required property var modelData
            readonly property real reveal: root.iconProgress(index)
            readonly property bool logicalFocus: root.modeRailExpanded && root.modeFocusIndex === index
            readonly property bool iconSelected: root.modeRailExpanded && root.modeFocusIndex >= 0 ? logicalFocus : activeMode
            readonly property bool activeMode: (index === 0 && root.mode === "apps") || (index === 1 && root.mode === "wallpapers") || (index === 2 && root.mode === "files")

            x: root.buttonCenterX(index) - root.buttonDiameter / 2
            y: root.height / 2 - root.buttonDiameter / 2
            width: root.buttonDiameter
            height: width
            opacity: reveal
            scale: 0.9 + reveal * 0.1

            M3.StateLayer {
                id: modeFeedback
                anchors.fill: parent
                radius: width / 2
                focused: modeButton.logicalFocus
                focusInset: true
                hovered: modeMouse.containsMouse
                pressed: modeMouse.pressed
                selected: modeButton.iconSelected
                selectedEnabled: true
                color: M3Tokens.color.m3onSurface
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: modeButton.modelData.icon
                iconSize: M3Tokens.size.iconM
                // Selection changes only FILL, keeping font metrics and the
                // centered icon box stable across outlined and filled states.
                width: iconSize
                height: iconSize
                font.weight: Font.Normal
                fill: modeButton.iconSelected ? 1 : 0
                color: M3Tokens.color.m3onSurfaceVariant
            }

            MouseArea {
                id: modeMouse

                anchors.fill: parent
                enabled: modeButton.reveal > 0.55
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                Accessible.name: modeButton.modelData.label
                Accessible.role: Accessible.Button
                Accessible.onPressAction: root.modeClicked(modeButton.index)
                onPressed: mouse => modeFeedback.startRipple(mouse.x, mouse.y)

                onClicked: {
                    root.modeClicked(modeButton.index);
                    root.focusInput();
                }
            }

            PopupToolTip {
                extraVisibleCondition: modeMouse.containsMouse && modeMouse.enabled
                text: I18n.tr("%1 (Ctrl+%2)").arg(modeButton.modelData.label).arg(modeButton.index + 1)
            }
        }
    }
}
