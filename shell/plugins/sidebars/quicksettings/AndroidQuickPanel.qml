// Adapted from iNiR AndroidQuickPanel. Service actions and descriptions
// are shared by the compact grid and the on-demand tile editor.
pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui.m3 as M3

Loader {
    id: root

    signal subViewRequested(string view, bool openSidebar)

    property bool editMode: false
    readonly property bool canUndo: editMode && !!item && !!item.canUndo

    sourceComponent: root.editMode ? editor : grid

    function busyForType(type) {
        return (type === "network" && NetworkService.busy)
            || (type === "bluetooth" && BluetoothService.busy);
    }

    function hasAltActionForType(type) {
        return type === "network" || type === "bluetooth" || type === "caffeine" || type === "audio" || type === "mic" || type === "night";
    }

    function titleForType(type) {
        switch (type) {
        case "night":
            return I18n.tr("Night Mode");
        case "network":
            return I18n.tr("Network");
        case "bluetooth":
            return I18n.tr("Bluetooth");
        case "caffeine":
            return I18n.tr("Caffeine");
        case "mic":
            return I18n.tr("Microphone");
        case "audio":
            return I18n.tr("Sound");
        case "theme":
            return I18n.tr("Appearance");
        case "dnd":
            return I18n.tr("Do not disturb");
        default:
            return type;
        }
    }

    function subtitleForType(type) {
        switch (type) {
        case "night":
            return !DisplayColor.available ? I18n.tr("Unavailable") : DisplayColor.preferences.nightEnabled ? I18n.tr("%1 K").arg(DisplayColor.schedule.temperature) : I18n.tr("Off");
        case "network":
            if (!NetworkService.available)
                return I18n.tr("Unavailable");
            if (NetworkService.wiredConnected)
                return NetworkService.activeConnection || I18n.tr("Wired");
            if (!NetworkService.wifiAvailable)
                return I18n.tr("No Wi-Fi device");
            return NetworkService.wifiEnabled ? NetworkService.activeConnection : I18n.tr("Off");
        case "bluetooth":
            if (!BluetoothService.available)
                return I18n.tr("Unavailable");
            if (!BluetoothService.enabled)
                return I18n.tr("Off");
            return BluetoothService.connected ? (BluetoothService.connectedName || I18n.tr("Connected")) : I18n.tr("On");
        case "caffeine":
            return IdleInhibitorService.isInhibited ? I18n.tr("Keep awake") : I18n.tr("Normal sleep");
        case "mic":
            if (!VolumeService.inputAvailable)
                return I18n.tr("Unavailable");
            return VolumeService.sourceMuted ? I18n.tr("Muted") : I18n.tr("On");
        case "audio":
            if (!VolumeService.outputAvailable)
                return I18n.tr("Unavailable");
            return VolumeService.sinkMuted ? I18n.tr("Muted") : Math.round(VolumeService.sinkVolume * 100) + "%";
        case "theme":
            return PersonalizationConfig.themeMode === "dark" ? I18n.tr("Dark") : I18n.tr("Light");
        case "dnd":
            return UiPreferences.dndEnabled ? I18n.tr("On") : I18n.tr("Off");
        default:
            return "";
        }
    }

    function iconForType(type) {
        switch (type) {
        case "night":
            return "nightlight";
        case "network":
            return NetworkService.wifiMaterialSymbol;
        case "bluetooth":
            return BluetoothService.connected ? "bluetooth_connected" : BluetoothService.enabled ? "bluetooth" : "bluetooth_disabled";
        case "caffeine":
            return "coffee";
        case "mic":
            return VolumeService.sourceMuted ? "mic_off" : "mic";
        case "audio":
            return VolumeService.sinkMuted || VolumeService.sinkVolume <= 0 ? "volume_off" : "volume_up";
        case "theme":
            return PersonalizationConfig.themeMode === "dark" ? "dark_mode" : "light_mode";
        case "dnd":
            return UiPreferences.dndEnabled ? "notifications_paused" : "notifications";
        default:
            return "toggle_off";
        }
    }

    function toggledForType(type) {
        switch (type) {
        case "night":
            return DisplayColor.preferences.nightEnabled;
        case "network":
            return NetworkService.wifiEnabled;
        case "bluetooth":
            return BluetoothService.enabled;
        case "caffeine":
            return IdleInhibitorService.isInhibited;
        case "mic":
            return !VolumeService.sourceMuted;
        case "audio":
            return !VolumeService.sinkMuted && VolumeService.sinkVolume > 0;
        case "theme":
            return PersonalizationConfig.themeMode === "dark";
        case "dnd":
            return UiPreferences.dndEnabled;
        default:
            return false;
        }
    }

    function availableForType(type) {
        switch (type) {
        case "night":
            return DisplayColor.ready && DisplayColor.available;
        case "network":
            return NetworkService.available && NetworkService.wifiAvailable && NetworkService.wifiHardwareEnabled;
        case "bluetooth":
            return BluetoothService.available && !BluetoothService.blocked;
        case "mic":
            return VolumeService.inputAvailable;
        case "audio":
            return VolumeService.outputAvailable;
        default:
            return true;
        }
    }

    function triggerType(type) {
        switch (type) {
        case "night":
            DisplayColor.setPreference("nightEnabled", !DisplayColor.preferences.nightEnabled);
            break;
        case "network":
            NetworkService.toggleWifi();
            break;
        case "bluetooth":
            BluetoothService.toggle();
            break;
        case "caffeine":
            IdleInhibitorService.manualToggle();
            break;
        case "mic":
            VolumeService.toggleSourceMute();
            break;
        case "audio":
            VolumeService.toggleSinkMute();
            break;
        case "theme":
            ThemeService.setThemeMode(PersonalizationConfig.themeMode === "dark" ? "light" : "dark");
            break;
        case "dnd":
            UiPreferences.toggleDnd();
            break;
        }
    }

    function altType(type) {
        let view = "";
        if (type === "network")
            view = "network";
        else if (type === "bluetooth")
            view = "bluetooth";
        else if (type === "caffeine")
            view = "idle";
        else if (type === "audio")
            view = "audio";
        else if (type === "mic")
            view = "microphone";
        else if (type === "night")
            view = "night";

        if (view.length === 0)
            return;
        root.subViewRequested(view, true);
    }

    function undo() {
        if (root.canUndo)
            root.item.undoLastChange();
    }

    function reset() {
        if (root.editMode && root.item)
            root.item.change("reset", "");
    }

    Component {
        id: grid

        QuickToggleGroup {
            panel: root
            toggles: QuickToggleConfig.toggles
        }
    }

    Component {
        id: editor

        Column {
            id: list

            property var history: []
            property bool changing: false
            readonly property bool canUndo: history.length > 0
            readonly property int count: QuickToggleConfig.toggles.length
            readonly property var items: {
                const active = QuickToggleConfig.toggles;
                const unused = QuickToggleConfig.availableTypes
                    .filter(type => !active.some(toggle => toggle.type === type))
                    .map(type => ({ type: type, size: 1 }));
                return active.concat(unused);
            }

            spacing: M3Tokens.spacing.small

            function focusType(type) {
                const index = list.items.findIndex(item => item.type === type);
                const row = rows.itemAt(index);
                if (row)
                    row.focusMain();
            }

            function change(action, type) {
                const previous = QuickToggleConfig.toggles;
                // The config object replaces entries and rebinds its array on save.
                const before = previous.slice();
                list.changing = true;
                try {
                    if (action === "visibility")
                        QuickToggleConfig.toggleEnabled(type);
                    else if (action === "size")
                        QuickToggleConfig.toggleSize(type);
                    else if (action === "up" || action === "down")
                        QuickToggleConfig.move(type, action === "up" ? -1 : 1);
                    else if (action === "reset")
                        QuickToggleConfig.resetDefaults();
                } finally {
                    list.changing = false;
                }
                if (previous === QuickToggleConfig.toggles)
                    return;
                list.history = list.history.slice(-19).concat([{ tiles: before, type: type }]);
                if (type)
                    Qt.callLater(list.focusType, type);
            }

            function undoLastChange() {
                if (!list.canUndo)
                    return;
                const previous = list.history[list.history.length - 1];
                list.history = list.history.slice(0, -1);
                list.changing = true;
                try {
                    QuickToggleConfig.restore(previous.tiles);
                } finally {
                    list.changing = false;
                }
                if (previous.type)
                    Qt.callLater(list.focusType, previous.type);
            }

            // A reload from disk invalidates this edit session's history.
            Connections {
                target: QuickToggleConfig
                function onTogglesChanged() {
                    if (!list.changing)
                        list.history = [];
                }
            }

            M3.Label {
                width: parent.width
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                text: I18n.tr("Ctrl+↑/↓ to move · Right-click to resize")
                wrapMode: Text.WordWrap
            }

            Repeater {
                id: rows

                model: list.items.length

                SettingsActionRow {
                    id: row

                    required property int index
                    readonly property var entry: list.items[index]
                    readonly property string kind: entry ? entry.type : ""

                    width: list.width
                    title: root.titleForType(kind)
                    symbol: root.iconForType(kind)
                    inGrid: index < list.count
                    wide: !!entry && entry.size === 2
                    canHide: list.count > 1
                    canMoveUp: index > 0
                    canMoveDown: index < list.count - 1
                    onAction: name => list.change(name, row.kind)
                    onNavigate: offset => {
                        const target = rows.itemAt(row.index + offset);
                        if (target)
                            target.focusMain();
                    }
                }
            }
        }
    }
}
