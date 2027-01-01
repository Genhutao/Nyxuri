pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n
import "FilePickerMath.js" as FilePickerMath

M3.Surface {
    id: root

    property string currentPath: "/"
    property string homeDir: ""
    property string desktopDir: ""
    property string documentsDir: ""
    property string musicDir: ""
    property string picturesDir: ""
    property string videosDir: ""
    property string downloadsDir: ""
    property string formatSummary: ""
    property bool compact: false
    readonly property int inset: compact ? M3Tokens.spacing.small : M3Tokens.spacing.medium

    signal navigateRequested(string path)

    function normalizePath(path) {
        return FilePickerMath.normalizePath(path, root.homeDir);
    }

    Layout.preferredWidth: root.compact ? M3Tokens.size.touchTarget + 2 * root.inset
        : Math.max(M3Tokens.dp(184), M3Tokens.scaledSize(154))
    Layout.fillHeight: true
    Layout.minimumHeight: 0
    radius: M3Tokens.corner(23)
    tonalElevation: 2
    border.width: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
    border.color: M3Tokens.surfaceBorder("transparent")

    StyledFlickable {
        id: viewport

        anchors.fill: parent
        anchors.margins: root.inset
        contentWidth: width
        contentHeight: places.height
        interactive: contentOverflows
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        smoothWheelScrolling: M3Motion.detailActiveFor(root)

        function reveal(item) {
            if (item.y < contentY)
                contentY = item.y;
            else if (item.y + item.height > contentY + height)
                contentY = Math.max(0, item.y + item.height - height);
        }

        ColumnLayout {
            id: places

            width: viewport.width
            height: Math.max(implicitHeight, viewport.height)
            spacing: M3Tokens.spacing.extraSmall

            M3.Label {
                Layout.leftMargin: M3Tokens.spacing.medium
                Layout.topMargin: M3Tokens.spacing.extraSmall
                Layout.bottomMargin: M3Tokens.dp(6)
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: !root.compact
                text: I18n.tr("Location")
                color: M3Tokens.color.m3onSurface
                role: "bodyMedium"
                emphasized: true
                elide: Text.ElideRight
            }

            LocationButton {
                label: I18n.tr("Home")
                iconName: "home"
                path: root.homeDir
            }
            LocationButton {
                label: I18n.tr("Desktop")
                iconName: "desktop_windows"
                path: root.desktopDir
            }
            LocationButton {
                label: I18n.tr("Documents")
                iconName: "description"
                path: root.documentsDir
            }
            LocationButton {
                label: I18n.tr("Music")
                iconName: "music_note"
                path: root.musicDir
            }
            LocationButton {
                label: I18n.tr("Pictures")
                iconName: "image"
                path: root.picturesDir
            }
            LocationButton {
                label: I18n.tr("Videos")
                iconName: "movie"
                path: root.videosDir
            }
            LocationButton {
                label: I18n.tr("Downloads")
                iconName: "download"
                path: root.downloadsDir
            }

            Item {
                Layout.fillHeight: true
            }

            M3.Surface {
                visible: !root.compact && root.formatSummary !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: formatLabel.implicitHeight + M3Tokens.spacing.large
                radius: M3Tokens.innerRadius(root.radius, root.inset)
                tonalElevation: 3

                M3.Label {
                    id: formatLabel

                    anchors.fill: parent
                    anchors.leftMargin: M3Tokens.spacing.medium
                    anchors.rightMargin: M3Tokens.spacing.medium
                    text: root.formatSummary
                    textFormat: Text.PlainText
                    color: M3Tokens.color.m3onSurfaceVariant
                    role: "labelSmall"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    component LocationButton: FilePickerButton {
        id: locationButton

        required property string iconName
        required property string path
        readonly property string normalizedPath: root.normalizePath(path)

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredHeight: Math.max(M3Tokens.size.touchTarget, M3Tokens.scaledSize(24) + M3Tokens.spacing.small)
        visible: normalizedPath !== ""
        chosen: root.currentPath === normalizedPath
        radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
        Accessible.role: Accessible.ListItem
        Accessible.selectable: true
        Accessible.selected: chosen
        Accessible.description: normalizedPath
        onFocusChanged: if (focus) viewport.reveal(locationButton)
        onClicked: root.navigateRequested(normalizedPath)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: root.compact ? 0 : M3Tokens.spacing.medium
            anchors.rightMargin: root.compact ? 0 : M3Tokens.spacing.medium
            spacing: M3Tokens.dp(10)

            MaterialSymbol {
                Layout.alignment: Qt.AlignCenter
                text: locationButton.iconName
                iconSize: M3Tokens.size.iconS
                fill: locationButton.chosen ? 1 : 0
                color: locationButton.chosen ? locationButton.ink : M3Tokens.color.m3onSurfaceVariant
            }

            M3.Label {
                id: caption
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: !root.compact
                text: locationButton.label
                color: locationButton.ink
                role: "bodySmall"
                emphasized: locationButton.chosen
                elide: Text.ElideRight
            }
        }

        PopupToolTip {
            extraVisibleCondition: locationButton.hovered && (root.compact || caption.truncated)
            text: locationButton.label
        }
    }
}
