import re
import subprocess
import unittest
from pathlib import Path

from tests.utils import REPO_ROOT, TempEnv

SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


class ResidualInputWallpaperContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_preference_input_rejects_invalid_commit(self):
        source = read("ui/preferences/PreferenceInput.qml")
        self.assertIn("if (root.value !== input.text && root.valid)", source)
        commit_fn = source[source.index("function _commitInput():"):source.index("Layout.fillWidth:")]
        self.assertIn("if (!root.valid) {", commit_fn)
        self.assertIn("return;", commit_fn)

    def test_quicksliders_brightness_tracks_external_changes(self):
        source = read("plugins/sidebars/quicksettings/QuickSliders.qml")
        # The canonical slider owns its temporary drag value. Updating the
        # backend must not replace the binding after mouse or wheel input.
        self.assertIn("value: available ? LayoutMath.brightnessPosition(root.brightnessValue, DisplayColor.dimming,", source)
        self.assertIn("value: row.value", source)
        self.assertIn("autoUpdateValue: false", source)
        self.assertIn("onMoved: position => row.moveRequested(position)", source)
        self.assertNotRegex(source, r"\b\w+\.value\s*=(?!=)")

    def test_wallpaper_cycle_targets_selected_monitor(self):
        service = read("plugins/wallpaper/WallpaperService.qml")
        self.assertIn("function cycle(action, automatic, screenName)", service)
        self.assertIn("function applyCycle(action, screenName)", service)
        self.assertIn("root.setWallpaper(root.wallpapers[nextIndex], target)", service)
        self.assertIn("pendingCycleScreen", service)
        page = read("plugins/wallpaper/WallpaperPage.qml")
        desktop = read("plugins/wallpaper/WallpaperDesktopSection.qml")
        self.assertIn("selectedOutput: root.selectedDesktopOutput", page)
        self.assertIn("WallpaperService.cyclePrevious(root.selectedOutput)", desktop)
        self.assertIn("WallpaperService.cycleRandom(root.selectedOutput)", desktop)
        self.assertIn("WallpaperService.cycleNext(root.selectedOutput)", desktop)

    def test_wallpaper_scene_edges_follow_sidebar_role_table(self):
        scene = read("plugins/wallpaper/WallpaperSceneService.qml")
        self.assertIn("WidgetState.sidebarOpenStatesOnScreen(screenName)", scene)
        self.assertIn("SidebarPolicy.edgeOpen(\"left\", sidebarStatesOnScreen, PersonalizationConfig.sidebarPositions)", scene)
        self.assertIn('SidebarPolicy.edgeOpen("right", sidebarStatesOnScreen, PersonalizationConfig.sidebarPositions)', scene)
        for token in (
            "dashboardSidebarOpen",
            "quickSettingsOpen",
            "dashboardSidebarSide",
            "quickSettingsSidebarSide",
            "WidgetState.sidebarScreenName ===",
        ):
            self.assertNotIn(token, scene)


if __name__ == "__main__":
    unittest.main()
