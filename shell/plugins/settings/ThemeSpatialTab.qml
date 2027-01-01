pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import "SpatialValues.js" as Spatial

ColumnLayout {
    id: root

    readonly property SpatialBackend settings: SpatialBackend {}
    readonly property bool compact: width < Math.max(M3Tokens.dp(590), M3Tokens.scaledSize(580))
    readonly property bool narrow: width < Math.max(M3Tokens.dp(390), M3Tokens.scaledSize(385))
    readonly property var details: ["off", "subtle", "expressive"]
    readonly property var titles: ({
        shellSpatialView: I18n.tr("Projection"),
        shellSpatialDepth: I18n.tr("Layer depth"),
        shellPointerTilt: I18n.tr("Pointer tilt"),
        shellDetailMotion: I18n.tr("Detail motion"),
        shellTravelScale: I18n.tr("Travel distance"),
        shellShakeScale: I18n.tr("Boundary feedback"),
        shellDefocusScale: I18n.tr("Transition blur"),
        shellPressScale: I18n.tr("Press response"),
        shellStaggerScale: I18n.tr("Stagger delay"),
        shellFocusWidth: I18n.tr("Focus ring width"),
        shellStateLayerScale: I18n.tr("State layer opacity")
    })
    property bool importing: false
    property bool copyFailed: false

    function displayValue(key, value) {
        if (key === "shellDetailMotion")
            return value === "off" ? I18n.tr("Off", "ThemeSpatialTab")
                : value === "subtle" ? I18n.tr("Subtle") : I18n.tr("Expressive", "ThemeSpatialTab");
        if (key === "shellSpatialView")
            return value === "flat" ? "2D" : "3D";
        if (key === "shellFocusWidth")
            return Number(value.toFixed(3)) + " dp";
        return Number((value * 100).toFixed(3)) + "%";
    }

    signal revealRequested(Item target)

    spacing: M3Tokens.spacing.medium

    function closeChildWindows() {
        root.settings.finishPreview();
        copyFeedback.stop();
        root.importing = false;
        viewer.closeChildWindows();
    }

    SettingsSearchAnchor {
        anchorId: "theme.section.spatial"
        target: viewer
    }
    SettingsSearchAnchor {
        anchorId: "theme.section.detail-motion"
        target: detailLine
    }
    SettingsSearchAnchor {
        anchorId: "theme.section.interaction-share"
        target: actions
    }

    component Setting: PreferenceSlider {
        id: slider

        required property string field
        property int divisor: 100
        readonly property real configuredValue: root.settings.declared[slider.field]
        enabled: root.settings.editable
        label: root.titles[slider.field]
        from: 0
        to: 150
        stepSize: 1
        value: Math.round(root.settings.current[slider.field] * slider.divisor)
        valueLabel: value + "%"
        reserveResetSpace: true
        modified: root.settings.current[slider.field] !== slider.configuredValue
        resetTooltip: I18n.tr("Restore configured value")
        onMoved: next => root.settings.change(slider.field, next / slider.divisor, false)
        onCommitted: next => root.settings.change(slider.field, next / slider.divisor, true)
        onResetRequested: root.settings.change(slider.field, slider.configuredValue)
    }

    component Tool: M3.IconButton {
        id: tool

        size: root.narrow ? "xs" : "s"
        widthVariant: root.narrow ? "narrow" : "default"
        onActiveFocusChanged: if (activeFocus) root.revealRequested(tool)
        PopupToolTip {
            text: tool.accessibleName
            extraVisibleCondition: tool.hovered
        }
    }

    SpatialViewer {
        id: viewer

        Layout.fillWidth: true
        backend: root.settings
    }

    GridLayout {
        id: detailLine

        Layout.fillWidth: true
        columns: root.narrow ? 1 : 2
        columnSpacing: M3Tokens.spacing.small
        rowSpacing: M3Tokens.spacing.extraSmall

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: M3Tokens.dp(2)

            M3.Label {
                Layout.fillWidth: true
                text: root.titles.shellDetailMotion
                role: "titleMedium"
                emphasized: true
                wrapMode: Text.Wrap
            }
            M3.Label {
                Layout.fillWidth: true
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                text: M3Motion.reducedMotion ? I18n.tr("Reduce motion is on. Your preferences are kept.")
                    : I18n.tr("Buttons, lists and panels")
                wrapMode: Text.Wrap
            }
        }

        M3.ButtonGroup {
            id: motionGroup

            Layout.alignment: root.narrow ? Qt.AlignLeft : Qt.AlignRight
            variant: "connected"
            size: root.compact ? "xs" : "s"
            selectionRequired: true
            enabled: root.settings.editable
            readonly property bool icons: root.width < Math.max(M3Tokens.dp(300), M3Tokens.scaledSize(285))
            model: [
                {label: I18n.tr("Off", "ThemeSpatialTab"), icon: "motion_photos_off"},
                {label: I18n.tr("Subtle"), icon: "waves"},
                {label: I18n.tr("Expressive", "ThemeSpatialTab"), icon: "animation"}
            ].map(row => ({
                label: motionGroup.icons ? "" : row.label,
                accessibleName: row.label, icon: !root.compact || motionGroup.icons ? row.icon : ""
            }))
            onItemClicked: i => root.settings.change("shellDetailMotion", root.details[i])
            Binding {
                target: motionGroup
                property: "selectedIndex"
                value: root.details.indexOf(root.settings.current.shellDetailMotion)
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: root.compact ? 1 : 2
        columnSpacing: M3Tokens.spacing.medium
        rowSpacing: M3Tokens.spacing.medium

        PreferenceGroup {
            Layout.alignment: Qt.AlignTop

            Setting {
                field: "shellSpatialDepth"
                icon: "layers"
                enabled: root.settings.editable && root.settings.current.shellSpatialView === "perspective"
            }
            Setting {
                field: "shellPointerTilt"
                icon: "arrow_selector_tool"
                enabled: root.settings.editable && root.settings.current.shellSpatialView === "perspective"
                    && root.settings.current.shellSpatialDepth > 0
            }
            Setting {
                field: "shellTravelScale"
                icon: "open_with"
            }
            Setting {
                field: "shellStaggerScale"
                icon: "reorder"
            }
            Setting {
                field: "shellDefocusScale"
                icon: "blur_on"
                enabled: root.settings.editable && PersonalizationConfig.shellBlurEnabled
            }
        }
        PreferenceGroup {
            Layout.alignment: Qt.AlignTop

            Setting {
                field: "shellPressScale"
                icon: "touch_app"
            }
            Setting {
                field: "shellShakeScale"
                icon: "vibration"
            }
            Setting {
                field: "shellStateLayerScale"
                icon: "opacity"
                from: 50
            }
            Setting {
                field: "shellFocusWidth"
                icon: "filter_center_focus"
                divisor: 10
                from: 10
                to: 40
                valueLabel: (value / divisor).toFixed(1) + " dp"
            }
        }
    }

    RowLayout {
        id: actions

        Layout.fillWidth: true
        spacing: root.narrow ? 0 : M3Tokens.spacing.extraSmall

        Tool {
            icon: "undo"
            enabled: root.settings.canUndo
            accessibleName: I18n.tr("Undo adjustment")
            onClicked: root.settings.step(false)
        }
        Tool {
            icon: "redo"
            enabled: root.settings.canRedo
            accessibleName: I18n.tr("Redo adjustment")
            onClicked: root.settings.step(true)
        }
        Tool {
            icon: "settings_backup_restore"
            enabled: root.settings.canRestore
            accessibleName: I18n.tr("Restore configured interaction settings")
            onClicked: root.settings.apply(root.settings.declared)
        }

        Item { Layout.fillWidth: true }

        Tool {
            id: paste

            icon: root.importing ? "close" : "content_paste"
            accessibleName: root.importing ? I18n.tr("Cancel") : I18n.tr("Import interaction settings")
            enabled: root.settings.editable || root.importing
            onClicked: {
                root.importing = !root.importing;
                if (!root.importing)
                    paste.forceActiveFocus(Qt.TabFocusReason);
            }
        }

        M3.Button {
            id: copy

            size: root.narrow ? "xs" : "s"
            variant: "text"
            icon: copyFeedback.running ? (root.copyFailed ? "error" : "check") : "content_copy"
            text: copyFeedback.running ? (root.copyFailed ? I18n.tr("Copy failed") : I18n.tr("Copied"))
                : (root.compact ? I18n.tr("Copy") : I18n.tr("Copy interaction settings"))
            accessibleName: copyFeedback.running ? text : I18n.tr("Copy interaction settings")
            enabled: root.settings.editable
            onActiveFocusChanged: if (activeFocus) root.revealRequested(copy)
            onClicked: {
                root.copyFailed = true;
                try {
                    const snippet = root.settings.serialize();
                    if (snippet) {
                        Quickshell.clipboardText = snippet;
                        root.copyFailed = false;
                    }
                } catch (e) {
                    root.copyFailed = true;
                }
                copyFeedback.restart();
            }
            PopupToolTip {
                text: copy.accessibleName
                extraVisibleCondition: root.compact && copy.hovered
            }
        }
    }

    Timer {
        id: copyFeedback
        interval: 1800
        repeat: false
    }

    // The user pastes into the field. Opening or searching this tab never
    // inspects the clipboard. Only an explicit second action applies a diff.
    Loader {
        id: form

        active: root.importing
        visible: active
        Layout.fillWidth: true
        function revealEntry() {
            if (form.item)
                root.revealRequested(form);
        }
        onLoaded: Qt.callLater(form.revealEntry)
        sourceComponent: ColumnLayout {
            id: entry

            readonly property var candidate: root.settings.parse(code.text)
            readonly property var changed: root.settings.changes(candidate)
            spacing: M3Tokens.spacing.small

            M3.TextField {
                id: code

                Layout.fillWidth: true
                label: I18n.tr("Paste interaction JSON")
                maxLength: Spatial.maxLength + 1
                error: code.text.length > 0 && !entry.candidate
                errorText: I18n.tr("Unrecognized settings")
                transform: BoundaryFeedback {
                    id: invalidCode
                    owner: code
                }
                onAccepted: {
                    if (code.error)
                        invalidCode.play();
                    else if (applyButton.enabled)
                        applyButton.forceActiveFocus(Qt.TabFocusReason);
                }
                Component.onCompleted: Qt.callLater(code.focusInput)
            }

            M3.Label {
                Layout.fillWidth: true
                visible: !entry.changed.length
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                text: !entry.candidate ? I18n.tr("Only motion, focus and preview settings can change.")
                    : I18n.tr("Already applied")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }

            Repeater {
                model: entry.changed
                delegate: GridLayout {
                    id: comparison

                    required property string modelData
                    readonly property var before: root.settings.current[modelData]
                    readonly property var after: entry.candidate ? entry.candidate[modelData] : before
                    readonly property string oldValue: root.displayValue(modelData, before)
                    readonly property string newValue: root.displayValue(modelData, after)

                    Layout.fillWidth: true
                    columns: root.narrow ? 1 : 2
                    columnSpacing: M3Tokens.spacing.small
                    rowSpacing: M3Tokens.spacing.extraSmall

                    M3.Label {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: root.titles[comparison.modelData]
                        role: "bodySmall"
                        wrapMode: Text.Wrap
                    }
                    M3.Label {
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: root.narrow ? root.width : root.width * 0.6
                        role: "labelMedium"
                        color: M3Tokens.color.m3primary
                        text: comparison.oldValue === comparison.newValue
                            ? String(comparison.before) + " → " + String(comparison.after)
                            : comparison.oldValue + " → " + comparison.newValue
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }

            M3.Button {
                id: applyButton
                Layout.alignment: Qt.AlignRight
                text: I18n.tr("Apply")
                variant: "filled"
                size: "s"
                enabled: root.settings.editable && entry.changed.length > 0
                onActiveFocusChanged: if (activeFocus) root.revealRequested(applyButton)
                onClicked: {
                    if (root.settings.apply(entry.candidate)) {
                        root.importing = false;
                        paste.forceActiveFocus(Qt.TabFocusReason);
                    }
                }
            }
        }
    }
}
