pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../commons/FileUtils.js" as FileUtils
import qs.ui.m3 as M3
import "ClipboardSelection.js" as Selection

// M3 Expressive list row delegate for split details and compact list views.
Item {
    id: root

    required property var entry
    required property int index
    required property bool selected
    property bool selecting: false
    property int markOrder: 0
    property int quickIndex: 0
    property bool altHeld: false
    property bool actionRunning: false
    property bool actionForThis: false
    property string actionState: "idle"
    property bool compactMode: true
    property bool hoverEnabled: true
    property bool canPaste: true

    signal clicked(bool keepOpen)
    signal doubleClicked(bool keepOpen)
    signal hoveredIndex(int idx)
    signal pinClicked
    signal pasteClicked
    signal copyClicked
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
    readonly property bool isLink: subtype === "link"
    readonly property bool isCode: subtype === "code"
    readonly property bool isFile: kind === "file" || kind === "file-list"
    readonly property bool isImage: kind === "image"

    readonly property string titleText: {
        if (isFile) {
            const files = Array.isArray(entry?.files) ? entry.files : [];
            if (files.length > 1)
                return I18n.tr("%n file(s)", "clipboard file count", files.length);
            if (files.length === 1 && String(files[0].name || "") !== "")
                return String(files[0].name);
            return I18n.tr("File");
        }
        if (isImage)
            return I18n.tr("Clipboard image");
        if (kind === "binary")
            return I18n.tr("Binary clipboard content");
        const lines = rawPreview.replace(/\r\n/g, "\n").split("\n").map(l => l.replace(/\t/g, " ").trim()).filter(Boolean);
        if (lines.length > 0)
            return lines[0].slice(0, 180);
        return subtype === "html" ? I18n.tr("HTML content") : I18n.tr("Empty text");
    }

    readonly property string subtitleText: {
        const prefix = root.isPin ? (I18n.tr("Pinned") + " · ") : "";
        if (isColor)
            return prefix + I18n.tr("Color · %1").arg(colorHex.toUpperCase());
        if (isLink) {
            const m = rawPreview.trim().match(/^https?:\/\/([^\/\?#]+)/i);
            return prefix + (m ? m[1] : I18n.tr("Link"));
        }
        if (isFile) {
            const files = Array.isArray(entry?.files) ? entry.files : [];
            if (files.length > 1)
                return prefix + files.slice(0, 3).map(f => String(f.name || "")).filter(Boolean).join(", ");
            if (files.length === 1)
                return prefix + String(files[0].path || I18n.tr("File"));
            return prefix + I18n.tr("File");
        }
        if (isImage) {
            const mime = String(entry?.mimeType || "");
            const fmt = mime.indexOf("/") >= 0 ? mime.split("/").pop().toUpperCase() : "IMG";
            const dims = (entry?.width > 0 && entry?.height > 0) ? `${entry.width}×${entry.height}` : "";
            const size = entry?.byteSize ? FileUtils.humanReadableSize(entry.byteSize) : "";
            return [fmt, dims, size].filter(Boolean).join(" · ");
        }
        if (kind === "binary") {
            const size = entry?.byteSize ? FileUtils.humanReadableSize(entry.byteSize) : "";
            return [I18n.tr("Binary"), size].filter(Boolean).join(" · ");
        }
        const lines = rawPreview.replace(/\r\n/g, "\n").split("\n").map(l => l.replace(/\t/g, " ").trim()).filter(Boolean);
        if (lines.length > 1)
            return prefix + lines[1].slice(0, 120);
        // Cliphist text rows only expose a shortened display preview, not its byte size.
        return prefix + (isCode ? I18n.tr("Code") : subtype === "html" ? "HTML" : I18n.tr("Text"));
    }

    readonly property string iconSymbol: {
        if (isLink)
            return "link";
        if (isCode)
            return "code";
        if (isFile)
            return "description";
        if (isImage)
            return "image";
        if (kind === "binary")
            return "data_object";
        return "notes";
    }

    readonly property bool quick: altHeld && quickIndex >= 1 && quickIndex <= 9
    readonly property bool markable: Selection.selectable(entry)
    readonly property color ink: selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface

    implicitHeight: Math.max(M3Tokens.dp(isImage && compactMode ? 76 : 68), content.implicitHeight + M3Tokens.padding.large)
    Accessible.role: selecting ? Accessible.CheckBox : Accessible.ListItem
    Accessible.name: titleText
    Accessible.description: subtitleText
    Accessible.selected: selected
    Accessible.checked: selecting && markOrder > 0
    Accessible.onPressAction: root.clicked(false)

    M3.StateLayer {
        id: layer
        anchors.fill: parent
        radius: M3Tokens.shape.large
        hovered: itemMouse.containsMouse
        pressed: itemMouse.pressed
        color: root.ink
        selectedEnabled: root.selecting && root.markOrder > 0
        selected: selectedEnabled
        selectedColor: M3Tokens.color.m3primary
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => layer.startRipple(mouse.x, mouse.y)
        onPositionChanged: if (root.hoverEnabled && !root.selected) root.hoveredIndex(root.index)
        onEntered: if (root.hoverEnabled && !root.selected) root.hoveredIndex(root.index)
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                const pt = itemMouse.mapToItem(null, mouse.x, mouse.y);
                root.contextMenuRequested(pt.x, pt.y);
            } else {
                root.clicked((mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0);
            }
        }
        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton && !root.selecting)
                root.doubleClicked((mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0);
        }
    }

    RowLayout {
        id: content
        anchors.fill: parent
        anchors.leftMargin: M3Tokens.padding.medium
        anchors.rightMargin: M3Tokens.padding.medium
        spacing: M3Tokens.spacing.medium

        Item {
            Layout.preferredWidth: root.isImage && root.compactMode ? M3Tokens.dp(52) : M3Tokens.size.controlS
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter

            Loader {
                anchors.fill: parent
                active: root.isImage && !root.selecting && root.visible
                sourceComponent: ClipboardThumbnail {
                    entryId: root.entryId
                    previewUrl: String(root.entry?.previewUrl || "")
                    radius: M3Tokens.shape.medium
                }
            }

            MaterialShapeCanvas {
                anchors.centerIn: parent
                visible: !root.isImage && !root.selecting && !root.quick
                implicitSize: M3Tokens.size.controlS
                shape: root.selected ? MaterialShapeCanvas.Shape.Cookie4Sided : MaterialShapeCanvas.Shape.Square
                color: root.isColor ? root.colorHex : root.isPin ? M3Tokens.color.m3tertiaryContainer
                     : root.selected ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: !root.isImage && !root.isColor && !root.selecting && !root.quick
                text: root.iconSymbol
                iconSize: M3Tokens.size.iconM
                fill: root.selected || root.isPin ? 1 : 0
                color: root.isPin ? M3Tokens.color.m3onTertiaryContainer
                     : root.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
            }

            ClipboardMark {
                anchors.centerIn: parent
                visible: root.selecting || root.quick
                number: root.quick ? root.quickIndex : root.markOrder
                selectable: root.markable
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter
            spacing: M3Tokens.spacing.extraSmall

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                M3.Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.titleText
                    textFormat: Text.PlainText
                    fontKind: root.isColor || root.isCode ? "mono" : "ui"
                    emphasized: root.selected || root.markOrder > 0
                    color: root.ink
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                MaterialSymbol {
                    visible: root.isPinned && !root.isPin
                    text: "keep"
                    iconSize: M3Tokens.size.iconS
                    fill: 1
                    color: root.selected ? root.ink : M3Tokens.color.m3tertiary
                }
            }

            M3.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.subtitleText
                textFormat: Text.PlainText
                role: "bodySmall"
                color: root.selected ? root.ink : M3Tokens.color.m3onSurfaceVariant
                elide: Text.ElideMiddle
                maximumLineCount: 1
            }
        }

        Loader {
            Layout.alignment: Qt.AlignVCenter
            active: visible
            visible: !root.selecting && (root.selected || root.actionForThis)
            sourceComponent: ClipboardCardActions {
                budget: root.width - M3Tokens.dp(96) - Math.max(M3Tokens.dp(140), M3Tokens.scaledSize(120))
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
                    const pt = root.mapToItem(null, root.width, root.height);
                    root.contextMenuRequested(pt.x, pt.y);
                }
            }
        }
    }
}
