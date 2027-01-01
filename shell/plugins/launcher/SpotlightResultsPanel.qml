import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "./views"
import qs.ui.m3 as M3

PageDepth {
    id: root

    strength: 0.78
    radius: root.style.resultRadius
    // A close can interrupt a mode turn. Let the live tilt finish under
    // the window fade, without switching to a second angle mid-flight.
    motionEnabled: root.presented || root.reveal > 0 || root._modeInFlight
    property real reveal: 0
    property bool _modeInFlight: false
    position: root._modeInFlight ? 0 : root.reveal
    onBusyChanged: if (root.busy || root.animationsEnabled) root._modeInFlight = root.busy
    onAnimationsEnabledChanged: if (root.animationsEnabled) root._modeInFlight = root.busy
    property string _lastMode: ""

    required property SpotlightStyle style
    required property string mode
    required property var results
    required property var wallpaperModel
    required property int selectedIndex
    property string searchError: ""
    property string query: ""
    property string appsLayout: UiPreferences.spotlightAppStyle
    property bool controlHeld: false
    property bool quickKeys: false
    property string fileState: "idle"
    property var fileError: null
    property bool expanded: mode !== "web"
    property bool loading: false
    property bool providerAvailable: true
    property var providerError: null
    property bool wallpaperHasMore: false
    property bool appsHaveMore: false
    property real availableHeight: 100000
    readonly property real contentOpacity: 1 - 0.22 * root.progress
    property real targetWidth: width
    property bool animationsEnabled: true
    property bool presented: true
    property bool fileMenuActive: false
    readonly property bool spatialEnabled: root.animationsEnabled && M3Motion.travelEnabled

    readonly property var searchCapacities: searchResults.capacities
    readonly property bool searchHorizontalSelection: searchResults.horizontalSelection
    readonly property bool commandList: ["commands", "settings", "actions", "slash", "calculator"].includes(mode)
    readonly property bool fileMode: mode === "files"
    readonly property int fileHeaderHeight: statusText !== "" && results.length > 0 ? Math.max(M3Tokens.size.controlXS, M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.lineHeight) + M3Tokens.padding.small) : 0
    readonly property string statusText: searchError || (fileMode ? fileError?.message || (fileState === "limited" ? I18n.tr("Limited results — refine your search") : "") : "")
    readonly property int footerHeight: results.length > 0 && availableHeight >= style.resultRowHeight * 3 && !loading && providerAvailable ? actionButton.implicitHeight + M3Tokens.spacing.medium : 0
    readonly property int extraHeight: style.resultPadding * 2 + fileHeaderHeight + footerHeight + root.resultBottomSpacer
    readonly property int pageSize: {
        const viewport = Math.max(0, height - extraHeight);
        if (appGridActive)
            return Math.max(1, Math.floor(viewport / appGrid.cellHeight)) * appGrid.columns;
        if (mode === "wallpapers")
            return Math.max(1, Math.floor(viewport / wallpaperGrid.cellHeight)) * wallpaperGrid.columnCount;
        return Math.max(1, Math.floor((viewport + style.resultRowSpacing) / (style.resultRowHeight + style.resultRowSpacing)));
    }
    readonly property bool appGridActive: mode === "apps" && appsLayout === "grid"
    readonly property int wallpaperColumnCount: wallpaperGrid.columnCount
    readonly property int appGridColumns: appGrid.columns
    readonly property real wallpaperPreviewWidth: wallpaperGrid.previewWidth
    readonly property Item blurRegionItem: panelBlurRegion
    readonly property bool modalActive: fileMenuActive
    readonly property real resultMaskRadius: M3Tokens.innerRadius(style.resultRadius, style.resultPadding)
    readonly property real wallpaperMaskRadius: M3Tokens.innerRadius(style.resultRadius, style.wallpaperPanelPadding)
    readonly property real resultBottomSpacer: M3Tokens.shape.large + M3Tokens.spacing.small

    readonly property int targetHeight: {
        if (!expanded)
            return 0;
        if (loading || !providerAvailable || results.length === 0)
            return Math.min(availableHeight, style.emptyHeight + fileHeaderHeight);
        if (mode === "search")
            return Math.min(availableHeight, searchResults.rowsHeight + style.resultPadding * 2 + fileHeaderHeight + footerHeight + root.resultBottomSpacer);
        if (root.appGridActive)
            return Math.min(availableHeight, style.appGridMaxHeight, Math.ceil(results.length / appGrid.columns) * style.appGridCellHeight + style.resultPadding * 2 + fileHeaderHeight + footerHeight + root.resultBottomSpacer);
        if (mode === "wallpapers")
            return Math.min(style.wallpaperGridHeight, Math.max(0, availableHeight), Math.ceil(results.length / wallpaperGrid.columnCount) * wallpaperGrid.cellHeight + extraHeight);
        return Math.min(availableHeight, style.resultMaxHeight, results.length * (style.resultRowHeight + style.resultRowSpacing) - style.resultRowSpacing + style.resultPadding * 2 + fileHeaderHeight + footerHeight + root.resultBottomSpacer);
    }

    signal searchActivationRequested(string id)
    signal revealRequested(int index)
    signal copyRequested(int index)
    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal modalClosed
    signal wallpaperMoreRequested(int minimumCount)
    signal appsMoreRequested

    height: targetHeight
    opacity: expanded ? 1 : 0
    visible: height > 0.5 || opacity > 0.01

    Behavior on width {
        enabled: root.spatialEnabled
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    Behavior on height {
        enabled: root.spatialEnabled
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    Behavior on opacity {
        enabled: root.animationsEnabled && M3Motion.enabled
        M3.EffectsAnim {
            speed: M3Motion.normal
        }
    }

    // A mode change hands the keyboard to its new provider synchronously.
    // Keep the shared panel readable while its live surface turns and never
    // restart an in-flight handoff from a blank frame.
    onModeChanged: {
        const previous = root._lastMode;
        root._lastMode = root.mode;
        if (!previous || !root.animationsEnabled || !root.presented || !root.expanded || root.modalActive)
            return;
        const order = ["search", "apps", "wallpapers", "files", "commands", "settings", "actions", "calculator", "slash"];
        root.arrive(order.indexOf(root.mode) < order.indexOf(previous) ? -1 : 1);
    }

    ResultArrival {
        id: panelEntrance
        route: root.presented && root.expanded ? (root.appGridActive ? "app-grid" : root.mode) : ""
        hasResults: root.results.length > 0
        query: root.query
    }

    function gridColumns() {
        return root.wallpaperColumnCount;
    }

    function navigationStep(direction) {
        if (mode === "search")
            return searchResults.navigationIndex(direction < 0 ? "up" : "down") - selectedIndex;
        return mode === "wallpapers" ? direction * gridColumns() : (root.appGridActive ? direction * appGrid.columns : direction);
    }

    function searchNavigationIndex(direction) {
        return searchResults.navigationIndex(direction);
    }

    Item {
        id: panelBlurRegion
        opacity: root.raised ? 0 : 1
        anchors.fill: parent
        anchors.margins: root.style.blurEdgeInset
        property real radius: Math.max(0, root.style.resultRadius - root.style.blurEdgeInset)
    }

    Rectangle {
        id: panelSurface
        anchors.fill: parent
        radius: root.style.resultRadius
        color: root.style.panelColor
        border.width: 1
        border.color: root.style.borderColor
        visible: root.GraphicsInfo.api === GraphicsInfo.Software
    }

    MultiEffect {
        visible: !panelSurface.visible
        anchors.fill: panelSurface
        source: panelSurface
        autoPaddingEnabled: true
        shadowEnabled: true
        shadowColor: root.style.shadowColor
        shadowBlur: root.style.shadowBlur
        shadowVerticalOffset: root.style.shadowVerticalOffset
        shadowHorizontalOffset: 0
    }

    // Visual surface with crisp 1px border
    Rectangle {
        anchors.fill: parent
        radius: root.style.resultRadius
        color: "transparent"
        border.width: 1
        border.color: root.style.borderColor
        antialiasing: true
        z: 10
    }

    AppGridView {
        id: appGrid
        arrival: panelEntrance
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: root.style.resultPadding + root.fileHeaderHeight
        anchors.bottomMargin: root.style.resultPadding + root.footerHeight
        opacity: root.contentOpacity
        readonly property real layoutWidth: Math.max(0, root.targetWidth - root.style.resultPadding * 2)
        width: Math.min(layoutWidth, Math.max(1, Math.floor(layoutWidth / root.style.appGridCellWidth)) * root.style.appGridCellWidth)
        visible: root.appGridActive
        style: root.style
        results: root.appGridActive ? root.results : []
        hasMore: root.appGridActive && root.appsHaveMore
        onMoreRequested: root.appsMoreRequested()
        selectedIndex: root.selectedIndex
        quickKeys: root.quickKeys
        viewportMaskRadius: root.resultMaskRadius
        bottomSpacer: root.resultBottomSpacer
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: index => root.activationRequested(index)
    }

    SearchResultsView {
        id: searchResults
        arrival: panelEntrance
        opacity: root.contentOpacity
        anchors.fill: parent
        anchors.margins: root.style.resultPadding
        anchors.topMargin: root.style.resultPadding + root.fileHeaderHeight
        anchors.bottomMargin: root.style.resultPadding + root.footerHeight
        visible: root.mode === "search"
        layoutWidth: Math.max(0, root.targetWidth - root.style.resultPadding * 2)
        style: root.style
        results: root.mode === "search" ? root.results : []
        selectedIndex: root.selectedIndex
        query: root.query
        quickKeys: root.quickKeys
        viewportMaskRadius: root.resultMaskRadius
        bottomSpacer: root.resultBottomSpacer
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: id => root.searchActivationRequested(id)
    }

    CaelestiaResultList {
        id: listResults
        arrival: panelEntrance
        anchors.fill: parent
        anchors.margins: root.style.resultPadding
        anchors.topMargin: root.fileHeaderHeight + root.style.resultPadding
        anchors.bottomMargin: root.style.resultPadding + root.footerHeight
        opacity: root.contentOpacity
        visible: (root.mode === "apps" || root.fileMode || root.commandList) && !root.appGridActive && root.results.length > 0
        results: visible ? root.results : []
        selectedIndex: root.selectedIndex
        query: root.query
        fileMode: root.fileMode
        commandList: root.commandList
        hasMore: root.mode === "apps" && root.appsHaveMore
        onMoreRequested: root.appsMoreRequested()
        style: root.style
        controlHeld: root.controlHeld
        quickKeys: root.quickKeys
        viewportMaskRadius: root.resultMaskRadius
        bottomSpacer: root.resultBottomSpacer
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: index => root.activationRequested(index)
        onRevealRequested: index => root.revealRequested(index)
        onCopyRequested: index => root.copyRequested(index)
        onMenuOpened: root.fileMenuActive = true
        onMenuClosed: {
            root.fileMenuActive = false;
            root.modalClosed();
        }
    }

    WallpaperGridView {
        id: wallpaperGrid
        arrival: panelEntrance
        anchors.fill: parent
        anchors.margins: root.style.wallpaperPanelPadding
        anchors.topMargin: root.style.wallpaperPanelPadding + root.fileHeaderHeight
        anchors.bottomMargin: root.style.wallpaperPanelPadding + root.footerHeight
        opacity: root.contentOpacity
        visible: root.mode === "wallpapers" && root.results.length > 0
        activeMode: root.mode === "wallpapers"
        style: root.style
        results: root.results
        wallpaperModel: root.wallpaperModel
        selectedIndex: root.selectedIndex
        hasMore: root.wallpaperHasMore
        quickKeys: root.quickKeys
        viewportMaskRadius: root.wallpaperMaskRadius
        bottomSpacer: root.resultBottomSpacer
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: index => root.activationRequested(index)
        onMoreRequested: minCount => root.wallpaperMoreRequested(minCount)
    }

    M3.Label {
        visible: root.fileHeaderHeight > 0
        x: M3Tokens.padding.large
        y: M3Tokens.padding.small
        width: parent.width - M3Tokens.padding.large * 2
        text: root.statusText
        textFormat: Text.PlainText
        elide: Text.ElideRight
        role: "bodySmall"
        color: root.fileError || root.searchError ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
        Accessible.role: Accessible.AlertMessage
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: M3Tokens.padding.largeIncreased
        y: footer.y - M3Tokens.spacing.medium
        height: M3Tokens.size.divider
        color: root.style.borderColor
        visible: footer.visible
    }

    RowLayout {
        id: footer
        readonly property var selection: root.results[root.selectedIndex]
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: root.style.resultPadding
        anchors.bottomMargin: root.style.resultPadding
        spacing: M3Tokens.spacing.medium
        visible: root.footerHeight > 0 && root.height > root.footerHeight + root.style.resultRowHeight
        opacity: root.contentOpacity

        M3.Label {
            text: Math.max(0, root.selectedIndex + 1) + " / " + root.results.length + ((root.mode === "wallpapers" && root.wallpaperHasMore) || (root.mode === "apps" && root.appsHaveMore) ? "+" : "")
            color: M3Tokens.color.m3onSurfaceVariant
            role: "labelMedium"
            fontKind: "numeric"
        }
        M3.Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            readonly property int lastShortcut: Math.min(9, root.results.length)
            text: {
                if (footer.width < M3Tokens.scaledSize(200)) return "";
                if (root.mode === "calculator") return I18n.tr("Calculator");
                if (footer.width < M3Tokens.scaledSize(380)) return lastShortcut > 1 ? "Alt + 1–" + lastShortcut : "";
                if (root.fileMode && !root.quickKeys) return I18n.tr("Enter — Open · Ctrl+Enter — Show in file manager");
                return lastShortcut > 1 ? I18n.tr("Alt + 1–%1 to open").arg(lastShortcut) : "";
            }
            color: M3Tokens.color.m3onSurfaceVariant
            role: "bodySmall"
        }
        M3.Button {
            id: actionButton
            size: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.lineHeight) + M3Tokens.spacing.small > M3Tokens.size.controlXS ? "s" : "xs"
            variant: "tonal"
            icon: "keyboard_return"
            enabled: !!footer.selection && !footer.selection.appObject?.dragOnly && footer.selection.available !== false
            text: root.mode === "calculator" ? I18n.tr("Copy") : root.mode === "wallpapers" || footer.selection?.provider === "wallpapers" ? I18n.tr("Apply") : I18n.tr("Open")
            onClicked: root.activationRequested(root.selectedIndex)
        }
    }

    // Empty / Loading state
    Item {
        anchors.fill: parent
        visible: root.expanded && root.height >= M3Tokens.size.controlXS && (root.loading || !root.providerAvailable || root.results.length === 0)
        opacity: root.contentOpacity

        Column {
            anchors.centerIn: parent
            spacing: M3Tokens.spacing.small

            M3.LoadingIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: visible
                visible: root.loading && root.height >= root.style.emptyHeight * 0.75
                accessibleName: I18n.tr("Searching…")
                size: M3Tokens.size.iconL
            }

            MaterialSymbol {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.loading && root.height >= root.style.emptyHeight * 0.75
                text: root.providerError || root.statusText ? "error" : root.mode === "calculator" ? "calculate" : root.fileMode ? "folder_search" : root.mode === "wallpapers" ? "image" : "search_off"
                iconSize: M3Tokens.size.iconL
                color: root.providerError || root.statusText ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
            }

            M3.Label {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(0, Math.min(520, root.width - M3Tokens.padding.extraLarge))
                text: {
                    if (root.providerError?.message) return root.providerError.message;
                    if (root.statusText) return root.statusText;
                    if (!root.providerAvailable) return I18n.tr("Current provider is unavailable");
                    if (root.mode === "calculator") return root.loading ? I18n.tr("Calculating…") : I18n.tr("Enter a supported expression");
                    if (root.loading) return root.fileMode ? I18n.tr("Searching…") : I18n.tr("Reading…");
                    if (root.fileMode && root.fileState === "idle") return I18n.tr("Search files and folders");
                    if (root.fileMode && root.fileState === "limited") return I18n.tr("Search stopped before completion — refine your search");
                    return I18n.tr("No matching results");
                }
                color: M3Tokens.color.m3onSurfaceVariant
                role: "bodyMedium"
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                maximumLineCount: Math.max(1, Math.min(3, Math.floor((root.height - M3Tokens.size.iconL - M3Tokens.padding.large) / M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.lineHeight))))
                elide: Text.ElideRight
            }
        }
    }

    PointerRelief {
        anchors.fill: parent
        anchors.margins: M3Tokens.dp(3)
        radius: Math.max(0, root.radius - anchors.margins)
        tracking: root.presented && root.expanded
        transition: root.progress
        transfer: root.busy ? root.mix : root.reveal
        originEdge: root.busy ? (root.forward ? "right" : "left") : "top"
    }
}
