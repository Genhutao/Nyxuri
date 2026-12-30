"""Capture the real Textual UI in an isolated home, without running any actions."""

import argparse
import asyncio
from contextlib import ExitStack
from html import unescape
import io
import os
from pathlib import Path
import re
from types import SimpleNamespace
from unittest.mock import patch

from tests.utils import TempEnv


def export_svg(app, theme) -> str:
    from rich.cells import cell_len
    from rich.console import Console

    # Same render path as Textual's export_screenshot, with a selectable
    # terminal palette and local fonts so saved captures stay offline.
    console = Console(
        width=app.size.width, height=app.size.height, file=io.StringIO(),
        force_terminal=True, color_system="truecolor", record=True, legacy_windows=False,
    )
    console.print(app.screen._compositor.render_update(full=True, screen_stack=app._background_screens))
    svg = console.export_svg(title="Nyxuri", theme=theme)
    svg = re.sub(r"@font-face\s*\{[^}]*\}", "", svg)
    svg = svg.replace("Fira Code, monospace", '"Cascadia Mono", "JetBrains Mono", monospace')

    # Rich 15 positions each segment by cell length but sets textLength
    # from character count. Let the text occupy its actual terminal cells.
    def fit_cells(match):
        before, size, after, raw = match.groups()
        text = unescape(raw)
        width = float(size) * cell_len(text) / max(1, len(text))
        return f'{before}{width:g}{after}{raw}</text>'

    return re.sub(r'(<text [^>]*?textLength=")([\d.]+)("[^>]*>)([^<]*)</text>', fit_cells, svg)


async def render(out: Path, lang: str, size: tuple[int, int]) -> None:
    from rich.terminal_theme import DEFAULT_TERMINAL_THEME, SVG_EXPORT_THEME
    from nyxuri.deploy import profiles
    from nyxuri.system import i18n
    from nyxuri.tui.app import NyxuriApp
    from nyxuri.tui.screens import ConfirmScreen
    from nyxuri.tui.system_pane import SystemPane

    with ExitStack() as stack:
        env = stack.enter_context(TempEnv())
        stack.enter_context(patch.dict(os.environ, USERPROFILE=str(env.home)))
        os.environ.pop("NO_COLOR", None)
        stack.callback(i18n.set_lang, i18n.get_lang())
        i18n.set_lang(lang)
        enabled = ["niri", "kitty", "fish", "shell.bar", "shell.launcher"]
        records = {uid: {"state": "enabled", "form": "default"} for uid in enabled}
        audit = {uid: "Synced" for uid in enabled}
        audit["niri"] = "Drifted"
        fake_probe = {"theme": "dark", "shell": "nyxuri-shell", "shell_running": True}
        stack.enter_context(patch("nyxuri.state.store.is_onboarded", return_value=True))
        stack.enter_context(patch("nyxuri.state.store.all_plugins", return_value=records))
        stack.enter_context(patch("nyxuri.state.store.active_shell", return_value="nyxuri-shell"))
        stack.enter_context(patch("nyxuri.deploy.engine.audit_plugins", return_value=audit))
        stack.enter_context(patch("nyxuri.tui.flows.install.probe_overview_state", return_value=fake_probe))
        snapshots = []
        for index, note in enumerate(("Theme", "Kitty", "Niri", "Kitty + Niri"), 1):
            folder = env.home / "snapshots" / f"snapshot_2026040{index}_103000"
            folder.mkdir(parents=True)
            (folder / "note.txt").write_text(note, encoding="utf-8")
            for name in note.lower().split(" + "):
                (folder / name).mkdir()
            snapshots.append(folder)
        stack.enter_context(patch("nyxuri.host.backup.get_all_backups", return_value=snapshots))
        app = NyxuriApp()
        out.mkdir(parents=True, exist_ok=True)
        async with app.run_test(size=size) as pilot:
            async def capture(name: str):
                await app.workers.wait_for_complete()
                await pilot.pause()
                for mode, palette in (("dark", SVG_EXPORT_THEME), ("light", DEFAULT_TERMINAL_THEME)):
                    path = out / f"{name}-{lang}-{mode}.svg"
                    path.write_text(export_svg(app, palette), encoding="utf-8")

            await capture("overview")
            app.screen.switch_to("plugins", focus_uid="kitty")
            await capture("plugins")
            app.screen.switch_to("forms", initial_app="kitty", form="transparent")
            await capture("forms")
            app.screen.switch_to("system", sub="doctor")
            await capture("diagnostics")
            app.screen.switch_to("system", sub="snap")
            await app.workers.wait_for_complete()
            await pilot.press("slash", *"kitty", "enter")
            await capture("snapshots")
            await pilot.press("escape")
            inventory = SimpleNamespace(returncode=0, stdout="firefox\ngit\nkrita\nvlc\n")
            with patch("nyxuri.system.pkg.run", return_value=inventory):
                app.screen.switch_to("system", sub="pkg")
                await app.workers.wait_for_complete()
                app.screen.query_one(SystemPane)._focus_content()
                await capture("featured")
            packages = ["[PAC] kitty", "[PAC] kitty-shell-integration", "[PAC] kitty-terminfo"]
            with patch("nyxuri.system.pkg.search_result", return_value=(0, packages, [])):
                field = app.screen.query_one("#sys-pkg-input")
                field.value = "repo kitty"
                field.focus()
                app.screen.query_one(SystemPane)._search_pkgs(field.value)
                await capture("packages")
            app.screen.switch_to("system", sub="profile")
            await capture("profiles")
            plan = profiles.plan({
                "schemaVersion": profiles.SCHEMA_VERSION,
                "plugins": [{"id": "kitty", "form": "transparent"}, {"id": "fish"}],
            })
            app.push_screen(ConfirmScreen(
                [i18n.msg("tui_profile_confirm", plan["changes"])],
                [i18n.msg("tui_choice_cancel"), i18n.msg("tui_profile_apply")],
                default=0, context=profiles.plan_lines(plan),
            ))
            await capture("plan")
            await pilot.press("escape")
            await pilot.press("ctrl+p", *"kitty", "down")
            await capture("jump")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--lang", choices=("zh", "en"), default="zh")
    parser.add_argument("--size", default="104x34", help="terminal columns x rows")
    args = parser.parse_args()
    match = re.fullmatch(r"(\d{2,3})x(\d{2,3})", args.size)
    if not match:
        parser.error("expected a terminal size such as 104x34")
    width, height = map(int, match.groups())
    asyncio.run(render(args.out, args.lang, (width, height)))


if __name__ == "__main__":
    main()
