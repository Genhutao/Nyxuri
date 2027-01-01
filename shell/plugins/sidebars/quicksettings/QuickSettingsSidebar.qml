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
    readonly property Item detailPage: subViewLoader.item?.page ?? null
    // An interrupted turn can request the retiring face again. Its data
    // subscriptions stay asleep until it really owns the visible slot.
    readonly property string liveDetail: subViewLoader.item?.route === root.activeSubView ? root.activeSubView : ""
    // WidgetPanel measures visible scroll children. Apply their natural
    // height after layout, outside the binding that shows the card. Changing
    // the active face or hiding the stack invalidates the pending sample.
    readonly property real measuredDetail: detailPage?.desiredContentHeight ?? 0
    property real detailHeight: 0
    readonly property real secondaryNaturalHeight: Math.ceil((detailHeight || M3Tokens.dp(320)) * uiScale)
    function measureDetail() {
        if (root.hasSubView && root.panelPresented && root.liveDetail && root.measuredDetail > 0)
            root.detailHeight = root.measuredDetail;
        else if (!root.detailPage)
            root.detailHeight = 0;
    }
    onMeasuredDetailChanged: Qt.callLater(root.measureDetail)
    onDetailPageChanged: Qt.callLater(root.measureDetail)
    onLiveDetailChanged: Qt.callLater(root.measureDetail)
    readonly property real columnHeight: Math.max(0, availableTotalHeight - (mediaHeight > 0 ? mediaHeight + cardGap : 0))
    readonly property var stack: LayoutMath.stack(columnHeight, primaryNaturalHeight, hasSubView ? Math.max(minDetailHeight, secondaryNaturalHeight) : 0, cardGap, minPrimaryHeight, minDetailHeight)
    readonly property real primaryTopY: Math.round(root.topClearance)
    // The gap itself opens and closes with the cards. On compact outputs
    // the last few pixels of the primary card no longer move the whole stack.
    readonly property real detailGap: Math.min(cardGap, primaryHeight, Math.max(0, M3Motion.travelEnabled ? Math.round(secondaryMotion.sample) : stack.secondary))
    readonly property real secondaryTopY: primaryTopY + primaryHeight + detailGap
    readonly property real maxSecondaryHeight: primaryHeight <= 0 ? columnHeight
        : Math.max(0, (mediaHeight > 0 ? availableTotalHeight - mediaHeight - cardGap * 2 : columnHeight - cardGap)
            - primaryHeight + (cardGap - detailGap))
    readonly property real mediaTopY: secondaryTopY + secondaryHeight + cardGap
    readonly property bool animateStack: root.contentOperational && revealController.settled && M3Motion.travelEnabled && M3Motion.activeFor(root)
    // The settled stack is already bounded. Reading live viewport limits
    // first during an instant resize can hide the very content being measured.
    readonly property real primaryHeight: M3Motion.travelEnabled ? Math.max(0, Math.min(columnHeight, Math.round(primaryMotion.sample))) : stack.primary
    readonly property real secondaryHeight: M3Motion.travelEnabled ? Math.max(0, Math.min(maxSecondaryHeight, Math.round(secondaryMotion.sample))) : stack.secondary
    readonly property real detailExposure: Math.max(0, Math.min(1, presenceMotion.sample))

    // A Behavior owns its nested animation even after being disabled. Own
    // the samples here so reduced motion cancels in flight, with no replay.
    component CardTravel: M3.SpatialAnim {
        id: axis
        required property real destination
        required property bool animate
        property real sample: 0

        target: axis
        property: "sample"
        speed: M3Motion.fast
        schemeOverride: "standard"

        function retarget() {
            axis.stop();
            if (!axis.animate || axis.destination === axis.sample) {
                axis.sample = axis.destination;
                return;
            }
            axis.from = axis.sample;
            axis.to = axis.destination;
            axis.start();
        }
        onDestinationChanged: retarget()
        onAnimateChanged: if (!axis.animate) retarget()
    }
    CardTravel { id: primaryMotion; destination: root.stack.primary; animate: root.animateStack }
    CardTravel { id: secondaryMotion; destination: root.stack.secondary; animate: root.animateStack }
    CardTravel { id: presenceMotion; destination: root.hasSubView ? 1 : 0; animate: root.animateStack }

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
        if (!root.contentOperational || !root.hasSubView || !subViewLoader.item?.ready || !secondarySurface.visible || root.detailPage.activeFocus)
            return;
        const first = root.detailPage.nextItemInFocusChain(true);
        let ancestor = first;
        while (ancestor && ancestor !== root.detailPage)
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
        pull: grip.fraction

        active: root.panelPresented && (root.hasSubView || root.detailExposure > 0)
        visible: active
        enabled: root.contentOperational && root.hasSubView && animOpacity > 0.05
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
        effectsProgress: revealController.visualOpacity * grip.strength * root.detailExposure
        staggerIndex: root.primaryHeight > 0 ? 1 : 0
        blurEnabled: !subViewLoader.item?.raised
        defocusEnabled: root.animateBlur
        uiScale: root.uiScale
        x: root.cardX + grip.offset
        y: root.secondaryTopY
        width: root.sidebarWidth
        height: root.secondaryHeight

        Loader {
            id: subViewLoader

            // The outside card clips the collapse. Preserve the final
            // scroll viewport until the last pixel leaves the stack.
            width: parent.width
            height: Math.max(parent.height, Math.min(root.minDetailHeight, root.columnHeight) / root.uiScale)
            active: root.contentRetained && secondarySurface.active
            onLoaded: Qt.callLater(root.focusDetail)
            sourceComponent: QuickDetailHost {
                requested: root.activeSubView
                components: root.subViewComponents
                routes: SidebarPolicy.subviewIds(root.roleId)
                strength: 0.68
                radius: secondarySurface.cardRadius / root.uiScale
                motionEnabled: root.contentOperational && revealController.settled && root.detailExposure === 1
                    && !grip.tracking && !grip.distance
                onReadyChanged: if (ready) Qt.callLater(root.focusDetail)
            }
        }
    }

    // 3. Only create the media player while there is an active source.
    FloatingCardSurface {
        id: mediaSurface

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
            foreground: root.contentOperational && root.liveDetail === "network"
        }
    }

    Component {
        id: subBluetoothComponent
        BluetoothContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational && root.liveDetail === "bluetooth"
        }
    }

    Component {
        id: subIdleComponent
        IdleContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational && root.liveDetail === "idle"
        }
    }

    Component {
        id: subAudioComponent
        AudioContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational && root.liveDetail === "audio"
        }
    }

    Component {
        id: subMicrophoneComponent
        MicrophoneContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational && root.liveDetail === "microphone"
        }
    }

    Component {
        id: subNightComponent
        NightModeContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            displayActive: root.contentOperational && root.liveDetail === "night"
        }
    }
}
