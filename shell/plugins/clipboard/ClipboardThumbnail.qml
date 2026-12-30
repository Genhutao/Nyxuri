import QtQuick
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3

// The containing view loads this only for image rows inside its render window.
Rectangle {
    id: root

    required property string entryId
    property string previewUrl: ""
    property bool failed: false

    color: M3Tokens.color.m3surfaceContainerHighest
    readonly property string url: {
        if (root.previewUrl)
            return root.previewUrl;
        const revision = ClipboardService.detailsRevision;
        return String(ClipboardService.detailsById[root.entryId]?.previewUrl || "");
    }

    function ensureImage(): void {
        if (visible && !ClipboardService.historyHidden && !url && entryId)
            ClipboardService.inspect(entryId);
    }

    Component.onCompleted: Qt.callLater(root.ensureImage)
    onVisibleChanged: if (visible) Qt.callLater(root.ensureImage)
    onEntryIdChanged: {
        failed = false;
        Qt.callLater(root.ensureImage);
    }

    Connections {
        target: ClipboardService
        function onInspectFailed(id, code, message) {
            if (String(id) === root.entryId)
                root.failed = true;
        }
    }

    Image {
        id: thumb
        anchors.fill: parent
        source: root.url
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: Math.ceil(width * 2)
        sourceSize.height: Math.ceil(height * 2)
        layer.enabled: visible && status === Image.Ready && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: thumb.width
                height: thumb.height
                radius: root.radius
            }
        }
    }

    Loader {
        anchors.centerIn: parent
        active: visible && thumb.status !== Image.Ready
        sourceComponent: root.failed || thumb.status === Image.Error ? errorSymbol : spinner
    }

    Component {
        id: spinner
        M3.LoadingIndicator {
            running: visible
            size: M3Tokens.size.controlXS
        }
    }

    Component {
        id: errorSymbol
        MaterialSymbol {
            text: "broken_image"
            iconSize: M3Tokens.size.iconM
            color: M3Tokens.color.m3onSurfaceVariant
        }
    }
}
