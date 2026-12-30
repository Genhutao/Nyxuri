pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../services/ClipboardParser.js" as ClipboardParser
import "ClipboardView.js" as ClipboardView
import "ClipboardKeys.js" as ClipboardKeys
import qs.ui.m3 as M3

// M3 Expressive independent clipboard overlay with staggered masonry notes,
// master-detail split, and compact list layouts.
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

    WlrLayershell.namespace: "nyxuri-shell-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (root.windowPhase === "hidden" || root.windowPhase === "closing") ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    signal closedAndHidden

    property string windowPhase: "hidden"
    readonly property real revealProgress: panelReveal.spatialProgress
    property string searchText: ""
    property string activeCategory: "all"
    property bool showClearConfirm: false
    property bool quickPreviewOpen: false
    property string _menuEntryId: ""
    property bool keyboardNavActive: false
    property bool altHeld: false
    readonly property bool concealed: ClipboardService.historyHidden
    readonly property bool live: windowPhase === "open" || windowPhase === "opening"
    readonly property bool canRead: live && !concealed
    readonly property bool _actionBusy: feedback.busy || batch.active
    property var sourceRows: []
    property var sourceById: ({})
    property var sourceCounts: ({})
    property int sourceDetailsRevision: -1
    readonly property var _keyConstants: ClipboardKeys.constants(Qt)
    property string _pendingPasteAfterCloseId: ""
    property string _pendingPasteShortcut: ""
    property int currentIndex: -1
    property var filteredEntries: []
    property var availableCategories: []
    property bool _pendingViewReset: false
    property bool _openingList: false

    readonly property string layoutMode: UiPreferences.spotlightClipboardStyle
    readonly property bool notesMode: layoutMode === "notes"
    readonly property bool detailsMode: layoutMode === "details"

    onNotesModeChanged: {
        if (notesMode && activeCategory !== "all") {
            activeCategory = "all";
            _pendingViewReset = true;
            rebuildFiltered();
        }
    }
    readonly property int panelWidth: M3Tokens.dp(notesMode || detailsMode ? 896 : 584)
    readonly property int panelMaxHeight: M3Tokens.dp(notesMode ? 640 : 616) + Math.max(0, M3Tokens.scaledSize(120) - 120)
    readonly property bool available: ClipboardService.canList
    readonly property string selectedEntryId: {
        const idx = root.currentIndex;
        if (idx >= 0 && idx < filteredEntries.length)
            return String(filteredEntries[idx].id || "");
        return "";
    }

    function setSearchText(value: string): void {
        root.searchText = value.slice(0, 2048);
    }

    function indexOfEntryId(id: string): int {
        return ClipboardView.indexOfEntryId(root.filteredEntries, id);
    }

    function menuIndex(): int {
        return ClipboardView.menuIndex(root.filteredEntries, root._menuEntryId);
    }

    function togglePrivacy(): void {
        ClipboardService.historyHidden = !root.concealed;
    }

    onConcealedChanged: {
        root.quickPreviewOpen = false;
        root.showClearConfirm = false;
        entryContextMenu.close();
        root.activeCategory = "all";
        root.setSearchText("");
        if (root.concealed) {
            ClipboardService.cancelPendingInspections();
            discardRows();
            panelContainer.forceActiveFocus();
        } else if (root.live) {
            root._openingList = true;
            ClipboardService.refresh(ClipboardService.historyLimit);
            rebuildSource();
            focusInput();
        }
    }

    function cycleLayout(): void {
        const next = ClipboardView.nextLayout(root.layoutMode);
        root.quickPreviewOpen = false;
        UiPreferences.setSpotlightClipboardStyle(next);
    }

    function openWindow(): void {
        if (root.windowPhase === "open" || root.windowPhase === "opening") {
            focusInput();
            return;
        }
        root.setSearchText("");
        root.activeCategory = "all";
        root.showClearConfirm = false;
        root.quickPreviewOpen = false;
        root._menuEntryId = "";
        if (entryContextMenu.opened)
            entryContextMenu.close();
        root.altHeld = false;
        root.keyboardNavActive = false;
        root._pendingViewReset = true;
        root._pendingPasteAfterCloseId = "";
        root._pendingPasteShortcut = "";
        root.visible = true;
        root.windowPhase = "opening";
        panelReveal.open = true;
        if (root.canRead) {
            root._openingList = true;
            ClipboardService.refresh(ClipboardService.historyLimit);
            rebuildSource();
        }
        focusInput();
    }

    function requestClose(): void {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return;
        root.windowPhase = "closing";
        root.showClearConfirm = false;
        root.quickPreviewOpen = false;
        root._menuEntryId = "";
        if (entryContextMenu.opened)
            entryContextMenu.close();
        root.altHeld = false;
        detailUpdates.stop();
        searchInspect.stop();
        ClipboardService.cancelPendingInspections();
        panelReveal.open = false;
    }

    function toggleWindow(): void {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            openWindow();
        else
            requestClose();
    }

    function focusInput(): void {
        Qt.callLater(() => {
            if (root.canRead)
                headerBar.focusSearch();
            else if (root.live)
                panelContainer.forceActiveFocus();
        });
    }

    function discardRows(): void {
        root.sourceRows = [];
        root.sourceById = {};
        root.filteredEntries = [];
        root.currentIndex = -1;
    }

    function entryCategory(entry): string {
        return ClipboardParser.entryCategory(entry);
    }

    function rebuildSource(): void {
        if (!root.canRead)
            return;
        detailUpdates.stop();
        const source = [];
        const index = Object.create(null);
        const previous = root.sourceById;
        const pins = ClipboardService.pins || [];
        for (const pin of pins) {
            const row = ClipboardView.indexedRow(previous[pin.id], pin, null, ClipboardService._buildPinEntry);
            index[pin.id] = row;
            source.push(row);
        }
        const history = ClipboardService.entries || [];
        const details = ClipboardService.detailsById;
        for (const entry of history) {
            if (entry.pinned === true)
                continue;
            const row = ClipboardView.indexedRow(previous[entry.id], entry, details[entry.id], null);
            index[entry.id] = row;
            source.push(row);
        }
        root.sourceRows = source;
        root.sourceById = index;
        root.sourceDetailsRevision = ClipboardService.detailsRevision;
        root.sourceCounts = ClipboardView.categoryCounts(source, root.entryCategory);
        root.availableCategories = ClipboardView.visibleCategories(categoryBar.categoryDefinitions(), root.sourceCounts, "all");
        root.rebuildFiltered();
    }

    function rebuildFiltered(): void {
        if (!root.canRead)
            return;
        const needle = root.searchText.trim();
        const source = root.sourceRows;
        const previousId = root.selectedEntryId;
        const counts = root.sourceCounts;
        const effectiveCategory = ClipboardView.resolveEffectiveCategory(root.activeCategory, counts);
        if (effectiveCategory !== root.activeCategory)
            root.activeCategory = effectiveCategory;

        const next = ClipboardView.filterEntries(source, effectiveCategory, needle, root.entryCategory);

        if (ClipboardView.sameRows(root.filteredEntries, next) && !root._pendingViewReset)
            return;
        root.filteredEntries = next;
        if (root._menuEntryId !== "" && root.indexOfEntryId(root._menuEntryId) < 0) {
            root._menuEntryId = "";
            if (entryContextMenu.opened)
                entryContextMenu.close();
        }
        if (next.length === 0) {
            root.setCurrentIndex(-1);
        } else if (root._pendingViewReset) {
            root._pendingViewReset = false;
            root.setCurrentIndex(0);
            Qt.callLater(() => {
                if (root.notesMode)
                    masonryView.resetScroll();
                else
                    entryList.positionViewAtBeginning();
            });
        } else {
            const restored = ClipboardView.findRestoredIndex(next, previousId);
            root.setCurrentIndex(restored >= 0 ? restored : 0);
        }
    }

    function setCurrentIndex(idx: int): void {
        root.currentIndex = ClipboardView.clampIndex(root.filteredEntries.length, idx);
        if (root.notesMode)
            masonryView.ensureIndexAvailable(root.currentIndex);
        else
            entryList.setCurrentIndex(root.currentIndex);
    }

    function cycleCategory(delta: int): void {
        const cats = root.availableCategories;
        if (!cats || cats.length <= 1)
            return;
        root.activeCategory = ClipboardView.cycleCategoryValue(cats, root.activeCategory, delta);
        root._pendingViewReset = true;
        rebuildFiltered();
    }

    function activateAt(idx: int, keepOpen: bool, plainText: bool, autoPaste: bool): void {
        if (!root.canRead || root.showClearConfirm || idx < 0 || idx >= root.filteredEntries.length)
            return;
        const entry = root.filteredEntries[idx];
        if (batch.selecting)
            batch.toggle(entry, false);
        else
            feedback.activate(String(entry.id || ""), keepOpen, plainText, autoPaste);
    }

    function pinAt(idx: int): void {
        if (!root.canRead || batch.selecting || root.showClearConfirm || idx < 0 || idx >= root.filteredEntries.length)
            return;
        ClipboardService.togglePin(String(root.filteredEntries[idx].id));
    }

    function deleteAt(idx: int): void {
        if (!root.canRead || batch.selecting || root.showClearConfirm || idx < 0 || idx >= root.filteredEntries.length)
            return;
        if (!root._actionBusy)
            ClipboardService.deleteEntry(String(root.filteredEntries[idx].id));
    }

    function openContextMenu(idx: int, sceneX: real, sceneY: real): void {
        if (!root.canRead || batch.selecting || root.showClearConfirm || idx < 0 || idx >= root.filteredEntries.length)
            return;
        root.setCurrentIndex(idx);
        root._menuEntryId = String(root.filteredEntries[idx]?.id || "");
        let lx = panelSurface.width / 2 - entryContextMenu.width / 2;
        let ly = (panelSurface.height - entryContextMenu.implicitHeight) / 2;
        if (sceneX >= 0 && sceneY >= 0) {
            const pt = panelSurface.mapFromItem(null, sceneX, sceneY);
            lx = pt.x;
            ly = pt.y;
        }
        const inset = M3Tokens.spacing.small;
        const maxX = Math.max(inset, panelSurface.width - entryContextMenu.width - inset);
        const maxY = Math.max(inset, panelSurface.height - entryContextMenu.implicitHeight - inset);
        entryContextMenu.popup(panelSurface, Math.max(inset, Math.min(maxX, lx)), Math.max(inset, Math.min(maxY, ly)));
    }

    function moveVertical(delta: int): void {
        const count = root.filteredEntries.length;
        if (count === 0)
            return;
        root.keyboardNavActive = true;
        if (root.notesMode) {
            const next = masonryView.moveVertical(delta);
            if (next >= 0)
                root.setCurrentIndex(next);
        } else {
            const cur = root.currentIndex < 0 ? 0 : root.currentIndex;
            root.setCurrentIndex(Math.max(0, Math.min(count - 1, cur + delta)));
        }
    }

    function moveHorizontal(delta: int): void {
        if (!root.notesMode || root.filteredEntries.length === 0)
            return;
        root.keyboardNavActive = true;
        const next = masonryView.moveHorizontal(delta);
        if (next >= 0)
            root.setCurrentIndex(next);
    }

    function markAt(index: int, extend: bool): void {
        if (!root.canRead || root._actionBusy || root.showClearConfirm || index < 0 || index >= root.filteredEntries.length)
            return;
        root.setCurrentIndex(index);
        batch.toggle(root.filteredEntries[index], extend);
    }

    function handleOverlayKey(event): void {
        if (!root.live || headerBar.composing)
            return;
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
        const alt = (event.modifiers & Qt.AltModifier) !== 0;
        // Virtual keyboards may send only a modifier mask, with no Alt release event.
        root.altHeld = event.key === Qt.Key_Alt || (root.altHeld && alt);
        const action = ClipboardKeys.resolveKeyAction({
            key: event.key,
            ctrl: ctrl,
            shift: shift,
            alt: alt
        }, root._keyConstants, {
            notesMode: root.notesMode,
            narrowDetails: entryList.narrowDetails,
            repeating: event.isAutoRepeat,
            editing: headerBar.editing,
            privacy: root.concealed,
            selecting: batch.selecting,
            joining: batch.active,
            hasHistory: ClipboardService.entries.length > 0,
            menuOpened: entryContextMenu.opened,
            quickPreviewOpen: root.quickPreviewOpen,
            showClearConfirm: root.showClearConfirm,
            searchText: root.searchText,
            activeCategory: root.activeCategory,
            currentIndex: root.currentIndex,
            count: root.filteredEntries.length,
            selectedEntryId: root.selectedEntryId
        });
        if (!action.accepted && action.action === "")
            return;
        event.accepted = true;
        switch (action.action) {
        case "togglePrivacy":
            root.togglePrivacy();
            break;
        case "toggleSelection":
            root.markAt(action.index, false);
            break;
        case "extendSelection":
            root.markAt(root.currentIndex, true);
            root.moveVertical(action.delta);
            root.markAt(root.currentIndex, true);
            break;
        case "cycleSeparator":
            batch.changeSeparator();
            break;
        case "copySelection":
            batch.submit();
            break;
        case "cancelSelection":
            batch.cancel();
            break;
        case "movePage":
        case "moveTo":
            root.keyboardNavActive = true;
            const step = root.notesMode ? masonryView.pageStep() : entryList.pageStep;
            root.setCurrentIndex(action.action === "moveTo" ? action.index : root.currentIndex + action.delta * step);
            break;
        case "activate":
            if (action.select === true)
                root.setCurrentIndex(action.index);
            root.activateAt(action.index, action.keepOpen, action.plainText, action.autoPaste);
            break;
        case "contextMenu":
            root.openContextMenu(action.index, -1, -1);
            break;
        case "closeMenu":
            entryContextMenu.close();
            break;
        case "closePreview":
            root.quickPreviewOpen = false;
            break;
        case "cancelClear":
            root.showClearConfirm = false;
            break;
        case "clearSearch":
            root.setSearchText("");
            break;
        case "resetCategory":
            root.activeCategory = "all";
            root.rebuildFiltered();
            break;
        case "requestClose":
            root.requestClose();
            break;
        case "cycleCategory":
            root.cycleCategory(action.delta);
            break;
        case "moveVertical":
            root.moveVertical(action.delta);
            break;
        case "pinAt":
            root.pinAt(action.index);
            break;
        case "moveHorizontal":
            root.moveHorizontal(action.delta);
            break;
        case "toggleQuickPreview":
            root.quickPreviewOpen = !root.quickPreviewOpen;
            break;
        case "undoDelete":
            ClipboardService.undoDelete();
            break;
        case "cycleLayout":
            root.cycleLayout();
            break;
        case "clearAll":
            root.confirmClear();
            break;
        case "askClear":
            root.showClearConfirm = true;
            break;
        case "deleteAt":
            root.deleteAt(action.index);
            break;
        }
    }

    function confirmClear(): void {
        if (root.showClearConfirm && root.canRead && !root._actionBusy && !batch.selecting) {
            root.showClearConfirm = false;
            ClipboardService.clear(true);
        }
    }

    onSearchTextChanged: {
        if (!root.canRead)
            return;
        root._pendingViewReset = true;
        if (root.sourceDetailsRevision !== ClipboardService.detailsRevision)
            root.rebuildSource();
        else
            root.rebuildFiltered();
        searchInspect.stop();
        if (root.searchText.trim())
            searchInspect.restart();
    }

    Timer {
        id: searchInspect
        interval: 180
        onTriggered: {
            if (!root.canRead || !root.searchText.trim())
                return;
            const source = ClipboardService.entries || [];
            for (let i = 0; i < Math.min(source.length, 30); i++) {
                const entry = source[i];
                if (entry.payloadKind === "text" && !entry.pinned && !ClipboardService.detailsById[entry.id])
                    ClipboardService.inspect(String(entry.id));
            }
        }
    }

    Timer {
        id: detailUpdates
        interval: 80
        onTriggered: root.rebuildSource()
    }

    Connections {
        target: ClipboardService
        enabled: root.canRead
        function onRevisionChanged() {
            if (root._openingList && !root.keyboardNavActive && !batch.selecting && !root.searchText && !root.quickPreviewOpen)
                root._pendingViewReset = true;
            root._openingList = false;
            if (batch.active)
                batch.invalidate();
            Qt.callLater(root.rebuildSource);
        }
        function onDetailsRevisionChanged() {
            if (root.searchText.trim() && !detailUpdates.running)
                detailUpdates.start();
        }
        function onPinnedChanged() { Qt.callLater(root.rebuildSource); }
        function onDeleted(id) { root.rebuildSource(); }
        function onCleared() {
            root.showClearConfirm = false;
            root.quickPreviewOpen = false;
            root.rebuildSource();
        }
    }

    ClipboardBatchBackend {
        id: batch
        contextActive: root.canRead
        byId: root.sourceById
        onFailed: message => feedback.fail(message)
        onTextReady: value => feedback.copyText(value, true)
    }

    ClipboardFeedback {
        id: feedback
        listening: root.canRead
        onSelectionCopied: batch.cancel()
        onCloseRequested: root.requestClose()
        onPasteRequested: (id, shortcut) => {
            root._pendingPasteAfterCloseId = id;
            root._pendingPasteShortcut = shortcut;
            root.requestClose();
        }
    }

    M3.RevealContainer {
        id: panelReveal
        controllerOnly: true
        originEdge: "top"
        revealMode: "grow"
        speed: M3Motion.normal
        onOpened: {
            if (root.windowPhase === "opening") {
                root.windowPhase = "open";
                root.focusInput();
            }
        }
        onClosed: {
            if (root.windowPhase === "closing") {
                const pendingPasteId = root._pendingPasteAfterCloseId;
                const pendingPasteShortcut = root._pendingPasteShortcut;
                root._pendingPasteAfterCloseId = "";
                root._pendingPasteShortcut = "";
                root.windowPhase = "hidden";
                root.visible = false;
                root.discardRows();
                root.closedAndHidden();
                if (pendingPasteId !== "")
                    ClipboardService.triggerPasteKeystroke(pendingPasteId, pendingPasteShortcut);
            }
        }
    }

    CompositorBlurRegion {
        targetWindow: root
        backgroundItem: panelBlurAnchor
        blurEnabled: root.visible && panelReveal.settled && PersonalizationConfig.spotlightBlurEnabled
    }

    // Soft scrim + click outside to close
    Rectangle {
        anchors.fill: parent
        color: Appearance.applyAlpha(M3Tokens.color.m3scrim, Math.max(0, Math.min(1, panelReveal.effectsProgress)) * 0.24)

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: root.requestClose()
        }
    }

    FocusScope {
        id: panelContainer
        focus: true
        width: Math.min(root.panelWidth, Math.max(0, root.width - M3Tokens.padding.extraLarge))
        height: Math.min(root.panelMaxHeight, Math.max(0, root.height - M3Tokens.padding.extraLarge))
        anchors.centerIn: parent

        Behavior on width {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        Behavior on height {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        opacity: Math.max(0, Math.min(1, panelReveal.effectsProgress))
        scale: M3Motion.reducedMotion ? 1 : (0.95 + 0.05 * panelReveal.spatialProgress)
        transform: Translate {
            y: M3Motion.reducedMotion ? 0 : ((1 - panelReveal.spatialProgress) * -M3Tokens.spacing.large)
        }

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => root.handleOverlayKey(event)
        Keys.onReleased: event => {
            if (event.key === Qt.Key_Alt)
                root.altHeld = false;
        }

        // Block clicks inside panel from reaching backdrop scrim
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: panelBlurAnchor
            anchors.fill: parent
            readonly property real radius: M3Tokens.shape.extraLarge
        }

        M3.Elevation {
            anchors.fill: panelSurface
            radius: panelSurface.radius
            level: 2
        }

        Rectangle {
            id: panelSurface
            anchors.fill: parent
            radius: M3Tokens.shape.extraLarge
            antialiasing: true
            color: Appearance.applyAlpha(M3Tokens.color.m3surfaceContainerLow, PersonalizationConfig.spotlightOpacity >= 0 ? PersonalizationConfig.spotlightOpacity : PersonalizationConfig.shellBackgroundOpacity)
            border.width: M3Tokens.size.divider
            border.color: M3Tokens.surfaceBorder(M3Tokens.color.m3outlineVariant)
            clip: true

            ColumnLayout {
                anchors.fill: parent
                visible: !root.concealed
                readonly property bool compact: panelSurface.width < M3Tokens.dp(440) || panelSurface.height < M3Tokens.dp(400)
                anchors.margins: compact ? M3Tokens.padding.small : M3Tokens.padding.large
                spacing: compact ? M3Tokens.spacing.extraSmall : M3Tokens.spacing.medium

                ClipboardHeaderBar {
                    id: headerBar
                    searchText: root.searchText
                    resultCount: root.filteredEntries.length
                    notesMode: root.notesMode
                    detailsMode: root.detailsMode
                    showClearConfirm: root.showClearConfirm
                    selecting: batch.selecting
                    actionBusy: root._actionBusy
                    onPrivacyRequested: root.togglePrivacy()
                    onSelectionRequested: {
                        root.quickPreviewOpen = false;
                        if (batch.selecting)
                            batch.cancel();
                        else
                            batch.selecting = true;
                        root.focusInput();
                    }
                    onClearConfirmed: root.confirmClear()
                    onSearchEdited: value => root.setSearchText(value)
                    onCycleLayoutRequested: root.cycleLayout()
                    onClearConfirmRequested: root.showClearConfirm = true
                    onClearCancelRequested: root.showClearConfirm = false
                    onCloseRequested: root.requestClose()
                    onKeyPressed: event => root.handleOverlayKey(event)
                    onAltReleased: root.altHeld = false
                }

                ClipboardBatchBar {
                    visible: batch.selecting
                    controller: batch
                    entries: root.filteredEntries
                }

                ClipboardCategoryBar {
                    id: categoryBar
                    visible: !root.notesMode && root.available && root.availableCategories.length > 1
                    categories: root.availableCategories
                    activeCategory: root.activeCategory
                    onCategorySelected: value => {
                        root.activeCategory = value;
                        root._pendingViewReset = true;
                        root.rebuildFiltered();
                    }
                }

                // Main Content Body
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    enabled: !root.showClearConfirm && !batch.active

                    // 1. Staggered Masonry Notes View
                    ClipboardMasonryView {
                        id: masonryView
                        anchors.fill: parent
                        visible: root.notesMode && root.available && root.filteredEntries.length > 0
                        entries: root.filteredEntries
                        selecting: batch.selecting
                        markedIds: batch.ids
                        onMarkRequested: idx => root.markAt(idx, false)
                        currentIndex: root.currentIndex
                        hoverEnabled: !root.keyboardNavActive
                        altHeld: root.altHeld
                        actionRunning: root._actionBusy
                        actionEntryId: feedback.entryId
                        actionState: feedback.phase
                        canPaste: ClipboardService.canPaste
                        onCurrentIndexChangedRequested: idx => root.setCurrentIndex(idx)
                        onPasteRequested: idx => root.activateAt(idx, false, false, true)
                        onCopyRequested: idx => root.activateAt(idx, false, false, false)
                        onPinRequested: idx => root.pinAt(idx)
                        onDeleteRequested: idx => root.deleteAt(idx)
                        onPreviewRequested: idx => {
                            root.setCurrentIndex(idx);
                            root.quickPreviewOpen = true;
                        }
                        onContextMenuRequested: (idx, sx, sy) => root.openContextMenu(idx, sx, sy)
                        onPointerMoved: root.keyboardNavActive = false
                    }

                    ClipboardEntryList {
                        id: entryList
                        entries: root.filteredEntries
                        selecting: batch.selecting
                        markedIds: batch.ids
                        onMarkRequested: idx => root.markAt(idx, false)
                        currentIndex: root.currentIndex
                        notesMode: root.notesMode
                        detailsMode: root.detailsMode
                        available: root.available
                        selectedEntryId: root.selectedEntryId
                        keyboardNavActive: root.keyboardNavActive
                        altHeld: root.altHeld
                        actionRunning: root._actionBusy
                        actionEntryId: feedback.entryId
                        actionState: feedback.phase
                        canPaste: ClipboardService.canPaste
                        canRestore: ClipboardService.canRestore
                        actionError: feedback.error
                        onSelectRequested: idx => root.setCurrentIndex(idx)
                        onPreviewRequested: root.quickPreviewOpen = true
                        onActivateRequested: (idx, keepOpen, plainText, autoPaste) => root.activateAt(idx, keepOpen, plainText, autoPaste)
                        onPinRequested: idx => root.pinAt(idx)
                        onDeleteRequested: idx => root.deleteAt(idx)
                        onContextMenuRequested: (idx, sx, sy) => root.openContextMenu(idx, sx, sy)
                        onHoverIndexRequested: idx => {
                            root.keyboardNavActive = false;
                            root.setCurrentIndex(idx);
                        }
                        onPointerMoved: root.keyboardNavActive = false
                        onCopyTextRequested: value => feedback.copyText(value, false)
                        onRoutedKey: event => root.handleOverlayKey(event)
                    }

                    ClipboardEmptyState {
                        available: root.available
                        resultCount: root.filteredEntries.length
                        searchText: root.searchText
                        activeCategory: root.activeCategory
                        onResetRequested: {
                            root.activeCategory = "all";
                            root.setSearchText("");
                            root.rebuildFiltered();
                            root.focusInput();
                        }
                    }

                    ClipboardQuickPreview {
                        open: (root.notesMode || entryList.narrowDetails) && root.quickPreviewOpen && !batch.selecting
                        entryId: root.selectedEntryId
                        currentIndex: root.currentIndex
                        canRestore: ClipboardService.canRestore
                        canPaste: ClipboardService.canPaste
                        actionRunning: root._actionBusy
                        actionError: feedback.error
                        onCloseRequested: root.quickPreviewOpen = false
                        onActivateRequested: (idx, keepOpen, plainText, autoPaste) => root.activateAt(idx, keepOpen, plainText, autoPaste)
                        onPinRequested: idx => root.pinAt(idx)
                        onCopyTextRequested: value => feedback.copyText(value, false)
                        onRoutedKey: event => root.handleOverlayKey(event)
                    }
                }
            }

            ClipboardActionMenu {
                id: entryContextMenu
                parent: panelSurface
                menuEntry: root._menuEntryId !== "" && root.menuIndex() >= 0 ? root.filteredEntries[root.menuIndex()] : null
                notesMode: root.notesMode || entryList.narrowDetails
                onClosed: root.focusInput()
                onActivateRequested: (keepOpen, plainText, autoPaste) => root.activateAt(root.menuIndex(), keepOpen, plainText, autoPaste)
                onPreviewRequested: {
                    root.setCurrentIndex(root.menuIndex());
                    root.quickPreviewOpen = true;
                }
                onMarkRequested: root.markAt(root.menuIndex(), false)
                onPinRequested: root.pinAt(root.menuIndex())
                onDeleteRequested: root.deleteAt(root.menuIndex())
            }

            ClipboardActionToast {
                id: actionErrorToast
                actionError: feedback.error
                copied: feedback.phase === "copied" && feedback.entryId === "joined"
            }

            ClipboardUndoSnackbar { enabled: !root.concealed && !batch.selecting && !root.showClearConfirm }

            ClipboardShield {
                anchors.fill: parent
                visible: root.concealed
                onRevealRequested: root.togglePrivacy()
                onCloseRequested: root.requestClose()
            }
        }
    }
}
