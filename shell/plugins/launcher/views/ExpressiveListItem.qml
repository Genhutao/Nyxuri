pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui.m3 as M3
import qs.services
import qs.ui
import qs.commons.i18n
import ".."
import "./SearchHighlight.js" as Highlight

// Fork & Trim from references/caelestia/modules/launcher/items/AppItem.qml
// Only instantiate the leading visual and interaction needed by this result.
Item {
    id: root

    required property var modelData
    required property int index
    required property bool selected
    property string query: ""
    property bool fileMode: false
    property bool commandList: false
    property bool unifiedSearch: false
    property bool controlHeld: false
    property bool hoverEnabled: true
    property int iconSize: M3Tokens.size.controlS
    property bool quickKeys: false
    property real entryOffset: 0
    property real entryFold: 0
    required property real cornerRadius

    signal interactionStarted()
    signal selectionRequested(int idx)
    signal activationRequested(int idx)
    signal revealRequested(int idx)
    signal menuRequested(int idx)

    readonly property string providerKind: String(modelData?.provider || "")
    readonly property bool isWallpaper: providerKind === "wallpapers" || modelData?.iconKind === "wallpaper"
    readonly property bool isApp: !fileMode && !commandList && !isWallpaper && !modelData?.symbol && (providerKind === "" || providerKind === "apps")
    readonly property string titleText: String(modelData?.title || modelData?.name || "")
    readonly property string subtitleText: {
        if (fileMode && controlHeld && selected)
            return String(modelData?.location || modelData?.subtitle || "");
        return String(modelData?.subtitle || modelData?.desc || "");
    }
    readonly property string categoryHint: {
        if (!unifiedSearch || isApp)
            return "";
        switch (providerKind) {
        case "settings":
            return I18n.tr("Settings");
        case "actions":
            return I18n.tr("Actions");
        case "wallpapers":
            return I18n.tr("Wallpapers");
        case "extension":
            return modelData?.sourceId === "files" ? I18n.tr("Files") : I18n.tr("Web");
        default:
            return "";
        }
    }

    M3.StateLayer {
        id: feedback
        anchors.fill: parent
        radius: root.cornerRadius
        hovered: root.hoverEnabled && itemMouse.containsMouse && !root.selected
        pressed: itemMouse.pressed
        color: M3Tokens.color.m3onSurface
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        anchors.rightMargin: revealButton.active ? revealButton.width + M3Tokens.padding.medium : 0
        // Keep the entire row selectable when the pointer is over rich
        // highlighted text. The file action retains its own reserved slot.
        z: 1
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: root.fileMode ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
        Accessible.name: root.titleText
        Accessible.role: Accessible.ListItem
        Accessible.description: root.subtitleText
        Accessible.selected: root.selected
        Accessible.onPressAction: root.activationRequested(root.index)

        onPositionChanged: {
            if (root.hoverEnabled)
                root.selectionRequested(root.index);
        }
        onEntered: {
            if (root.hoverEnabled)
                root.selectionRequested(root.index);
        }
        onPressed: mouse => {
            root.interactionStarted();
            feedback.startRipple(mouse.x, mouse.y);
            if (appDrag.item)
                appDrag.item.resetGesture();
        }
        onClicked: mouse => {
            if (appDrag.item?.dragged)
                return;
            root.selectionRequested(root.index);
            if (root.fileMode && mouse.button === Qt.RightButton)
                root.menuRequested(root.index);
            else
                root.activationRequested(root.index);
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: M3Tokens.padding.medium
        anchors.rightMargin: M3Tokens.padding.medium
        spacing: M3Tokens.spacing.medium
        transform: Translate { y: root.entryOffset }

        AppIconFold {
            id: fold
            Layout.preferredWidth: root.isWallpaper ? M3Tokens.dp(56) : root.iconSize
            Layout.preferredHeight: root.isWallpaper ? M3Tokens.size.iconL : root.iconSize
            Layout.alignment: Qt.AlignVCenter
            phase: root.entryFold

            Loader {
                id: iconContainer
                anchors.fill: parent
                sourceComponent: root.isApp ? appIcon : root.fileMode && root.modelData?.file ? fileIcon : root.isWallpaper ? wallpaperThumb : symbolBadge
                property real pressScale: itemMouse.pressed ? 1 - 0.08 * M3Motion.pressScale : 1
                scale: pressScale * fold.artworkScale
                transform: fold.faceTransform
                Behavior on pressScale {
                    enabled: M3Motion.detailEnabled && M3Motion.activeFor(root)
                    M3.SpatialAnim { speed: M3Motion.fast }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: M3Tokens.spacing.none
            Layout.minimumWidth: 0

            M3.Label {
                Layout.fillWidth: true
                id: titleLabel
                Layout.minimumWidth: 0
                text: Highlight.highlightContent(root.titleText, root.query, M3Tokens.color.m3primary)
                textFormat: Text.StyledText
                role: root.providerKind === "calculator" ? "titleLarge" : "bodyMedium"
                fontKind: root.providerKind === "calculator" ? "numeric" : "ui"
                emphasized: root.selected
                color: M3Tokens.color.m3onSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            M3.Label {
                Layout.fillWidth: true
                id: subtitleLabel
                Layout.minimumWidth: 0
                visible: root.subtitleText !== ""
                text: root.subtitleText
                textFormat: Text.PlainText
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                elide: root.fileMode && root.controlHeld && root.selected ? Text.ElideMiddle : Text.ElideRight
                maximumLineCount: 1
            }
        }

        M3.Label {
            readonly property bool shortcut: root.quickKeys && root.index < 9
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: root.width * 0.28
            visible: shortcut || (root.categoryHint !== "" && root.width >= M3Tokens.dp(360))
            text: shortcut ? "Alt+" + (root.index + 1) : root.categoryHint
            elide: Text.ElideRight
            textFormat: Text.PlainText
            role: "labelMedium"
            emphasized: shortcut
            color: shortcut ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
        }

        Loader {
            id: revealButton
            active: root.fileMode && root.selected
            visible: active
            sourceComponent: M3.IconButton {
                id: revealAction
                icon: "folder_open"
                accessibleName: I18n.tr("Show in file manager")
                onClicked: root.revealRequested(root.index)
                PopupToolTip {
                    extraVisibleCondition: revealAction.hovered
                    text: revealAction.accessibleName
                }
            }
        }
    }

    PopupToolTip {
        extraVisibleCondition: root.hoverEnabled && itemMouse.containsMouse && (titleLabel.truncated || subtitleLabel.truncated) && !LauncherState.externalDragActive
        text: root.titleText + (root.subtitleText ? "\n" + root.subtitleText : "")
    }

    Loader {
        id: appDrag
        anchors.fill: parent
        active: !!root.modelData?.appObject
        sourceComponent: SpotlightAppDrag {
            hitTarget: itemMouse
            desktopId: String(root.modelData?.appObject?.id || "")
            iconItem: iconContainer
        }
    }

    Component {
        id: fileIcon
        FileThemeIcon {
            resolvedSources: IconThemeService.resolveFileIcons(candidates)
            entryKey: String(root.modelData?.id || "")
            themeIcon: String(root.modelData?.icon || "")
            mimeType: String(root.modelData?.file?.mimeType || "")
            directory: !!root.modelData?.file?.isDirectory
        }
    }

    Component {
        id: appIcon
        ApplicationIcon {
            applicationId: root.modelData?.appObject?.id || ""
            desktopEntry: root.modelData?.appObject ?? null
            iconPath: root.modelData?.appIcon || root.modelData?.icon || ""
            sourceScale: 2
            ink: M3Tokens.color.m3onSurfaceVariant
        }
    }

    Component {
        id: wallpaperThumb
        Rectangle {
            id: thumb
            color: M3Tokens.color.m3surfaceContainerHigh
            radius: M3Tokens.innerRadius(root.cornerRadius, M3Tokens.padding.small)
            layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: thumb.width
                    height: thumb.height
                    radius: thumb.radius
                    antialiasing: true
                }
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "image"
                visible: thumbnail.status !== Image.Ready
                iconSize: M3Tokens.size.iconS
                color: M3Tokens.color.m3onSurfaceVariant
            }
            Image {
                id: thumbnail
                anchors.fill: parent
                source: String(root.modelData?.previewUrl || root.modelData?.preview || "")
                sourceSize.width: Math.round(thumb.width * 2)
                sourceSize.height: Math.round(thumb.height * 2)
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
            }
        }
    }

    Component {
        id: symbolBadge
        Item {
            MaterialShapeCanvas {
                anchors.centerIn: parent
                implicitSize: root.iconSize
                shape: root.selected ? MaterialShapeCanvas.Shape.Cookie4Sided : MaterialShapeCanvas.Shape.Square
                color: root.selected ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: String(root.modelData?.symbol || root.modelData?.icon || "terminal")
                iconSize: M3Tokens.size.iconS
                fill: root.selected ? 1 : 0
                color: root.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
            }
        }
    }
}
