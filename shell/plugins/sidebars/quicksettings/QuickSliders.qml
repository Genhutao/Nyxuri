pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import "QuickSettingsLayout.js" as LayoutMath

ColumnLayout {
    id: root

    signal subViewRequested(string view, bool openSidebar)

    property var screen: null
    property bool foreground: false
    property real pullExpansion: 0
    readonly property real gammaCutoff: 0.3
    readonly property var brightnessMonitor: BrightnessService.getMonitorForScreen(screen)
    readonly property bool brightnessAvailable: !!brightnessMonitor?.available
    readonly property real brightnessValue: brightnessAvailable ? brightnessMonitor.brightness : 0

    onForegroundChanged: {
        if (foreground && !brightnessAvailable)
            BrightnessService.retryUnavailable(screen);
    }

    spacing: M3Tokens.spacing.extraSmall + root.pullExpansion

    function brightnessLevels(position) {
        return LayoutMath.brightnessLevels(position, DisplayColor.dimmingLowerLimit, root.gammaCutoff);
    }

    function applyBrightness(position) {
        if (!root.brightnessAvailable || !Number.isFinite(position))
            return;
        const next = root.brightnessLevels(position);
        if (next.dimming === 1 || root.brightnessValue > 0)
            BrightnessService.setBrightnessForScreen(root.screen, next.hardware, next.dimming < 1);
        if (DisplayColor.dimming !== next.dimming)
            DisplayColor.setDimming(next.dimming);
    }

    LevelRow {
        id: brightnessRow

        label: I18n.tr("Brightness")
        device: root.screen ? root.screen.name : ""
        view: "night"
        viewLabel: I18n.tr("Night Mode")
        symbol: available && control.clampedValue < root.gammaCutoff ? "wb_twilight" : "light_mode"
        available: root.brightnessAvailable
        showUnavailable: true
        locked: WidgetState.brightnessLocked
        marker: available ? root.gammaCutoff : -1
        value: available ? LayoutMath.brightnessPosition(root.brightnessValue, DisplayColor.dimming, DisplayColor.dimmingLowerLimit, root.gammaCutoff) : 0
        formatValue: position => {
            if (!available)
                return I18n.tr("Unavailable");
            const levels = root.brightnessLevels(position);
            return Math.round(100 * (levels.dimming < 1 ? levels.dimming : levels.hardware)) + "%";
        }
        valueDescription: control.clampedValue < root.gammaCutoff
            ? I18n.tr("Software dimming: %1%").arg(Math.round(100 * root.brightnessLevels(control.clampedValue).dimming))
            : control.formattedValue
        onLockToggled: WidgetState.brightnessLocked = !WidgetState.brightnessLocked
        onMoveRequested: position => root.applyBrightness(position)
    }

    LevelRow {
        id: soundRow

        label: I18n.tr("Sound")
        device: VolumeService.sinkName
        view: "audio"
        symbol: muted || value <= 0 ? "volume_off" : VolumeService.isHeadphone ? "headphones" : "volume_up"
        available: VolumeService.outputAvailable
        muted: VolumeService.sinkMuted
        locked: WidgetState.volumeLocked
        value: VolumeService.sinkVolume
        maximum: 1.5
        marker: 1 / maximum
        onMoveRequested: position => VolumeService.setSinkVolume(position)
        onLockToggled: {
            if (!WidgetState.volumeLocked)
                WidgetState.lockedSinkVolume = VolumeService.sinkVolume;
            WidgetState.volumeLocked = !WidgetState.volumeLocked;
        }

        Connections {
            target: root.foreground ? WidgetState : null
            function onSoundLockShakeRequested() {
                soundRow.showLock();
            }
        }
    }

    LevelRow {
        label: I18n.tr("Microphone")
        device: VolumeService.sourceName
        view: "microphone"
        symbol: muted ? "mic_off" : "mic"
        available: VolumeService.inputAvailable
        muted: VolumeService.sourceMuted
        locked: WidgetState.micLocked
        value: VolumeService.sourceVolume
        onMoveRequested: position => VolumeService.setSourceVolume(position)
        onLockToggled: WidgetState.micLocked = !WidgetState.micLocked
    }

    component LevelRow: RowLayout {
        id: row

        required property string label
        required property string device
        required property string symbol
        required property string view
        required property real value
        required property bool locked
        property alias control: slider
        property string viewLabel: label
        property bool available: true
        property bool showUnavailable: false
        property bool muted: false
        property real maximum: 1
        property real marker: -1
        property var formatValue: level => Math.round(level * 100) + "%"
        property string valueDescription: slider.formattedValue
        readonly property string description: !available ? I18n.tr("Unavailable")
            : (muted ? I18n.tr("Muted") + " · " : "") + valueDescription
        readonly property bool boosted: maximum > 1 && slider.clampedValue > 1

        signal lockToggled
        signal moveRequested(real position)

        function showLock() {
            if (!row.available || !root.foreground)
                return;
            rejection.play();
            // Give the same explanation without displacing keyboard focus,
            // including when the user has disabled shake or reduced motion.
            lockHint.restart();
        }

        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        M3.Slider {
            id: slider

            Layout.fillWidth: true
            Layout.minimumWidth: M3Tokens.size.touchTarget
            size: "m"
            enabled: row.available
            accessibleName: row.label
            Accessible.description: row.description
            insetIcon: width >= M3Tokens.dp(96) ? row.symbol : ""
            locked: row.locked
            wheelEnabled: true
            showValueIndicator: false
            autoUpdateValue: false
            to: row.maximum
            markerRatio: row.marker
            value: row.value
            valueFormatter: row.formatValue
            activeColorOverride: row.boosted ? M3Tokens.color.m3tertiary : M3Tokens.color.m3primary
            activeOnColorOverride: row.boosted ? M3Tokens.color.m3onTertiary : M3Tokens.color.m3onPrimary
            onLockedInteraction: row.showLock()
            onMoved: position => row.moveRequested(position)
            onResetRequested: row.moveRequested(1)

            M3.Label {
                anchors.fill: parent
                anchors.leftMargin: slider.insetIcon ? M3Tokens.dp(40) : M3Tokens.spacing.small
                anchors.rightMargin: M3Tokens.spacing.medium
                visible: row.showUnavailable && !row.available
                text: I18n.tr("Unavailable")
                role: "labelLarge"
                color: M3Tokens.color.m3onSurfaceVariant
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                maximumLineCount: 1
                elide: Text.ElideRight
                Accessible.ignored: true
            }

            PopupToolTip {
                extraVisibleCondition: slider.hovered && !slider.pressed
                text: row.label + " · " + row.description + (row.device ? "\n" + row.device : "")
            }
        }

        M3.Label {
            Layout.preferredWidth: Math.max(M3Tokens.dp(44), M3Tokens.scaledSize(44))
            horizontalAlignment: Text.AlignRight
            text: row.available ? slider.formattedValue : "—"
            role: "labelLarge"
            emphasized: row.boosted
            color: row.boosted ? M3Tokens.color.m3tertiary : M3Tokens.color.m3onSurface
            maximumLineCount: 1
            elide: Text.ElideRight
        }

        M3.IconButton {
            id: lockButton

            enabled: row.available
            toggleable: true
            autoToggle: false
            checked: row.locked
            variant: row.locked ? "tonal" : "standard"
            icon: row.locked ? "lock" : "lock_open"
            transform: BoundaryFeedback {
                id: rejection
                owner: lockButton
                active: row.locked && root.foreground
            }
            accessibleName: (row.locked ? I18n.tr("Unlock %1") : I18n.tr("Lock %1")).arg(row.label)
            onClicked: row.lockToggled()

            PopupToolTip {
                text: lockButton.accessibleName
                extraVisibleCondition: lockButton.hovered || (root.foreground && row.locked && lockHint.running)
            }

            Timer {
                id: lockHint
                interval: 1100
                repeat: false
                readonly property bool eligible: root.foreground && row.locked && lockButton.visible
                onEligibleChanged: if (!eligible) stop()
            }
        }

        M3.IconButton {
            id: details

            icon: "chevron_right"
            accessibleName: I18n.tr("%1 details").arg(row.viewLabel)
            onClicked: root.subViewRequested(row.view, false)

            PopupToolTip {
                text: details.accessibleName + (row.device ? "\n" + row.device : "")
                extraVisibleCondition: details.hovered
            }
        }
    }
}
