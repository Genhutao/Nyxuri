"""Export local profiles, write Studio, or review a plan before applying it."""

from __future__ import annotations

from pathlib import Path
from typing import TYPE_CHECKING

from nyxuri.system.i18n import msg
from nyxuri.system.steps import describe_steps, steps_succeeded

if TYPE_CHECKING:
    from nyxuri.tui.flows.core import Session


PROFILE_LABELS = {
    "studio": ("tui_profile_studio", "tui_profile_studio_desc"),
    "export": ("tui_profile_export", "tui_profile_export_desc"),
    "plan": ("tui_profile_plan", "tui_profile_plan_desc"),
    "apply": ("tui_profile_apply", "tui_profile_apply_desc"),
}
PROFILE_ACTIONS = tuple(PROFILE_LABELS)


def _default_path(action: str, last_profile: Path | None) -> Path:
    from nyxuri.deploy.profiles import PROFILE_FILENAME, STUDIO_FILENAME
    from nyxuri.system.env import get_env, get_xdg_user_dir

    if action in ("plan", "apply") and last_profile is not None:
        return last_profile
    directory = get_xdg_user_dir("DOWNLOAD")
    if not directory.is_dir():
        directory = get_env().home
    return directory / (STUDIO_FILENAME if action == "studio" else PROFILE_FILENAME)


def _apply(session: Session, plan: dict) -> None:
    from nyxuri.deploy import profiles
    from nyxuri.host.plugin_packages import plugin_package_installer

    def run(task):
        task.post_step_start("profile", msg("tui_profile_apply"))
        try:
            steps = session._run_in_task(
                task, profiles.apply, plan, install_packages=plugin_package_installer,
            )
        except (ValueError, KeyError, OSError) as exc:
            task.post_step_finish("profile", "fail", str(exc))
            task.has_summary = task.hold_open = True
            return False
        for kind, line in describe_steps(steps):
            task.post_step_line("profile", line, kind=kind, dim=False)
        ok = steps_succeeded(steps)
        task.post_step_finish("profile", "ok" if ok else "fail")
        task.has_summary = task.hold_open = True
        return ok

    session.run_task(msg("tui_profile_apply"), run, hold_on_output=True)
    session.invalidate_workshop(clear_details=True)


def profile_action(session: Session, action: str, last_profile: Path | None) -> tuple[Path | None, bool]:
    """Return the selected path and whether deployment may have touched state."""
    from nyxuri.deploy import profiles

    if action not in PROFILE_ACTIONS:
        raise ValueError("Unknown profile action")
    creating = action in ("studio", "export")
    prompt = msg("tui_profile_save_path") if creating else msg("tui_profile_read_path")
    raw = session.text(prompt, value=str(_default_path(action, last_profile)), allow_empty=False)
    if not raw:
        return None, False
    try:
        path = Path(raw).expanduser()
        if creating:
            if action == "studio":
                profiles.write_studio(path)
            else:
                profiles.write_profile(path, profiles.export_profile())
            return path, False

        plan = session.loading(msg("tui_profile_checking"), lambda: profiles.plan(profiles.load_profile(path)))
        context = list(profiles.plan_lines(plan))
        if action == "plan" or not plan["changes"]:
            summary = msg("tui_profile_changes", plan["changes"]) if plan["changes"] else msg("tui_profile_current")
            session.confirm([summary], [msg("tui_choice_confirm")], context=context)
            return path, False
        answer = session.confirm(
            [msg("tui_profile_confirm", plan["changes"])],
            [msg("tui_choice_cancel"), msg("tui_profile_apply")],
            default=0, context=context,
        )
        if answer != 1:
            return path, False
        if any(item["changed"] and (item["requires_root"] or item.get("system_paths")) for item in plan["items"]):
            if not session.backend.ensure_sudo():
                return path, False
        _apply(session, plan)
        return path, True
    except FileExistsError:
        session.confirm([msg("tui_profile_exists"), raw], [msg("tui_choice_confirm")])
    except (ValueError, KeyError, OSError, RuntimeError) as exc:
        session.confirm([msg("tui_profile_error"), str(exc)], [msg("tui_choice_confirm")])
    return None, False
