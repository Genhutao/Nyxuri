pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import ".."

// Unified elegant Caelestia vertical list for Spotlight search results.
Item {
    id: root

    required property SpotlightStyle style
    required property var results
    required property int selectedIndex
    property string query: ""
    property ResultArrival arrival
    property bool quickKeys: false
    property real layoutWidth: width
    property real viewportMaskRadius: M3Tokens.shape.large
    property real bottomSpacer: 0

    readonly property var capacities: ({
            apps: 5,
            wallpapers: 2
        })
    readonly property bool horizontalSelection: false
    readonly property int maxVisibleRows: 8
    readonly property real rowsHeight: {
        const count = Math.min(maxVisibleRows, results.length);
        const listH = count > 0 ? count * (style.resultRowHeight + style.resultRowSpacing) - style.resultRowSpacing : 0;
        return listH;
    }

    signal selectionRequested(int index)
    signal activationRequested(string id)

    function navigationIndex(direction) {
        if (!results || results.length === 0)
            return -1;
        if (selectedIndex < 0)
            return 0;
        return Math.max(0, Math.min(results.length - 1, selectedIndex + (direction === "up" ? -1 : 1)));
    }

    CaelestiaResultList {
        anchors.fill: parent
        arrival: root.arrival
        results: root.results
        style: root.style
        quickKeys: root.quickKeys
        selectedIndex: root.selectedIndex
        query: root.query
        unifiedSearch: true
        viewportMaskRadius: root.viewportMaskRadius
        bottomSpacer: root.bottomSpacer
        onSelectionRequested: idx => root.selectionRequested(idx)
        onActivationRequested: idx => {
            const item = root.results[idx];
            if (item && item.id !== undefined)
                root.activationRequested(String(item.id));
        }
    }
}
