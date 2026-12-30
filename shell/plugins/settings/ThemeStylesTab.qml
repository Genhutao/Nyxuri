pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import "ThemeStyleValues.js" as Styles

ColumnLayout {
    id: root

    readonly property ThemeStyleBackend styles: ThemeStyleBackend {}
    readonly property bool compact: width < Math.max(M3Tokens.dp(450), M3Tokens.scaledSize(460))
    readonly property string activeTitle: {
        if (styles.activePreset >= 0)
            return root.titleFor(styles.presets[styles.activePreset]);
        if (styles.activeSaved >= 0)
            return styles.saved[styles.activeSaved].name;
        return I18n.tr("Custom");
    }
    property var pendingRemoval: null
    property bool naming: false
    property bool copyFailed: false

    signal customize
    signal revealRequested(Item target)

    spacing: M3Tokens.spacing.medium

    function titleFor(preset) {
        return I18n.language === "zh_CN" ? preset.zh : I18n.tr(preset.name);
    }

    function closeChildWindows() {
        copyFeedback.stop();
        deleteDialog.close();
        root.naming = false;
    }

    function focusTile(index, dx, dy) {
        if (dx && (index % tiles.columns + dx < 0 || index % tiles.columns + dx >= tiles.columns))
            return;
        const next = tileRepeater.itemAt(index + dy * tiles.columns + dx);
        if (next)
            next.forceActiveFocus(Qt.TabFocusReason);
    }

    function finishNaming() {
        root.naming = false;
        if (saveStyle.enabled)
            saveStyle.forceActiveFocus(Qt.TabFocusReason);
        else
            adjust.forceActiveFocus(Qt.TabFocusReason);
    }

    SettingsSearchAnchor {
        anchorId: "theme.section.styles"
        target: heading
    }

    SettingsSearchAnchor {
        anchorId: "theme.section.style-export"
        target: copyStyle
    }

    RowLayout {
        id: heading

        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: M3Tokens.dp(2)

            M3.Label {
                Layout.fillWidth: true
                text: root.activeTitle
                textFormat: Text.PlainText
                role: "titleMedium"
                emphasized: true
                elide: Text.ElideRight
            }

            M3.Label {
                Layout.fillWidth: true
                visible: !root.compact
                text: I18n.tr("Density %1% · Text %2%")
                    .arg(Math.round(PersonalizationConfig.shellDensityScale * 100))
                    .arg(Math.round(PersonalizationConfig.shellFontScale * 100))
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                elide: Text.ElideRight
            }
        }

        M3.IconButton {
            id: undoStyle
            variant: "standard"
            size: "s"
            enabled: root.styles.canUndo
            icon: "undo"
            accessibleName: I18n.tr("Undo style change")
            onClicked: root.styles.activate(ThemeService.previousInterfaceStyle, true)
            PopupToolTip {
                text: undoStyle.accessibleName
                extraVisibleCondition: undoStyle.hovered
            }
        }

        M3.IconButton {
            id: saveStyle
            variant: "standard"
            size: "s"
            icon: root.styles.activeSaved >= 0 ? "bookmark" : "bookmark_add"
            enabled: root.naming || root.styles.canSave
            accessibleName: root.styles.activeSaved >= 0 ? I18n.tr("Style already saved") : I18n.tr("Save current style")
            onClicked: {
                if (root.naming)
                    root.finishNaming();
                else
                    root.naming = true;
            }
            PopupToolTip {
                text: saveStyle.accessibleName
                extraVisibleCondition: saveStyle.hovered
            }
        }

        M3.Button {
            id: adjust
            size: "s"
            variant: "tonal"
            icon: "tune"
            text: root.compact ? "" : accessibleName
            accessibleName: I18n.tr("Customize")
            onClicked: root.customize()
            PopupToolTip {
                text: adjust.accessibleName
                extraVisibleCondition: root.compact && adjust.hovered
            }
        }
    }

    Loader {
        id: nameEditor

        Layout.fillWidth: true
        active: root.naming
        visible: active
        sourceComponent: RowLayout {
            spacing: M3Tokens.spacing.small

            M3.TextField {
                id: nameField

                Layout.fillWidth: true
                Layout.minimumWidth: 0
                variant: "outlined"
                label: I18n.tr("Style name")
                maxLength: Styles.nameLimit
                error: root.styles.nameTaken(text)
                errorText: I18n.tr("Name already in use")
                onAccepted: {
                    if (root.styles.saveCurrent(text))
                        root.finishNaming();
                }
                Component.onCompleted: Qt.callLater(() => {
                    if (nameField) {
                        nameField.focusInput();
                        root.revealRequested(nameField);
                    }
                })
            }

            M3.IconButton {
                variant: "standard"
                size: "s"
                icon: "close"
                accessibleName: I18n.tr("Cancel")
                onClicked: root.finishNaming()
            }

            M3.IconButton {
                variant: "filled"
                size: "s"
                icon: "check"
                accessibleName: I18n.tr("Save current style")
                enabled: root.styles.canSave && !nameField.error && Styles.validName(nameField.text)
                onClicked: nameField.accepted()
            }
        }
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: root.styles.loadFailed || !root.styles.libraryValid || ConfigService.degraded
            || ConfigService.writeFailed || ConfigService.lastError !== ""
        tone: "error"
        message: root.styles.loadFailed ? I18n.tr("Could not load the built-in styles")
            : !root.styles.libraryValid ? I18n.tr("Check interfaceStyles.saved in your configuration")
            : I18n.tr("Could not save settings")
    }

    GridLayout {
        id: tiles

        Layout.fillWidth: true
        columns: Math.max(1, Math.min(3, Math.floor((width + columnSpacing)
            / (Math.max(M3Tokens.dp(132), M3Tokens.scaledSize(114)) + columnSpacing))))
        columnSpacing: M3Tokens.spacing.medium
        rowSpacing: columnSpacing
        uniformCellWidths: true

        Repeater {
            id: tileRepeater
            model: root.styles.presets

            delegate: ThemeStyleTile {
                id: tile
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.minimumWidth: 0
                enabled: root.styles.editable
                preset: modelData
                title: root.titleFor(modelData)
                preview: ColorExtractionService.schemePreviews[modelData.theme.matugenScheme] || null
                selected: index === root.styles.activePreset
                onChosen: root.styles.activate(tile.modelData, false)
                onNavigate: (dx, dy) => root.focusTile(tile.index, dx, dy)
                onActiveFocusChanged: {
                    if (activeFocus)
                        root.revealRequested(tile);
                }
            }
        }
    }

    M3.Label {
        Layout.fillWidth: true
        Layout.leftMargin: M3Tokens.padding.extraSmall
        Layout.rightMargin: M3Tokens.padding.extraSmall
        text: I18n.tr("Styles keep your wallpaper, light or dark mode, and reduced motion preference.")
        role: "bodySmall"
        color: M3Tokens.color.m3onSurfaceVariant
        wrapMode: Text.Wrap
    }

    ColumnLayout {
        visible: root.styles.saved.length > 0
        Layout.fillWidth: true
        spacing: M3Tokens.dp(2)

        PreferenceHeader {
            first: true
            text: I18n.tr("Saved styles")
            M3.Label {
                role: "labelMedium"
                text: root.styles.saved.length + " / " + Styles.savedLimit
                color: M3Tokens.color.m3onSurfaceVariant
            }
        }

        PreferenceGroup {
            Repeater {
                model: root.styles.saved
                delegate: ConnectedRect {
                    id: savedRow

                    required property var modelData
                    required property int index
                    readonly property bool selected: index === root.styles.activeSaved
                    Layout.fillWidth: true
                    implicitHeight: savedContent.implicitHeight + M3Tokens.padding.small * 2

                    RowLayout {
                        id: savedContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.large
                        anchors.rightMargin: M3Tokens.padding.small
                        spacing: M3Tokens.spacing.small

                        M3.Label {
                            Layout.fillWidth: true
                            text: savedRow.modelData.name
                            textFormat: Text.PlainText
                            role: "bodyMedium"
                            emphasized: savedRow.selected
                            maximumLineCount: 2
                            wrapMode: Text.WrapAnywhere
                            elide: Text.ElideRight
                        }

                        M3.IconButton {
                            id: useSaved
                            icon: savedRow.selected ? "check" : "palette"
                            variant: savedRow.selected ? "tonal" : "standard"
                            size: "s"
                            enabled: root.styles.editable && !savedRow.selected
                            accessibleName: I18n.tr("Apply %1").arg(savedRow.modelData.name)
                            onClicked: root.styles.activate(savedRow.modelData, false)
                            onActiveFocusChanged: if (activeFocus) root.revealRequested(savedRow)
                            PopupToolTip {
                                text: useSaved.accessibleName
                                textFormat: Text.PlainText
                                extraVisibleCondition: useSaved.hovered
                            }
                        }

                        M3.IconButton {
                            id: removeSaved
                            icon: "delete"
                            variant: "standard"
                            size: "s"
                            enabled: root.styles.editable
                            accessibleName: I18n.tr("Remove %1").arg(savedRow.modelData.name)
                            onClicked: {
                                root.pendingRemoval = savedRow.modelData;
                                deleteDialog.open();
                            }
                            onActiveFocusChanged: if (activeFocus) root.revealRequested(savedRow)
                            PopupToolTip {
                                text: removeSaved.accessibleName
                                textFormat: Text.PlainText
                                extraVisibleCondition: removeSaved.hovered
                            }
                        }
                    }
                }
            }
        }
    }

    Timer {
        id: copyFeedback
        interval: 1800
        repeat: false
    }

    GridLayout {
        Layout.fillWidth: true
        columns: root.width < restore.implicitWidth + copyStyle.implicitWidth + columnSpacing * 2 ? 1 : 3
        columnSpacing: M3Tokens.spacing.small
        rowSpacing: M3Tokens.spacing.extraSmall

        M3.Button {
            id: restore
            Layout.alignment: Qt.AlignLeft
            size: "s"
            variant: "text"
            icon: "settings_backup_restore"
            text: root.compact ? I18n.tr("Restore") : accessibleName
            accessibleName: I18n.tr("Restore configured style")
            enabled: root.styles.canRestore
            onActiveFocusChanged: if (activeFocus) root.revealRequested(this)
            onClicked: root.styles.activate(root.styles.declared, false)
            PopupToolTip {
                text: restore.accessibleName
                extraVisibleCondition: root.compact && restore.hovered
            }
        }

        Item {
            visible: parent.columns === 3
            Layout.fillWidth: true
        }

        M3.Button {
            id: copyStyle
            Layout.alignment: Qt.AlignRight
            size: "s"
            variant: "text"
            icon: copyFeedback.running ? (root.copyFailed ? "error" : "check") : "content_copy"
            text: copyFeedback.running ? (root.copyFailed ? I18n.tr("Copy failed") : I18n.tr("Copied"))
                : (root.compact ? I18n.tr("Copy") : I18n.tr("Copy style TOML"))
            accessibleName: copyFeedback.running ? text : I18n.tr("Copy style TOML")
            enabled: root.styles.editable
            onClicked: {
                root.copyFailed = true;
                try {
                    const snippet = root.styles.styleToml();
                    if (snippet.length > 0) {
                        Quickshell.clipboardText = snippet;
                        root.copyFailed = false;
                    }
                } catch (e) {
                    root.copyFailed = true;
                }
                copyFeedback.restart();
            }

            PopupToolTip {
                text: copyStyle.accessibleName
                extraVisibleCondition: root.compact && copyStyle.hovered
            }
        }
    }

    MaterialDialog {
        id: deleteDialog

        anchors.centerIn: Overlay.overlay
        width: Math.min(M3Tokens.dp(420), root.width)
        dim: true
        Overlay.modal: Rectangle { color: Qt.alpha(M3Tokens.color.m3scrim, 0.32) }
        dialogTitle: I18n.tr("Remove saved style?")
        messageText: I18n.tr("Your current appearance will stay the same.")
        onClosed: root.pendingRemoval = null
        contentComponent: Component {
            M3.Label {
                text: root.pendingRemoval?.name ?? ""
                textFormat: Text.PlainText
                role: "titleSmall"
                wrapMode: Text.WrapAnywhere
            }
        }
        actionsComponent: Component {
            GridLayout {
                columns: width < cancelRemoval.implicitWidth + confirmRemoval.implicitWidth
                    + columnSpacing * 2 ? 1 : 3
                columnSpacing: M3Tokens.spacing.small
                rowSpacing: M3Tokens.spacing.extraSmall
                Item {
                    visible: parent.columns === 3
                    Layout.fillWidth: true
                }
                M3.Button {
                    id: cancelRemoval

                    Layout.alignment: Qt.AlignRight
                    Component.onCompleted: deleteDialog.initialFocusItem = this
                    size: "s"
                    variant: "text"
                    text: I18n.tr("Cancel")
                    onClicked: deleteDialog.close()
                }
                M3.Button {
                    id: confirmRemoval

                    Layout.alignment: Qt.AlignRight
                    enabled: root.styles.editable && !!root.pendingRemoval
                    size: "s"
                    variant: "filled"
                    tone: "error"
                    text: I18n.tr("Remove")
                    onClicked: {
                        root.styles.remove(root.pendingRemoval);
                        deleteDialog.close();
                    }
                }
            }
        }
    }
}
