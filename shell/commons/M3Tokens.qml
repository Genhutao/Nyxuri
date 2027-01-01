pragma Singleton
import QtQuick
import qs.commons

// Material 3 Expressive single-source L1 token contract for Nyxuri Shell.
// Every official numeric value traces verbatim to:
//   .agents/skills/m3-expressive/references/tokens.md
// Nyxuri Variant axes (densityScale, cornerScale, fontScale) are injected
// exclusively through Appearance and stay orthogonal to the raw official specs.
// Pure QtObject (no Quickshell import) so plain Qt6 qml offscreen probes load
// it identically to Quickshell.
QtObject {
    id: root

    // --- Nyxuri Variant Axes (customizable) ---
    readonly property real densityCompact: 0.85
    readonly property real densityStandard: 1.0
    readonly property real densityComfortable: 1.1
    readonly property real densityScale: Math.max(0.75, Math.min(1.25, Appearance.densityScale))
    readonly property real cornerScale: Math.max(0.0, Math.min(2.0, Appearance.cornerRadiusScale))
    readonly property real fontScale: Math.max(0.75, Math.min(1.5, Appearance.uiFontScale))
    readonly property bool strongText: "strongText" in Appearance && Appearance.strongText
    readonly property bool surfaceBorders: "globalBorderEnabled" in Appearance && Appearance.globalBorderEnabled
    readonly property real surfaceBorderOpacity: root.surfaceBorders ? Math.max(0, Math.min(1, Appearance.globalBorderOpacity)) : 0
    // Nyxuri Variant: the main stroke and the 1dp contrast line occupy
    // the original 3dp footprint at rest. Disabled text uses its own tokens.
    readonly property real focusWidth: "focusWidth" in Appearance && Number.isFinite(Appearance.focusWidth)
        ? Math.max(1, Math.min(4, Appearance.focusWidth)) : root.size.focusRingOuter - root.size.focusRingInner
    readonly property real stateLayerScale: "stateLayerScale" in Appearance && Number.isFinite(Appearance.stateLayerScale)
        ? Math.max(0.5, Math.min(1.5, Appearance.stateLayerScale)) : 1

    function surfaceBorder(normalColor) {
        return root.surfaceBorders ? Qt.alpha(root.color.m3outline, root.surfaceBorderOpacity) : normalColor;
    }

    function dp(value) {
        return Math.round(value * root.densityScale);
    }

    function corner(value) {
        return value >= 9999 ? 9999 : Math.round(value * root.cornerScale);
    }

    function resolvedRadius(tokenRadius, width, height) {
        const cap = Math.max(0, Math.min(width, height) / 2);
        return tokenRadius >= 9999 ? cap : Math.min(tokenRadius, cap);
    }

    // M3E optical roundness (required when nesting containers).
    function innerRadius(outerRadius, padding) {
        return Math.max(0, outerRadius - padding);
    }

    function scaledSize(sp) {
        return Math.round(sp * root.fontScale);
    }

    // --- 10-step Shape Scale (M3 Expressive, ShapeTokens 14_1_0) ---
    readonly property QtObject shapeRaw: QtObject {
        readonly property int none: 0
        readonly property int extraSmall: 4
        readonly property int small: 8
        readonly property int medium: 12
        readonly property int large: 16
        readonly property int largeIncreased: 20
        readonly property int extraLarge: 28
        readonly property int extraLargeIncreased: 32
        readonly property int extraExtraLarge: 48
        readonly property int full: 9999
    }

    readonly property QtObject shape: QtObject {
        readonly property int none: 0
        readonly property int extraSmall: root.corner(root.shapeRaw.extraSmall)
        readonly property int small: root.corner(root.shapeRaw.small)
        readonly property int medium: root.corner(root.shapeRaw.medium)
        readonly property int large: root.corner(root.shapeRaw.large)
        readonly property int largeIncreased: root.corner(root.shapeRaw.largeIncreased)
        readonly property int extraLarge: root.corner(root.shapeRaw.extraLarge)
        readonly property int extraLargeIncreased: root.corner(root.shapeRaw.extraLargeIncreased)
        readonly property int extraExtraLarge: root.corner(root.shapeRaw.extraExtraLarge)
        readonly property int full: 9999
    }

    // --- 4dp Spacing & Padding Grid (scales uniformly with densityScale) ---
    readonly property QtObject spacingRaw: QtObject {
        readonly property int none: 0
        readonly property int extraSmall: 4
        readonly property int small: 8
        readonly property int medium: 12
        readonly property int large: 16
        readonly property int largeIncreased: 20
        readonly property int extraLarge: 24
        readonly property int extraLargeIncreased: 32
        readonly property int extraExtraLarge: 48
    }

    readonly property QtObject spacing: QtObject {
        readonly property int none: 0
        readonly property int extraSmall: root.dp(root.spacingRaw.extraSmall)
        readonly property int small: root.dp(root.spacingRaw.small)
        readonly property int medium: root.dp(root.spacingRaw.medium)
        readonly property int large: root.dp(root.spacingRaw.large)
        readonly property int largeIncreased: root.dp(root.spacingRaw.largeIncreased)
        readonly property int extraLarge: root.dp(root.spacingRaw.extraLarge)
        readonly property int extraLargeIncreased: root.dp(root.spacingRaw.extraLargeIncreased)
        readonly property int extraExtraLarge: root.dp(root.spacingRaw.extraExtraLarge)
    }

    readonly property QtObject padding: QtObject {
        readonly property int none: 0
        readonly property int extraSmall: root.dp(root.spacingRaw.extraSmall)
        readonly property int small: root.dp(root.spacingRaw.small)
        readonly property int medium: root.dp(root.spacingRaw.medium)
        readonly property int large: root.dp(root.spacingRaw.large)
        readonly property int largeIncreased: root.dp(root.spacingRaw.largeIncreased)
        readonly property int extraLarge: root.dp(root.spacingRaw.extraLarge)
        readonly property int extraLargeIncreased: root.dp(root.spacingRaw.extraLargeIncreased)
        readonly property int extraExtraLarge: root.dp(root.spacingRaw.extraExtraLarge)
    }

    // --- M3E Control Heights, Optical Icon Sizes & Accessibility Floors ---
    readonly property QtObject size: QtObject {
        readonly property int controlXS: root.dp(32)
        readonly property int controlS: root.dp(40)
        readonly property int controlM: root.dp(56)
        readonly property int controlL: root.dp(96)
        readonly property int controlXL: root.dp(136)
        // Accessibility floor: interactive hit target never shrinks below 48dp under compact density.
        readonly property int touchTarget: Math.max(48, root.dp(48))
        readonly property int iconXS: root.dp(18)
        readonly property int iconS: root.dp(20)
        readonly property int iconM: root.dp(24)
        readonly property int iconL: root.dp(32)
        readonly property int iconXL: root.dp(48)
        readonly property int iconButtonXL: root.dp(40)
        readonly property int divider: 1
        // Keep compositor edge activation stable when the user changes density.
        readonly property int hotCorner: 8
        // Unscaled M3 focus indicator geometry (dual-stroke secondary + onSecondary).
        readonly property int focusRingOuter: 3
        readonly property int focusRingInner: 1
        readonly property int focusRingOffset: 2
    }

    // Caelestia lock cards keep their original 85% rhythm at normal density.
    // Geometry belongs to these surfaces, independent of the output scale.
    readonly property QtObject lock: QtObject {
        readonly property real unit: 0.85 * root.densityScale
        readonly property real gapSmall: 8 * unit
        readonly property real gapMedium: 12 * unit
        readonly property real gapLarge: 24 * unit
        readonly property real centerWidth: 600 * unit
        readonly property real columnGap: 40 * unit
        readonly property real cardGap: 16 * unit
        readonly property real outerPadding: 20 * unit
        readonly property real cardRadius: root.corner(33 * unit)
        readonly property real cardRadiusSmall: root.corner(23 * unit)
        readonly property real authHeight: Math.max(root.size.touchTarget, 64 * unit)
        readonly property real timeFontSize: root.scaledSize(112 * 0.85)
        readonly property real timeSuffixFontSize: root.scaledSize(75 * 0.85)
        readonly property real dateFontSize: root.scaledSize(37 * 0.85)
        readonly property real iconPanelSize: 213 * unit
        readonly property real compactBreakpoint: root.dp(640)
        readonly property real veryCompactBreakpoint: root.dp(540)
        readonly property real forecastBreakpoint: root.dp(680)
        readonly property real fetchExpandedBreakpoint: root.dp(700)
        readonly property real resourceProgressPadding: 60 * unit
        readonly property real resourceProgressStroke: 9 * unit
        readonly property real resourceProgressGap: 9 * unit
        readonly property real resourceIconScale: 0.82
    }

    // --- Font Family & Rendering Bridge (single source for m3/Text & controls) ---
    readonly property QtObject font: QtObject {
        readonly property string ui: Fonts.ui
        readonly property string mono: Fonts.mono
        readonly property string numeric: Fonts.numeric
        readonly property string expressive: Fonts.expressive
        readonly property string iconRounded: Fonts.materialSymbolsRounded
        readonly property string iconOutlined: Fonts.materialSymbolsOutlined
        readonly property int renderType: Fonts.renderType
        readonly property int hintingPreference: Fonts.hintingPreference
    }

    // --- M3 Elevation Levels (dp) & RectangularShadow Mapping ---
    readonly property QtObject elevation: QtObject {
        readonly property int level0: 0
        readonly property int level1: 1
        readonly property int level2: 3
        readonly property int level3: 6
        readonly property int level4: 8
        readonly property int level5: 12
    }

    function shadowSpec(level) {
        switch (level) {
        case 1:
            return { blur: 4, offsetY: 1, spread: 0, opacity: 0.18 };
        case 2:
            return { blur: 8, offsetY: 2, spread: 0.5, opacity: 0.22 };
        case 3:
            return { blur: 12, offsetY: 4, spread: 1, opacity: 0.25 };
        case 4:
            return { blur: 16, offsetY: 6, spread: 1.5, opacity: 0.28 };
        case 5:
            return { blur: 20, offsetY: 8, spread: 2, opacity: 0.30 };
        default:
            return { blur: 0, offsetY: 0, spread: 0, opacity: 0 };
        }
    }

    // --- 30-Style Official M3E Type Scale (TypeScaleTokens v0_103) ---
    // Note: uses `size` (not `pixelSize`) to stay clean under test_type_scale.py.
    readonly property QtObject type: QtObject {
        // Nyxuri variant: keep both M3 tables intact. The accessible text
        // preference selects the matching emphasized role for regular uses.
        readonly property QtObject baseline: root.strongText ? emphasized : standard
        readonly property QtObject standard: QtObject {
            readonly property QtObject displayLarge: QtObject {
                readonly property int size: 57
                readonly property int lineHeight: 64
                readonly property real tracking: -0.2
                readonly property int weight: Font.Normal
            }
            readonly property QtObject displayMedium: QtObject {
                readonly property int size: 45
                readonly property int lineHeight: 52
                readonly property real tracking: 0
                readonly property int weight: Font.Normal
            }
            readonly property QtObject displaySmall: QtObject {
                readonly property int size: 36
                readonly property int lineHeight: 44
                readonly property real tracking: 0
                readonly property int weight: Font.Normal
            }
            readonly property QtObject headlineLarge: QtObject {
                readonly property int size: 32
                readonly property int lineHeight: 40
                readonly property real tracking: 0
                readonly property int weight: Font.Normal
            }
            readonly property QtObject headlineMedium: QtObject {
                readonly property int size: 28
                readonly property int lineHeight: 36
                readonly property real tracking: 0
                readonly property int weight: Font.Normal
            }
            readonly property QtObject headlineSmall: QtObject {
                readonly property int size: 24
                readonly property int lineHeight: 32
                readonly property real tracking: 0
                readonly property int weight: Font.Normal
            }
            readonly property QtObject titleLarge: QtObject {
                readonly property int size: 22
                readonly property int lineHeight: 28
                readonly property real tracking: 0
                readonly property int weight: Font.Normal
            }
            readonly property QtObject titleMedium: QtObject {
                readonly property int size: 16
                readonly property int lineHeight: 24
                readonly property real tracking: 0.2
                readonly property int weight: Font.Medium
            }
            readonly property QtObject titleSmall: QtObject {
                readonly property int size: 14
                readonly property int lineHeight: 20
                readonly property real tracking: 0.1
                readonly property int weight: Font.Medium
            }
            readonly property QtObject bodyLarge: QtObject {
                readonly property int size: 16
                readonly property int lineHeight: 24
                readonly property real tracking: 0.5
                readonly property int weight: Font.Normal
            }
            readonly property QtObject bodyMedium: QtObject {
                readonly property int size: 14
                readonly property int lineHeight: 20
                readonly property real tracking: 0.2
                readonly property int weight: Font.Normal
            }
            readonly property QtObject bodySmall: QtObject {
                readonly property int size: 12
                readonly property int lineHeight: 16
                readonly property real tracking: 0.4
                readonly property int weight: Font.Normal
            }
            readonly property QtObject labelLarge: QtObject {
                readonly property int size: 14
                readonly property int lineHeight: 20
                readonly property real tracking: 0.1
                readonly property int weight: Font.Medium
            }
            readonly property QtObject labelMedium: QtObject {
                readonly property int size: 12
                readonly property int lineHeight: 16
                readonly property real tracking: 0.5
                readonly property int weight: Font.Medium
            }
            readonly property QtObject labelSmall: QtObject {
                readonly property int size: 11
                readonly property int lineHeight: 16
                readonly property real tracking: 0.5
                readonly property int weight: Font.Medium
            }
        }

        readonly property QtObject emphasized: QtObject {
            readonly property QtObject displayLarge: QtObject {
                readonly property int size: 57
                readonly property int lineHeight: 64
                readonly property real tracking: 0
                readonly property int weight: Font.Medium
            }
            readonly property QtObject displayMedium: QtObject {
                readonly property int size: 45
                readonly property int lineHeight: 52
                readonly property real tracking: 0
                readonly property int weight: Font.Medium
            }
            readonly property QtObject displaySmall: QtObject {
                readonly property int size: 36
                readonly property int lineHeight: 44
                readonly property real tracking: 0
                readonly property int weight: Font.Medium
            }
            readonly property QtObject headlineLarge: QtObject {
                readonly property int size: 32
                readonly property int lineHeight: 40
                readonly property real tracking: 0
                readonly property int weight: Font.Medium
            }
            readonly property QtObject headlineMedium: QtObject {
                readonly property int size: 28
                readonly property int lineHeight: 36
                readonly property real tracking: 0
                readonly property int weight: Font.Medium
            }
            readonly property QtObject headlineSmall: QtObject {
                readonly property int size: 24
                readonly property int lineHeight: 32
                readonly property real tracking: 0
                readonly property int weight: Font.Medium
            }
            readonly property QtObject titleLarge: QtObject {
                readonly property int size: 22
                readonly property int lineHeight: 28
                readonly property real tracking: 0
                readonly property int weight: Font.Medium
            }
            readonly property QtObject titleMedium: QtObject {
                readonly property int size: 16
                readonly property int lineHeight: 24
                readonly property real tracking: 0.15
                readonly property int weight: Font.Bold
            }
            readonly property QtObject titleSmall: QtObject {
                readonly property int size: 14
                readonly property int lineHeight: 20
                readonly property real tracking: 0.1
                readonly property int weight: Font.Bold
            }
            readonly property QtObject bodyLarge: QtObject {
                readonly property int size: 16
                readonly property int lineHeight: 24
                readonly property real tracking: 0.15
                readonly property int weight: Font.Medium
            }
            readonly property QtObject bodyMedium: QtObject {
                readonly property int size: 14
                readonly property int lineHeight: 20
                readonly property real tracking: 0.25
                readonly property int weight: Font.Medium
            }
            readonly property QtObject bodySmall: QtObject {
                readonly property int size: 12
                readonly property int lineHeight: 16
                readonly property real tracking: 0.4
                readonly property int weight: Font.Medium
            }
            readonly property QtObject labelLarge: QtObject {
                readonly property int size: 14
                readonly property int lineHeight: 20
                readonly property real tracking: 0.1
                readonly property int weight: Font.Bold
            }
            readonly property QtObject labelMedium: QtObject {
                readonly property int size: 12
                readonly property int lineHeight: 16
                readonly property real tracking: 0.5
                readonly property int weight: Font.Bold
            }
            readonly property QtObject labelSmall: QtObject {
                readonly property int size: 11
                readonly property int lineHeight: 16
                readonly property real tracking: 0.5
                readonly property int weight: Font.Bold
            }
        }

        readonly property int monoSmall: 12
        readonly property int monoMedium: 14
        readonly property int monoLarge: 16
    }

    // --- Pure M3 Color Roles (zero pre-mixed hover colors) ---
    // Prefixed with `m3` (matching Caelestia Colours.palette and Appearance.m3colors)
    // to avoid Qt6 QML's `on<Property>` collision where sibling `surface` +
    // `onSurface` properties silently evaluate `onSurface` to #000000.
    readonly property QtObject color: QtObject {
        readonly property color m3surface: Appearance.m3colors.m3surface
        readonly property color m3surfaceDim: Appearance.m3colors.m3surfaceDim
        readonly property color m3surfaceBright: Appearance.m3colors.m3surfaceBright
        readonly property color m3surfaceContainerLowest: Appearance.m3colors.m3surfaceContainerLowest
        readonly property color m3surfaceContainerLow: Appearance.m3colors.m3surfaceContainerLow
        readonly property color m3surfaceContainer: Appearance.m3colors.m3surfaceContainer
        readonly property color m3surfaceContainerHigh: Appearance.m3colors.m3surfaceContainerHigh
        readonly property color m3surfaceContainerHighest: Appearance.m3colors.m3surfaceContainerHighest
        readonly property color m3onSurface: Appearance.m3colors.m3onSurface
        readonly property color m3onSurfaceVariant: Appearance.m3colors.m3onSurfaceVariant
        readonly property color m3outline: Appearance.m3colors.m3outline
        readonly property color m3outlineVariant: Appearance.m3colors.m3outlineVariant
        readonly property color m3primary: Appearance.m3colors.m3primary
        readonly property color m3onPrimary: Appearance.m3colors.m3onPrimary
        readonly property color m3primaryContainer: Appearance.m3colors.m3primaryContainer
        readonly property color m3onPrimaryContainer: Appearance.m3colors.m3onPrimaryContainer
        readonly property color m3primaryFixed: Appearance.m3colors.m3primaryFixed
        readonly property color m3primaryFixedDim: Appearance.m3colors.m3primaryFixedDim
        readonly property color m3onPrimaryFixed: Appearance.m3colors.m3onPrimaryFixed
        readonly property color m3onPrimaryFixedVariant: Appearance.m3colors.m3onPrimaryFixedVariant
        readonly property color m3secondary: Appearance.m3colors.m3secondary
        readonly property color m3onSecondary: Appearance.m3colors.m3onSecondary
        readonly property color m3secondaryContainer: Appearance.m3colors.m3secondaryContainer
        readonly property color m3onSecondaryContainer: Appearance.m3colors.m3onSecondaryContainer
        readonly property color m3tertiary: Appearance.m3colors.m3tertiary
        readonly property color m3onTertiary: Appearance.m3colors.m3onTertiary
        readonly property color m3tertiaryContainer: Appearance.m3colors.m3tertiaryContainer
        readonly property color m3onTertiaryContainer: Appearance.m3colors.m3onTertiaryContainer
        readonly property color m3error: Appearance.m3colors.m3error
        readonly property color m3onError: Appearance.m3colors.m3onError
        readonly property color m3errorContainer: Appearance.m3colors.m3errorContainer
        readonly property color m3onErrorContainer: Appearance.m3colors.m3onErrorContainer
        readonly property color m3inverseSurface: Appearance.m3colors.m3inverseSurface
        readonly property color m3inverseOnSurface: Appearance.m3colors.m3inverseOnSurface
        readonly property color m3inversePrimary: Appearance.m3colors.m3inversePrimary
        readonly property color m3scrim: Appearance.m3colors.m3scrim
        // Lock media controls always sit on a darkened wallpaper.
        readonly property color m3onWallpaper: "colors" in Appearance && Appearance.colors
            && "colOnImage" in Appearance.colors ? Appearance.colors.colOnImage : Qt.rgba(1, 1, 1, 0.96)
        readonly property color m3shadow: Appearance.m3colors.m3shadow
        readonly property color m3success: Appearance.m3colors.m3success
    }

    // Tonal surface ladder: -1 = Lowest, 0 = surface, 1 = Low, 2 = Container, 3 = High, 4 = Highest.
    function tonalSurface(level) {
        switch (level) {
        case 0:
            return root.color.m3surface;
        case 1:
            return root.color.m3surfaceContainerLow;
        case 2:
            return root.color.m3surfaceContainer;
        case 3:
            return root.color.m3surfaceContainerHigh;
        case 4:
            return root.color.m3surfaceContainerHighest;
        default:
            return level < 0 ? root.color.m3surfaceContainerLowest : root.color.m3surfaceContainerHighest;
        }
    }

    // --- State Layer & Disabled Opacity Tokens (M3 standard) ---
    readonly property QtObject stateOpacity: QtObject {
        readonly property real hover: 0.08
        readonly property real focus: 0.10
        readonly property real pressed: 0.10
        readonly property real dragged: 0.16
        readonly property real selected: 0.10
        readonly property real disabledContainer: 0.12
        readonly property real disabledButtonContainer: 0.10
        readonly property real disabledFieldContainer: 0.04
        readonly property real disabledContent: 0.38
    }
}
