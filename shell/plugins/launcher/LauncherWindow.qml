import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Controls.Material
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.ui
import "../../commons/SpotlightCommands.js" as Commands
import qs.commons.i18n
import qs.ui.m3 as M3

PanelWindow {
    id: root

    visible: false
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "nyxuri-shell-spotlight"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    Material.theme: Appearance.m3colors.darkmode ? Material.Dark : Material.Light
    Material.accent: M3Tokens.color.m3primary

    property var pendingSearchActivation: null
    property bool queryUpdating: false
    property bool commandSelectionExplicit: false
    property string pendingWebUrl: ""
    property string windowPhase: "hidden"
    property bool closeAfterDrag: false
    // Keep delegates/previews alive through the entire exit animation and cleanup.
    // The window and IPC host stay resident; only the heavy results subtree dies.
    property bool resultsRetained: false
    onResultsRetainedChanged: {
        if (!resultsRetained) {
            appProvider.release();
            wallpaperProvider.release();
            searchProvider.release();
        }
    }
    readonly property var resultsPanel: resultsLoader.item
    readonly property bool resultsLoaded: resultsLoader.item !== null
    // Component-root properties shadow outer ids; inject the existing style object.
    readonly property alias launcherStyle: style
    readonly property string mode: session.viewMode
    readonly property string appsLayout: session.appsLayout
    // Keep the content query while the input is used for a slash command.
    property string contentQuery: ""
    property bool modeRailExpanded: false
    property int modeFocusIndex: -1
    property alias query: session.query
    property bool controlHeld: false
    property bool quickKeys: false
    property int selectedResultIndex: -1
    property string selectedResultId: ""

    property real windowProgress: 0
    property real railProgress: 0
    property real webProgress: 0
    property real _windowAnimationTarget: 0
    property real _railAnimationTarget: 0
    property real _webAnimationTarget: 0

    onWebProgressChanged: spotlightBlur.publish()

    readonly property bool calculating: mode === "calculator" || (mode === "search" && !session.literalQuery && query.startsWith("="))
    readonly property var activeResults: {
        if (session.slashDraft || mode === "commands") return commandProvider.results;
        if (calculating) return calculator.results;
        if (["search", "settings", "actions"].includes(mode)) return searchProvider.results;
        if (mode === "apps") return appProvider.results;
        if (mode === "wallpapers") return wallpaperProvider.results;
        if (mode === "files") return fileProvider.results;
        return [];
    }
    readonly property bool spotlightModalActive: fileProvider.reviewOpen || (resultsPanel ? resultsPanel.modalActive : false)
    readonly property bool wallpaperMode: mode === "wallpapers"
    readonly property bool appGridMode: mode === "apps" && session.appsLayout === "grid"
    readonly property bool showing: windowPhase !== "hidden" && root.visible
    readonly property bool windowActive: searchBar.Window.active
    readonly property bool searchHasFocus: searchBar.inputActiveFocus
    readonly property real searchMainLeft: searchBar.mainLeft
    readonly property real searchMainRight: searchBar.mainRight
    readonly property real searchRequestedWidth: searchBar.requestedMainWidth
    readonly property real webPressDepth: searchBar.pressDepth
    readonly property real webPressScaleX: searchBar.pressScaleX
    readonly property real webPressScaleY: searchBar.pressScaleY
    readonly property real searchShadowBlur: searchBar.pressShadowBlur
    readonly property real searchShadowVerticalOffset: searchBar.pressShadowVerticalOffset
    readonly property real resultsPanelWidth: (resultsPanel ? resultsPanel.width : 0)
    readonly property real resultsPanelHeight: (resultsPanel ? resultsPanel.height : 0)
    readonly property int wallpaperGridColumns: (resultsPanel ? resultsPanel.wallpaperColumnCount : 1)
    readonly property real wallpaperPreviewWidth: (resultsPanel ? resultsPanel.wallpaperPreviewWidth : 0)
    readonly property int blurRegionCount: spotlightBlur.regionObjects.length

    // The source stays mapped during a platform drag; let the pointer reach
    // the Dock's separate layer surface outside the launcher card.
    mask: Region {
        x: LauncherState.externalDragActive ? spotlightRoot.x : 0
        y: LauncherState.externalDragActive ? spotlightRoot.y : 0
        width: LauncherState.externalDragActive ? spotlightRoot.width : root.width
        height: LauncherState.externalDragActive ? spotlightRoot.height : root.height
    }

    Connections {
        target: LauncherState
        function onExternalDragActiveChanged() {
            if (LauncherState.externalDragActive)
                return;
            if (root.closeAfterDrag) {
                root.closeAfterDrag = false;
                root.requestClose();
            } else {
                root.focusSpotlight();
            }
        }
    }

    SpotlightSessionController {
        id: session
        onCommandRejected: searchBar.flashError()
        onBaseNavigationRequested: mode => {
            if (!root.showing || root.windowPhase === "closing")
                return;
            Qt.callLater(() => {
                if (root.mode !== mode || session.slashDraft)
                    return;
                if (mode === "wallpapers")
                    wallpaperProvider.refresh();
            });
        }
        onContextRestored: {
            root.focusSpotlight();
        }
        onSelectionRestored: id => Qt.callLater(() => {
                root.selectedResultId = id;
                root.reconcileSelection();
            })
        onActionRequested: id => {
            if (id === "theme.light" || id === "theme.dark")
                ThemeService.setThemeMode(id === "theme.dark" ? "dark" : "light");
            else {
                const activation = {
                    provider: id === "clipboard.open" ? "clipboard-open" : id === "location.open" ? "map" : "settings-open"
                };
                if (root.windowPhase === "hidden")
                    root.executeSearchActivation(activation);
                else {
                    root.pendingSearchActivation = activation;
                    root.requestClose();
                }
            }
        }
    }
    SpotlightCommandProvider {
        id: commandProvider
        active: root.showing && (session.slashDraft || root.mode === "commands")
        slash: session.slashDraft
        query: session.slashDraft ? session.route.name : root.contentQuery
        sessionState: ({
                mode: session.baseMode,
                tool: session.tool
            })
    }

    SpotlightStyle {
        id: style
    }

    CalculatorBackend {
        id: calculator
        requested: root.showing && root.windowPhase !== "closing" && root.calculating
        query: root.mode === "calculator" ? root.query : root.query.slice(1)
    }

    SpotlightAppProvider {
        id: appProvider
        active: root.showing && root.windowPhase !== "closing" && !session.slashDraft && root.mode === "apps"
        query: active ? root.contentQuery : ""
        order: session.appsOrder
        limit: session.appsLayout === "grid" ? 120 : 50
    }

    SpotlightWallpaperProvider {
        id: wallpaperProvider
        active: root.showing && root.windowPhase !== "closing" && !session.slashDraft && root.mode === "wallpapers"
        query: active ? root.contentQuery : ""
    }

    SpotlightFileProvider {
        id: fileProvider
        onReviewOpenChanged: if (reviewOpen) root.quickKeys = false
        onReviewClosed: root.focusSpotlight()
        active: root.showing && root.windowPhase !== "closing" && !session.slashDraft && root.mode === "files"
        query: active ? root.contentQuery : ""
        onActivated: root.requestClose()
    }

    SpotlightSearchProvider {
        id: searchProvider
        active: root.showing && root.windowPhase !== "closing" && !session.slashDraft && !root.calculating && ["search", "settings", "actions"].includes(root.mode)
        filter: ["settings", "actions"].includes(root.mode) ? root.mode : ""
        query: active ? root.contentQuery : ""
        capacities: (resultsPanel ? resultsPanel.searchCapacities : ({
                    apps: 6,
                    wallpapers: 4
                }))
        retainedResultId: root.mode === "search" && !root.queryUpdating ? root.selectedResultId : ""
        onModeRequested: (mode, query) => {
            root.query = query;
            if (mode === "web")
                root.enterWeb();
            else
                root.setLocalMode(mode);
            root.setRailExpanded(false);
        }
        onCloseRequested: root.requestClose()
        onDeferredRequested: (provider, sourceId, query) => {
            root.pendingSearchActivation = {
                provider: provider,
                sourceId: sourceId,
                query: query
            };
            root.requestClose();
        }
    }

    function releaseControl(event) {
        root.controlHeld = event.key !== Qt.Key_Control && (event.modifiers & Qt.ControlModifier) !== 0;
        root.quickKeys = event.key !== Qt.Key_Alt && (event.modifiers & Qt.AltModifier) !== 0;
    }

    function normalizedMode(value) {
        const requested = String(value || "").toLowerCase();
        return requested === "search" || requested === "apps" || requested === "wallpapers" || requested === "files" || requested === "commands" ? requested : "";
    }

    function modeIndex(value) {
        if (value === "files")
            return 2;
        if (value === "wallpapers")
            return 1;
        return value === "apps" ? 0 : -1;
    }

    function modeForIndex(index) {
        return ["apps", "wallpapers", "files"][Math.max(0, Math.min(style.modeButtonCount - 1, index))];
    }

    function animateWindow(target) {
        root._windowAnimationTarget = target;
        windowAnimation.stop();
        windowAnimation.from = root.windowProgress;
        windowAnimation.to = target;
        windowAnimation.duration = Math.max(1, (target > root.windowProgress ? style.windowOpenDuration : style.windowCloseDuration) * Math.abs(target - root.windowProgress));
        windowAnimation.restart();
    }

    function animateRail(target) {
        root._railAnimationTarget = target;
        railAnimation.stop();
        railAnimation.from = root.railProgress;
        railAnimation.to = target;
        railAnimation.duration = Math.max(1, style.railDuration * Math.abs(target - root.railProgress));
        railAnimation.restart();
    }

    function animateWeb(target) {
        root._webAnimationTarget = target;
        webAnimation.stop();
        webAnimation.from = root.webProgress;
        webAnimation.to = target;
        webAnimation.duration = Math.max(1, style.webDuration * Math.abs(target - root.webProgress));
        webAnimation.restart();
    }

    function openSpotlight(requestedMode) {
        if (LauncherState.externalDragActive)
            return false;
        // Synchronous Loader creation restores geometry/delegates before focus.
        root.resultsRetained = true;
        root.pendingWebUrl = "";
        root.pendingSearchActivation = null;
        SpotlightSearchService.cancelActivation();
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            root.query = "";
        const localMode = normalizedMode(requestedMode || "search");
        if (localMode !== "")
            setLocalMode(localMode);
        else if (root.windowPhase === "hidden")
            setLocalMode("search");

        if (root.windowPhase === "open" || root.windowPhase === "opening") {
            root.focusSpotlight();
            return true;
        }

        if (!root.visible)
            root.visible = true;
        root.windowPhase = "opening";
        if (root.mode === "wallpapers")
            wallpaperProvider.refresh();
        root.animateWindow(1);
        root.focusSpotlight();
        return true;
    }

    function focusSpotlight() {
        if (!root.showing || root.spotlightModalActive || LauncherState.externalDragActive)
            return;
        Qt.callLater(() => {
            if (root.showing && !root.spotlightModalActive && !LauncherState.externalDragActive)
                searchBar.focusInput();
        });
    }

    function requestClose() {
        if (LauncherState.externalDragActive) {
            root.closeAfterDrag = true;
            return true;
        }
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return false;
        root.controlHeld = false;
        root.quickKeys = false;
        root.windowPhase = "closing";
        root.modeRailExpanded = false;
        root.modeFocusIndex = -1;
        root.animateRail(0);
        root.animateWindow(0);
        return true;
    }

    function toggleWindow() {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return root.openSpotlight();
        return root.requestClose();
    }

    function openWindow() {
        return root.openSpotlight();
    }

    function setRailExpanded(expanded) {
        if (root.modeRailExpanded === expanded && root._railAnimationTarget === (expanded ? 1 : 0))
            return;
        root.modeRailExpanded = expanded;
        if (!expanded)
            root.modeFocusIndex = -1;
        root.animateRail(expanded ? 1 : 0);
    }

    function setLocalMode(requestedMode) {
        if (LauncherState.externalDragActive)
            return false;
        const localMode = normalizedMode(requestedMode);
        if (!localMode)
            return false;
        session.switchMode(localMode, true);
        root.focusSpotlight();
        return true;
    }

    function runCommand(name) {
        if (LauncherState.externalDragActive)
            return "BUSY";
        const entry = Commands.exact(name);
        if (!entry || entry.kind === "override")
            return "INVALID_COMMAND";
        if (entry.kind === "mode") {
            root.openSpotlight(entry.value);
            return "OK";
        }
        if (entry.kind === "tool") {
            root.openSpotlight("search");
            session.activate(entry.id, "", false);
            root.setRailExpanded(false);
            root.focusSpotlight();
            return "OK";
        }
        return session.activate(entry.id, "", false) ? "OK" : "INVALID_COMMAND";
    }

    function executeSearchActivation(activation) {
        if (!activation)
            return;
        if (activation.provider === "clipboard-open") {
            if (ActionGateway.clipboardHost)
                ActionGateway.clipboardHost.open();
        } else if (activation.provider === "map") {
            ActionGateway.requestSettingsOpen("language-region.section.region-weather-location");
        } else if (activation.provider === "settings-open")
            ActionGateway.requestSettingsOpen();
        else if (activation.provider === "settings")
            ActionGateway.requestSettingsSearch(activation.sourceId);
        else if (activation.provider === "actions")
            SpotlightCatalog.execute(activation.sourceId);
        else if (activation.provider === "web")
            SpotlightSearchService.openUrl(SpotlightSearchService.searchUrl(activation.query, true));
    }

    function openWebMode() {
        if (!root.showing || root.windowPhase === "closing")
            root.openSpotlight("search");
        return root.enterWeb();
    }
    function enterWeb() {
        if (session.tool !== "web")
            session.enterTool("web", root.query, false);
        root.setRailExpanded(false);
        root.focusSpotlight();
        return true;
    }
    function exitWeb() {
        return session.tool === "web" && session.pop();
    }

    function moveModeFocus(delta) {
        if (!root.modeRailExpanded) {
            root.modeFocusIndex = Math.max(0, root.modeIndex(root.mode));
            root.setRailExpanded(true);
            return;
        }
        const current = root.modeFocusIndex < 0 ? 0 : root.modeFocusIndex;
        root.modeFocusIndex = (current + delta + style.modeButtonCount) % style.modeButtonCount;
    }

    function selectResult(index) {
        if (root.activeResults.length === 0 || index < 0) {
            root.selectedResultIndex = -1;
            root.selectedResultId = "";
            return false;
        }

        const bounded = Math.max(0, Math.min(root.activeResults.length - 1, index));
        const result = root.activeResults[bounded];
        root.selectedResultIndex = bounded;
        root.selectedResultId = result && result.id !== undefined ? String(result.id) : "";
        if (!session.applying && !session.slashDraft)
            session.rememberSelection(root.selectedResultId);
        return true;
    }

    function moveSelectionByOffset(offset) {
        if (session.slashDraft)
            root.commandSelectionExplicit = true;
        if (root.mode === "web" || root.activeResults.length === 0)
            return;
        const current = root.selectedResultIndex < 0 ? 0 : root.selectedResultIndex;
        if (!session.slashDraft && root.mode === "apps" && current + offset >= root.activeResults.length - 1)
            appProvider.loadMore(current + Math.abs(offset) + 2);
        if (!session.slashDraft && root.mode === "wallpapers" && wallpaperProvider.hasMore && current + offset >= root.activeResults.length - 1) {
            wallpaperProvider.loadMore(current + Math.abs(offset) + root.wallpaperGridColumns * 2);
        }
        root.selectResult(Math.max(0, Math.min(root.activeResults.length - 1, current + offset)));
    }

    function moveSelection(direction) {
        root.moveSelectionByOffset((resultsPanel ? resultsPanel.navigationStep(direction) : 0));
    }

    function reconcileSelection() {
        if (root.activeResults.length === 0) {
            root.selectResult(-1);
            return;
        }

        let restoredIndex = -1;
        if (root.selectedResultId !== "") {
            for (let index = 0; index < root.activeResults.length; index += 1) {
                const result = root.activeResults[index];
                if (result && String(result.id) === root.selectedResultId) {
                    restoredIndex = index;
                    break;
                }
            }
        }
        root.selectResult(restoredIndex >= 0 ? restoredIndex : 0);
    }

    function openWebQuery() {
        const value = String(root.query || "").trim();
        if (value === "")
            return false;
        if (root.windowPhase === "closing" || root.windowPhase === "hidden")
            return false;
        root.pendingWebUrl = SpotlightSearchService.searchUrl(value);
        return root.requestClose();
    }

    function activateResult(index) {
        if (LauncherState.externalDragActive || root.queryUpdating || root.windowPhase === "closing"
                || root.windowPhase === "hidden" || index < 0 || index >= root.activeResults.length)
            return false;
        if (!root.selectResult(index))
            return false;
        if (session.slashDraft)
            return session.activate(root.selectedResultId, session.route.arguments, true);
        return root.activateSelected();
    }

    function activateSelected() {
        if (root.windowPhase === "closing" || root.windowPhase === "hidden" || root.queryUpdating)
            return false;
        if (root.modeRailExpanded && root.modeFocusIndex >= 0) {
            root.setLocalMode(root.modeForIndex(root.modeFocusIndex));
            root.setRailExpanded(false);
            return true;
        }
        if (session.slashDraft)
            return root.commandSelectionExplicit && root.selectedResultId
                    ? session.activate(root.selectedResultId, session.route.arguments, true) : session.executeSlash();
        if (root.mode === "commands")
            return session.activate(root.selectedResultId, "", false);
        if (root.mode === "web")
            return root.openWebQuery();
        if (root.selectedResultIndex < 0)
            return false;

        if (root.calculating)
            return calculator.copyResult(root.selectedResultIndex) && root.requestClose();
        if (["search", "settings", "actions"].includes(root.mode))
            return searchProvider.activate(root.selectedResultId);
        if (root.mode === "apps") {
            if (appProvider.execute(root.selectedResultIndex)) {
                root.requestClose();
                return true;
            }
            return false;
        }
        if (root.mode === "files")
            return fileProvider.execute(root.selectedResultIndex, false);
        if (root.mode === "wallpapers")
            return wallpaperProvider.execute(root.selectedResultIndex);
        return false;
    }

    function modeButtonCenterX(index) {
        return searchBar.buttonCenterX(index);
    }

    function resultNavigationStep(direction) {
        return (resultsPanel ? resultsPanel.navigationStep(direction) : 0);
    }

    function webPressDepthAt(progress) {
        return searchBar.pressDepthForProgress(progress);
    }

    function webPressScaleXAt(progress) {
        return searchBar.pressScaleXForProgress(progress);
    }

    function webPressScaleYAt(progress) {
        return searchBar.pressScaleYForProgress(progress);
    }

    function webShadowBlurAt(progress) {
        return searchBar.shadowBlurForProgress(progress);
    }

    function webShadowVerticalOffsetAt(progress) {
        return searchBar.shadowVerticalOffsetForProgress(progress);
    }

    function handleEscape() {
        if (root.spotlightModalActive)
            return;
        if (root.modeRailExpanded || root.railProgress > 0.001) {
            root.setRailExpanded(false);
        } else if (session.tool || (root.mode === "commands" && session.state.parent)) {
            session.pop();
        } else if (root.query !== "") {
            root.query = "";
        } else {
            root.requestClose();
        }
    }

    function handleKey(event, fromSearch) {
        if (LauncherState.externalDragActive) {
            event.accepted = true;
            return;
        }
        if (root.spotlightModalActive)
            return;
        root.controlHeld = event.key === Qt.Key_Control || (event.modifiers & Qt.ControlModifier) !== 0;
        root.quickKeys = event.key === Qt.Key_Alt || (event.modifiers & Qt.AltModifier) !== 0;
        if (searchBar.inputComposing) {
            root.quickKeys = false;
            event.accepted = false;
            return;
        }
        const control = (event.modifiers & Qt.ControlModifier) !== 0;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;

        if (!fromSearch && event.key === Qt.Key_Backspace) {
            event.accepted = false;
            return;
        }
        if (control && event.key === Qt.Key_0) {
            root.setLocalMode("search");
            root.setRailExpanded(false);
            event.accepted = true;
            return;
        }
        if (control && event.key === Qt.Key_1) {
            root.setLocalMode("apps");
            root.setRailExpanded(false);
            event.accepted = true;
            return;
        }
        if (control && event.key === Qt.Key_2) {
            root.setLocalMode("wallpapers");
            root.setRailExpanded(false);
            event.accepted = true;
            return;
        }
        if (control && event.key === Qt.Key_3) {
            root.setLocalMode("files");
            root.setRailExpanded(false);
            event.accepted = true;
            return;
        }
        if (control && event.key === Qt.Key_K) {
            root.enterWeb();
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            root.moveModeFocus(event.key === Qt.Key_Backtab || shift ? -1 : 1);
            event.accepted = true;
            return;
        }
        if (fromSearch && !control && !shift && event.key === Qt.Key_Backspace && session.canBackspace({
            selection: searchBar.hasSelection,
            preedit: searchBar.inputComposing,
            modal: root.spotlightModalActive,
            repeat: event.isAutoRepeat,
            searchFocus: root.searchHasFocus
        })) {
            session.pop();
            event.accepted = true;
            return;
        }
        if (fromSearch && root.modeRailExpanded && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            root.moveModeFocus(event.key === Qt.Key_Left ? -1 : 1);
            event.accepted = true;
            return;
        }
        if (fromSearch && root.modeRailExpanded && event.text && event.text.charCodeAt(0) >= 32 && !control)
            root.setRailExpanded(false);
        if (event.key === Qt.Key_Escape) {
            root.handleEscape();
            event.accepted = true;
            return;
        }
        const modifiers = event.modifiers & ~Qt.KeypadModifier;
        if (!root.modeRailExpanded && modifiers === Qt.AltModifier && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            if (!event.isAutoRepeat)
                root.activateResult(event.key - Qt.Key_1);
            event.accepted = true;
            return;
        }
        if (root.mode === "files" && !session.slashDraft && modifiers === (Qt.ControlModifier | Qt.ShiftModifier)
                && event.key === Qt.Key_C && !root.modeRailExpanded && !root.queryUpdating) {
            if (!event.isAutoRepeat)
                fileProvider.copyPath(root.selectedResultIndex);
            event.accepted = true;
            return;
        }
        const plainArrow = event.modifiers === Qt.NoModifier || event.modifiers === Qt.KeypadModifier;
        if (plainArrow && !root.modeRailExpanded && resultsPanel && (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown)) {
            root.moveSelectionByOffset((event.key === Qt.Key_PageUp ? -1 : 1) * resultsPanel.pageSize);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Up && plainArrow) {
            root.moveSelection(-1);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Down && plainArrow) {
            root.moveSelection(1);
            event.accepted = true;
            return;
        }
        if (root.mode === "search" && !root.modeRailExpanded && plainArrow && resultsPanel && resultsPanel.searchHorizontalSelection && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            root.selectResult(resultsPanel.searchNavigationIndex(event.key === Qt.Key_Left ? "left" : "right"));
            event.accepted = true;
            return;
        }
        const gridNavigation = !session.slashDraft && (root.mode === "wallpapers" || (resultsPanel && resultsPanel.appGridActive)) && plainArrow;
        if (gridNavigation && event.key === Qt.Key_Left) {
            root.moveSelectionByOffset(-1);
            event.accepted = true;
            return;
        }
        if (gridNavigation && event.key === Qt.Key_Right) {
            root.moveSelectionByOffset(1);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.mode === "files" && !session.slashDraft && modifiers === Qt.ControlModifier && !root.modeRailExpanded && !root.queryUpdating) {
                if (!event.isAutoRepeat)
                    fileProvider.execute(root.selectedResultIndex, true);
            } else if (modifiers === Qt.NoModifier) {
                if (!event.isAutoRepeat)
                    root.activateSelected();
            }
            event.accepted = true;
        }
    }

    function syncContentQuery() {
        if (!session.slashDraft)
            root.contentQuery = root.query;
        root.selectedResultId = "";
        root.selectedResultIndex = -1;
        root.queryUpdating = false;
        root.reconcileSelection();
    }

    onQueryChanged: {
        root.commandSelectionExplicit = false;
        root.queryUpdating = true;
        // Let the session route settle before forwarding input to providers.
        Qt.callLater(root.syncContentQuery);
    }
    onActiveResultsChanged: {
        if (!root.queryUpdating)
            root.reconcileSelection();
    }

    M3.SpatialAnim {
        id: windowAnimation

        target: root
        property: "windowProgress"
        speed: M3Motion.normal
        exiting: root._windowAnimationTarget < 1

        onFinished: {
            if (root._windowAnimationTarget >= 1) {
                root.windowProgress = 1;
                root.windowPhase = "open";
                root.focusSpotlight();
                return;
            }
            root.windowProgress = 0;
            root.windowPhase = "hidden";
            root.visible = false;
            if (root.pendingWebUrl !== "") {
                const url = root.pendingWebUrl;
                root.pendingWebUrl = "";
                SpotlightSearchService.openUrl(url);
            }
            const activation = root.pendingSearchActivation;
            root.pendingSearchActivation = null;
            root.query = "";
            session.reset("search");
            root.selectedResultIndex = -1;
            root.selectedResultId = "";
            root.modeRailExpanded = false;
            root.modeFocusIndex = -1;
            root.railProgress = 0;
            root.webProgress = 0;
            root.executeSearchActivation(activation);
            // An activation may have reopened the window. Never unload that session.
            if (root.windowPhase === "hidden")
                root.resultsRetained = false;
        }
    }

    M3.SpatialAnim {
        id: railAnimation

        target: root
        property: "railProgress"
        speed: M3Motion.fast
        schemeOverride: "standard"
    }

    M3.SpatialAnim {
        id: webAnimation

        target: root
        property: "webProgress"
        speed: M3Motion.fast
        onFinished: {
            if (root._webAnimationTarget === 0 && session.visiblePills.length) {
                searchBar.commitPills();
                root.animateWeb(1);
            }
        }
    }

    CompositorBlurRegion {
        id: spotlightBlur

        targetWindow: root
        backgroundItem: searchBar.blurRegionItems[0]
        additionalBackgroundItems: searchBar.blurRegionItems.slice(1).concat(resultsPanel ? [resultsPanel.blurRegionItem] : [])
        blurEnabled: root.showing && PersonalizationConfig.spotlightBlurEnabled
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.requestClose()
    }

    FocusScope {
        id: spotlightRoot

        focus: true
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => root.handleKey(event, root.searchHasFocus)

        readonly property real baseY: Math.max(M3Tokens.spacing.large, Math.min(root.height * 0.22 - searchBar.height / 2, root.height - searchBar.height - style.resultGap - Math.min(root.appGridMode ? style.appGridMaxHeight : style.resultMaxHeight, root.height * 0.55) - style.windowBottomMargin))

        width: Math.min(root.wallpaperMode ? style.wallpaperPanelWidth : root.appGridMode ? Math.max(style.canvasWidth, style.appGridPanelWidth) : style.canvasWidth, Math.max(0, root.width - Math.min(style.windowHorizontalMargin, M3Tokens.spacing.large) * 2))
        height: searchBar.height + style.resultGap + (resultsPanel ? resultsPanel.height : 0)
        anchors.horizontalCenter: parent.horizontalCenter
        y: baseY + style.initialYOffset * M3Motion.travelScale * (1 - root.windowProgress)
        opacity: (root.windowPhase === "opening" || root.windowPhase === "open") ? 1 : 0
        scale: 1 - (1 - style.initialScale) * M3Motion.travelScale * (1 - root.windowProgress)
        transformOrigin: Item.Top

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        SpotlightSearchBar {
            id: searchBar

            width: parent.width
            anchors.top: parent.top
            style: style
            mode: root.calculating ? "calculator" : root.mode
            modeRailExpanded: root.modeRailExpanded
            modeFocusIndex: root.modeFocusIndex
            railProgress: root.railProgress
            webProgress: root.webProgress
            requestedMainWidth: Math.max(0, Math.min(style.searchWidth, width - style.effectBleed * 2))
            text: root.query
            onTextChanged: root.query = text
            onRoutedKey: event => root.handleKey(event, true)
            onReleasedKey: event => root.releaseControl(event)
            onInputComposingChanged: {
                if (inputComposing) {
                    root.controlHeld = false;
                    root.quickKeys = false;
                    root.setRailExpanded(false);
                }
            }
            pillEntries: session.visiblePills
            pillError: session.error
            onPillClosed: session.pop()
            onModeRailRequested: root.moveModeFocus(1)
            onPillTransitionRequested: target => root.animateWeb(target)
            onSearchRequested: {
                root.setLocalMode("search");
                root.setRailExpanded(false);
            }
            onModeClicked: index => {
                root.modeFocusIndex = index;
                root.setLocalMode(root.modeForIndex(index));
                root.setRailExpanded(false);
            }
        }

        TapHandler {
            acceptedButtons: Qt.AllButtons
            onPressedChanged: {
                if (pressed)
                    root.controlHeld = false;
            }
        }

        Loader {
            id: resultsLoader

            active: root.resultsRetained
            asynchronous: false
            anchors.top: searchBar.bottom
            anchors.topMargin: style.resultGap
            anchors.horizontalCenter: parent.horizontalCenter

            sourceComponent: SpotlightResultsPanel {
                targetWidth: session.slashDraft ? searchBar.requestedMainWidth : root.wallpaperMode ? Math.min(style.wallpaperPanelWidth, spotlightRoot.width) : (root.appGridMode ? Math.min(style.appGridPanelWidth, spotlightRoot.width) : searchBar.requestedMainWidth)
                width: targetWidth
                animationsEnabled: root.windowPhase === "open"
                presented: root.windowPhase === "opening" || root.windowPhase === "open"
                reveal: M3Motion.revealDepth(root.windowProgress)

                style: root.launcherStyle
                mode: session.slashDraft ? "slash" : root.calculating ? "calculator" : root.mode
                appsLayout: session.appsLayout
                expanded: session.slashDraft || root.calculating || (root.mode !== "web" && (root.mode !== "search" || root.contentQuery.trim() !== ""))

                searchError: session.error || (["search", "settings", "actions"].includes(mode) ? searchProvider.error : "")
                results: root.activeResults
                query: session.slashDraft ? session.route.name : root.calculating ? "" : root.contentQuery
                wallpaperModel: wallpaperProvider.resultModel
                selectedIndex: root.selectedResultIndex
                controlHeld: root.controlHeld
                quickKeys: root.quickKeys
                fileState: fileProvider.searchState
                fileError: fileProvider.error
                onRevealRequested: index => fileProvider.execute(index, true)
                onCopyRequested: index => fileProvider.copyPath(index)
                loading: root.calculating ? calculator.loading : mode === "files" && fileProvider.searchState === "loading"
                providerAvailable: mode !== "files" || fileProvider.searchState !== "unavailable"
                providerError: root.calculating ? calculator.error ? {message: calculator.error} : null : mode === "files" ? fileProvider.error : null
                wallpaperHasMore: wallpaperProvider.hasMore
                appsHaveMore: appProvider.hasMore
                availableHeight: Math.max(0, root.height - spotlightRoot.baseY - searchBar.height - style.resultGap - style.windowBottomMargin)

                onSearchActivationRequested: id => {
                    if (root.windowPhase !== "closing" && !root.queryUpdating)
                        searchProvider.activate(id);
                }
                onSelectionRequested: index => root.selectResult(index)
                onActivationRequested: index => root.activateResult(index)
                onModalClosed: root.focusSpotlight()
                onWallpaperMoreRequested: minimumCount => wallpaperProvider.loadMore(minimumCount)
                onAppsMoreRequested: appProvider.loadMore()
            }
        }
    }
}
