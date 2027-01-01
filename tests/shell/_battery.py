"""Qt power fixture. Keep both production adapters and replace only UPower."""
import shutil
from pathlib import Path

from tests.shell.ui.test_m3e_controls import _write_qmldir
from tests.utils import SHELL_DIR


def install_battery(imports: Path) -> None:
    services = imports / "qs/services"
    for name in ("Battery.qml", "PowerService.qml"):
        shutil.copyfile(SHELL_DIR / "services" / name, services / name)

    module = imports / "Quickshell/Services/UPower"
    module.mkdir(parents=True, exist_ok=True)
    (module / "UPowerDeviceState.qml").write_text("""import QtQuick
QtObject { enum State { Unknown, Charging, Discharging, Empty, FullyCharged } }
""", encoding="utf-8")
    (module / "UPowerDeviceType.qml").write_text("""import QtQuick
QtObject { enum Kind { Unknown, Battery } }
""", encoding="utf-8")
    (module / "UPowerDevice.qml").write_text("""import QtQuick
QtObject {
    property bool ready: true
    property bool isPresent: true
    property int state: UPowerDeviceState.Charging
    property real percentage: 1
    property real changeRate: 24.1
    property real timeToFull: 8640
    property real timeToEmpty: 0
    property bool healthSupported: true
    property real healthPercentage: 92
}
""", encoding="utf-8")
    (module / "UPower.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
    property bool onBattery: false
    property UPowerDevice displayDevice: UPowerDevice {}
    property var devices: ({values: []})
}
""", encoding="utf-8")
    _write_qmldir(module, "Quickshell.Services.UPower", list(module.glob("*.qml")))
