pragma Singleton
import QtQuick
import qs.commons
import qs.services

// D4c/D4e: barConfigs fontScale & iconScale multipliers (default 1.0 = the
// M3 type scale and end4 icon baselines untouched). Multi-bar surfaces
// pass their injected `widgetBar` through fontFor()/iconFor() so each bar
// scales independently; settings/uninjected callers fall back to activeBarConfig.
QtObject {
    readonly property real font: fontFor(null, null)
    readonly property real icon: iconFor(null, null)

    // Use the same cross-axis budget as BarCapsule. Scaling a glyph
    // must never increase the physical window or shrink its hit target.
    function capsuleCross(widgetBar, widgetEntry, vertical): real {
        const axes = widgetBar?.axes ?? PersonalizationConfig.barAxes;
        const override = widgetEntry?.overrides?.verticalInset;
        const inset = typeof override === "number" && override >= 0 ? override : (axes.capsuleVerticalInset ?? 4);
        const cross = vertical ? PersonalizationConfig.resolvedVerticalBarWidth(axes) : PersonalizationConfig.resolvedBarHeight(axes);
        return Math.max(18, cross - 2 * inset);
    }

    function textLimit(cross, lines): int {
        // Reserve room for ascenders/descenders in CJK and fallback fonts.
        return Math.max(8, Math.floor(0.76 * cross / Math.max(1, lines)));
    }

    function fontForPopup(widgetBar, widgetEntry): real {
        return Math.max(0.75, Math.min(1.65, fontFor(widgetBar, widgetEntry)));
    }

    function iconForPopup(widgetBar, widgetEntry): real {
        return Math.max(0.6, Math.min(1.5, iconFor(widgetBar, widgetEntry)));
    }

    function fontFor(widgetBar, widgetEntry): real {
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barVal = Number(axes ? axes.fontScale : 1);
        const entryVal = Number(widgetEntry && widgetEntry.overrides ? widgetEntry.overrides.fontScale : 1);
        const safeBar = isFinite(barVal) && barVal > 0 ? barVal : 1;
        const safeEntry = isFinite(entryVal) && entryVal > 0 ? Math.max(0.5, Math.min(2.0, entryVal)) : 1;
        // Type tokens are raw sp. Multiply the three axes before rounding.
        return M3Tokens.fontScale * safeBar * safeEntry;
    }

    function iconFor(widgetBar, widgetEntry): real {
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barVal = Number(axes ? axes.iconScale : 1);
        const entryVal = Number(widgetEntry && widgetEntry.overrides ? widgetEntry.overrides.iconScale : 1);
        const safeBar = isFinite(barVal) && barVal > 0 ? barVal : 1;
        const safeEntry = isFinite(entryVal) && entryVal > 0 ? Math.max(0.5, Math.min(2.0, entryVal)) : 1;
        return safeBar * safeEntry;
    }

    function fontFamilyFor(widgetBar, widgetEntry): string {
        const ov = widgetEntry && widgetEntry.overrides ? widgetEntry.overrides : null;
        const entryFont = ov ? String(ov.fontFamily || ov.customFont || "").trim() : "";
        if (entryFont !== "")
            return entryFont;
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barFont = axes ? String(axes.fontFamily || "").trim() : "";
        return barFont !== "" ? barFont : (Fonts.ui || "sans-serif");
    }

    function fontWeightFor(widgetBar, widgetEntry, fallbackWeight): int {
        const ov = widgetEntry && widgetEntry.overrides ? widgetEntry.overrides : null;
        const entryW = Number(ov ? ov.fontWeight : -1);
        if (isFinite(entryW) && entryW > 0)
            return Math.round(entryW);
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barW = Number(axes ? axes.fontWeight : -1);
        if (isFinite(barW) && barW > 0)
            return Math.round(barW);
        if (fallbackWeight !== undefined && fallbackWeight > 0)
            return fallbackWeight;
        return (Fonts.uiWeight !== undefined && Fonts.uiWeight > 0) ? Fonts.uiWeight : Font.Normal;
    }
}
