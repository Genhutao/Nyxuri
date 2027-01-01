import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "QuickSettingsLayout.js" as LayoutMath
import "../common"
import qs.ui.m3 as M3

Item {
    id: root

    signal presentationClosed

    property string roleId: "quicksettings"
    property var panelScreen: null
    property bool presentationAllowed: true
    readonly property bool requestedOpen: WidgetState.isSidebarOpen(root.roleId)
    readonly property bool onLeft: PersonalizationConfig.sidebarSide(root.roleId) === "left"

    // ScreenBarLayout avoidance insets
    readonly property real railInset: ScreenBarLayout.reservation(panelScreen, root.onLeft ? "left" : "right")
    readonly property real topInset: ScreenBarLayout.reservation(panelScreen, "top")
    readonly property real bottomInset: ScreenBarLayout.reservation(panelScreen, "bottom")
    readonly property real outerMargin: M3Tokens.spacing.large
    readonly property real topClearance: outerMargin + topInset
    readonly property real bottomClearance: outerMargin + bottomInset
    readonly property real leftClearance: outerMargin + (root.onLeft ? railInset : 0)
    readonly property real rightClearance: outerMargin + (root.onLeft ? 0 : railInset)

    // Keep type and pointer targets at their configured density. Scale as a
    // last resort only when the actual output is narrower than the controls.
    readonly property real uiScale: Math.max(0.5, Math.min(1, sidebarWidth / M3Tokens.dp(272)))
    readonly property real configuredBaseWidth: PersonalizationConfig.sidebarWidth
    readonly property real sidebarWidth: Math.round(Math.min(configuredBaseWidth, Math.max(0, width - leftClearance - rightClearance)))
    readonly property real cardGap: Math.round(M3Tokens.spacing.medium * uiScale)
    readonly property real availableTotalHeight: Math.max(0, Math.floor(height - topClearance - bottomClearance))
    readonly property color panelColor: Qt.alpha(Appearance.m3colors.darkmode ? M3Tokens.color.m3surfaceContainerLowest : M3Tokens.color.m3surfaceContainerLow,
                                               PersonalizationConfig.sidebarOpacity >= 0 ? PersonalizationConfig.sidebarOpacity : PersonalizationConfig.shellBackgroundOpacity)

    readonly property string activeView: WidgetState.sidebarView(root.roleId) || SidebarPolicy.defaultView(root.roleId)
    readonly property string activeSubView: SidebarPolicy.subviewIds(root.roleId).indexOf(root.activeView) >= 0 ? root.activeView : ""
    readonly property bool hasSubView: activeSubView.length > 0
    readonly property var subViewComponents: ({
            "network": subNetworkComponent,
            "bluetooth": subBluetoothComponent,
            "idle": subIdleComponent,
            "audio": subAudioComponent,
            "microphone": subMicrophoneComponent,
            "night": subNightComponent
        })

    // Reserve useful space for the selected view before sizing the scrollable
    // grid. On a very short output the detail temporarily replaces the grid.
    readonly property real minPrimaryHeight: Math.ceil(((quickSettingsLoader.item ? quickSettingsLoader.item.chromeHeight : M3Tokens.dp(88)) + M3Tokens.size.controlM) * uiScale)
    readonly property real minDetailHeight: Math.ceil(M3Tokens.dp(240) * uiScale)
    readonly property real mediaBudget: availableTotalHeight - (hasSubView ? minDetailHeight : minPrimaryHeight) - cardGap
    readonly property real mediaRoom: availableTotalHeight - primaryNaturalHeight - cardGap - (hasSubView ? minDetailHeight + cardGap : 0)
    readonly property bool showMedia: panelPresented && mediaBudget >= Math.ceil(M3Tokens.dp(124) * uiScale) && !!MediaService.active
    readonly property real mediaHeight: Math.ceil((mediaCard ? mediaCard.implicitHeight : 0) * uiScale)
    readonly property real primaryNaturalHeight: Math.ceil((quickSettingsLoader.item ? quickSettingsLoader.item.desiredHeight : 0) * uiScale)
    readonly property real secondaryNaturalHeight: Math.ceil((subViewLoader.item && subViewLoader.item.desiredContentHeight > 0 ? subViewLoader.item.desiredContentHeight : M3Tokens.dp(320)) * uiScale)
    readonly property real columnHeight: Math.max(0, availableTotalHeight - (mediaHeight > 0 ? mediaHeight + cardGap : 0))
    readonly property var stack: LayoutMath.stack(columnHeight, primaryNaturalHeight, hasSubView ? Math.max(minDetailHeight, secondaryNaturalHeight) : 0, cardGap, minPrimaryHeight, minDetailHeight)
    readonly property real primaryTopY: Math.round(root.topClearance)
    readonly property real secondaryTopY: primaryTopY + (primaryHeight > 0 ? primaryHeight + cardGap : 0)
    readonly property real maxSecondaryHeight: primaryHeight <= 0 ? columnHeight
        : Math.max(0, (mediaHeight > 0 ? availableTotalHeight - mediaHeight - cardGap * 2 : columnHeight - cardGap) - primaryHeight)
    readonly property real mediaTopY: Math.round(secondaryHeight > 0 ? secondaryTopY + secondaryHeight + cardGap : primaryTopY + primaryHeight + cardGap)
    readonly property real primaryHeight: Math.max(0, Math.min(columnHeight, Math.round(animatedPrimary)))
    readonly property real secondaryHeight: Math.max(0, Math.min(maxSecondaryHeight, Math.round(animatedSecondary)))
    property real animatedPrimary: stack.primary
    property real animatedSecondary: stack.secondary

    Behavior on animatedPrimary {
        enabled: root.contentOperational && revealController.settled && M3Motion.travelEnabled && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    Behavior on animatedSecondary {
        enabled: root.contentOperational && revealController.settled && M3Motion.travelEnabled && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    readonly property alias blurBackgroundItem: primarySurface.blurItem
    readonly property var blurBackgroundItems: [primarySurface.blurItem, secondarySurface.blurItem, mediaSurface.blurItem]

    property bool panelPresented: false
    property bool contentRetained: false
    readonly property var mediaCard: mediaLoader.item
    property bool presentationOpen: false
    readonly property real revealProgress: revealController.spatialProgress
    readonly property bool contentReady: quickSettingsLoader.status === Loader.Ready && quickSettingsLoader.item !== null && quickSettingsLoader.item.readyForPresentation
    readonly property bool contentOperational: panelPresented && presentationOpen && requestedOpen && presentationAllowed

    function preparePresentation() {
        contentRetained = true;
        startPresentation();
    }

    function startPresentation() {
        if (!requestedOpen || !contentReady || !presentationAllowed)
            return;
        panelPresented = true;
        presentationOpen = true;
    }

    function focusDetail() {
        if (!root.contentOperational || !root.hasSubView || !subViewLoader.item || !secondarySurface.visible)
            return;
        const first = subViewLoader.item.nextItemInFocusChain(true);
        let ancestor = first;
        while (ancestor && ancestor !== subViewLoader.item)
            ancestor = ancestor.parent;
        if (ancestor)
            first.forceActiveFocus(Qt.TabFocusReason);
    }

    function beginClosing() {
        if (mediaCard)
            mediaCard.closeOutputs();
        presentationOpen = false;
        if (panelPresented)
            return;
        if (!PersonalizationConfig.keepSidebarsLoaded)
            contentRetained = false;
        root.presentationClosed();
    }

    function finishClosing() {
        if (requestedOpen)
            return;
        presentationOpen = false;
        panelPresented = false;
        if (mediaCard)
            mediaCard.closeOutputs();
        if (quickSettingsLoader.item)
            quickSettingsLoader.item.editMode = false;
        if (!PersonalizationConfig.keepSidebarsLoaded)
            contentRetained = false;
        root.presentationClosed();
    }

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented)
            return false;
        return mediaSurface.containsPoint(root, hostX, hostY) || primarySurface.containsPoint(root, hostX, hostY) || secondarySurface.containsPoint(root, hostX, hostY);
    }

    Component.onCompleted: {
        if (requestedOpen)
            preparePresentation();
    }

    onRequestedOpenChanged: {
        if (requestedOpen) {
            preparePresentation();
        } else {
            beginClosing();
        }
    }

    onPresentationAllowedChanged: {
        if (presentationAllowed)
            startPresentation();
    }

    Connections {
        target: PersonalizationConfig
        function onKeepSidebarsLoadedChanged() {
            if (!root.requestedOpen && !root.panelPresented && !PersonalizationConfig.keepSidebarsLoaded)
                root.contentRetained = false;
        }
    }

    onContentReadyChanged: {
        if (contentReady)
            startPresentation();
    }
    onContentOperationalChanged: {
        if (root.contentOperational && root.hasSubView)
            Qt.callLater(root.focusDetail);
    }

    M3.RevealContainer {
        id: revealController
        controllerOnly: true
        open: root.presentationOpen
        originEdge: root.onLeft ? "left" : "right"
        revealMode: "grow"
        speed: M3Motion.normal
        onClosed: {
            if (!root.presentationOpen && root.panelPresented)
                root.finishClosing();
        }
    }

    readonly property real cardX: root.onLeft ? root.leftClearance : root.width - root.rightClearance - root.sidebarWidth
    readonly property bool animateBlur: PersonalizationConfig.shellBlurEnabled && PersonalizationConfig.sidebarBlurEnabled

    SidebarGrip {
        id: grip

        sheet: root.primaryHeight > 0 ? primarySurface : secondarySurface
        onLeft: root.onLeft
        presented: root.panelPresented
        operational: root.contentOperational
        exposure: revealController.visualOpacity
        onDismissRequested: WidgetState.setSidebarOpen(root.roleId, false)
    }

    // 1. Detached Primary Quick Settings card (top)
    FloatingCardSurface {
        id: primarySurface
        presentDepth: root.panelPresented && revealController.open
        pull: grip.fraction

        active: root.panelPresented
        enabled: root.contentOperational
        cardRadius: M3Tokens.shape.extraLargeIncreased
        surfaceColor: root.panelColor
        borderWidth: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        spatialProgress: revealController.visualProgress
        effectsProgress: revealController.visualOpacity * grip.strength
        defocusEnabled: root.animateBlur
        uiScale: root.uiScale
        x: root.cardX + grip.offset
        y: root.primaryTopY
        width: root.sidebarWidth
        height: root.primaryHeight

        Loader {
            id: quickSettingsLoader

            anchors.fill: parent
            active: root.contentRetained
            asynchronous: true
            sourceComponent: quickSettingsComponent
        }
    }

    // 2. Detached Subview card (opened between primarySurface and mediaSurface)
    FloatingCardSurface {
        id: secondarySurface
        presentDepth: active && revealController.open
        pull: grip.fraction

        active: root.panelPresented && root.hasSubView && root.secondaryHeight > 0
        enabled: root.contentOperational
        onVisibleChanged: {
            if (visible)
                Qt.callLater(root.focusDetail);
        }
        cardRadius: M3Tokens.shape.extraLargeIncreased
        surfaceColor: root.panelColor
        borderWidth: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        spatialProgress: revealController.visualProgress
        effectsProgress: revealController.visualOpacity * grip.strength
        staggerIndex: root.primaryHeight > 0 ? 1 : 0
        defocusEnabled: root.animateBlur
        uiScale: root.uiScale
        x: root.cardX + grip.offset
        y: root.secondaryTopY
        width: root.sidebarWidth
        height: root.secondaryHeight

        Loader {
            id: subViewLoader

            anchors.fill: parent
            active: root.contentRetained && root.panelPresented && root.hasSubView
            onLoaded: Qt.callLater(root.focusDetail)
            sourceComponent: root.hasSubView ? (root.subViewComponents[root.activeSubView] || null) : null
        }
    }

    // 3. Only create the media player while there is an active source.
    FloatingCardSurface {
        id: mediaSurface

        presentDepth: active && revealController.open
        pull: grip.fraction
        active: root.panelPresented && !!root.mediaCard
        enabled: root.contentOperational
        cardRadius: M3Tokens.shape.extraLarge
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        spatialProgress: revealController.visualProgress
        effectsProgress: revealController.visualOpacity * grip.strength
        staggerIndex: root.hasSubView ? 2 : 1
        defocusEnabled: root.animateBlur && !!root.mediaCard && !root.mediaCard.hasReadyArt
        uiScale: root.uiScale
        borderWidth: mediaCard && mediaCard.hasReadyArt ? 0 : 1
        blurEnabled: !(mediaCard && mediaCard.hasReadyArt)
        surfaceColor: mediaCard && mediaCard.hasReadyArt ? "transparent" : root.panelColor
        x: root.cardX + grip.offset
        y: root.mediaTopY
        width: root.sidebarWidth
        height: root.mediaHeight

        Loader {
            id: mediaLoader
            anchors.fill: parent
            active: root.contentRetained && root.panelPresented && root.showMedia
            sourceComponent: mediaCardComponent
        }
    }

    Component {
        id: quickSettingsComponent

        QuickSettings {
            roleId: root.roleId
            screen: root.panelScreen
            foreground: root.contentOperational && !root.hasSubView
        }
    }

    Component {
        id: mediaCardComponent

        MediaPlayerCard {
            anchors.fill: parent
            activeTracking: root.contentOperational
            expanded: !PersonalizationConfig.sidebarMediaCardCompact && root.mediaRoom >= Math.ceil(M3Tokens.dp(172) * root.uiScale)
            cardRadius: mediaSurface.cardRadius / root.uiScale
        }
    }

    Component {
        id: subNetworkComponent
        NetworkContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subBluetoothComponent
        BluetoothContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subIdleComponent
        IdleContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subAudioComponent
        AudioContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subMicrophoneComponent
        MicrophoneContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subNightComponent
        NightModeContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            displayActive: root.contentOperational
        }
    }
}
