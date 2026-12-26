#!/usr/bin/env python3
"""Drive rex-theme.zsh in a real pty, acting as the terminal.

Checks that keys typed during a command reach the shell intact and that the
terminal's replies are never run as a command, for prompt, slow, and missing
replies; that a full line typed ahead still runs; and that long typed-ahead text
survives. Run: python3 zsh/.config/zsh/tests/rex-theme-pty.test.py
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


def run_typed(typed):
    """Type `typed` while a command runs, in a terminal that turns light meanwhile.

    Returns (whether ~/ran exists, the text left on the command line, the modes
    the hub was called with). A widget dumps $BUFFER to a file, since zle's
    redraws make a long line unreadable in the pty output.
    """
    home = tempfile.mkdtemp()
    hub_log = os.path.join(home, "hub.calls")
    hub = os.path.join(home, "hub")
    with open(hub, "w") as f:
        f.write(f'#!/bin/sh\necho "$DOTFILES_THEME_MODE" >> "{hub_log}"\n')
    os.chmod(hub, 0o755)
    env = dict(os.environ, TERM_PROGRAM="rex", TERM="xterm", HOME=home,
               REX_THEME_HUB=hub, XDG_CACHE_HOME=os.path.join(home, "cache"))
    pid, fd = pty.fork()
    if pid == 0:
        os.execvpe("zsh", ["zsh", "-f", "-i"], env)
    out = bytearray()
    answered = 0
    scheme = b"\x1b[?997;1n"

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
                os.write(fd, scheme + b"\x1b[?62;22c")

    def read(name):
        try:
            with open(os.path.join(home, name)) as f:
                return f.read()
        except OSError:
            return ""

    pump(0.5)
    os.write(fd, b"dump() { print -rn -- $BUFFER > ~/line }; zle -N dump; bindkey '^X' dump\r")
    pump(0.5)
    os.write(fd, f"source {HOOK}\r".encode())
    pump(1.0)
    os.write(fd, b"sleep 0.5\r")
    time.sleep(0.1)
    scheme = b"\x1b[?997;2n"
    os.write(fd, typed)
    pump(2.0)
    os.write(fd, b"\x18")
    pump(0.5)
    try:
        os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    os.waitpid(pid, 0)
    return os.path.exists(os.path.join(home, "ran")), read("line"), read("hub.calls").split()


def report(name, ok, detail):
    global fails
    print(("ok  " if ok else "FAIL") + f" {name}")
    if not ok:
        print("    ", detail)
        fails += 1


ran, line, modes = run_typed(b"touch ~/ran\r")
report("full line typed ahead runs", ran and line == "", f"ran={ran}, left on the line: {line!r}")
report("full line typed ahead: theme change still lands", modes[-1:] == ["light"],
       f"hub modes: {modes}")

# Longer than any small read cap, shorter than the tty's 4096-byte line limit.
long_text = "echo " + "x" * 2000
ran, line, modes = run_typed(long_text.encode())
report("long text typed ahead stays intact", line == long_text,
       f"got {len(line)} chars (want {len(long_text)}), ends {line[-20:]!r}")
report("long text typed ahead: theme change still lands", modes[-1:] == ["light"],
       f"hub modes: {modes}")


def run_local(omarchy, term_program=None):
    """Drive a non-Rex interactive shell in a pty; check local revert gating.

    Writes the registration status to $HOME/reg (the typed command line would
    otherwise be echoed and confuse an output scan). The stub hub logs each
    call and applies mocha to the state file, like the real hub.
    """
    home = tempfile.mkdtemp()
    if omarchy:
        os.makedirs(os.path.join(home, ".config", "omarchy"))
    cache = tempfile.mkdtemp()
    hub_log = os.path.join(cache, "hub.calls")
    hub = os.path.join(cache, "hub")
    with open(hub, "w") as f:
        f.write('#!/bin/sh\n'
                f'echo run >> "{hub_log}"\n'
                f'mkdir -p "{cache}/dotfiles-theme"\n'
                f'echo mocha > "{cache}/dotfiles-theme/flavor"\n')
    os.chmod(hub, 0o755)
    env = dict(os.environ, TERM="xterm", HOME=home, XDG_CACHE_HOME=cache,
               REX_THEME_HUB=hub)
    if term_program is None:
        env.pop("TERM_PROGRAM", None)
    else:
        env["TERM_PROGRAM"] = term_program
    pid, fd = pty.fork()
    if pid == 0:
        os.execvpe("zsh", ["zsh", "-f", "-i"], env)
    out = bytearray()

    def pump(t):
        end = time.time() + t
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.02)
            if not r:
                continue
            try:
                out.extend(os.read(fd, 4096))
            except OSError:
                return

    pump(0.3)
    os.write(fd, f"source {HOOK}\r".encode())
    # Under TERM_PROGRAM=rex the rex hook queries the tty at each prompt and
    # waits out the ~1s timeout when nobody answers; give it room.
    pump(2.5 if term_program else 0.5)
    os.write(fd, b"(( ${precmd_functions[(I)_omarchy_revert_precmd]} ))"
                 b" && print ON > $HOME/reg || print OFF > $HOME/reg\r")
    pump(2.0 if term_program else 0.5)
    os.write(fd, b"true\r")
    pump(0.5)
    os.write(fd, b"exit\r")
    pump(0.3)
    try:
        os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    os.waitpid(pid, 0)
    try:
        with open(os.path.join(home, "reg")) as f:
            reg = f.read().strip()
    except OSError:
        reg = "MISSING"
    calls = 0
    if os.path.exists(hub_log):
        with open(hub_log) as f:
            calls = len(f.read().strip().splitlines())
    return reg, calls


for name, omarchy, term_program, want_reg, want_calls in [
    ("omarchy machine, non-rex shell", True, None, "ON", 1),
    ("no omarchy dir", False, None, "OFF", 0),
    ("rex shell on an omarchy machine", True, "rex", "OFF", 0),
]:
    reg, calls = run_local(omarchy, term_program)
    ok = reg == want_reg and calls == want_calls
    print(("ok  " if ok else "FAIL") + f" {name}: local revert registered={reg}"
          f" (want {want_reg}), hub calls={calls} (want {want_calls})")
    if not ok:
        fails += 1

sys.exit(1 if fails else 0)
