import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Column {
    id: root

    property bool available: false
    property int resultCount: 0
    property string searchText: ""
    property string activeCategory: "all"
    readonly property bool filtered: !!searchText.trim() || activeCategory !== "all"
    readonly property bool loading: ClipboardService.loading && !root.resultCount
    readonly property bool compact: parent.height < M3Tokens.dp(220)

    signal resetRequested

    anchors.centerIn: parent
    width: Math.min(M3Tokens.dp(408), parent.width - M3Tokens.padding.large)
    spacing: compact ? M3Tokens.spacing.small : M3Tokens.spacing.medium
    visible: !root.available || root.resultCount === 0

    Loader {
        anchors.horizontalCenter: parent.horizontalCenter
        active: root.visible && root.loading
        sourceComponent: M3.LoadingIndicator {
            size: root.compact ? M3Tokens.size.controlXS : M3Tokens.size.iconXL
            running: visible
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !root.loading && !root.compact
        implicitWidth: M3Tokens.dp(80)
        implicitHeight: implicitWidth
        radius: M3Tokens.shape.extraLarge
        color: !root.available ? M3Tokens.color.m3errorContainer : M3Tokens.color.m3secondaryContainer

        MaterialSymbol {
            anchors.centerIn: parent
            text: !root.available ? "content_paste_off" : root.filtered ? "search_off" : "content_paste"
            iconSize: M3Tokens.size.iconL
            color: !root.available ? M3Tokens.color.m3onErrorContainer : M3Tokens.color.m3onSecondaryContainer
        }
    }

    M3.Label {
        width: parent.width
        text: root.loading ? I18n.tr("Reading…") : !root.available ? I18n.tr("Clipboard history is unavailable")
             : root.filtered ? I18n.tr("No matching results") : I18n.tr("Clipboard history is empty")
        textFormat: Text.PlainText
        role: root.compact ? "labelLarge" : "titleMedium"
        emphasized: true
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }

    M3.Label {
        width: parent.width
        visible: !root.compact && !root.loading && !!text
        text: !root.available ? String(ClipboardService.error?.message || "")
             : root.filtered ? I18n.tr("Try fewer words or remove the current filter.")
             : I18n.tr("Copy text or an image to see it here.")
        textFormat: Text.PlainText
        color: M3Tokens.color.m3onSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
    }

    M3.Button {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !root.loading && (!root.available || root.filtered)
        variant: "tonal"
        icon: root.available ? "filter_alt_off" : "refresh"
        text: root.available ? I18n.tr("Clear filters") : I18n.tr("Retry")
        onClicked: {
            if (root.available)
                root.resetRequested();
            else
                ClipboardService.refresh(ClipboardService.historyLimit);
        }
    }
}
