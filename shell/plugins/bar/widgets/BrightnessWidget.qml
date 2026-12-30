import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root

    readonly property var output: root.QsWindow.window?.screen
    readonly property var monitor: BrightnessService.getMonitorForScreen(root.output)
    readonly property bool available: !!root.monitor?.available
    readonly property real level: root.available ? root.monitor.brightness : 0

    widgetId: "brightness"
    icon: !root.available ? "light_mode" : (root.level > 0.7 ? "brightness_high" : (root.level > 0.35 ? "brightness_medium" : "brightness_low"))
    text: root.available ? Math.round(root.level * 100) + "%" : "—"
    tooltipText: I18n.tr("Brightness") + " · " + (root.available ? root.text : I18n.tr("Unavailable"))
    activeTint: root.available
    handleWheel: root.available
    Accessible.role: Accessible.Button
    Accessible.name: root.tooltipText
    Accessible.onPressAction: root.activated()
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("quicksettings", "settings", screenName))
            ActionGateway.requestSidebarToggle("quicksettings");
    }
    onWheeled: delta => {
        if (root.available && delta)
            BrightnessService.setBrightnessForScreen(root.output, root.level + (delta > 0 ? 0.05 : -0.05), false);
    }
}
