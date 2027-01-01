import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3

// Translucent M3 Expressive adaptive List-Detail shell (Caelestia Nexus aesthetic
// + official M3 layout.md breakpoints):
// - Compact (< 600dp): single pane, 16dp margin, single tonal back arrow
// - Medium (600-839dp): single pane, 24dp margin, single tonal back arrow
// - Expanded (840-1199dp): two panes, 24dp margin, 280-360dp nav pane
// - Large+ (>= 1200dp): two panes, 24dp margin, 320-412dp nav pane
// Back navigation injects cleanly into NexusPageBase's single header (never a
// duplicate top app bar); page switches use parallel async incubation and
// non-bouncy Standard motion per M3 transitions.md.
FloatingWindow {
    id: root

    property bool _wasShown: false
    property int currentPage: 0
    property int _lastPage: 0
    property real _animOffset: 0
    property bool _switchingPage: false
    property bool compactShowDetail: false
    property real _detailProgress: 0
    property string pendingPageSection: ""
    property var _history: []
    property int _historyIndex: -1
    readonly property bool detailActive: !root.isSinglePane || root.compactShowDetail

    readonly property bool isCompactBreakpoint: root.width < M3Tokens.dp(600)
    readonly property bool isSinglePane: root.width < M3Tokens.dp(840)
    readonly property real paneMargin: root.isCompactBreakpoint ? M3Tokens.padding.large : M3Tokens.padding.extraLarge
    // Continuous monotonic curve (840dp -> 280dp, 1200dp -> 336dp, >=1472dp -> 412dp).
    readonly property real navPaneWidth: Math.max(
        M3Tokens.dp(280),
        Math.min(M3Tokens.dp(412), Math.round(root.width * 0.28))
    )

    readonly property var pages: SpotlightCatalog.routes.filter(
        entry => entry.path.length === 1
            && (!entry.pluginId || (StateProjection.isEnabledUnit(entry.pluginId) && PluginRegistry.dependenciesReady(entry.pluginId)))
            && (entry.pluginCategory !== "compositor" || entry.pluginDomain === CompositorDriver.sessionCompositor)
    ).map(entry => Object.assign({}, entry, {
        title: SpotlightCatalog.title(entry.id),
        sourceTitle: entry.title,
        description: SpotlightCatalog.description(entry.id)
    }))

    readonly property var searchEntries: navPane.searchActive ? SpotlightCatalog.settings.filter(
        entry => (!entry.pluginId || (StateProjection.isEnabledUnit(entry.pluginId) && PluginRegistry.dependenciesReady(entry.pluginId)))
            && (entry.pluginCategory !== "compositor" || entry.pluginDomain === CompositorDriver.sessionCompositor)
    ) : []

    readonly property string currentRouteId: pages && pages[currentPage] ? pages[currentPage].id : ""
    readonly property var currentPageItem: pageLoader.ready ? pageLoader.item : null
    // A loaded page that renders its own NexusPageBase title owns the header;
    // the interim route-title shim hides.
    readonly property bool pageRendersTitle: pageLoader.item && pageLoader.item.rendersPageTitle === true
        && (pageLoader.ready || fadeOutAnim.running)

    onPagesChanged: {
        if (!root._wasShown)
            return;
        // A hot reload may shift an index without changing the desired page.
        const wanted = root._history[root._historyIndex];
        const same = pages.findIndex(page => page.id === wanted);
        if (same >= 0)
            currentPage = same;
        else if (currentPage >= pages.length)
            currentPage = Math.max(0, pages.length - 1);

        if (same < 0 && wanted) {
            root.closeChildWindows();
            root.pendingPageSection = "";
            root.searchLeaf = null;
            SettingsSearch.cancelSearch();
        }
        if (!pages.length) {
            root._setCompactDetail(false, false);
            root.updatePageSource();
        } else if (root.detailActive) {
            root.rememberPage(root.currentRouteId);
            root.updatePageSource();
        } else if (pageLoader.route && (same < 0 || pageLoader.source.toString() !== root.pageSource(root.currentPage).toString())) {
            // Discard a hidden, removed plugin without waking its replacement.
            pageLoader.route = "";
            pageLoader.owner = "";
            pageLoader.source = "";
        }
        root._lastPage = root.currentPage;
    }

    function rememberPage(id) {
        if (!id || root._history[root._historyIndex] === id)
            return;
        root._history = root._history.slice(0, root._historyIndex + 1).concat([id]).slice(-32);
        root._historyIndex = root._history.length - 1;
    }

    function navigateHistory(delta) {
        // Subpages and the compact list retain their own back semantics.
        if (delta < 0 && root.goBack())
            return true;
        for (let i = root._historyIndex + delta; i >= 0 && i < root._history.length; i += delta) {
            const index = root.pages.findIndex(page => page.id === root._history[i]);
            if (index < 0 || index === root.currentPage)
                continue;
            root._historyIndex = i;
            return root.selectPage(index);
        }
        if (delta > 0 && !root.detailActive && root._historyIndex >= 0)
            return root.selectPage(root.currentPage);
        return false;
    }

    function _setCompactDetail(show, animate) {
        const target = show ? 1 : 0;
        if (show && root.isSinglePane && !root.compactShowDetail)
            focusBoundary.forceActiveFocus(Qt.OtherFocusReason);
        root.compactShowDetail = show;
        paneSlideAnim.stop();
        if (!root.isSinglePane || !animate || !root._wasShown || !M3Motion.enabled || M3Motion.reducedMotion) {
            root._detailProgress = target;
            return;
        }
        paneSlideAnim.from = root._detailProgress;
        paneSlideAnim.to = target;
        paneSlideAnim.restart();
    }

    onIsSinglePaneChanged: {
        if (!root._wasShown)
            return;
        // Resize without moving a focused search field off screen.
        root._setCompactDetail(root.isSinglePane && !navPane.searchFocused && root._historyIndex >= 0, false);
        if (!root.isSinglePane) {
            root.rememberPage(root.currentRouteId);
            root.updatePageSource();
        }
    }

    property int searchRequestSerial: -1
    property var searchLeaf: null
    readonly property var searchPageAnchor: pageSearchAnchor

    function prepareSearchTarget(entry, serial) {
        if (!entry || !entry.path || entry.path.length === 0)
            return;
        searchRequestSerial = serial;
        const wasApplying = SettingsSearch.applyingSearch;
        SettingsSearch.applyingSearch = true;
        try {
            if (root.openPage(entry.path[0]))
                root.advanceSearchTarget(entry, serial);
        } finally {
            SettingsSearch.applyingSearch = wasApplying;
        }
    }

    function advanceSearchTarget(entry, serial) {
        if (searchRequestSerial !== serial)
            return "cancelled";
        if (!entry || !entry.path || !pages || !pages[currentPage] || pages[currentPage].id !== entry.path[0])
            return "cancelled";
        if (pageLoader.failed)
            return "cancelled";
        if (!pageLoader.ready || !pageLoader.item || pageLoader.route !== entry.path[0])
            return "loading";
        const page = pageLoader.item;
        const state = typeof page.openSearchPath === "function" ? page.openSearchPath(entry.path.slice(1), serial) : "ready";
        searchLeaf = page.searchLeaf || page;
        return state;
    }

    function handleSearchActivation(entry) {
        if (!entry)
            return;
        if (entry.anchor) {
            SettingsSearch.cancelSearch();
            SettingsSearch.searchError = "";
            SettingsSearch.beginSearch(entry);
            root.prepareSearchTarget(entry, SettingsSearch.searchSerial);
            SettingsSearch.retrySearch();
        } else {
            root.openPage(entry.id);
        }
    }

    function showNavigation() {
        if (SettingsSearch.searchTarget)
            SettingsSearch.cancelSearch();
        root._setCompactDetail(false, true);
        navPane.focusSelection();
    }

    function goBack() {
        if (!root.detailActive)
            return false;
        if (pageLoader.ready && pageLoader.item && typeof pageLoader.item.handleBack === "function" && pageLoader.item.handleBack())
            return true;
        if (root.isSinglePane && root.compactShowDetail) {
            root.showNavigation();
            return true;
        }
        return false;
    }

    SettingsSearchAnchor {
        id: pageSearchAnchor
        registerAnchor: false
        anchorId: "page"
        target: root.searchLeaf
        wholePage: true
    }

    signal popoutClosed

    function updatePageSource() {
        const page = root.pages[root.currentPage];
        pageLoader.route = page ? String(page.id || "") : "";
        pageLoader.owner = page ? String(page.pluginId || "") : "";
        const target = root.pageSource(root.currentPage);
        if (pageLoader.source.toString() !== target.toString())
            pageLoader.source = target;
    }

    function showWindow() {
        fadeOutAnim.stop();
        switchAnim.stop();
        paneSlideAnim.stop();
        pageContainer.reset();
        root._switchingPage = false;
        pageLoader.holdPresentation = false;
        pageContainer.opacity = 1;
        pageSlideTranslate.y = 0;
        if (!root._wasShown)
            root._setCompactDetail(root.isSinglePane && root._historyIndex >= 0, false);
        root._detailProgress = root.isSinglePane && root.compactShowDetail ? 1 : 0;
        if (root.detailActive) {
            root.rememberPage(root.currentRouteId);
            root.updatePageSource();
            root.applyPendingPageSection();
        }
        root._lastPage = root.currentPage;
        root._wasShown = true;
        root.visible = true;
    }

    function hideWindow() {
        if (root.visible) {
            fadeOutAnim.stop();
            switchAnim.stop();
            root._switchingPage = false;
            pageLoader.holdPresentation = false;
            root.closeChildWindows();
            root.visible = false;
        }
    }

    function _maybeStartFadeIn() {
        if (!root._switchingPage || pageLoader.holdPresentation || fadeOutAnim.running || (!pageLoader.ready && !pageLoader.failed))
            return;
        root._switchingPage = false;
        pageSlideTranslate.y = root._animOffset;
        switchAnim.restart();
        if (!paneSlideAnim.running)
            pageContainer.arrive(root._animOffset);
    }

    function toggleWindow() {
        if (root.visible)
            root.hideWindow();
        else
            root.showWindow();
    }

    function pageSource(index) {
        if (index < 0 || index >= pages.length)
            return "";

        if (pages[index].sourceUrl !== undefined)
            return pages[index].sourceUrl;

        return Qt.resolvedUrl("SchemaSettingsPage.qml");
    }

    function knowsPage(pageId) {
        if (!pageId)
            return false;
        for (let index = 0; index < pages.length; ++index) {
            const p = pages[index];
            if (p.id === pageId || (p.aliases && p.aliases.includes(pageId)))
                return true;
        }
        const targetRoute = SpotlightCatalog.route(pageId) || SpotlightCatalog.setting(pageId);
        if (!targetRoute || !targetRoute.path || targetRoute.path.length === 0)
            return pageId === "general";
        const topId = targetRoute.path[0];
        for (let index = 0; index < pages.length; ++index) {
            if (pages[index].id === topId)
                return true;
        }
        return false;
    }

    function openPage(pageId, section) {
        if (!pageId)
            return false;

        for (let index = 0; index < pages.length; ++index) {
            const p = pages[index];
            if (p.id === pageId || (p.aliases && p.aliases.includes(pageId)))
                return root.selectPage(index, section);
        }

        const targetRoute = SpotlightCatalog.route(pageId) || SpotlightCatalog.setting(pageId);
        if (targetRoute && targetRoute.path && targetRoute.path.length > 0) {
            const topId = targetRoute.path[0];
            for (let index = 0; index < pages.length; ++index) {
                if (pages[index].id === topId) {
                    const nested = !targetRoute.anchor && targetRoute.path.length > 1 ? targetRoute.path[1] : "";
                    return root.selectPage(index, section || nested);
                }
            }
        }

        if (pageId === "general")
            return root.selectPage(pages.findIndex(p => p.id === "bar"), section);
        return false;
    }

    function selectPage(index, section) {
        const next = root.pages[index];
        if (!next)
            return false;
        if (!SettingsSearch.applyingSearch) {
            if (SettingsSearch.searchTarget)
                SettingsSearch.cancelSearch();
            SettingsSearch.searchError = "";
        }
        const changing = pageLoader.route !== next.id;
        const animate = changing && root.visible && root._wasShown && root.detailActive
            && pageLoader.item && M3Motion.enabled && !M3Motion.reducedMotion;
        if (changing) {
            root.closeChildWindows();
            root.searchLeaf = null;
        }
        root.pendingPageSection = section || "";
        root.currentPage = index;
        root.rememberPage(next.id);
        if (root.isSinglePane && !root.compactShowDetail)
            root._setCompactDetail(true, true);
        if (!root._wasShown)
            return true;

        if (animate) {
            fadeOutAnim.stop();
            switchAnim.stop();
            root._animOffset = M3Tokens.spacing.large * (root.currentPage > root._lastPage ? 1 : -1);
            root._switchingPage = true;
            pageLoader.holdPresentation = true;
        } else if (changing) {
            fadeOutAnim.stop();
            switchAnim.stop();
            pageContainer.reset();
            root._switchingPage = false;
            pageLoader.holdPresentation = false;
            pageContainer.opacity = 1;
            pageSlideTranslate.y = 0;
        }
        root.updatePageSource();
        if (animate) {
            fadeOutAnim.restart();
            if (!paneSlideAnim.running)
                pageContainer.depart(root._animOffset);
        }
        root._lastPage = root.currentPage;
        root.applyPendingPageSection();
        SettingsSearch.retrySearch();
        return true;
    }

    function openPageSection(pageId, section) {
        return root.openPage(pageId, section);
    }

    function applyPendingPageSection() {
        if (!root.pendingPageSection || !pageLoader.ready || !pageLoader.item || pageLoader.route !== root.currentRouteId)
            return;
        const section = root.pendingPageSection;
        root.pendingPageSection = "";
        if (typeof pageLoader.item.openSection === "function")
            pageLoader.item.openSection(section);
    }

    function closeChildWindows() {
        const page = pageLoader.item;
        if (page && typeof page.closeChildWindows === "function")
            page.closeChildWindows();
    }

    visible: false
    // Focused by name through ToplevelManager — SettingsBackend.focusWindow()
    // matches this exact title; keep it stable.
    title: "nyxuri-settings"
    // Floor kept inside implicit-size math: Quickshell 0.3.2 collapses the
    // window to its floor when explicit min-size properties are assigned.
    readonly property int screenHeight: root.screen && root.screen.height > 0 ? root.screen.height : 900
    readonly property int screenWidth: root.screen && root.screen.width > 0 ? root.screen.width : 1600
    implicitHeight: Math.min(Math.max(1, root.screenHeight - M3Tokens.padding.large * 2),
        Math.max(M3Tokens.dp(500), Math.round(root.screenHeight * 0.7)))
    implicitWidth: Math.min(Math.max(1, root.screenWidth - M3Tokens.padding.large * 2),
        Math.max(M3Tokens.dp(800), Math.round(root.implicitHeight * (16 / 9))))
    color: "transparent"

    onVisibleChanged: {
        if (!root.visible && root._wasShown) {
            SettingsSearch.cancelSearch();
            root.closeChildWindows();
            root._setCompactDetail(false, false);
            root._wasShown = false;
            root.popoutClosed();
        }
    }

    Component.onDestruction: root.closeChildWindows()

    Rectangle {
        id: outerBackground

        anchors.fill: parent
        color: BlurService.backgroundColor(M3Tokens.color.m3surface)
    }

    CompositorBlurRegion {
        targetWindow: root
        backgroundItem: outerBackground
    }

    FocusScope {
        id: focusBoundary

        anchors.fill: parent
        focus: true

        Shortcut {
            sequence: "Ctrl+F"
            context: Qt.WindowShortcut
            enabled: root.visible && focusBoundary.activeFocus
            autoRepeat: false
            onActivated: {
                if (root.isSinglePane && root.compactShowDetail) {
                    if (SettingsSearch.searchTarget)
                        SettingsSearch.cancelSearch();
                    root._setCompactDetail(false, true);
                }
                navPane.focusSearch();
            }
        }

        Shortcut {
            sequence: "Alt+Left"
            context: Qt.WindowShortcut
            enabled: root.visible && focusBoundary.activeFocus
            autoRepeat: false
            onActivated: root.navigateHistory(-1)
        }

        Shortcut {
            sequence: "Alt+Right"
            context: Qt.WindowShortcut
            enabled: root.visible && focusBoundary.activeFocus
            autoRepeat: false
            onActivated: root.navigateHistory(1)
        }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
                if (navPane.searchActive) {
                    navPane.clearSearch();
                    event.accepted = true;
                    return;
                }
                if (root.goBack()) {
                    event.accepted = true;
                    return;
                }
            }
        }

        function releaseInputFocus(position) {
            const input = focusBoundary.Window.activeFocusItem;
            if (!(input instanceof TextInput) && !(input instanceof TextEdit))
                return;
            if (input.contains(input.mapFromItem(focusBoundary, position)))
                return;
            input.focus = false;
            focusBoundary.forceActiveFocus(Qt.MouseFocusReason);
        }

        MouseArea {
            anchors.fill: parent
            z: 1000
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                if (mouse.button === Qt.BackButton || mouse.button === Qt.ForwardButton) {
                    mouse.accepted = root.navigateHistory(mouse.button === Qt.BackButton ? -1 : 1);
                    return;
                }
                focusBoundary.releaseInputFocus(Qt.point(mouse.x, mouse.y));
                mouse.accepted = false;
            }
            onWheel: wheel => wheel.accepted = false
        }

        // Left nav zone: full height on m3surfaceContainerLow; edge-locked single-pane slide.
        Rectangle {
            id: navZone

            x: root.isSinglePane ? (-root._detailProgress * focusBoundary.width) : 0
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root.isSinglePane ? focusBoundary.width : (root.navPaneWidth + M3Tokens.padding.large * 2)
            opacity: root.isSinglePane ? (1 - root._detailProgress) : 1
            enabled: !root.isSinglePane || !root.compactShowDetail
            visible: enabled || root._detailProgress < 0.999
            color: M3Tokens.color.m3surfaceContainerLow

            Item {
                anchors.fill: parent
                z: 0

                DragHandler {
                    target: null
                    acceptedButtons: Qt.LeftButton
                    onActiveChanged: {
                        if (active)
                            root.startSystemMove();
                    }
                }
            }

            NexusNavPane {
                id: navPane

                z: 1
                anchors.fill: parent
                anchors.margins: root.isSinglePane ? root.paneMargin : M3Tokens.padding.large
                currentIndex: root.currentPage
                showActiveIndicator: !root.isSinglePane
                routes: root.pages
                searchEntries: root.searchEntries
                onRouteActivated: index => root.selectPage(index)
                onSearchEntryActivated: entry => root.handleSearchActivation(entry)
            }
        }

        // Right transparent detail canvas: edge-locked with navZone (navZone.x + navZone.width === detailPane.x).
        PageDepth {
            id: detailPane

            position: root.isSinglePane && paneSlideAnim.running ? 1 - root._detailProgress : 0

            x: root.isSinglePane ? ((1 - root._detailProgress) * focusBoundary.width) : navZone.width
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root.isSinglePane ? focusBoundary.width : Math.max(0, focusBoundary.width - navZone.width)
            opacity: root.isSinglePane ? root._detailProgress : 1
            enabled: root.detailActive
            visible: root.detailActive || root._detailProgress > 0.001

            Item {
                anchors.fill: parent
                anchors.margins: root.paneMargin

                // Invisible top drag band behind page content (leaves back buttons clickable).
                Item {
                    z: 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: M3Tokens.dp(44)

                    DragHandler {
                        target: null
                        acceptedButtons: Qt.LeftButton
                        onActiveChanged: {
                            if (active)
                                root.startSystemMove();
                        }
                    }
                }

                // The common, healthy path needs no alert components or tooltips.
                Loader {
                    id: statusBanners

                    readonly property var trippedUnits: pageLoader.presentationActive ? ShellStartupService.trippedUnitList() : []
                    active: pageLoader.presentationActive && (SettingsSearch.searchError !== ""
                        || ConfigService.degraded || ConfigService.diagnostics.length > 0 || ConfigService.writeFailed
                        || NotificationService.historyDegraded || NotificationService.historySaveFailed
                        || statusBanners.trippedUnits.length > 0 || (PluginRegistry.failedPlugins || []).length > 0)
                    z: 200
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: M3Tokens.spacing.medium

                    sourceComponent: ColumnLayout {
                        spacing: M3Tokens.spacing.small

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: SettingsSearch.searchError !== ""
                            tone: "error"
                            message: SettingsSearch.searchError
                        }

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: ConfigService.degraded
                            tone: "error"
                            message: I18n.tr("The configuration file could not be read; settings are running on defaults and changes are not being saved")
                            PopupToolTip {
                                extraVisibleCondition: configErrorHover.hovered
                                text: ConfigService.lastError
                            }
                            HoverHandler {
                                id: configErrorHover
                            }
                        }

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: !ConfigService.degraded && ConfigService.diagnostics.length > 0
                            tone: "warning"
                            message: {
                                if (ConfigService.diagnostics.length === 0)
                                    return "";
                                const first = ConfigService.diagnostics[0];
                                return (first.source ? first.source + ": " : "") + first.path + " — " + first.message;
                            }
                        }

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: ConfigService.writeFailed
                            tone: "error"
                            message: I18n.tr("The configuration file could not be written; changes will be lost on restart")
                            PopupToolTip {
                                extraVisibleCondition: configWriteErrorHover.hovered
                                text: ConfigService.writeError
                            }
                            HoverHandler {
                                id: configWriteErrorHover
                            }
                        }

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: NotificationService.historyDegraded
                            tone: "error"
                            message: I18n.tr("Notification history could not be read; it will be replaced on the next save")
                        }

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: NotificationService.historySaveFailed
                            tone: "error"
                            message: I18n.tr("Notification history could not be written; it will be lost on restart")
                        }

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: statusBanners.trippedUnits.length > 0
                            tone: "error"
                            message: I18n.tr("UI plugin circuit breaker tripped: %1").arg(statusBanners.trippedUnits.map(entry => entry.unit + " (" + entry.reason + ")").join(", "))
                        }

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: (PluginRegistry.failedPlugins || []).length > 0
                            tone: "warning"
                            message: I18n.tr("Plugin manifest rejected: %1").arg((PluginRegistry.failedPlugins || []).map(entry => entry.id).join(", "))
                        }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: M3Tokens.spacing.large

                    // Interim route-title shim for any legacy page without NexusPageBase.
                    Item {
                        Layout.fillWidth: true
                        visible: !root.pageRendersTitle
                        implicitHeight: root.pageRendersTitle ? 0 : Math.max(routeTitle.implicitHeight, compactBack.visible ? compactBack.implicitHeight : 0)

                        DragHandler {
                            target: null
                            acceptedButtons: Qt.LeftButton
                            onActiveChanged: {
                                if (active)
                                    root.startSystemMove();
                            }
                        }

                        M3.IconButton {
                            id: compactBack

                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.isSinglePane && root.compactShowDetail
                            size: "s"
                            variant: "tonal"
                            icon: "arrow_back"
                            accessibleName: I18n.tr("Go back")
                            onClicked: root.goBack()
                        }

                        StyledText {
                            id: routeTitle

                            anchors.left: compactBack.visible ? compactBack.right : parent.left
                            anchors.leftMargin: compactBack.visible ? M3Tokens.padding.medium : 0
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.pages && root.pages[root.currentPage] ? root.pages[root.currentPage].title : ""
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
                            font.weight: M3Tokens.type.emphasized.titleLarge.weight
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        PageDepth {
                            id: pageContainer
                            vertical: true

                            // The outgoing page is paint-only during its fade. Never
                            // let a click edit the previous route while loading.
                            enabled: pageLoader.ready || pageLoader.failed
                            visible: enabled || fadeOutAnim.running
                            anchors.fill: parent
                            transform: Translate {
                                id: pageSlideTranslate
                                y: 0
                            }

                            SettingsPageHost {
                                id: pageLoader

                                anchors.fill: parent
                                animationsEnabled: false
                                asynchronous: true

                                property var parentModal: root

                                presentationActive: root.visible && root.detailActive
                                onFailedChanged: {
                                    if (failed) {
                                        SettingsSearch.retrySearch();
                                        root._maybeStartFadeIn();
                                    }
                                }
                                onLoaded: {
                                    if (item && "parentModal" in item)
                                        item.parentModal = parentModal;

                                    const page = item;
                                    if (page && "presentationActive" in page)
                                        page.presentationActive = Qt.binding(function () {
                                            return pageLoader.presentationActive && pageLoader.ready && pageLoader.item === page;
                                        });
                                    if (page && "showCompactBack" in page)
                                        page.showCompactBack = Qt.binding(function () {
                                            return root.isSinglePane && root.compactShowDetail;
                                        });

                                    root.applyPendingPageSection();
                                    SettingsSearch.retrySearch();
                                    root._maybeStartFadeIn();
                                }
                            }

                            Connections {
                                function onNavigateRequested(pageId) {
                                    root.openPage(pageId);
                                }

                                function onCompactBackRequested() {
                                    if (root.isSinglePane)
                                        root.showNavigation();
                                }

                                target: pageLoader.item
                                ignoreUnknownSignals: true
                            }
                        }

                        // Keep the first frame cheap and the normal fade uninterrupted.
                        // A slow plugin gets feedback even while its container is faded.
                        Loader {
                            id: pageFeedback

                            readonly property bool waiting: pageLoader.presentationActive && pageLoader.source.toString().length > 0
                                && !pageLoader.ready && !pageLoader.failed
                            property bool delayed: false

                            anchors.centerIn: parent
                            active: waiting && delayed
                            onWaitingChanged: {
                                if (!waiting)
                                    delayed = false;
                            }

                            Timer {
                                interval: 250
                                running: pageFeedback.waiting
                                onTriggered: pageFeedback.delayed = true
                            }

                            sourceComponent: ColumnLayout {
                                spacing: M3Tokens.spacing.small

                                M3.LoadingIndicator {
                                    Layout.alignment: Qt.AlignHCenter
                                    accessibleName: I18n.tr("Loading")
                                }

                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: I18n.tr("Loading…")
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                    color: M3Tokens.color.m3onSurfaceVariant
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    M3.EffectsAnim {
        id: paneSlideAnim
        speed: M3Motion.fast
        target: root
        property: "_detailProgress"
    }

    M3.EffectsAnim {
        id: fadeOutAnim
        speed: M3Motion.fast
        target: pageContainer
        property: "opacity"
        to: 0
        onFinished: {
            pageContainer.reset();
            pageLoader.holdPresentation = false;
            root.updatePageSource();
            root._maybeStartFadeIn();
        }
    }

    ParallelAnimation {
        id: switchAnim

        M3.EffectsAnim {
            speed: M3Motion.fast
            target: pageContainer
            property: "opacity"
            to: 1
        }

        M3.SpatialAnim {
            schemeOverride: "standard"
            speed: M3Motion.fast
            target: pageSlideTranslate
            property: "y"
            to: 0
        }
    }
}
