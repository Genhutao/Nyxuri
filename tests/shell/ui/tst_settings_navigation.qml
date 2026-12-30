import QtQuick
import QtTest
import "SettingsSearchIndex.js" as SearchIndex

Rectangle {
    id: root

    width: 352
    height: 442
    color: "black"

    NexusNavPane {
        id: nav

        anchors.fill: parent
        anchors.margins: 16
        property string opened: ""
        routes: Array.from({ length: 96 }, (_, i) => ({
            id: "page." + i,
            title: "Audio " + i,
            icon: "settings",
            group: Math.floor(i / 5),
            description: "Settings " + i
        }))
        searchEntries: routes
        onRouteActivated: index => nav.currentIndex = index
        onSearchEntryActivated: entry => nav.opened = entry.id
    }

    TestCase {
        name: "SettingsNavigation"
        when: windowShown

        function test_pointer_activation() {
            nav.clearSearch();
            nav.currentIndex = 0;
            const list = Array.from(nav.children).find(child => child instanceof ListView);
            tryCompare(list, "currentIndex", 0);
            tryVerify(() => list.itemAtIndex(1) !== null);
            const row = list.itemAtIndex(1);
            mouseClick(list, 88, row.y - list.contentY + row.height / 2);
            compare(nav.currentIndex, 1);
            mouseClick(nav, 84, 24);
            tryCompare(nav, "searchFocused", true);
            keyClick(Qt.Key_A);
            tryCompare(list, "count", 30);
            mouseClick(nav, nav.width - 28, 26);
            tryCompare(nav, "searchActive", false);
            tryCompare(list, "count", 96);
        }

        function test_focus_and_recycled_rows() {
            compare(SearchIndex.normalize("Ａｕｄｉｏ"), "audio");
            const list = Array.from(nav.children).find(child => child instanceof ListView);
            verify(list);
            tryCompare(list, "count", 96);
            waitForRendering(nav);
            // A software renderer must draw the row surface under the search bar.
            const image = grabImage(nav);
            verify(image.green(120, 110) > 0);
            verify(list.contentItem.children.length < list.count);
            compare(nav.searchIndex.length, 0);

            nav.focusSearch();
            tryCompare(nav, "searchFocused", true);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Return);
            compare(nav.currentIndex, 1);
            keyClick(Qt.Key_Tab);
            tryCompare(list, "activeFocus", true);
            keyClick(Qt.Key_End);
            tryCompare(list, "currentIndex", 95);
            tryVerify(() => list.currentItem.y + list.currentItem.height <= list.contentY + list.height - list.fadeHeight + 1);
            keyClick(Qt.Key_Down);
            tryCompare(list, "currentIndex", 0);
            keyClick(Qt.Key_Up);
            keyClick(Qt.Key_Return);
            compare(nav.currentIndex, 95);
            nav.currentIndex = 26;
            tryCompare(list, "currentIndex", 26);
            keyClick(Qt.Key_Home);
            tryCompare(list, "currentIndex", 0);
            tryVerify(() => list.currentItem.y >= list.contentY + list.fadeHeight - 1);

            nav.focusSearch();
            keyClick(Qt.Key_A);
            tryCompare(list, "count", 30);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Return);
            compare(nav.opened, nav.filteredSearchResults[1].id);
            nav.focusSearch();
            keyClick(Qt.Key_Z);
            compare(nav.searchQuery.toLowerCase(), "z");
            tryCompare(list, "count", 0);
            keyClick(Qt.Key_Escape);
            tryCompare(list, "count", 96);
            compare(nav.searchIndex.length, 0);
            compare(nav.currentIndex, 26);
        }
    }
}
