pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.services

// Fork & Trim from references/caelestia/modules/launcher/WallpaperList.qml
// Centered PathView wallpaper carousel driven by SpotlightWallpaperProvider results.
PathView {
    id: root

    required property var results
    required property int selectedIndex
    required property real maxAvailableWidth
    required property real maxAvailableHeight
    property bool quickKeys: false

    signal selectionRequested(int index)
    signal activationRequested(int index)

    readonly property int captionHeight: M3Tokens.scaledSize(M3Tokens.type.baseline.labelMedium.lineHeight) + M3Tokens.spacing.small
    readonly property int previewWidth: Math.max(1, Math.floor(Math.min(260, maxAvailableWidth - M3Tokens.padding.medium * 2, (maxAvailableHeight - captionHeight - M3Tokens.padding.large * 2) * 16 / 9)))
    readonly property int itemWidth: previewWidth + M3Tokens.padding.medium * 2
    readonly property int numItems: {
        if (maxAvailableWidth <= 0 || results.length === 0)
            return 1;
        const maxItems = Math.max(1, Math.floor(maxAvailableWidth / itemWidth));
        const visible = Math.min(maxItems, 5, results.length);
        if (visible === 2)
            return 1;
        if (visible > 1 && visible % 2 === 0)
            return visible - 1;
        return Math.max(1, visible);
    }

    model: root.results
    currentIndex: Math.max(0, Math.min(root.results.length - 1, root.selectedIndex))
    onCurrentIndexChanged: {
        if (currentIndex >= 0 && currentIndex !== root.selectedIndex)
            root.selectionRequested(currentIndex);
    }

    implicitWidth: Math.min(numItems, Math.max(1, count)) * itemWidth
    implicitHeight: Math.round(previewWidth * 9 / 16) + M3Tokens.padding.large + M3Tokens.padding.medium + captionHeight
    pathItemCount: numItems
    cacheItemCount: 4

    snapMode: PathView.SnapToItem
    preferredHighlightBegin: 0.5
    preferredHighlightEnd: 0.5
    highlightRangeMode: PathView.StrictlyEnforceRange
    highlightMoveDuration: M3Motion.detailActiveFor(root) && M3Motion.travelScale > 0
        ? M3Motion.scaledDuration(M3Motion.effectsSpec(M3Motion.normal).duration) : 0

    delegate: EdgeWallpaperItem {
        previewWidth: root.previewWidth
        quickKeys: root.quickKeys
        // Derive perspective from the live position, including an unfinished
        // swipe. The selected index can change while PathView is still moving.
        focusOffset: root.numItems <= 1 ? 0
            : Math.max(-1, Math.min(1, (root.width / 2 - x - width / 2) / Math.max(1, root.itemWidth)))
        activeCurrentWallpaper: {
            const wp = ActionGateway.wallpaperHost;
            if (!wp)
                return false;
            const cur = wp.currentWallpaper || (wp.wallpaperForScreen ? wp.wallpaperForScreen("") : "");
            if (wp.normalizedPath)
                return wp.normalizedPath(modelData?.path) === wp.normalizedPath(cur);
            return String(modelData?.path || "").trim() === String(cur || "").trim();
        }
        onClicked: idx => {
            root.selectionRequested(idx);
            root.activationRequested(idx);
        }
    }

    path: Path {
        startY: root.height / 2

        PathAttribute {
            name: "z"
            value: 0
        }
        PathLine {
            x: root.width / 2
            relativeY: 0
        }
        PathAttribute {
            name: "z"
            value: 1
        }
        PathLine {
            x: root.width
            relativeY: 0
        }
    }

    WheelHandler {
        onWheel: event => {
            if (event.angleDelta.y > 0)
                root.decrementCurrentIndex();
            else if (event.angleDelta.y < 0)
                root.incrementCurrentIndex();
        }
    }
}
