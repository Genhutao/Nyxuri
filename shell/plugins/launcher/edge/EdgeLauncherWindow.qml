pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import ".."
import "../../../commons/SpotlightCommands.js" as Commands
import "./EdgeRoute.js" as EdgeRoute
import qs.ui.m3 as M3

// Fork & Trim from references/caelestia/modules/launcher/Wrapper.qml
// Faithful 1:1 Caelestia bottom-edge drawer with concave skirt wings fusing seamlessly into screen bottom.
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
    WlrLayershell.keyboardFocus: root.windowPhase === "hidden" ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    Material.theme: Appearance.m3colors.darkmode ? Material.Dark : Material.Light
    Material.accent: M3Tokens.color.m3primary

    property string windowPhase: "hidden"
    property real offsetScale: 1 - drawerReveal.visualProgress
    property string mode: "apps"
    property string query: ""
    property int selectedResultIndex: 0
    property bool resultsRetained: false
    onResultsRetainedChanged: {
        if (!resultsRetained) {
            appProvider.release();
            wallpaperProvider.release();
            searchProvider.release();
        }
    }
    property var pendingActivation: null
    property string commandError: ""
    onQueryChanged: commandError = ""

    readonly property bool resultsLoaded: contentLoader.item !== null
    readonly property string appsLayout: "list"
    readonly property var resultsPanel: null
    readonly property bool showing: root.windowPhase !== "hidden" && root.visible
    readonly property int skirtRadius: M3Tokens.shape.extraLarge
    readonly property real effectiveOpacity: PersonalizationConfig.spotlightOpacity >= 0 ? PersonalizationConfig.spotlightOpacity : PersonalizationConfig.shellBackgroundOpacity
    readonly property color drawerFillColor: Appearance.applyAlpha(M3Tokens.color.m3surface, effectiveOpacity)

    readonly property var route: EdgeRoute.route(mode, query)
    readonly property string effectiveMode: route.mode
    readonly property string providerQuery: route.query
    readonly property bool accepting: showing && windowPhase !== "closing"
    readonly property string feedback: {
        if (commandError) return commandError;
        if (effectiveMode === "files") return fileProvider.error?.message || "";
        if (effectiveMode === "calculator") return calculator.error;
        if (["settings", "actions"].includes(effectiveMode)) return searchProvider.error;
        return "";
    }

    readonly property var activeResults: {
        switch (effectiveMode) {
        case "calculator":
            return calculator.results;
        case "settings":
        case "actions":
            return searchProvider.results;
        case "web":
            return providerQuery.trim() ? [{
                    id: "web", provider: "web", title: I18n.tr("Search the web for “%1”").arg(providerQuery),
                    subtitle: SpotlightSearchService.searchEngineName, symbol: "travel_explore"
                }] : [];
        case "wallpapers":
            return wallpaperProvider.results;
        case "files":
            return fileProvider.results;
        case "commands":
            return commandProvider.results;
        default:
            return appProvider.results;
        }
    }

    CalculatorBackend {
        id: calculator
        requested: root.accepting && root.effectiveMode === "calculator"
        query: root.providerQuery
    }

    SpotlightSearchProvider {
        id: searchProvider
        active: root.accepting && ["settings", "actions"].includes(root.effectiveMode)
        filter: root.effectiveMode === "settings" ? "settings" : "actions"
        query: active ? root.providerQuery : ""
        onModeRequested: (mode, query) => root.chooseMode(mode, query)
        onDeferredRequested: (provider, sourceId, query) => root.defer({provider: provider, sourceId: sourceId})
    }

    SpotlightAppProvider {
        id: appProvider
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "apps"
        query: active ? root.providerQuery : ""
        order: UiPreferences.spotlightAppOrder
        limit: 60
    }

    SpotlightWallpaperProvider {
        id: wallpaperProvider
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "wallpapers"
        query: active ? root.providerQuery : ""
    }

    SpotlightFileProvider {
        id: fileProvider
        onReviewClosed: Qt.callLater(() => {
            if (root.accepting && contentLoader.item)
                contentLoader.item.focusInput();
        })
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "files"
        query: active ? root.providerQuery : ""
        onActivated: root.requestClose()
    }

    SpotlightCommandProvider {
        id: commandProvider
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "commands"
        query: active ? root.providerQuery : ""
        sessionState: ({
                mode: root.mode,
                tool: ""
            })
    }

    onActiveResultsChanged: {
        if (activeResults.length === 0)
            root.selectedResultIndex = -1;
        else if (root.selectedResultIndex < 0 || root.selectedResultIndex >= activeResults.length)
            root.selectedResultIndex = 0;
    }

    function normalizedMode(value) {
        const requested = String(value || "").toLowerCase();
        if (requested === "search" || requested === "apps")
            return "apps";
        if (["wallpapers", "files", "commands", "settings", "actions", "web", "calculator"].includes(requested))
            return requested;
        return "";
    }

    function chooseMode(mode, text) {
        root.mode = root.normalizedMode(mode) || "apps";
        root.query = text || "";
        root.selectedResultIndex = root.activeResults.length ? 0 : -1;
        if (root.mode === "wallpapers")
            wallpaperProvider.refresh();
        if (contentLoader.item)
            contentLoader.item.focusInput();
    }

    function openSpotlight(requestedMode) {
        root.pendingActivation = null;
        root.resultsRetained = true;
        SpotlightSearchService.cancelActivation();
        const target = normalizedMode(requestedMode || "apps") || "apps";
        const preserve = root.accepting && ["apps", "wallpapers", "files"].includes(root.effectiveMode) && ["apps", "wallpapers", "files"].includes(target);
        root.chooseMode(target, preserve ? root.providerQuery : "");

        if (root.windowPhase === "open" || root.windowPhase === "opening") {
            return true;
        }

        root.visible = true;
        root.windowPhase = "opening";
        drawerReveal.open = true;
        if (target === "wallpapers")
            wallpaperProvider.refresh();
        Qt.callLater(() => {
            if (contentLoader.item)
                contentLoader.item.focusInput();
        });
        return true;
    }

    function openWebMode() {
        return openSpotlight("web");
    }

    function requestClose() {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return false;
        root.windowPhase = "closing";
        drawerReveal.open = false;
        return true;
    }

    function toggleWindow() {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return openSpotlight("apps");
        return requestClose();
    }

    function defer(action) {
        root.pendingActivation = action;
        root.requestClose();
    }

    function execute(action) {
        if (!action)
            return;
        if (action.provider === "settings")
            ActionGateway.requestSettingsSearch(action.sourceId, "bottom");
        else if (action.provider === "actions")
            SpotlightCatalog.execute(action.sourceId);
        else if (action.provider === "web")
            SpotlightSearchService.openUrl(SpotlightSearchService.searchUrl(action.query, true));
        else if (action.provider === "clipboard.open") {
            if (ActionGateway.clipboardHost)
                ActionGateway.clipboardHost.open();
        } else if (action.provider === "settings.open")
            ActionGateway.requestSettingsOpen("", "bottom");
        else if (action.provider === "location.open")
            ActionGateway.requestSettingsOpen("language-region.section.region-weather-location", "bottom");
        else if (action.provider === "theme.light" || action.provider === "theme.dark")
            ThemeService.setThemeMode(action.provider === "theme.dark" ? "dark" : "light");
    }

    function runCommand(name) {
        const entry = Commands.exact(name);
        if (!entry || entry.kind === "override")
            return "INVALID_COMMAND";
        if (entry.kind === "mode" || entry.kind === "tool")
            root.openSpotlight(entry.value);
        else if (entry.id === "clipboard.open" && !ActionGateway.clipboardHost) {
            root.commandError = I18n.tr("This result is currently unavailable");
            return "UNAVAILABLE";
        } else if (root.accepting)
            root.defer({provider: entry.id});
        else
            root.execute({provider: entry.id});
        return "OK";
    }

    function activateAt(index) {
        if (!root.accepting || index < 0 || index >= root.activeResults.length)
            return;
        const item = root.activeResults[index];
        if (!item)
            return;

        switch (root.effectiveMode) {
        case "apps":
            if (appProvider.execute(index))
                root.requestClose();
            else if (!item.appObject?.dragOnly)
                root.commandError = I18n.tr("This result is currently unavailable");
            break;
        case "wallpapers":
            if (wallpaperProvider.execute(index))
                root.requestClose();
            else
                root.commandError = I18n.tr("This result is currently unavailable");
            break;
        case "files":
            fileProvider.execute(index, false);
            break;
        case "commands": {
            const entry = Commands.byId(item.id);
            if (!entry)
                return;
            if (root.route.arguments && entry.kind !== "tool")
                root.commandError = I18n.tr("This command does not accept arguments");
            else if (entry.kind === "mode" || entry.kind === "tool")
                root.chooseMode(entry.value, root.route.arguments || "");
            else
                root.runCommand(entry.slashName);
            break;
        }
        case "web":
            root.defer({provider: "web", query: root.providerQuery});
            break;
        case "calculator":
            if (calculator.copyResult(index))
                root.requestClose();
            break;
        case "settings":
        case "actions":
            searchProvider.activate(item.id);
            break;
        }
    }

    M3.RevealContainer {
        id: drawerReveal
        controllerOnly: true
        // With motion off, opened/closed update windowPhase synchronously.
        originEdge: "bottom"
        revealMode: "slide"
        fadeOnSlide: false
        speed: M3Motion.normal
        onOpened: {
            if (root.windowPhase === "opening") {
                root.windowPhase = "open";
                if (contentLoader.item)
                    contentLoader.item.focusInput();
            }
        }
        onClosed: {
            if (root.windowPhase === "closing") {
                root.windowPhase = "hidden";
                root.visible = false;
                root.query = "";
                root.mode = "apps";
                root.selectedResultIndex = 0;
                root.resultsRetained = false;
                const action = root.pendingActivation;
                root.pendingActivation = null;
                root.execute(action);
            }
        }
    }

    CompositorBlurRegion {
        targetWindow: root
        backgroundItem: drawerBlurAnchor
        blurEnabled: root.showing && drawerReveal.settled && PersonalizationConfig.spotlightBlurEnabled
    }

    // Click outside drawer to close
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onClicked: root.requestClose()
    }

    // Bottom-anchored drawer + concave left/right skirt wings
    Item {
        id: drawerWrapper
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -(height + 8) * root.offsetScale
        width: (contentLoader.item ? contentLoader.item.implicitWidth : 632) + root.skirtRadius * 2
        height: contentLoader.item ? contentLoader.item.implicitHeight : 94
        opacity: drawerReveal.visualOpacity

        Item {
            id: drawerBlurAnchor
            anchors.centerIn: drawerSurface
            width: drawerSurface.width
            height: drawerSurface.height
            readonly property real radius: root.skirtRadius
        }

        // Left concave skirt wing fusing into bottom edge
        EdgeSkirtCorner {
            anchors.right: drawerSurface.left
            anchors.bottom: drawerSurface.bottom
            implicitSize: root.skirtRadius
            corner: EdgeSkirtCorner.CornerEnum.BottomRight
            color: root.drawerFillColor
        }

        // Right concave skirt wing fusing into bottom edge
        EdgeSkirtCorner {
            anchors.left: drawerSurface.right
            anchors.bottom: drawerSurface.bottom
            implicitSize: root.skirtRadius
            corner: EdgeSkirtCorner.CornerEnum.BottomLeft
            color: root.drawerFillColor
        }

        Rectangle {
            id: drawerSurface
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: contentLoader.item ? contentLoader.item.implicitWidth : 632
            height: parent.height
            topLeftRadius: root.skirtRadius
            topRightRadius: root.skirtRadius
            bottomLeftRadius: 0
            bottomRightRadius: 0
            antialiasing: true
            color: root.drawerFillColor
            clip: true

            PointerRelief {
                anchors.fill: parent
                anchors.margins: M3Tokens.dp(3)
                anchors.bottomMargin: -root.skirtRadius
                z: 1
                radius: Math.max(0, root.skirtRadius - anchors.margins)
                reveal: drawerReveal
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Loader {
                id: contentLoader
                anchors.fill: parent
                active: root.resultsRetained

                sourceComponent: EdgeContent {
                    presented: root.accepting
                    reviewOpen: fileProvider.reviewOpen
                    mode: root.effectiveMode
                    query: root.query
                    providerQuery: root.providerQuery
                    error: root.feedback
                    appsHaveMore: appProvider.hasMore
                    onAppsMoreRequested: appProvider.loadMore()
                    results: root.activeResults
                    selectedIndex: root.selectedResultIndex
                    maxHeight: Math.max(0, root.height - M3Tokens.padding.large)
                    maxWidth: Math.max(0, root.width - Math.min(root.skirtRadius, root.width * 0.04) * 2)
                    loading: root.effectiveMode === "calculator" ? calculator.loading : root.effectiveMode === "files" && fileProvider.searchState === "loading"
                    onQueryEdited: text => {
                        root.query = text;
                        root.selectedResultIndex = 0;
                    }
                    onSelectionMoved: delta => {
                        const count = root.activeResults.length;
                        if (count === 0)
                            return;
                        const current = root.selectedResultIndex < 0 ? 0 : root.selectedResultIndex;
                        if (root.effectiveMode === "apps" && current + delta >= count - 1)
                            appProvider.loadMore(current + Math.abs(delta) + 2);
                        if (root.effectiveMode === "wallpapers" && current + delta >= count - 1)
                            wallpaperProvider.loadMore(current + Math.abs(delta) + 2);
                        root.selectedResultIndex = Math.max(0, Math.min(root.activeResults.length - 1, current + delta));
                    }
                    onSelectionRequested: idx => {
                        root.selectedResultIndex = idx;
                        if (root.effectiveMode === "wallpapers" && idx >= root.activeResults.length - 2)
                            wallpaperProvider.loadMore(idx + 4);
                    }
                    onActivationRequested: idx => root.activateAt(idx)
                    onRevealRequested: idx => fileProvider.execute(idx, true)
                    onCopyRequested: idx => fileProvider.copyPath(idx)
                    onAccepted: root.activateAt(root.selectedResultIndex)
                    onModeSelected: targetMode => root.chooseMode(targetMode, "")
                    onModeCycleRequested: delta => {
                        const cycle = ["apps", "wallpapers", "files"];
                        const cur = cycle.indexOf(root.effectiveMode);
                        const next = cycle[(Math.max(0, cur) + delta + cycle.length) % cycle.length];
                        root.chooseMode(next, cur < 0 ? "" : root.providerQuery);
                    }
                    onCloseRequested: root.requestClose()
                }
            }
        }
    }
}
