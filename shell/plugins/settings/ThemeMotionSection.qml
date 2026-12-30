pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    readonly property bool anyModified: Math.abs(PersonalizationConfig.shellDensityScale - 1.0) > 0.005
        || Math.abs(PersonalizationConfig.shellFontScale - 1.0) > 0.005
        || PersonalizationConfig.shellStrongText
        || Math.abs(PersonalizationConfig.shellMotionSpeedScale - 1.0) > 0.005
        || PersonalizationConfig.shellMotionScheme !== "expressive"
        || PersonalizationConfig.shellReducedMotion

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Interface & motion")
        showReset: root.anyModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: PersonalizationConfig.resetShellMotionAndText()
    }

    PreferenceGroup {
        PreferenceSlider {
            id: density

            icon: "density_medium"
            label: I18n.tr("Interface density")
            value: Math.round(PersonalizationConfig.shellDensityScale * 100)
            valueLabel: value + "%"
            from: 75
            to: 125
            stepSize: 1
            modified: value !== 100
            onMoved: next => PersonalizationConfig.setShellDensityScale(next / 100, false)
            onCommitted: next => PersonalizationConfig.setShellDensityScale(next / 100, true)
            onResetRequested: PersonalizationConfig.setShellDensityScale(1, true)

            SettingsSearchAnchor {
                target: density
                anchorId: "theme.section.m3-expressive"
            }
        }

        PreferenceSlider {
            id: textScale

            icon: "format_size"
            label: I18n.tr("Text size")
            value: Math.round(PersonalizationConfig.shellFontScale * 100)
            valueLabel: value + "%"
            from: 75
            to: 150
            stepSize: 1
            modified: value !== 100
            onMoved: next => PersonalizationConfig.setShellFontScale(next / 100, false)
            onCommitted: next => PersonalizationConfig.setShellFontScale(next / 100, true)
            onResetRequested: PersonalizationConfig.setShellFontScale(1, true)

            SettingsSearchAnchor {
                target: textScale
                anchorId: "theme.section.readability"
            }
        }

        PreferenceToggle {
            icon: "format_bold"
            text: I18n.tr("Emphasize text")
            subtext: I18n.tr("Use heavier text for Material controls and labels")
            checked: PersonalizationConfig.shellStrongText
            autoToggle: false
            modified: checked
            onToggled: checked => PersonalizationConfig.setShellStrongText(checked)
            onResetRequested: PersonalizationConfig.setShellStrongText(false)
        }
    }

    PreferenceHeader {
        text: I18n.tr("Motion")
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "motion_photos_off"
            text: I18n.tr("Reduce motion")
            subtext: I18n.tr("Use subtle fades instead of spring motion")
            checked: PersonalizationConfig.shellReducedMotion
            autoToggle: false
            modified: checked
            onToggled: checked => PersonalizationConfig.setShellReducedMotion(checked)
            onResetRequested: PersonalizationConfig.setShellReducedMotion(false)
        }

        PreferenceToggle {
            icon: "animation"
            text: I18n.tr("Expressive motion")
            subtext: I18n.tr("Add spring movement to transitions")
            checked: PersonalizationConfig.shellMotionScheme === "expressive"
            autoToggle: false
            enabled: !PersonalizationConfig.shellReducedMotion
            modified: !checked
            onToggled: checked => PersonalizationConfig.setShellMotionScheme(checked ? "expressive" : "standard")
            onResetRequested: PersonalizationConfig.setShellMotionScheme("expressive")
        }

        PreferenceSlider {
            icon: "speed"
            label: I18n.tr("Animation speed")
            value: Math.round(PersonalizationConfig.shellMotionSpeedScale * 100)
            valueLabel: value + "%"
            from: 50
            to: 200
            stepSize: 5
            modified: value !== 100
            onMoved: next => PersonalizationConfig.setShellMotionSpeedScale(next / 100, false)
            onCommitted: next => PersonalizationConfig.setShellMotionSpeedScale(next / 100, true)
            onResetRequested: PersonalizationConfig.setShellMotionSpeedScale(1, true)
        }
    }
}
