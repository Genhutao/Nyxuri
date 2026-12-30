pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import "components"
import "SettingsSearchIndex.js" as SearchIndex

// Master navigation pane (Caelestia Nexus NavPane on M3Tokens):
// - Pure borderless pill search bar on top with live SpotlightCatalog filtering
//   and keyboard navigation (Up/Down/Enter/Escape)
// - Purely geometric grouped clusters driven directly by manifest `group` keys
//   (extra gap + connected 28dp outer rounding; zero category header noise)
// Presentation-only: never imports backend singletons or services.
ColumnLayout {
    id: root

    property int currentIndex: 0
    property bool showActiveIndicator: true
    property var routes: []
    property var searchEntries: []

    property int _searchSelectedIndex: 0
    property int _keyboardNavIndex: -1

    readonly property bool searchActive: searchBar.text.trim().length > 0
    readonly property string searchQuery: searchBar.text.trim()
    readonly property bool searchFocused: searchBar.inputFocused
    readonly property int selectionIndex: root.searchActive ? root._searchSelectedIndex
        : root._keyboardNavIndex >= 0 ? root._keyboardNavIndex : root.currentIndex

    signal routeActivated(int index)
    signal searchEntryActivated(var entry)

    // Keep the two presentations in one virtual list. The row remembers
    // which model it came from while ListView recycles delegates.
    readonly property var navModel: {
        const searching = root.searchActive;
        const entries = searching ? root.filteredSearchResults : root.routes;
        const rows = [];
        for (let i = 0; i < entries.length; ++i) {
            const entry = entries[i];
            const groupStart = i === 0 || (!searching && entry.group !== entries[i - 1].group);
            rows.push({
                entry: entry,
                search: searching,
                first: groupStart,
                last: i === entries.length - 1 || (!searching && entry.group !== entries[i + 1].group)
            });
        }
        return rows;
    }

    readonly property var searchIndex: root.searchActive ? SearchIndex.indexSettings(root.searchEntries) : []
    readonly property var filteredSearchResults: root.searchActive ? SearchIndex.search(root.searchIndex, root.searchQuery) : []

    onSearchQueryChanged: {
        root._keyboardNavIndex = -1;
        root._searchSelectedIndex = 0;
    }
    onRoutesChanged: root._keyboardNavIndex = -1
    onCurrentIndexChanged: root._keyboardNavIndex = -1
    onSelectionIndexChanged: Qt.callLater(root.revealSelection)
    onFilteredSearchResultsChanged: {
        if (root._searchSelectedIndex >= root.filteredSearchResults.length)
            root._searchSelectedIndex = 0;
    }

    function focusSearch(): void {
        searchBar.focusInput(true);
    }

    function focusSelection(): void {
        if (root.searchActive || !root.navModel.length) {
            searchBar.focusInput();
            return;
        }
        root._keyboardNavIndex = -1;
        root.revealSelection();
        navList.forceActiveFocus(Qt.BacktabFocusReason);
    }

    function revealSelection(): void {
        const index = root.selectionIndex;
        if (!navList.visible || index < 0 || index >= navList.count)
            return;
        navList.cancelFlick();
        navList.currentIndex = index;
        // ListView's beginning/end helpers ignore the visual margins. Keep
        // the focused card and its full focus ring clear of both fades.
        const item = navList.currentItem;
        if (!item)
            return;
        const edge = Math.min(navList.fadeHeight, Math.max(0, (navList.height - item.height) / 2));
        if (index === 0 || item.y < navList.contentY + edge)
            navList.contentY = item.y - edge;
        else if (item.y + item.height > navList.contentY + navList.height - edge)
            navList.contentY = item.y + item.height + edge - navList.height;
    }

    function clearSearch(): void {
        searchBar.clear();
        root._searchSelectedIndex = 0;
    }

    function handleMoveHighlight(delta): void {
        const count = root.navModel.length;
        if (!count)
            return;
        const next = (root.selectionIndex + delta + count) % count;
        if (root.searchActive)
            root._searchSelectedIndex = next;
        else
            root._keyboardNavIndex = next;
        root.revealSelection();
    }

    function moveToEdge(last): void {
        const edge = last ? root.navModel.length - 1 : 0;
        root.handleMoveHighlight(edge - root.selectionIndex);
    }

    function activateRow(index): void {
        const row = root.navModel[index];
        if (!row)
            return;
        if (row.search) {
            root._searchSelectedIndex = index;
            root.searchEntryActivated(row.entry);
        } else {
            root._keyboardNavIndex = -1;
            root.routeActivated(index);
        }
    }

    spacing: M3Tokens.spacing.large

    NexusSearchBar {
        id: searchBar

        Layout.fillWidth: true
        placeholderText: I18n.tr("Search settings")
        onMoveHighlight: delta => root.handleMoveHighlight(delta)
        onAcceptResult: {
            if (root.searchActive || root._keyboardNavIndex >= 0)
                root.activateRow(root.selectionIndex);
        }
        onEscapePressed: {
            if (root.searchActive)
                root.clearSearch();
            else
                root._keyboardNavIndex = -1;
        }
    }

    VerticalFadeFlickable {
        id: navList

        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: count > 0
        activeFocusOnTab: visible
        clip: true
        reuseItems: true
        keyNavigationEnabled: false
        animateAppearance: false
        boundsBehavior: Flickable.StopAtBounds
        topMargin: M3Tokens.padding.large
        bottomMargin: M3Tokens.padding.large
        spacing: M3Tokens.spacing.extraSmall
        highlightMoveDuration: 0
        highlightResizeDuration: 0
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: fadeHeight
        preferredHighlightEnd: height - fadeHeight
        model: root.navModel

        onModelChanged: Qt.callLater(root.revealSelection)
        onHeightChanged: Qt.callLater(root.revealSelection)
        onVisibleChanged: {
            if (visible)
                Qt.callLater(root.revealSelection);
        }

        delegate: FocusScope {
            id: cell

            required property int index
            required property var modelData
            readonly property var entry: cell.modelData.entry

            width: navList.width
            height: navRow.implicitHeight + (cell.index > 0 && cell.modelData.first ? M3Tokens.spacing.medium : 0)

            NexusNavRow {
                id: navRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                focus: true
                active: !cell.modelData.search && root.showActiveIndicator && root.currentIndex === cell.index
                highlighted: cell.modelData.search ? root.selectionIndex === cell.index
                    : searchBar.inputFocused && root._keyboardNavIndex === cell.index
                title: cell.entry.title || ""
                description: cell.entry.anchor ? (cell.entry.breadcrumb || "") : (cell.entry.description || cell.entry.breadcrumb || "")
                icon: cell.entry.icon || "settings"
                first: cell.modelData.first
                last: cell.modelData.last
                onActivated: root.activateRow(cell.index)
                onMoveRequested: delta => root.handleMoveHighlight(delta)
                onEdgeRequested: last => root.moveToEdge(last)
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        active: root.searchActive && root.filteredSearchResults.length === 0
        visible: active

        sourceComponent: Item {
            ColumnLayout {
                width: parent.width
                anchors.centerIn: parent
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "search_off"
                    iconSize: M3Tokens.size.iconL
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("No matching settings")
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    elide: Text.ElideRight
                }

                M3.Button {
                    Layout.alignment: Qt.AlignHCenter
                    variant: "text"
                    text: I18n.tr("Clear search")
                    onClicked: {
                        root.clearSearch();
                        root.focusSearch();
                    }
                }
            }
        }
    }
}
