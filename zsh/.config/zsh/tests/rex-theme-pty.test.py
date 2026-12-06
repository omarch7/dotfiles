#!/usr/bin/env python3
"""Drive rex-theme.zsh in a real pty, acting as the terminal.

Checks that keys typed during a command reach the shell intact and that the
terminal's replies are never run as a command, for prompt, slow, and missing
replies. Run: python3 zsh/.config/zsh/tests/rex-theme-pty.test.py
"""
import os
import pty
import select
import signal
import sys
import tempfile
import time

HOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "rex-theme.zsh")
QUERY = b"\x1b[?996n"


def run(reply, delay=0.0):
    """reply: 'both' (scheme + DA1), 'da1' (DA1 only), 'none'."""
    cache = tempfile.mkdtemp()
    env = dict(os.environ, TERM_PROGRAM="rex", TERM="xterm", REX_THEME_HUB="/bin/true",
               XDG_CACHE_HOME=cache)
    pid, fd = pty.fork()
    if pid == 0:
        os.execvpe("zsh", ["zsh", "-f", "-i"], env)
    out = bytearray()
    answered = 0

    def pump(t):
        nonlocal answered
        end = time.time() + t
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.02)
            if not r:
                continue
            try:
                out.extend(os.read(fd, 4096))
            except OSError:
                return
            while out.count(QUERY) > answered:
                answered += 1
                if delay:
                    time.sleep(delay)
                if reply == "both":
                    os.write(fd, b"\x1b[?997;1n")
                if reply in ("both", "da1"):
                    os.write(fd, b"\x1b[?62;22c")

    pump(0.5)
    os.write(fd, f"source {HOOK}\r".encode())
    pump(1.5)
    os.write(fd, b"sleep 0.5\r")
    time.sleep(0.1)
    os.write(fd, b"echo TYPED-nope")
    pump(2.5)
    os.write(fd, b"\r")
    pump(2.5)
    os.write(fd, b"exit\r")
    pump(0.5)
    # A mangled command line may never run exit; don't wait on it.
    try:
        os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    os.waitpid(pid, 0)
    return out.decode(errors="replace")


fails = 0
for name, reply, delay in [
    ("prompt reply", "both", 0.0),
    ("slow reply (0.5s)", "both", 0.5),
    ("no scheme reply, DA1 only", "da1", 0.0),
]:
    out = run(reply, delay)
    ok = "TYPED-nope\r\n" in out and "command not found" not in out
    print(("ok  " if ok else "FAIL") + f" {name}: typed keys intact, no reply bytes run")
    if not ok:
        print("     tail:", repr(out[-300:]))
        fails += 1
sys.exit(1 if fails else 0)
