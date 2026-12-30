pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../commons/FileUtils.js" as FileUtils
import qs.ui.m3 as M3

// Hero M3 Expressive clipboard preview card (split pane & masonry Space-preview sheet).
Rectangle {
    id: root

    required property string entryId
    property bool canRestore: true
    property bool canPaste: true
    property bool actionRunning: false
    property string actionError: ""
    property bool wrapText: true
    property bool modalSheet: false
    readonly property bool compact: width < Math.max(M3Tokens.dp(364), M3Tokens.scaledSize(360))

    property string requestedId: ""
    property bool waiting: false
    property string failure: ""

    readonly property var baseEntry: {
        const _rev = ClipboardService.revision;
        return ClipboardService.findEntry(entryId);
    }
    readonly property var detail: {
        const _rev = ClipboardService.detailsRevision;
        const _listRev = ClipboardService.revision;
        return ClipboardService.detail(entryId) || baseEntry;
    }
    readonly property bool isPin: !!baseEntry?.isPin
    readonly property bool isPinned: isPin || !!baseEntry?.pinned
    readonly property string kind: detail ? String(detail.payloadKind || "text") : ""
    readonly property string subtype: detail ? String(detail.textSubtype || "plain") : ""
    readonly property var files: detail && Array.isArray(detail.files) ? detail.files : []
    readonly property string fullText: detail ? String(detail.searchText !== undefined ? detail.searchText : (detail.preview || "")) : ""
    readonly property string colorHex: detail ? String(detail.colorHex || "") : ""
    readonly property bool isColor: colorHex !== ""
    readonly property bool isLink: subtype === "link"
    readonly property bool isCode: subtype === "code"
    readonly property bool isImage: kind === "image"
    readonly property string imageUrl: {
        if (waiting || failure !== "" || !detail)
            return "";
        const url = String(detail.previewUrl || "");
        return url.indexOf("file:///") === 0 ? url : "";
    }

    readonly property string colorRgbText: {
        if (!isColor)
            return "";
        const c = Qt.color(colorHex);
        const r = Math.round(c.r * 255);
        const g = Math.round(c.g * 255);
        const b = Math.round(c.b * 255);
        return "rgb(" + r + ", " + g + ", " + b + ")";
    }

    readonly property string colorHslText: {
        if (!isColor)
            return "";
        const c = Qt.color(colorHex);
        const r = c.r;
        const g = c.g;
        const b = c.b;
        const max = Math.max(r, g, b);
        const min = Math.min(r, g, b);
        let h = 0;
        let s = 0;
        const l = (max + min) / 2;
        if (max !== min) {
            const d = max - min;
            s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
            if (max === r)
                h = (g - b) / d + (g < b ? 6 : 0);
            else if (max === g)
                h = (b - r) / d + 2;
            else
                h = (r - g) / d + 4;
            h /= 6;
        }
        return "hsl(" + Math.round(h * 360) + ", " + Math.round(s * 100) + "%, " + Math.round(l * 100) + "%)";
    }

    readonly property string typeLabel: {
        if (isColor)
            return I18n.tr("Color");
        if (isImage)
            return I18n.tr("Image");
        if (isLink)
            return I18n.tr("Link");
        if (isCode)
            return I18n.tr("Code");
        if (kind === "file" || kind === "file-list")
            return I18n.tr("Files");
        if (subtype === "html")
            return "HTML";
        if (kind === "binary")
            return I18n.tr("Binary");
        return I18n.tr("Text");
    }

    readonly property string typeIcon: {
        if (isColor)
            return "palette";
        if (isImage)
            return "image";
        if (isLink)
            return "link";
        if (isCode)
            return "code";
        if (kind === "file" || kind === "file-list")
            return "description";
        if (subtype === "html")
            return "html";
        if (kind === "binary")
            return "data_object";
        return "notes";
    }

    signal restoreRequested(bool plainText)
    signal pasteRequested(bool plainText)
    signal pinRequested
    signal closeRequested
    signal routedKey(var event)
    signal copyTextRequested(string value)

    radius: M3Tokens.shape.largeIncreased
    color: M3Tokens.color.m3surfaceContainerLow
    border.width: M3Tokens.size.divider
    border.color: M3Tokens.color.m3outlineVariant
    clip: true

    function selectEntry(): void {
        selectionDelay.stop();
        inspectTimeoutTimer.stop();
        if (requestedId !== "")
            ClipboardService.releasePriorityInspect(requestedId);
        requestedId = "";
        failure = "";
        if (entryId === "" || entryId.startsWith("pin:") || baseEntry?.payloadKind === "binary") {
            waiting = false;
            return;
        }
        const cached = ClipboardService.detail(entryId);
        const isImg = baseEntry && baseEntry.payloadKind === "image";
        if (isImg) {
            const hasUrl = !!(cached && cached.previewUrl) || !!(baseEntry && baseEntry.previewUrl);
            waiting = !hasUrl;
            if (waiting) {
                selectionDelay.restart();
                inspectTimeoutTimer.restart();
            }
        } else {
            // Show the text preview while full content loads.
            waiting = false;
            if (!cached)
                selectionDelay.restart();
        }
    }

    onEntryIdChanged: selectEntry()
    Component.onCompleted: selectEntry()
    Component.onDestruction: {
        inspectTimeoutTimer.stop();
        if (requestedId !== "")
            ClipboardService.releasePriorityInspect(requestedId);
    }

    Timer {
        id: selectionDelay
        interval: 50
        onTriggered: {
            if (!root.visible || ClipboardService.historyHidden)
                return;
            root.requestedId = root.entryId;
            ClipboardService.inspect(root.entryId, true, false);
        }
    }

    Timer {
        id: inspectTimeoutTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (root.waiting)
                root.waiting = false;
        }
    }

    Connections {
        target: ClipboardService
        function onInspected(id) {
            if (id !== root.entryId)
                return;
            inspectTimeoutTimer.stop();
            root.waiting = false;
            root.failure = "";
        }
        function onDetailsRevisionChanged() {
            if (root.isImage && root.imageUrl !== "") {
                inspectTimeoutTimer.stop();
                root.waiting = false;
            }
        }
        function onInspectFailed(id, code, message) {
            if (id !== root.entryId)
                return;
            inspectTimeoutTimer.stop();
            root.waiting = false;
            root.failure = message;
        }
    }

    function metadataText(): string {
        if (!detail || waiting || failure !== "")
            return "";
        const parts = [];
        if (kind === "text") {
            const chars = typeof detail.characterCount === "number" ? detail.characterCount : fullText.length;
            const words = detail.wordCount ?? (fullText.trim() === "" ? 0 : fullText.trim().split(/\s+/).length);
            const lines = typeof detail.textLineCount === "number" ? detail.textLineCount : (fullText === "" ? 0 : fullText.split("\n").length);
            parts.push(I18n.tr("%1 chars").arg(chars));
            parts.push(I18n.tr("%1 words").arg(words));
            parts.push(I18n.tr("%1 lines").arg(lines));
            if (fullText.length >= 65536)
                return I18n.tr("Preview limited to 65,536 characters");
        } else if (kind === "image" || kind === "binary") {
            const fmt = (detail.mimeType || "image").split("/").pop().toUpperCase();
            parts.push(fmt);
            if (detail.width > 0 && detail.height > 0)
                parts.push(`${detail.width} × ${detail.height}`);
            if (typeof detail.byteSize === "number")
                parts.push(FileUtils.humanReadableSize(detail.byteSize));
        } else if (files.length > 0) {
            parts.push(I18n.tr("%n file(s)", "clipboard file count", files.length));
        }
        return parts.join(" · ");
    }

    MouseArea {
        anchors.fill: parent
        visible: root.modalSheet
        enabled: root.modalSheet
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? M3Tokens.padding.small : M3Tokens.padding.large
        spacing: root.compact ? M3Tokens.spacing.small : M3Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small
            visible: !!root.entryId

            MaterialSymbol {
                text: root.typeIcon
                iconSize: M3Tokens.size.iconM
                color: M3Tokens.color.m3primary
            }

            M3.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.typeLabel
                role: "titleMedium"
                emphasized: true
                elide: Text.ElideRight
            }

            MaterialSymbol {
                visible: root.isPinned
                text: "keep"
                iconSize: M3Tokens.size.iconS
                color: M3Tokens.color.m3tertiary
                fill: 1
                Accessible.name: I18n.tr("Pinned")
            }

            ClipboardTool {
                visible: root.isLink && root.fullText.length < 65536 && !!ClipboardService.detail(root.entryId)
                icon: "open_in_new"
                accessibleName: I18n.tr("Open link")
                onClicked: {
                    const url = root.fullText.trim();
                    if (/^https?:\/\/\S+$/i.test(url))
                        Qt.openUrlExternally(url);
                }
            }

            ClipboardTool {
                visible: root.kind === "text" && !root.isColor && !root.isLink
                icon: root.wrapText ? "wrap_text" : "notes"
                toggleable: true
                checked: root.wrapText
                accessibleName: root.wrapText ? I18n.tr("Wrap lines") : I18n.tr("No line wrap")
                onClicked: root.wrapText = !root.wrapText
            }

            ClipboardTool {
                visible: root.modalSheet
                icon: "close"
                accessibleName: I18n.tr("Close preview")
                onClicked: root.closeRequested()
            }
        }

        // Main preview canvas
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: M3Tokens.spacing.small
                visible: !root.entryId || root.waiting || !!root.failure || !root.detail || root.kind === "binary" || (root.isImage && (!root.imageUrl || previewImage.status === Image.Error))

                M3.LoadingIndicator {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.waiting
                    running: visible
                }

                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !root.waiting
                    text: root.failure ? "error_outline" : !root.entryId ? "content_paste" : "preview_off"
                    iconSize: M3Tokens.size.iconL
                    color: root.failure ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                }

                M3.Label {
                    width: parent.width
                    visible: !root.waiting
                    text: !root.entryId ? I18n.tr("Select an entry") : root.failure || I18n.tr("Preview unavailable")
                    textFormat: Text.PlainText
                    color: M3Tokens.color.m3onSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }

            ListView {
                id: fileList
                anchors.fill: parent
                clip: true
                visible: root.files.length > 0 && !root.waiting && !root.failure
                model: visible ? root.files : []
                boundsBehavior: Flickable.StopAtBounds
                spacing: M3Tokens.spacing.extraSmall
                ScrollBar.vertical: StyledScrollBar {}
                WheelScrollController { flickable: fileList }

                delegate: RowLayout {
                    required property var modelData
                    readonly property string path: String(modelData.path || modelData.name || "")
                    width: fileList.width - M3Tokens.padding.small
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        text: modelData.directory ? "folder" : "description"
                        iconSize: M3Tokens.size.iconS
                        color: M3Tokens.color.m3primary
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: parent.path
                        textFormat: Text.PlainText
                        fontKind: "mono"
                        role: "bodySmall"
                        elide: Text.ElideMiddle
                    }

                    ClipboardTool {
                        icon: "content_copy"
                        accessibleName: I18n.tr("Copy path")
                        enabled: !root.actionRunning && root.canRestore
                        onClicked: root.copyTextRequested(parent.path)
                    }
                }
            }

            // Color Hero Preview (M3E Cookie7Sided swatch + clickable HEX / RGB / HSL pills)
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width, M3Tokens.dp(360))
                spacing: M3Tokens.spacing.large
                visible: root.isColor && !root.waiting && root.failure === ""

                MaterialShapeCanvas {
                    Layout.alignment: Qt.AlignHCenter
                    visible: parent.parent.height >= M3Tokens.dp(232)
                    implicitSize: Math.min(M3Tokens.dp(128), Math.max(0, parent.parent.height - M3Tokens.dp(180)))
                    shape: MaterialShapeCanvas.Shape.Cookie7Sided
                    color: root.colorHex || "transparent"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Repeater {
                        model: [
                            {
                                label: "HEX",
                                value: root.colorHex.toUpperCase()
                            },
                            {
                                label: "RGB",
                                value: root.colorRgbText
                            },
                            {
                                label: "HSL",
                                value: root.colorHslText
                            }
                        ]

                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: Math.max(M3Tokens.size.controlS, M3Tokens.scaledSize(28))
                            radius: M3Tokens.shape.medium
                            color: M3Tokens.color.m3surfaceContainerHigh
                            border.width: M3Tokens.size.divider
                            border.color: M3Tokens.color.m3outlineVariant

                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.label + " " + modelData.value
                            Accessible.onPressAction: root.copyTextRequested(modelData.value)

                            M3.StateLayer {
                                id: formatLayer
                                anchors.fill: parent
                                radius: parent.radius
                                hovered: fmtMouse.containsMouse
                                pressed: fmtMouse.pressed
                                color: M3Tokens.color.m3onSurface
                            }

                            MouseArea {
                                id: fmtMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: mouse => formatLayer.startRipple(mouse.x, mouse.y)
                                onClicked: root.copyTextRequested(String(modelData.value || ""))
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: M3Tokens.padding.medium
                                anchors.rightMargin: M3Tokens.padding.medium
                                spacing: M3Tokens.spacing.small

                                M3.Label {
                                    text: modelData.label
                                    textFormat: Text.PlainText
                                    role: "labelMedium"
                                    emphasized: true
                                    color: M3Tokens.color.m3primary
                                }

                                M3.Label {
                                    Layout.fillWidth: true
                                    text: modelData.value
                                    textFormat: Text.PlainText
                                    fontKind: "mono"
                                    role: "bodySmall"
                                    color: M3Tokens.color.m3onSurface
                                    elide: Text.ElideRight
                                }

                                MaterialSymbol {
                                    text: "content_copy"
                                    iconSize: M3Tokens.size.iconS
                                    color: M3Tokens.color.m3onSurfaceVariant
                                }
                            }
                        }
                    }
                }
            }

            // Image Hero Preview
            Rectangle {
                id: previewImgFrame
                anchors.fill: parent
                visible: root.isImage && root.imageUrl !== "" && !root.waiting && root.failure === "" && previewImage.status !== Image.Error
                radius: M3Tokens.shape.large
                color: M3Tokens.color.m3surfaceContainer

                Item {
                    id: previewImgBox
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.small
                    layer.enabled: previewImgFrame.visible && GraphicsInfo.api !== GraphicsInfo.Software
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: previewImgBox.width
                            height: previewImgBox.height
                            radius: M3Tokens.innerRadius(M3Tokens.shape.large, M3Tokens.padding.small)
                        }
                    }

                    Image {
                        id: previewImage
                        anchors.fill: parent
                        source: root.imageUrl
                        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Loader {
                        anchors.centerIn: parent
                        active: visible && previewImage.status === Image.Loading
                        sourceComponent: M3.LoadingIndicator { running: visible }
                    }
                }
            }

            // Text / Code / Link Preview
            Flickable {
                id: textScroll
                anchors.fill: parent
                visible: root.kind === "text" && !root.isColor && !root.waiting && root.failure === ""
                clip: true
                readonly property real maskRadius: Math.min(M3Tokens.shape.medium, width / 2, height / 2)
                readonly property real bottomSpacer: M3Tokens.shape.medium + M3Tokens.spacing.medium
                layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: textScroll.width
                        height: textScroll.height
                        color: "white"
                        antialiasing: true
                        topLeftRadius: 0
                        topRightRadius: 0
                        bottomLeftRadius: textScroll.maskRadius
                        bottomRightRadius: textScroll.maskRadius
                    }
                }
                contentWidth: root.wrapText ? width : Math.max(width, bodyText.implicitWidth)
                contentHeight: bodyText.implicitHeight + textScroll.bottomSpacer
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: StyledScrollBar {}
                WheelScrollController {
                    flickable: textScroll
                }

                Connections {
                    target: root
                    function onEntryIdChanged() {
                        textScroll.contentX = 0;
                        textScroll.contentY = 0;
                    }
                }

                TextEdit {
                    id: bodyText
                    width: root.wrapText ? Math.max(0, textScroll.width - M3Tokens.padding.medium) : Math.max(textScroll.width, implicitWidth)
                    height: Math.max(textScroll.height, implicitHeight)
                    text: textScroll.visible ? root.fullText : ""
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: root.wrapText ? TextEdit.Wrap : TextEdit.NoWrap
                    color: M3Tokens.color.m3onSurface
                    selectedTextColor: M3Tokens.color.m3onPrimary
                    selectionColor: M3Tokens.color.m3primary
                    renderType: M3Tokens.font.renderType
                    font.family: (root.isCode || root.isLink) ? M3Tokens.font.mono : M3Tokens.font.ui
                    font.pixelSize: M3Tokens.scaledSize((root.isCode || root.isLink) ? M3Tokens.type.baseline.bodySmall.size : M3Tokens.type.baseline.bodyMedium.size)
                    font.hintingPreference: M3Tokens.font.hintingPreference

                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: event => {
                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C && bodyText.selectedText.length > 0) {
                            bodyText.copy();
                            event.accepted = true;
                        } else {
                            root.routedKey(event);
                        }
                    }
                }
            }
        }

        M3.Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.height >= M3Tokens.dp(260) && !!text
            text: root.actionError || root.metadataText()
            role: "labelMedium"
            color: root.actionError ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small
            visible: !!root.entryId && !!root.detail

            ClipboardTool {
                visible: !root.isImage && root.kind !== "binary"
                icon: "keep"
                toggleable: true
                checked: root.isPinned
                accessibleName: root.isPinned ? I18n.tr("Unpin (Ctrl+P)") : I18n.tr("Pin (Ctrl+P)")
                enabled: !root.actionRunning
                onClicked: root.pinRequested()
            }

            ClipboardTool {
                visible: root.subtype === "html"
                icon: "notes"
                accessibleName: I18n.tr("Plain text")
                enabled: root.canRestore && !root.actionRunning
                onClicked: root.restoreRequested(true)
            }

            Item { Layout.fillWidth: true }

            M3.Button {
                size: "s"
                variant: root.canPaste ? "tonal" : "filled"
                icon: "content_copy"
                text: root.compact ? "" : I18n.tr("Copy")
                accessibleName: I18n.tr("Copy")
                enabled: root.canRestore && !root.actionRunning
                onClicked: root.restoreRequested(false)
            }

            M3.Button {
                visible: root.canPaste
                size: "s"
                icon: "content_paste"
                text: root.compact ? "" : I18n.tr("Paste")
                accessibleName: I18n.tr("Paste")
                enabled: root.canRestore && !root.actionRunning
                onClicked: root.pasteRequested(false)
            }
        }
    }
}
