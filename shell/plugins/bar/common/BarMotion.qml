pragma Singleton

import QtQuick
import QtQuick.Window
import Quickshell
import qs.commons
import qs.services

// An auto-hidden bar stays mapped to catch edge events. Use its actual
// window, never the active bar configuration or another output's state.
QtObject {
    function presented(item): bool {
        if (!item || !item.visible || GlobalStates.screenLocked)
            return false;
        const native = item.Window.window;
        if (native && (!native.visible || native.visibility === Window.Minimized))
            return false;
        const win = item.QsWindow.window;
        return !win || ((win.barVisualOpacity ?? 1) > 0 && !win.hideForOverview
            && (!win.autoHideEnabled || !!win.mustShow || !!win.hideHold));
    }

    function detailFor(item): bool {
        return M3Motion.detailActiveFor(item) && presented(item);
    }

    function travelFor(item): bool {
        return M3Motion.travelEnabled && detailFor(item);
    }
}
