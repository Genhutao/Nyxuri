import QtQuick
import Qt5Compat.GraphicalEffects
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import "../common"
import "./notifications"
import "./infotools"

// M3 Expressive Side Sheet Dashboard (default left, default 420dp wide, full height).
// Unified single-container architecture in both framed and frameless modes:
//   - Primary Tabs (Inbox | Tools | Weather) sit flush at the top sharing the
//     same surface, separated by a 1dp hairline divider and a 3dp sliding underline.
//   - Weather rises full-bleed behind the translucent tab row and smoothly adapts
//     tab ink to day/night sky contrast.
Item {
    id: root

    signal presentationClosed

    property string roleId: "dashboard"
    property var panelScreen: null
    property bool presentationAllowed: true
    property var weatherSourceOverride: null
    property bool keepLoaded: PersonalizationConfig.keepSidebarsLoaded

    readonly property bool requestedOpen: WidgetState.isSidebarOpen(root.roleId)
    readonly property bool onLeft: PersonalizationConfig.sidebarSide(root.roleId) === "left"
    readonly property string originEdge: root.onLeft ? "left" : "right"
    readonly property bool framed: PersonalizationConfig.sidebarFramed
    readonly property string defaultView: SidebarPolicy.defaultView(root.roleId)
    readonly property string requestedView: WidgetState.sidebarView(root.roleId) || root.defaultView
    property string activeView: ""
    property string retiringView: ""

    function retains(view) {
        return root.contentRetained && root.retiringView === view && viewHost.mix < 1;
    }

    function ink(view) {
        if (root.activeView === view)
            return root.retiringView ? viewHost.mix : 1;
        return root.retains(view) ? 1 - viewHost.mix : 0;
    }

    function commitView() {
        if (root.activeView === root.requestedView)
            return;
        root.retiringView = viewHost.mix < 1 ? root.activeView : "";
        root.activeView = root.requestedView;
    }

    onRequestedViewChanged: {
        if (!root.activeView)
            return;
        if (root.requestedView === root.activeView)
            return viewHost.settle();
        const tabs = SidebarPolicy.views(root.roleId);
        const direction = tabs.findIndex(tab => tab.id === root.requestedView)
            - tabs.findIndex(tab => tab.id === root.activeView);
        viewHost.exchange(root.LayoutMirroring.enabled ? -direction : direction, root.commitView);
    }
    readonly property bool isInfoView: root.activeView === "info"
    readonly property bool isToolsView: root.activeView === "tools"
    readonly property bool isWeatherView: SidebarPolicy.viewPrimaryOnly(root.roleId, root.activeView) && root.activeView === "weather"

    // ScreenBarLayout avoidance insets
    readonly property real railInset: ScreenBarLayout.reservation(panelScreen, root.onLeft ? "left" : "right")
    readonly property real topInset: ScreenBarLayout.reservation(panelScreen, "top")
    readonly property real bottomInset: ScreenBarLayout.reservation(panelScreen, "bottom")
    readonly property real outerMargin: M3Tokens.padding.large
    readonly property real topClearance: outerMargin + topInset
    readonly property real bottomClearance: outerMargin + bottomInset
    readonly property real leftClearance: outerMargin + (root.onLeft ? railInset : 0)
    readonly property real rightClearance: outerMargin + (root.onLeft ? 0 : railInset)

    readonly property real layoutHeight: height > 0 ? height : (panelScreen ? panelScreen.height : 0)
    readonly property real configuredBaseWidth: M3Tokens.dp(PersonalizationConfig.dashboardSidebarWidth)
    readonly property real sidebarWidth: Math.round(Math.min(configuredBaseWidth, Math.max(0, width - leftClearance - rightClearance)))
    property real _availableHeightValue: 0
    readonly property real availableTotalHeight: _availableHeightValue

    function refreshAvailableHeight() {
        root._availableHeightValue = Math.max(0, layoutHeight - topClearance - bottomClearance);
    }
    function scheduleAvailableHeightRefresh() {
        Qt.callLater(root.refreshAvailableHeight);
    }
    onHeightChanged: root.scheduleAvailableHeightRefresh()
    onTopClearanceChanged: root.scheduleAvailableHeightRefresh()
    onBottomClearanceChanged: root.scheduleAvailableHeightRefresh()

    readonly property alias blurBackgroundItem: sheetFrame.blurItem
    readonly property var blurBackgroundItems: {
        if (root.framed)
            return sheetFrame.blurItem ? [sheetFrame.blurItem] : [];
        return unifiedIsland.blurItem ? [unifiedIsland.blurItem] : [];
    }

    property bool panelPresented: false
    property bool contentRetained: false
    readonly property var notificationList: notificationLoader.item
    readonly property var toolsPane: toolsLoader.item
    readonly property var weatherView: weatherLoader.item
    property bool presentationOpen: false
    readonly property real revealProgress: revealController.spatialProgress
    readonly property bool contentReady: true
    readonly property bool contentOperational: root.panelPresented && root.presentationOpen && root.presentationAllowed
    readonly property int instantiatedViewCount: (weatherLoader.item ? 1 : 0) + (notificationLoader.item ? 1 : 0) + (toolsLoader.item ? 1 : 0)
    readonly property real cardX: root.onLeft ? root.leftClearance : root.width - root.rightClearance - root.sidebarWidth

    function syncNotificationsState() {
        const activeInfo = root.contentOperational && root.isInfoView;
        if (activeInfo) {
            NotificationService.hideAllPopups();
            NotificationService.markAllRead();
            TimeService.refreshNow();
        }
    }
    onContentOperationalChanged: root.syncNotificationsState()
    onIsInfoViewChanged: root.syncNotificationsState()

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

    function beginClosing() {
        presentationOpen = false;
        if (panelPresented)
            return;
        if (!keepLoaded)
            contentRetained = false;
        root.presentationClosed();
    }

    function finishClosing() {
        if (requestedOpen)
            return;
        presentationOpen = false;
        panelPresented = false;
        if (!root.keepLoaded)
            contentRetained = false;
        root.presentationClosed();
    }

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented)
            return false;
        return sheetFrame.containsPoint(root, hostX, hostY);
    }

    function cycleTab(delta) {
        const views = SidebarPolicy.views(root.roleId);
        if (views.length === 0)
            return;
        const idx = Math.max(0, views.findIndex(v => v.id === root.activeView));
        const next = (idx + delta + views.length) % views.length;
        tabBar.selectTab(next, true);
    }

    Component.onCompleted: {
        root.activeView = root.requestedView;
        root.scheduleAvailableHeightRefresh();
        if (requestedOpen)
            preparePresentation();
    }

    onRequestedOpenChanged: {
        if (requestedOpen)
            preparePresentation();
        else
            beginClosing();
    }

    onPresentationAllowedChanged: {
        if (presentationAllowed)
            startPresentation();
    }

    onKeepLoadedChanged: {
        if (!root.keepLoaded && !requestedOpen && !root.panelPresented)
            root.contentRetained = false;
    }

    Shortcut {
        sequence: "Ctrl+PgDown"
        context: Qt.WindowShortcut
        enabled: root.contentOperational
        onActivated: root.cycleTab(1)
    }

    Shortcut {
        sequence: "Ctrl+PgUp"
        context: Qt.WindowShortcut
        enabled: root.contentOperational
        onActivated: root.cycleTab(-1)
    }

    M3.RevealContainer {
        id: revealController
        controllerOnly: true
        open: root.presentationOpen
        originEdge: root.originEdge
        revealMode: "grow"
        speed: M3Motion.normal
        onClosed: {
            if (!root.presentationOpen && root.panelPresented)
                root.finishClosing();
        }
    }

    SidebarGrip {
        id: grip

        sheet: sheetFrame
        onLeft: root.onLeft
        presented: root.panelPresented
        operational: root.contentOperational
        exposure: revealController.visualOpacity
        onDismissRequested: WidgetState.setSidebarOpen(root.roleId, false)
    }

    SidebarSheetFrame {
        id: sheetFrame
        presentDepth: root.panelPresented && revealController.open
        pull: grip.fraction
        active: root.panelPresented
        framed: root.framed
        originEdge: root.originEdge
        revealProgress: root.revealProgress
        spatialProgress: revealController.visualProgress
        effectsProgress: revealController.visualOpacity * grip.strength
        uiScale: Math.max(0.5, Math.min(1, root.sidebarWidth / M3Tokens.dp(272)))
        contentPadding: 0
        blurEnabled: PersonalizationConfig.sidebarBlurEnabled
        x: root.cardX + grip.offset
        y: root.topClearance
        width: root.sidebarWidth
        height: root.availableTotalHeight
        layer.enabled: root.panelPresented && visible && localEffects > 0.01 && localEffects < 0.98
            && M3Motion.defocusScale > 0 && PersonalizationConfig.shellBlurEnabled
            && PersonalizationConfig.sidebarBlurEnabled && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: TransitionBlur { progress: sheetFrame.localEffects }

        // Single unified floating island when frameless (tabs + body share one surface & blur)
        FloatingIsland {
            id: unifiedIsland
            z: 0
            anchors.fill: parent
            visible: !root.framed
            active: !root.framed && root.panelPresented
            originEdge: root.originEdge
            staggerIndex: 0
            revealProgress: root.revealProgress
            // The sheet already transforms the entire subtree, including this
            // backing surface. A second transform makes it lag behind the text.
            spatialProgress: 1
            effectsProgress: 1
            islandRadius: M3Tokens.shape.extraLarge
            blurEnabled: PersonalizationConfig.sidebarBlurEnabled && !sheetFrame.lifted && sheetFrame.localEffects >= 0.98
                && Math.abs(1 - sheetFrame.localSpatial) < 0.03
        }

        // 1. Active tab body (Weather rises full-bleed behind the translucent tab row)
        PageDepth {
            id: viewHost
            z: 1
            anchors.fill: parent
            enabled: root.contentOperational
            strength: 0.72
            motionEnabled: root.contentOperational && revealController.settled && !grip.tracking && !grip.distance
            onMixChanged: if (mix === 1) root.retiringView = ""

            // --- Notifications ---
            PageSlice {
                id: notifPaneWrap
                anchors.fill: parent
                anchors.topMargin: tabBar.height
                portion: root.ink("info")
                fromEnd: root.activeView === "info" ? viewHost.forward : !viewHost.forward
                enabled: root.isInfoView && root.requestedView === "info"
                visible: portion > 0

                Loader {
                    id: notificationLoader
                    anchors.fill: parent
                    anchors.topMargin: M3Tokens.padding.medium
                    anchors.leftMargin: M3Tokens.padding.large
                    anchors.rightMargin: M3Tokens.padding.large
                    anchors.bottomMargin: M3Tokens.padding.large
                    active: root.contentRetained && root.isInfoView || root.retains("info")
                    sourceComponent: notificationListComponent
                }
            }

            // --- Tools (Planner / Pomodoro / Stopwatch) ---
            PageSlice {
                id: toolsPaneWrap
                anchors.fill: parent
                anchors.topMargin: tabBar.height
                portion: root.ink("tools")
                fromEnd: root.activeView === "tools" ? viewHost.forward : !viewHost.forward
                enabled: root.isToolsView && root.requestedView === "tools"
                visible: portion > 0

                Loader {
                    id: toolsLoader
                    anchors.fill: parent
                    active: root.contentRetained && root.isToolsView || root.retains("tools")
                    sourceComponent: toolsPaneComponent
                }
            }

            // --- Weather (full-bleed sky canvas masked once to exact outer container radius) ---
            PageSlice {
                id: weatherPaneWrap
                anchors.fill: parent
                portion: root.ink("weather")
                fromEnd: root.activeView === "weather" ? viewHost.forward : !viewHost.forward
                enabled: root.isWeatherView && root.requestedView === "weather"
                visible: portion > 0

                Item {
                    id: weatherMaskWrap
                    anchors.fill: parent
                    layer.enabled: root.panelPresented && weatherPaneWrap.visible && weatherLoader.item !== null
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: weatherMaskWrap.width
                            height: weatherMaskWrap.height
                            radius: root.framed ? sheetFrame.sheetRadius : unifiedIsland.islandRadius
                            antialiasing: true
                        }
                    }

                    Loader {
                        id: weatherLoader
                        anchors.fill: parent
                        // Keep a preloaded sky alive across the handoff. mix
                        // changes before the new active view is committed.
                        active: root.contentRetained && root.isWeatherView || root.retains("weather")
                            || (viewHost.canTurn && root.requestedView === "weather"
                                && (!root.retiringView || root.retiringView === root.activeView))
                        asynchronous: true
                        source: "weather/WeatherView.qml"
                        onLoaded: {
                            // Inject the preview source before activating the live lease.
                            item.embedded = true;
                            item.topChromeInset = Qt.binding(() => tabBar.height);
                            item.weatherSourceOverride = Qt.binding(() => root.weatherSourceOverride);
                            item.foreground = Qt.binding(() => root.panelPresented && root.isWeatherView);
                            item.presentationActive = Qt.binding(() => root.panelPresented && root.isWeatherView);
                        }
                    }

                    Loader {
                        anchors.centerIn: parent
                        active: root.contentOperational && weatherLoader.status === Loader.Loading
                        sourceComponent: M3.LoadingIndicator {
                            accessibleName: I18n.tr("Loading…")
                        }
                    }

                    M3.Label {
                        anchors.centerIn: parent
                        width: parent.width - M3Tokens.padding.large * 2
                        visible: weatherLoader.status === Loader.Error
                        role: "titleMedium"
                        text: I18n.tr("Weather unavailable")
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        // 2. Seamless M3 Primary Tabs overlaid flush at the top of the shared container
        DashboardSidebarContent {
            id: tabBar
            z: 2
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: M3Tokens.dp(56)
            roleId: root.roleId
            screenName: root.panelScreen ? root.panelScreen.name : ""
            foreground: root.contentOperational
            bodyFocusTarget: root.isInfoView ? root.notificationList?.firstFocusItem ?? null
                : root.isToolsView ? root.toolsPane?.firstFocusItem ?? null
                : root.weatherView?.firstFocusItem ?? null
            overlayMode: root.isWeatherView && weatherLoader.item !== null
            overlayInk: weatherLoader.item ? weatherLoader.item.headerInk : M3Tokens.color.m3primary
            overlayInkMuted: weatherLoader.item ? weatherLoader.item.headerInkMuted : M3Tokens.color.m3onSurfaceVariant
        }
    }

    Component {
        id: notificationListComponent
        NotificationList {
            anchors.fill: parent
            foreground: root.panelPresented && root.isInfoView
        }
    }

    Component {
        id: toolsPaneComponent
        ToolsPane {
            anchors.fill: parent
            active: root.contentOperational && root.isToolsView
            presentationActive: root.panelPresented && root.isToolsView
        }
    }

}
