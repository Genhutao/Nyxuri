import QtQuick
import qs.commons
import qs.services

QtObject {
    readonly property real effectiveOpacity: PersonalizationConfig.spotlightOpacity >= 0 ? PersonalizationConfig.spotlightOpacity : PersonalizationConfig.shellBackgroundOpacity
    readonly property color surfaceColor: Appearance.applyAlpha(M3Tokens.color.m3surfaceContainerHigh, effectiveOpacity)
    readonly property color panelColor: Appearance.applyAlpha(M3Tokens.color.m3surfaceContainerLow, effectiveOpacity)
    readonly property color borderColor: M3Tokens.surfaceBorder(Appearance.applyAlpha(M3Tokens.color.m3outlineVariant, 0.65))
    readonly property color shadowColor: Appearance.applyAlpha(M3Tokens.color.m3shadow, Appearance.m3colors.darkmode ? 0.34 : 0.20)

    readonly property int canvasWidth: 1100
    readonly property int searchWidth: 760
    readonly property int searchHeight: Math.max(M3Tokens.size.controlM, M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.lineHeight) + M3Tokens.padding.large)
    readonly property int searchHorizontalPadding: M3Tokens.padding.largeIncreased
    readonly property int searchIconSize: M3Tokens.size.iconM
    readonly property int modeButtonCount: 3
    readonly property int modeButtonDiameter: searchHeight
    readonly property int modeButtonGap: M3Tokens.spacing.small
    readonly property int effectBleed: 18
    readonly property int resultGap: M3Tokens.spacing.extraSmall
    readonly property int resultRadius: M3Tokens.shape.extraLarge
    readonly property int resultPadding: M3Tokens.padding.medium
    readonly property int resultMaxHeight: 440
    // Caelestia's compact desktop list expands for the independent font scale.
    readonly property int resultRowHeight: Math.max(M3Tokens.size.controlM, M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.lineHeight + M3Tokens.type.baseline.bodySmall.lineHeight) + M3Tokens.padding.largeIncreased)
    readonly property int resultRowSpacing: M3Tokens.spacing.extraSmall
    readonly property int resultScrollDuration: M3Motion.detailEnabled && M3Motion.travelScale > 0 ? M3Motion.scaledDuration(M3Motion.effectsSpec(M3Motion.normal).duration) : 0
    readonly property int appGridPanelWidth: PersonalizationConfig.spotlightGridColumns * appGridCellWidth + resultPadding * 2
    readonly property int appGridMaxHeight: 560
    readonly property int appGridCellWidth: Math.max(M3Tokens.dp(136), appGridIconSize + M3Tokens.padding.largeIncreased * 2)
    readonly property int appGridCellHeight: appGridIconSize + appGridLabelHeight + M3Tokens.padding.medium * 2 + M3Tokens.spacing.small + appGridGap
    readonly property int appGridGap: M3Tokens.spacing.small
    readonly property int appGridIconSize: PersonalizationConfig.spotlightIconSize
    readonly property int appGridLabelHeight: M3Tokens.scaledSize(2 * M3Tokens.type.baseline.bodyMedium.lineHeight)
    readonly property real appGridHoverScale: 1 + 0.10 * M3Motion.travelScale
    readonly property real appGridPressedScale: 1 - 0.06 * M3Motion.pressScale
    // Wayland blur regions have a hard, integer edge. Keep that edge beneath
    // the antialiased translucent surface so X-Ray wallpaper-only blur cannot
    // expose a stair-stepped boundary.
    readonly property int blurEdgeInset: 2
    readonly property int wallpaperPanelWidth: 1240
    readonly property int wallpaperGridHeight: 600
    readonly property int wallpaperPanelPadding: M3Tokens.padding.medium
    readonly property int wallpaperMaxColumns: 5
    readonly property int wallpaperMinPreviewWidth: 210
    readonly property int wallpaperGridGap: M3Tokens.spacing.large
    readonly property real wallpaperPreviewAspectRatio: 16 / 9
    readonly property int wallpaperLabelGap: M3Tokens.spacing.small
    readonly property int wallpaperLabelHeight: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.lineHeight) + M3Tokens.padding.small
    readonly property real wallpaperHoverScale: 1 + 0.045 * M3Motion.travelScale
    readonly property int wallpaperCurrentMarkSize: M3Tokens.size.controlXS
    readonly property int windowHorizontalMargin: 32
    readonly property int windowBottomMargin: 40
    readonly property int emptyHeight: Math.max(M3Tokens.dp(144), resultRowHeight * 2)
    readonly property int enginePillHeight: Math.max(M3Tokens.size.controlXS, M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.lineHeight) + M3Tokens.padding.small)
    readonly property int windowOpenDuration: M3Motion.scaledDuration(M3Motion.spatialSpec(M3Motion.fast).duration)
    readonly property int windowCloseDuration: M3Motion.scaledDuration(M3Motion.exitSpatial.duration)
    readonly property int railDuration: M3Motion.scaledDuration(M3Motion.spatialSpec(M3Motion.slow).duration)
    readonly property int webDuration: M3Motion.scaledDuration(M3Motion.spatialSpec(M3Motion.fast).duration)
    readonly property real initialScale: 0.96
    readonly property real initialYOffset: -8
    readonly property real shadowBlur: 0.72
    readonly property real shadowVerticalOffset: 7

    function clamp(value, lower, upper) {
        return Math.max(lower, Math.min(upper, value));
    }

    function smoothstep(value) {
        const clamped = clamp(value, 0, 1);
        return clamped * clamped * (3 - 2 * clamped);
    }

    function wallpaperColumnsForWidth(gridWidth) {
        const width = Math.max(0, Number(gridWidth) || 0);
        const pitch = wallpaperMinPreviewWidth + wallpaperGridGap;
        return Math.max(1, Math.min(wallpaperMaxColumns, Math.floor((width + wallpaperGridGap) / pitch)));
    }
}
