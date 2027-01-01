pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.cards
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Changing the face is independent of showing the card on the desktop.
ColumnLayout {
    id: root

    property bool presentationActive: false
    readonly property bool cookieClockActive: UiPreferences.sidebarClockStyle === "cookie"
    readonly property bool spatialClockActive: UiPreferences.sidebarClockStyle === "spatial"
    readonly property bool desktopCardsAvailable: StateProjection.primed && StateProjection.isEnabledUnit("shell.desktopcards")
    readonly property var clockOptions: [
        { label: I18n.tr("Digital"), value: "digital", icon: "timer" },
        { label: I18n.tr("Cookie"), value: "cookie", icon: "schedule" },
        { label: I18n.tr("Spatial"), value: "spatial", icon: "view_in_ar" }
    ]
    readonly property bool editable: UiPreferences.preferencesReady && !ConfigService.degraded
        && !ConfigService.loading && !ConfigService.promotePending
    readonly property FontMetrics clockFont: FontMetrics {
        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.size)
        font.weight: M3Tokens.type.baseline.labelLarge.weight
        font.letterSpacing: M3Tokens.type.baseline.labelLarge.tracking
    }
    readonly property var gpuOptions: buildGpuOptions()
    readonly property var capacityDiskOptions: buildCapacityDiskOptions()

    function gpuPciLabel(gpu) {
        const pciId = String(gpu.pciId || "");
        if (pciId !== "")
            return pciId;
        const id = String(gpu.id || "");
        return id.indexOf("pci:") === 0 ? id.slice(4) : id;
    }

    function buildGpuOptions() {
        const options = [
            {
                "value": "auto",
                "label": I18n.tr("Auto")
            }
        ];
        const names = ({});
        for (let index = 0; index < SystemMonitorService.gpus.length; index += 1) {
            const name = String(SystemMonitorService.gpus[index].name || I18n.tr("Graphics device"));
            names[name] = Number(names[name] || 0) + 1;
        }
        for (let index = 0; index < SystemMonitorService.gpus.length; index += 1) {
            const gpu = SystemMonitorService.gpus[index];
            const id = String(gpu.id || "");
            if (id === "")
                continue;
            const name = String(gpu.name || I18n.tr("Graphics device"));
            options.push({
                "value": id,
                "label": names[name] > 1 ? name + " · " + root.gpuPciLabel(gpu) : name
            });
        }
        const preferred = UiPreferences.systemMonitorGpuId;
        if (preferred !== "auto") {
            let found = false;
            for (let index = 1; index < options.length; index += 1) {
                if (options[index].value === preferred) {
                    found = true;
                    break;
                }
            }
            if (!found)
                options.push({
                    "value": preferred,
                    "label": preferred + " · " + I18n.tr("Currently unavailable")
                });
        }
        return options;
    }

    function buildCapacityDiskOptions() {
        const _lang = I18nService.language;
        const options = [
            {
                "value": "follow-io",
                "label": I18n.tr("Follow Disk I/O card")
            }
        ];
        for (let index = 0; index < SystemMonitorService.disks.length; index += 1) {
            const device = String(SystemMonitorService.disks[index].device || "");
            if (device !== "")
                options.push({
                    "value": device,
                    "label": device
                });
        }
        const preferred = UiPreferences.storageCapacityDiskDevice;
        if (preferred !== "follow-io") {
            let found = false;
            for (let index = 1; index < options.length; index += 1) {
                if (options[index].value === preferred) {
                    found = true;
                    break;
                }
            }
            if (!found)
                options.push({
                    "value": preferred,
                    "label": preferred + " · " + I18n.tr("Currently unavailable")
                });
        }
        return options;
    }

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Clock style")
    }

    component ClockPicker: ConnectedRect {
        id: picker

        required property var options
        required property string selected
        required property string label
        property string description: ""
        readonly property int current: Math.max(0, options.findIndex(option => option.value === picker.selected))
        signal chosen(string value)

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: Math.max(M3Tokens.dp(60), pickerGrid.implicitHeight + M3Tokens.padding.medium * 2)

        GridLayout {
            id: pickerGrid

            readonly property real labelWidth: picker.options.reduce((sum, option) =>
                sum + Math.max(M3Tokens.size.touchTarget,
                    Math.ceil(root.clockFont.advanceWidth(option.label)) + M3Tokens.dp(32)) + M3Tokens.dp(2), 0)
            readonly property bool iconsOnly: width < labelWidth

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            columns: width < labelWidth + M3Tokens.dp(picker.description.length ? 220 : 140) ? 1 : 2
            columnSpacing: M3Tokens.spacing.small
            rowSpacing: M3Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: picker.options[picker.current].icon
                    iconSize: M3Tokens.size.iconM
                    fill: 1
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 0

                    M3.Label {
                        Layout.fillWidth: true
                        text: pickerGrid.iconsOnly ? picker.options[picker.current].label : picker.label
                        role: "bodyMedium"
                        elide: Text.ElideRight
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        visible: picker.description.length > 0
                        text: picker.description
                        role: "labelSmall"
                        color: M3Tokens.color.m3onSurfaceVariant
                        wrapMode: Text.Wrap
                    }
                }
            }

            M3.ButtonGroup {
                id: choices

                Layout.alignment: pickerGrid.columns === 1 ? Qt.AlignHCenter : Qt.AlignRight
                variant: "connected"
                size: "xs"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                enabled: root.editable
                model: picker.options.map(option => pickerGrid.iconsOnly
                    ? { icon: option.icon, accessibleName: option.label } : { label: option.label })
                onItemClicked: idx => picker.chosen(picker.options[idx].value)
            }

            Binding {
                target: choices
                property: "selectedIndex"
                value: picker.current
            }
        }
    }

    PreferenceGroup {
        ClockPicker {
            id: clockStyleRow

            label: I18n.tr("Style")
            description: root.spatialClockActive ? I18n.tr("Sculpture with a digital clock")
                : root.cookieClockActive ? I18n.tr("Customizable analog polygon dial") : I18n.tr("Clean numeric clock face")
            selected: UiPreferences.sidebarClockStyle
            options: root.clockOptions
            onChosen: value => UiPreferences.setSidebarClockStyle(value)

            SettingsSearchAnchor {
                id: searchAnchor2

                target: clockStyleRow
                anchorId: "sidebar.section.clock-style"
            }
        }

        PreferenceToggle {
            icon: "desktop_windows"
            text: I18n.tr("Show clock on desktop")
            subtext: root.desktopCardsAvailable ? "" : I18n.tr("Enable Desktop Cards to show the clock")
            enabled: root.desktopCardsAvailable && SystemCardService.preferencesLoaded
                && SessionState.storeReady && !SessionState.degraded
            checked: SystemCardService.desktopCardIds.includes("time")
            autoToggle: false
            onToggled: checked => SystemCardService.setDesktopVisible("time", checked, root.Window.window?.screen?.name)
        }
    }

    Loader {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.topMargin: M3Tokens.spacing.medium
        visible: root.spatialClockActive
        active: visible && root.presentationActive

        sourceComponent: GridLayout {
            id: previewGrid

            readonly property var size: SystemCardService.cardSize("time")
            columns: width < size.width + M3Tokens.dp(312) ? 1 : 2
            columnSpacing: M3Tokens.spacing.large
            rowSpacing: M3Tokens.spacing.medium

            SpatialClockFace {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.min(previewGrid.width, previewGrid.size.width)
                Layout.preferredHeight: width * previewGrid.size.height / previewGrid.size.width
            }

            PreferenceGroup {
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter

                ClockPicker {
                    label: I18n.tr("Clock face")
                    selected: UiPreferences.sidebarSpatialShape
                    options: [
                        { label: I18n.tr("Trefoil"), value: "trefoil", icon: "all_inclusive" },
                        { label: I18n.tr("Blossom"), value: "blossom", icon: "filter_vintage" },
                        { label: I18n.tr("Ribbon"), value: "ribbon", icon: "waves" }
                    ]
                    onChosen: value => UiPreferences.setSidebarSpatialShape(value)
                }

                PreferenceToggle {
                    icon: "av_timer"
                    text: I18n.tr("Dial markers")
                    enabled: root.editable
                    checked: UiPreferences.sidebarSpatialMarks
                    autoToggle: false
                    onToggled: checked => UiPreferences.setSidebarSpatialMarks(checked)
                }
            }
        }
    }

    // Cookie clock controls appear only when Cookie style is active.
    PreferenceHeader {
        visible: root.cookieClockActive
        text: I18n.tr("Dial geometry")
    }

    PreferenceGroup {
        visible: root.cookieClockActive

        PreferenceStepper {
            label: I18n.tr("Sides")
            subtext: I18n.tr("0 or 1 produces a circle; up to 40 sides")
            value: UiPreferences.sidebarCookieSides
            from: 0
            to: 40
            stepSize: 1
            onMoved: value => UiPreferences.setSidebarCookieSides(value)
        }

        PreferenceToggle {
            icon: "rotate_right"
            text: I18n.tr("Constantly rotate")
            checked: UiPreferences.sidebarCookieConstantlyRotate
            onToggled: UiPreferences.setSidebarCookieConstantlyRotate(checked)
        }

        PreferenceSelect {
            icon: "radio_button_checked"
            label: I18n.tr("Dial style")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "none"
                },
                {
                    "label": I18n.tr("Dots"),
                    "value": "dots"
                },
                {
                    "label": I18n.tr("Full"),
                    "value": "full"
                },
                {
                    "label": I18n.tr("Digital"),
                    "value": "numbers"
                }
            ]
            currentValue: UiPreferences.sidebarCookieDialStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieDialStyle(value)
        }

        PreferenceToggle {
            icon: "access_time"
            text: I18n.tr("Hour marks")
            subtext: I18n.tr("Available with Dots or Full dials")
            enabled: UiPreferences.sidebarCookieDialStyle === "dots" || UiPreferences.sidebarCookieDialStyle === "full"
            checked: UiPreferences.sidebarCookieHourMarks
            onToggled: UiPreferences.setSidebarCookieHourMarks(checked)
        }

        PreferenceToggle {
            icon: "pin"
            text: I18n.tr("Digits in the middle")
            subtext: I18n.tr("Unavailable with the Numbers dial")
            enabled: UiPreferences.sidebarCookieDialStyle !== "numbers"
            checked: UiPreferences.sidebarCookieTimeIndicators
            onToggled: UiPreferences.setSidebarCookieTimeIndicators(checked)
        }
    }

    PreferenceHeader {
        visible: root.cookieClockActive
        text: I18n.tr("Hands & date")
    }

    PreferenceGroup {
        visible: root.cookieClockActive

        PreferenceSelect {
            icon: "schedule"
            label: I18n.tr("Hour hand")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Classic"),
                    "value": "classic"
                },
                {
                    "label": I18n.tr("Hollow"),
                    "value": "hollow"
                },
                {
                    "label": I18n.tr("Fill"),
                    "value": "fill"
                }
            ]
            currentValue: UiPreferences.sidebarCookieHourHandStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieHourHandStyle(value)
        }

        PreferenceSelect {
            icon: "schedule"
            label: I18n.tr("Minute hand")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Classic"),
                    "value": "classic"
                },
                {
                    "label": I18n.tr("Thin"),
                    "value": "thin"
                },
                {
                    "label": I18n.tr("Medium"),
                    "value": "medium"
                },
                {
                    "label": I18n.tr("Bold"),
                    "value": "bold"
                }
            ]
            currentValue: UiPreferences.sidebarCookieMinuteHandStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieMinuteHandStyle(value)
        }

        PreferenceSelect {
            icon: "timer"
            label: I18n.tr("Second hand")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Classic"),
                    "value": "classic"
                },
                {
                    "label": I18n.tr("Line"),
                    "value": "line"
                },
                {
                    "label": I18n.tr("Dots"),
                    "value": "dot"
                }
            ]
            currentValue: UiPreferences.sidebarCookieSecondHandStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieSecondHandStyle(value)
        }

        PreferenceSelect {
            icon: "calendar_today"
            label: I18n.tr("Date style")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Bubble"),
                    "value": "bubble"
                },
                {
                    "label": I18n.tr("Border"),
                    "value": "border"
                },
                {
                    "label": I18n.tr("Rect"),
                    "value": "rect"
                }
            ]
            currentValue: UiPreferences.sidebarCookieDateStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieDateStyle(value)
        }
    }

    // System monitor hardware sources
    PreferenceHeader {
        text: I18n.tr("System monitor")
    }

    PreferenceGroup {
        PreferenceSelect {
            icon: "developer_board"
            label: I18n.tr("GPU")
            subtext: I18n.tr("Select the graphics device shown by the GPU card")
            model: root.gpuOptions
            currentValue: UiPreferences.systemMonitorGpuId
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSystemMonitorGpuId(value)
        }

        PreferenceSelect {
            icon: "data_usage"
            label: I18n.tr("Disk capacity")
            subtext: I18n.tr("Select the physical disk shown by the capacity card")
            model: root.capacityDiskOptions
            currentValue: UiPreferences.storageCapacityDiskDevice
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setStorageCapacityDiskDevice(value)
        }

        PreferenceInput {
            id: intervalRow

            label: I18n.tr("System monitor snapshot interval")
            subtext: I18n.tr("Polling interval in milliseconds (100–60000 ms)")
            smallField: true
            value: String(UiPreferences.systemMonitorIntervalMs)
            validate: text => {
                const parsed = Number(text);
                return Number.isInteger(parsed) && parsed >= 100 && parsed <= 60000;
            }
            onEditingFinished: value => {
                UiPreferences.setSystemMonitorIntervalMs(Number(value));
                intervalRow.field.text = String(UiPreferences.systemMonitorIntervalMs);
            }
        }
    }
}
