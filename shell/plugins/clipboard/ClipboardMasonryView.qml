pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import "ClipboardMasonry.js" as Masonry

// Deterministic shortest-column staggered masonry view with 2D spatial keyboard navigation.
Item {
    id: root

    property var entries: []
    property int currentIndex: -1
    property bool hoverEnabled: true
    property bool altHeld: false
    property bool actionRunning: false
    property string actionEntryId: ""
    property string actionState: "idle"
    property bool canPaste: true
    property bool selecting: false
    property var markedIds: []
    signal markRequested(int idx)

    property var _layoutPositions: []
    property real _totalContentHeight: 0
    property int _columnCount: 3
    property real _maxCardHeight: 0
    readonly property var metrics: ({
        body: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.lineHeight),
        header: M3Tokens.padding.medium * 2 + M3Tokens.size.controlXS + M3Tokens.spacing.small,
        gap: M3Tokens.spacing.medium,
        inset: M3Tokens.spacing.small,
        minColumn: Math.max(M3Tokens.dp(212), M3Tokens.scaledSize(192))
    })
    readonly property real viewportMaskRadius: M3Tokens.shape.largeIncreased
    readonly property real bottomSpacer: M3Tokens.shape.largeIncreased + M3Tokens.spacing.small
    readonly property int edgeInset: metrics.inset
    property real _lastPointerX: -1
    property real _lastPointerY: -1

    signal currentIndexChangedRequested(int idx)
    signal pasteRequested(int idx)
    signal copyRequested(int idx)
    signal pinRequested(int idx)
    signal deleteRequested(int idx)
    signal previewRequested(int idx)
    signal contextMenuRequested(int idx, real sceneX, real sceneY)
    signal pointerMoved

    readonly property var visibleEntries: visible ? entries : []

    function pageStep(): int {
        return _columnCount * Math.max(1, Math.floor(height / (metrics.header + metrics.body * 3)));
    }

    function recomputeLayout(): void {
        if (!flickable)
            return;
        const result = Masonry.layout(root.visibleEntries, root.width, root.metrics);
        root._columnCount = result.columns;
        root._maxCardHeight = result.maxHeight;
        root._layoutPositions = result.positions;
        root._totalContentHeight = result.height;
        if (!root.hoverEnabled)
            root.ensureCurrentVisible();
        syncViewport();
    }

    // Only instantiate notes in and around the viewport. Incremental changes
    // preserve images and pointer state on the notes still in view.
    function syncViewport(): void {
        if (!flickable || !slots)
            return;
        const range = Masonry.range(root._layoutPositions, root._maxCardHeight, flickable.bucket * flickable.step, flickable.height, flickable.step);
        while (slots.count && slots.get(0).sourceIndex < range.first)
            slots.remove(0);
        while (slots.count && slots.get(slots.count - 1).sourceIndex >= range.end)
            slots.remove(slots.count - 1);
        if (!slots.count && range.first < range.end)
            slots.append({sourceIndex: range.first});
        if (slots.count) {
            for (let i = slots.get(0).sourceIndex - 1; i >= range.first; i--)
                slots.insert(0, {sourceIndex: i});
            for (let i = slots.get(slots.count - 1).sourceIndex + 1; i < range.end; i++)
                slots.append({sourceIndex: i});
        }
    }

    function resetScroll(): void {
        flickable.cancelFlick();
        flickable.contentY = 0;
    }

    function resetView(): void {
        root.resetScroll();
        root.recomputeLayout();
    }

    function ensureIndexAvailable(idx: int): void {
        if (root.visible && idx >= root._layoutPositions.length && idx < root.entries.length)
            root.recomputeLayout();
    }

    function pasteAt(index: int): void {
        root.currentIndexChangedRequested(index);
        if (!root.selecting)
            root.pasteRequested(index);
    }

    function ensureCurrentVisible(): void {
        const idx = root.currentIndex;
        if (idx < 0 || idx >= root._layoutPositions.length)
            return;
        const pos = root._layoutPositions[idx];
        const pad = root.edgeInset + M3Tokens.padding.extraSmall;
        const top = pos.y - pad;
        const bottom = pos.y + pos.h + pad;
        const viewTop = flickable.contentY;
        const viewBottom = flickable.contentY + flickable.height;
        if (top < viewTop) {
            flickable.contentY = Math.max(0, top);
        } else if (bottom > viewBottom) {
            const maxY = Math.max(0, flickable.contentHeight - flickable.height);
            flickable.contentY = Math.min(maxY, bottom - flickable.height);
        }
    }

    function moveVertical(delta: int): int {
        const positions = root._layoutPositions;
        const count = positions.length;
        if (count === 0)
            return -1;
        if (root.currentIndex < 0 || root.currentIndex >= count)
            return root.currentIndex < 0 ? 0 : count - 1;
        const cur = positions[root.currentIndex];
        const sameCol = positions.filter(p => p.col === cur.col);
        const posInCol = sameCol.findIndex(p => p.index === cur.index);
        const nextPosInCol = posInCol + delta;
        if (nextPosInCol >= 0 && nextPosInCol < sameCol.length)
            return sameCol[nextPosInCol].index;
        // Fallback linear wrap across edge
        return Math.max(0, Math.min(count - 1, root.currentIndex + delta));
    }

    function moveHorizontal(delta: int): int {
        const positions = root._layoutPositions;
        const count = positions.length;
        if (count === 0)
            return -1;
        if (root.currentIndex < 0 || root.currentIndex >= count)
            return 0;
        const cur = positions[root.currentIndex];
        const targetCol = cur.col + delta;
        if (targetCol < 0 || targetCol >= root._columnCount)
            return root.currentIndex;
        const curMidY = cur.y + cur.h / 2;
        let bestIdx = root.currentIndex;
        let bestDist = 1e9;
        for (let i = 0; i < positions.length; i++) {
            const p = positions[i];
            if (p.col !== targetCol)
                continue;
            const dist = Math.abs((p.y + p.h / 2) - curMidY);
            if (dist < bestDist) {
                bestDist = dist;
                bestIdx = p.index;
            }
        }
        return bestIdx;
    }

    onMetricsChanged: recomputeLayout()
    onVisibleEntriesChanged: recomputeLayout()
    onCurrentIndexChanged: if (!root.hoverEnabled) ensureCurrentVisible()
    onWidthChanged: recomputeLayout()

    ListModel { id: slots }

    Flickable {
        id: flickable
        anchors.fill: parent
        clip: true
        readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)
        layer.enabled: root.visible && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: flickable.width
                height: flickable.height
                color: "white"
                antialiasing: true
                topLeftRadius: flickable.maskRadius
                topRightRadius: flickable.maskRadius
                bottomLeftRadius: flickable.maskRadius
                bottomRightRadius: flickable.maskRadius
            }
        }
        contentWidth: width
        readonly property real step: Math.max(M3Tokens.dp(96), Math.ceil(height / 4))
        readonly property int bucket: Math.max(0, Math.floor(contentY / step))
        contentHeight: root._totalContentHeight + root.bottomSpacer
        onBucketChanged: root.syncViewport()
        onHeightChanged: {
            if (!root.hoverEnabled)
                root.ensureCurrentVisible();
            root.syncViewport();
        }
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: StyledScrollBar {}
        WheelScrollController {
            flickable: flickable
        }

        Item {
            width: flickable.width
            height: root._totalContentHeight

            Repeater {
                model: slots

                delegate: ClipboardNoteCard {
                    required property int sourceIndex
                    readonly property var pos: root._layoutPositions[sourceIndex] || {x: 0, y: 0, w: 0, h: 0}

                    x: pos.x
                    y: pos.y
                    width: pos.w
                    height: pos.h

                    entry: root.visibleEntries[sourceIndex] || null
                    cardIndex: sourceIndex
                    selected: sourceIndex === root.currentIndex
                    selecting: root.selecting
                    markOrder: root.markedIds.indexOf(entryId) + 1
                    quickIndex: sourceIndex + 1
                    altHeld: root.altHeld
                    hoverEnabled: root.hoverEnabled
                    actionRunning: root.actionRunning
                    actionForThis: root.actionEntryId !== "" && root.actionEntryId === entryId
                    actionState: root.actionState
                    canPaste: root.canPaste

                    onHoveredIndex: idx => {
                        if (root.hoverEnabled && idx !== root.currentIndex)
                            root.currentIndexChangedRequested(idx);
                    }
                    onClicked: {
                        if (root.selecting)
                            root.markRequested(sourceIndex);
                        else
                            root.currentIndexChangedRequested(sourceIndex);
                    }
                    onDoubleClicked: root.pasteAt(sourceIndex)
                    onPasteClicked: root.pasteAt(sourceIndex)
                    onCopyClicked: {
                        root.currentIndexChangedRequested(sourceIndex);
                        root.copyRequested(sourceIndex);
                    }
                    onPinClicked: root.pinRequested(sourceIndex)
                    onDeleteClicked: root.deleteRequested(sourceIndex)
                    onContextMenuRequested: (sx, sy) => root.contextMenuRequested(sourceIndex, sx, sy)
                }
            }
        }
    }

    // PointerMoveGate: unlock hover only when pointer coordinates actually move (never blocks child hover/clicks)
    HoverHandler {
        id: pointerGate
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onPointChanged: {
            const p = point.position;
            if (Math.abs(p.x - root._lastPointerX) > 1.5 || Math.abs(p.y - root._lastPointerY) > 1.5) {
                root._lastPointerX = p.x;
                root._lastPointerY = p.y;
                root.pointerMoved();
            }
        }
    }
}
