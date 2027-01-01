pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../views"
import ".."
import qs.ui.m3 as M3

// Fork & Trim from references/caelestia/modules/launcher/ContentList.qml
Item {
    id: root

    required property string mode
    required property string query
    required property var results
    required property int selectedIndex
    required property real maxHeight
    required property real maxWidth
    property bool loading: false
    property bool quickKeys: false
    property bool presented: true
    property bool appsHaveMore: false
    signal appsMoreRequested
    property string error: ""

    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal revealRequested(int index)
    signal copyRequested(int index)
    signal menuClosed

    SpotlightStyle {
        id: listStyle
    }

    readonly property bool showWallpapers: mode === "wallpapers"
    readonly property int itemWidth: 600
    readonly property int itemHeight: listStyle.resultRowHeight
    readonly property int itemSpacing: listStyle.resultRowSpacing
    readonly property int pageSize: showWallpapers ? wallpaperList.numItems : Math.max(1, Math.floor((height + itemSpacing) / (itemHeight + itemSpacing)))
    readonly property int maxShown: 8
    readonly property int visibleCount: Math.min(maxShown, results.length)
    readonly property int listHeight: visibleCount > 0 ? (itemHeight + itemSpacing) * visibleCount - itemSpacing + resultList.bottomSpacer : 0
    readonly property int desiredWidth: showWallpapers ? Math.min(maxWidth, Math.max(itemWidth * 1.2, wallpaperList.implicitWidth)) : Math.min(maxWidth, itemWidth)
    readonly property int desiredHeight: {
        if (showWallpapers)
            return Math.min(maxHeight, results.length > 0 ? wallpaperList.implicitHeight : emptyState.implicitHeight + M3Tokens.padding.large * 2);
        if (results.length === 0)
            return Math.min(maxHeight, emptyState.implicitHeight + M3Tokens.padding.large * 2);
        return Math.min(maxHeight, listHeight + feedback.height);
    }

    implicitWidth: desiredWidth
    implicitHeight: desiredHeight
    clip: true

    Behavior on implicitWidth {
        enabled: root.presented && M3Motion.travelEnabled && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    Behavior on implicitHeight {
        enabled: root.presented && M3Motion.travelEnabled && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    M3.Label {
        id: feedback
        width: parent.width
        height: visible ? implicitHeight + M3Tokens.padding.small : 0
        visible: root.error !== "" && root.results.length > 0
        text: root.error
        textFormat: Text.PlainText
        color: M3Tokens.color.m3error
        role: "bodySmall"
        elide: Text.ElideRight
        Accessible.role: Accessible.AlertMessage
    }

    ResultArrival {
        id: edgeEntrance
        route: root.presented && !root.showWallpapers ? root.mode : ""
        query: root.query
        hasResults: root.results.length > 0
        fromBottom: true
    }

    CaelestiaResultList {
        id: resultList
        arrival: edgeEntrance
        anchors.fill: parent
        anchors.topMargin: feedback.height
        visible: !root.showWallpapers && root.results.length > 0
        results: visible ? root.results : []
        selectedIndex: root.selectedIndex
        query: root.query
        fileMode: root.mode === "files"
        commandList: ["commands", "actions", "settings", "web", "calculator"].includes(root.mode)
        quickKeys: root.quickKeys
        hasMore: root.mode === "apps" && root.appsHaveMore
        onMoreRequested: root.appsMoreRequested()
        style: listStyle
        viewportMaskRadius: M3Tokens.innerRadius(M3Tokens.shape.extraLarge, M3Tokens.padding.large)
        bottomSpacer: viewportMaskRadius
        onSelectionRequested: idx => root.selectionRequested(idx)
        onActivationRequested: idx => root.activationRequested(idx)
        onRevealRequested: idx => root.revealRequested(idx)
        onCopyRequested: idx => root.copyRequested(idx)
        onMenuClosed: root.menuClosed()
    }

    EdgeWallpaperList {
        id: wallpaperList
        anchors.centerIn: parent
        width: root.width
        visible: root.showWallpapers && root.results.length > 0
        results: visible ? root.results : []
        selectedIndex: root.selectedIndex
        maxAvailableWidth: root.maxWidth
        maxAvailableHeight: root.maxHeight
        quickKeys: root.quickKeys
        onSelectionRequested: idx => root.selectionRequested(idx)
        onActivationRequested: idx => root.activationRequested(idx)
    }

    RowLayout {
        id: emptyState
        anchors.centerIn: parent
        width: Math.max(1, Math.min(root.width - M3Tokens.padding.large * 2, implicitWidth))
        spacing: M3Tokens.spacing.medium
        visible: root.results.length === 0

        M3.LoadingIndicator {
            visible: root.loading
            running: visible
            size: M3Tokens.size.iconL
            accessibleName: I18n.tr("Searching…")
        }

        MaterialSymbol {
            visible: !root.loading
            text: root.error ? "error" : root.mode === "wallpapers" ? "image" : root.mode === "files" ? "folder_search" : root.mode === "calculator" ? "calculate" : root.mode === "web" ? "travel_explore" : "manage_search"
            iconSize: M3Tokens.size.iconL
            color: root.error ? M3Tokens.color.m3error : M3Tokens.color.m3primary
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: M3Tokens.spacing.extraSmall

            M3.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.loading ? I18n.tr("Searching…") : root.mode === "calculator" ? I18n.tr("Calculator") : root.mode === "web" ? I18n.tr("Web search") : root.mode === "files" && !root.query.trim() ? I18n.tr("Search files and folders") : I18n.tr("No results")
                elide: Text.ElideRight
                role: "titleMedium"
                color: M3Tokens.color.m3onSurface
            }

            M3.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: !root.loading
                text: root.error || (root.mode === "calculator" ? I18n.tr("Enter a supported expression") : root.mode === "web" ? I18n.tr("Search the web") : root.mode === "wallpapers" ? I18n.tr("No wallpapers match your query") : I18n.tr("Try typing something else, or press Tab to switch mode"))
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
            }
        }
    }
}
