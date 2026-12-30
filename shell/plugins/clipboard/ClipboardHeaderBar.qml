import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

GridLayout {
    id: root

    property string searchText: ""
    property int resultCount: 0
    property bool notesMode: false
    property bool detailsMode: false
    property bool showClearConfirm: false
    property bool selecting: false
    property bool actionBusy: false
    readonly property bool composing: searchInput.inputMethodComposing
    readonly property bool editing: searchInput.activeFocus && searchInput.text.length > 0
    readonly property bool narrow: width < M3Tokens.dp(440)

    signal searchEdited(string value)
    signal cycleLayoutRequested
    signal selectionRequested
    signal privacyRequested
    signal clearConfirmRequested
    signal clearConfirmed
    signal clearCancelRequested
    signal closeRequested
    signal keyPressed(var event)
    signal altReleased

    function focusSearch(): void {
        if (root.visible && !root.showClearConfirm)
            searchInput.forceActiveFocus();
    }

    onSearchTextChanged: {
        if (searchInput.text !== searchText)
            searchInput.text = searchText;
    }
    onShowClearConfirmChanged: if (!showClearConfirm) Qt.callLater(root.focusSearch)

    Layout.fillWidth: true
    columns: root.narrow || root.showClearConfirm ? 1 : 2
    columnSpacing: M3Tokens.spacing.small
    rowSpacing: M3Tokens.spacing.extraSmall

    Rectangle {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: Math.max(M3Tokens.size.touchTarget, M3Tokens.scaledSize(24) + M3Tokens.padding.medium)
        visible: !root.showClearConfirm
        radius: M3Tokens.shape.full
        color: M3Tokens.color.m3surfaceContainerHigh
        border.width: searchInput.activeFocus ? M3Tokens.dp(2) : M3Tokens.size.divider
        border.color: searchInput.activeFocus ? M3Tokens.color.m3primary : M3Tokens.color.m3outlineVariant

        Behavior on border.color {
            M3.ColorAnim { speed: M3Motion.fast }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: M3Tokens.padding.large
            anchors.rightMargin: M3Tokens.padding.small
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                text: "content_paste_search"
                iconSize: M3Tokens.size.iconM
                color: M3Tokens.color.m3primary
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0

                M3.Label {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: !searchInput.text && !root.composing
                    text: I18n.tr("Search clipboard history")
                    textFormat: Text.PlainText
                    color: M3Tokens.color.m3onSurfaceVariant
                    elide: Text.ElideRight
                }

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    color: M3Tokens.color.m3onSurface
                    selectionColor: M3Tokens.color.m3primary
                    selectedTextColor: M3Tokens.color.m3onPrimary
                    font.family: M3Tokens.font.ui
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    maximumLength: 2048
                    selectByMouse: true
                    clip: true
                    focus: true
                    Accessible.name: I18n.tr("Search clipboard history")
                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: event => root.keyPressed(event)
                    Keys.onReleased: event => {
                        if (event.key === Qt.Key_Alt)
                            root.altReleased();
                    }
                    onTextEdited: root.searchEdited(text)
                }
            }

            Rectangle {
                visible: root.resultCount > 0 && parent.width > M3Tokens.dp(200)
                implicitWidth: countText.implicitWidth + M3Tokens.padding.large
                implicitHeight: Math.max(M3Tokens.dp(24), countText.implicitHeight + M3Tokens.padding.extraSmall)
                radius: M3Tokens.shape.full
                color: M3Tokens.color.m3primaryContainer

                M3.Label {
                    id: countText
                    anchors.centerIn: parent
                    text: String(root.resultCount)
                    role: "labelMedium"
                    fontKind: "numeric"
                    emphasized: true
                    color: M3Tokens.color.m3onPrimaryContainer
                }
            }

            ClipboardTool {
                visible: root.searchText.length > 0
                icon: "close"
                accessibleName: I18n.tr("Clear search")
                onClicked: {
                    root.searchEdited("");
                    root.focusSearch();
                }
            }
        }
    }

    RowLayout {
        Layout.alignment: root.narrow ? Qt.AlignHCenter : Qt.AlignRight
        visible: !root.showClearConfirm
        spacing: M3Tokens.spacing.extraSmall

        ClipboardTool {
            icon: "checklist"
            variant: "tonal"
            toggleable: true
            checked: root.selecting
            accessibleName: root.selecting ? I18n.tr("Cancel selection (Esc)") : I18n.tr("Select text (Ctrl+M)")
            enabled: root.selecting || (!root.actionBusy && root.resultCount > 0)
            onClicked: root.selectionRequested()
        }

        ClipboardTool {
            icon: root.notesMode ? "dashboard" : (root.detailsMode ? "view_sidebar" : "view_agenda")
            accessibleName: root.notesMode ? I18n.tr("Staggered notes (Ctrl+\\)") : (root.detailsMode ? I18n.tr("Split details (Ctrl+\\)") : I18n.tr("Compact list (Ctrl+\\)"))
            onClicked: root.cycleLayoutRequested()
        }

        ClipboardTool {
            icon: "visibility_off"
            accessibleName: I18n.tr("Hide history (Ctrl+H)")
            onClicked: root.privacyRequested()
        }

        ClipboardTool {
            visible: !root.selecting && ClipboardService.entries.length > 0
            icon: "delete_sweep"
            enabled: !root.actionBusy
            accessibleName: I18n.tr("Clear history (Shift+Del)")
            onClicked: root.clearConfirmRequested()
        }

        ClipboardTool {
            icon: "close"
            accessibleName: I18n.tr("Close")
            onClicked: root.closeRequested()
        }
    }

    Rectangle {
        visible: root.showClearConfirm
        Layout.fillWidth: true
        implicitHeight: confirmRow.implicitHeight + M3Tokens.padding.medium
        radius: M3Tokens.shape.large
        color: M3Tokens.color.m3errorContainer

        GridLayout {
            id: confirmRow
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.small
            columns: root.narrow ? 1 : 2
            columnSpacing: M3Tokens.spacing.small
            rowSpacing: M3Tokens.spacing.extraSmall

            M3.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.leftMargin: M3Tokens.padding.small
                text: I18n.tr("Clear all unpinned history? This cannot be undone.")
                textFormat: Text.PlainText
                role: "labelLarge"
                wrapMode: Text.Wrap
                color: M3Tokens.color.m3onErrorContainer
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: M3Tokens.spacing.extraSmall
                ClipboardTool {
                    icon: "close"
                    tone: "onErrorContainer"
                    accessibleName: I18n.tr("Cancel")
                    onClicked: root.clearCancelRequested()
                }
                M3.Button {
                    text: I18n.tr("Clear unpinned")
                    icon: "delete_forever"
                    tone: "error"
                    size: "xs"
                    enabled: !root.actionBusy
                    onClicked: root.clearConfirmed()
                }
            }
        }
    }
}
