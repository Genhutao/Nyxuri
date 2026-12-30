"""POSIX-only smoke check for terminal hand-off, cancellation and restoration.

Run with python -m tests.tui.pty_smoke. This uses a private pseudoterminal,
not the invoking shell's input or alternative screen.
"""

import errno
import os
import select
import signal
import subprocess
import sys
import time
import traceback

from tests.utils import TempEnv


def run_app():
    from textual.binding import Binding
    from nyxuri.state import store
    from nyxuri.tui.app import NyxuriApp

    class ProbeApp(NyxuriApp):
        BINDINGS = [Binding("ctrl+e", "edit", priority=True, show=False)]

        def action_edit(self):
            def work():
                with self.suspend_from_worker():
                    # A local Python process stands in for the user's editor.
                    code = "import sys; assert sys.stdin.isatty(); print('NYXURI-PTY-CHILD')"
                    child = subprocess.run([sys.executable, "-I", "-S", "-c", code], check=True)
                    assert child.args == [sys.executable, "-I", "-S", "-c", code]
                self.call_from_thread(self._workspace_screen.notify_toast, "ok", "PTY-RESUMED")

            self.run_worker(work, thread=True)

    store.mark_onboarded()
    store.set_saved_lang("en")
    print(f"NYXURI-PTY-EXIT={ProbeApp().run_persistent()}", flush=True)


def probe():
    import pty
    import termios

    pid, fd = pty.fork()
    if not pid:
        try:
            os.environ.update(TERM="xterm-256color", LANG="C.UTF-8", LC_ALL="C.UTF-8")
            run_app()
        except BaseException:
            traceback.print_exc()
            os._exit(1)
        os._exit(0)

    stream = bytearray()
    last = 0

    def expect(marker, timeout=45):
        nonlocal last
        until = time.monotonic() + timeout
        while stream.find(marker, last) < 0 and time.monotonic() < until:
            if not select.select([fd], [], [], 0.5)[0]:
                continue
            try:
                buf = os.read(fd, 65536)
            except OSError as exc:
                if exc.errno != errno.EIO:
                    raise
                break
            if not buf:
                break
            stream.extend(buf)
        index = stream.find(marker, last)
        if index < 0:
            raise AssertionError(f"Missing {marker!r} in PTY output ending {stream[-500:]!r}")
        last = index + len(marker)
        print("ok", marker, flush=True)

    try:
        termios.tcsetwinsize(fd, (24, 80))
        expect(b"\x1b[?1049h")
        expect(b"ctrl+p")
        os.write(fd, b"\x05")  # Ctrl+E
        expect(b"\x1b[?1049l")
        expect(b"NYXURI-PTY-CHILD")
        expect(b"\x1b[?1049h")
        expect(b"PTY-RESUMED")
        os.write(fd, b"\x10")  # Ctrl+P
        expect(b"Quick jump")
        os.write(fd, b"kitty")
        expect(b"transparent")
        os.write(fd, b"\x03")  # Ctrl+C
        expect(b"\x1b[?1049l")
        expect(b"NYXURI-PTY-EXIT=cancel")
        assert b"\x1b[?25h" in stream[stream.rfind(b"\x1b[?1049h"):]
        _, status = os.waitpid(pid, 0)
        pid = 0
        assert os.waitstatus_to_exitcode(status) == 0
        print("ok cursor restored")
    finally:
        os.close(fd)
        if pid and os.waitpid(pid, os.WNOHANG)[0] == 0:
            os.kill(pid, signal.SIGKILL)
            os.waitpid(pid, 0)


if __name__ == "__main__":
    if os.name != "posix":
        raise SystemExit("This check needs a POSIX pseudoterminal.")
    with TempEnv():
        probe()
