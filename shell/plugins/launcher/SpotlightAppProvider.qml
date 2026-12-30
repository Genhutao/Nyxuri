import QtQuick
import Quickshell
import qs.services
import "./SpotlightLocalSearch.js" as LocalSearch

Item {
    id: root

    property string query: ""
    property var results: []
    property int limit: 50
    property bool hasMore: false
    property int loadedLimit: 0
    property string order: UiPreferences.spotlightAppOrder
    onOrderChanged: rebuild()

    function release() {
        root.loadedLimit = 0;
        root.hasMore = false;
        root.results = [];
    }

    function loadMore(minimumCount) {
        if (!active || !root.hasMore || LauncherState.externalDragActive)
            return;
        // Double the ranked prefix only while browsing. Keep the normal
        // type-to-search path bounded even after a long scrolling session.
        root.rebuild(Math.max(root.loadedLimit * 2, minimumCount || 0));
    }

    function rebuild(requested) {
        if (!active || LauncherState.externalDragActive)
            return;
        root.loadedLimit = Math.max(1, requested || root.limit);
        const next = LocalSearch.appResults(ApplicationService.launcherApplications, query, {
            order: root.order,
            history: SpotlightAppUsage.records,
            now: Date.now(),
            limit: root.loadedLimit + 1
        });
        root.hasMore = next.length > root.loadedLimit;
        if (root.hasMore)
            next.pop();
        root.results = next;
    }

    function execute(index) {
        const result = root.results[index];
        if (!active || !result || !result.appObject || result.appObject.dragOnly)
            return false;
        return SpotlightAppUsage.launch(result.id);
    }

    property bool active: true
    onActiveChanged: rebuild()

    onQueryChanged: rebuild()
    onLimitChanged: rebuild()
    Component.onCompleted: rebuild()

    Connections {
        target: LauncherState
        function onExternalDragActiveChanged() {
            if (!LauncherState.externalDragActive)
                root.rebuild(root.loadedLimit);
        }
    }

    Connections {
        target: SpotlightAppUsage
        function onReadyChanged() {
            if (SpotlightAppUsage.ready)
                root.rebuild();
        }
    }

    Connections {
        target: ApplicationService

        function onLauncherApplicationsChanged() {
            LocalSearch.clearAppSearchCache();
            root.rebuild();
        }
    }
}
