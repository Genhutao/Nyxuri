pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import "ClipboardSelection.js" as Selection

// M3 Expressive Bento sticky-note card for staggered masonry clipboard view.
Item {
    id: root

    required property var entry
    required property int cardIndex
    required property bool selected
    property bool selecting: false
    property int markOrder: 0
    property int quickIndex: 0
    property bool altHeld: false
    property bool hoverEnabled: true
    property bool actionRunning: false
    property bool actionForThis: false
    property string actionState: "idle"
    property bool canPaste: true

    signal clicked
    signal doubleClicked
    signal hoveredIndex(int idx)
    signal pasteClicked
    signal copyClicked
    signal pinClicked
    signal deleteClicked
    signal contextMenuRequested(real sceneX, real sceneY)

    readonly property string entryId: String(entry?.id || "")
    readonly property bool isPin: !!entry?.isPin
    readonly property bool isPinned: isPin || !!entry?.pinned
    readonly property string kind: String(entry?.payloadKind || "text")
    readonly property string subtype: String(entry?.textSubtype || "plain")
    readonly property string rawPreview: String(entry?.preview || "")
    readonly property string colorHex: String(entry?.colorHex || "")
    readonly property bool isColor: colorHex !== ""
    readonly property bool isImage: kind === "image"
    readonly property bool isLink: subtype === "link"
    readonly property bool isCode: subtype === "code"
    readonly property bool isFile: kind === "file" || kind === "file-list"
    readonly property bool quick: altHeld && quickIndex >= 1 && quickIndex <= 9
    readonly property bool marked: selecting && markOrder > 0
    readonly property bool markable: Selection.selectable(entry)
    readonly property color inkPrimary: isPin ? M3Tokens.color.m3onTertiaryContainer
        : marked ? M3Tokens.color.m3onPrimaryContainer
        : selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
    readonly property color inkSecondary: selected || isPin || marked ? inkPrimary : M3Tokens.color.m3onSurfaceVariant

    readonly property string badgeText: {
        if (isImage)
            return imageMetaText;
        if (isColor)
            return I18n.tr("Color");
        if (isFile) {
            const count = Number(entry?.fileCount || 0);
            return count > 1 ? I18n.tr("%n file(s)", "clipboard file count", count) : I18n.tr("File");
        }
        if (isLink) {
            const m = rawPreview.trim().match(/^https?:\/\/([^\/\?#]+)/i);
            return m ? m[1] : I18n.tr("Link");
        }
        if (isCode) {
            const lines = Number(entry?.lineCount || 0);
            return lines > 1 ? I18n.tr("Code · %1L").arg(lines) : I18n.tr("Code");
        }
        if (subtype === "html")
            return "HTML";
        if (kind === "binary")
            return I18n.tr("Binary");
        return I18n.tr("Text");
    }

    readonly property string imageMetaText: {
        const mime = String(entry?.mimeType || "");
        const fmt = mime.indexOf("/") >= 0 ? mime.split("/").pop().toUpperCase() : "IMG";
        const dims = (entry?.width > 0 && entry?.height > 0) ? (entry.width + "×" + entry.height) : "";
        return [fmt, dims].filter(Boolean).join(" · ");
    }

    readonly property string bodyText: {
        if (isColor)
            return colorHex.toUpperCase();
        if (isFile && entry?.files?.length)
            return entry.files.slice(0, 4).map(file => file.name || file.path).join("\n");
        if (kind === "binary")
            return I18n.tr("Binary clipboard content");
        return rawPreview.trim() || I18n.tr("Empty text");
    }

    Accessible.role: selecting ? Accessible.CheckBox : Accessible.ListItem
    Accessible.name: isImage ? imageMetaText : bodyText
    Accessible.selected: selected
    Accessible.checked: marked
    Accessible.onPressAction: root.clicked()

    Rectangle {
        id: cardBg
        anchors.fill: parent
        radius: M3Tokens.shape.largeIncreased
        color: root.isPin ? M3Tokens.color.m3tertiaryContainer
             : root.marked ? M3Tokens.color.m3primaryContainer
             : root.selected ? M3Tokens.color.m3secondaryContainer : M3Tokens.color.m3surfaceContainerHigh
        border.width: root.selected ? M3Tokens.dp(2) : M3Tokens.size.divider
        border.color: root.selected ? M3Tokens.color.m3primary : root.marked ? M3Tokens.color.m3outline : "transparent"
        antialiasing: true

        Behavior on color { M3.ColorAnim { speed: M3Motion.fast } }
        Behavior on border.color { M3.ColorAnim { speed: M3Motion.fast } }

        M3.StateLayer {
            id: layer
            anchors.fill: parent
            radius: cardBg.radius
            hovered: cardMouse.containsMouse
            pressed: cardMouse.pressed
            color: root.inkPrimary
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: mouse => layer.startRipple(mouse.x, mouse.y)
            onPositionChanged: if (root.hoverEnabled && !root.selected) root.hoveredIndex(root.cardIndex)
            onEntered: if (root.hoverEnabled && !root.selected) root.hoveredIndex(root.cardIndex)
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    const pt = cardMouse.mapToItem(null, mouse.x, mouse.y);
                    root.contextMenuRequested(pt.x, pt.y);
                } else {
                    root.clicked();
                }
            }
            onDoubleClicked: mouse => {
                if (mouse.button === Qt.LeftButton && !root.selecting)
                    root.doubleClicked();
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.medium
            spacing: M3Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: M3Tokens.size.controlXS
                spacing: M3Tokens.spacing.small

                ClipboardMark {
                    visible: root.selecting || root.quick
                    number: root.quick ? root.quickIndex : root.markOrder
                    selectable: root.markable
                }

                MaterialSymbol {
                    visible: !root.selecting && !root.quick
                    text: root.isPinned ? "keep" : String(root.entry?.icon || "notes")
                    iconSize: M3Tokens.size.iconS
                    color: root.isPinned ? M3Tokens.color.m3onTertiaryContainer : root.inkSecondary
                    fill: root.isPinned || root.selected ? 1 : 0
                }

                M3.Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.badgeText
                    textFormat: Text.PlainText
                    role: "labelMedium"
                    emphasized: true
                    color: root.inkSecondary
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }

                Loader {
                    visible: !root.selecting && (root.selected || root.actionForThis)
                    active: visible
                    sourceComponent: ClipboardCardActions {
                        budget: root.width - M3Tokens.dp(128)
                        canPin: !root.isImage && root.kind !== "binary"
                        pinned: root.isPinned
                        canPaste: root.canPaste
                        busy: root.actionRunning
                        feedback: root.actionForThis ? root.actionState : "idle"
                        onPinRequested: root.pinClicked()
                        onPasteRequested: root.pasteClicked()
                        onCopyRequested: root.copyClicked()
                        onDeleteRequested: root.deleteClicked()
                        onMoreRequested: {
                            const pt = root.mapToItem(null, root.width, M3Tokens.size.controlS);
                            root.contextMenuRequested(pt.x, pt.y);
                        }
                    }
                }
            }

            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.isImage
                active: visible
                sourceComponent: ClipboardThumbnail {
                    entryId: root.entryId
                    previewUrl: String(root.entry?.previewUrl || "")
                    radius: M3Tokens.innerRadius(cardBg.radius, M3Tokens.padding.medium)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.isColor
                radius: M3Tokens.innerRadius(cardBg.radius, M3Tokens.padding.medium)
                color: root.colorHex || "transparent"
                border.width: M3Tokens.size.divider
                border.color: M3Tokens.color.m3outlineVariant
            }

            M3.Label {
                Layout.fillWidth: true
                Layout.fillHeight: !root.isColor
                Layout.minimumWidth: 0
                Layout.minimumHeight: 0
                visible: !root.isImage
                text: root.bodyText
                textFormat: Text.PlainText
                role: root.isColor ? "titleMedium" : root.isCode ? "bodySmall" : "bodyMedium"
                fontKind: root.isCode || root.isColor ? "mono" : "ui"
                emphasized: root.isColor
                color: root.inkPrimary
                wrapMode: Text.Wrap
                maximumLineCount: 6
                elide: Text.ElideRight
                clip: true
            }
        }
    }
}
