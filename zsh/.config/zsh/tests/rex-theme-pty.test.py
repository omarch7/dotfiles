#!/usr/bin/env python3
"""Drive rex-theme.zsh in a real pty, acting as the terminal.

Checks that keys typed during a command reach the shell intact and that the
terminal's replies never end up in the command line, whether they are prompt,
slow, late, missing, or meant for the program that just exited. Each case runs
its own zsh; they run in parallel since they mostly wait.
Run: python3 zsh/.config/zsh/tests/rex-theme-pty.test.py
"""
import os
import pty
import select
import signal
import sys
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor

HOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "rex-theme.zsh")
QUERY = b"\x1b[?996n"
DARK, LIGHT, DA1 = b"\x1b[?997;1n", b"\x1b[?997;2n", b"\x1b[?62;22c"

# The hook stays off inside Neovim, so don't inherit that from the caller.
os.environ.pop("NVIM", None)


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


class Session:
    """A zsh with the hook loaded, in a pty that answers like a terminal.

    `scheme`, `delay` and `interrupt` can change between steps. ^X dumps $BUFFER
    to a file, since zle's redraws make the pty output hard to read. The stub hub
    logs the mode of each call.
    """

    def __init__(self, keymap="emacs", **extra):
        self.scheme, self.delay, self.interrupt = DARK, 0.0, False
        self.out, self.answered, self.answered_da1 = bytearray(), 0, 0
        self.home = tempfile.mkdtemp()
        hub = os.path.join(self.home, "hub")
        with open(hub, "w") as f:
            f.write('#!/bin/sh\necho "$DOTFILES_THEME_MODE" >> "$HOME/hub.calls"\n')
        os.chmod(hub, 0o755)
        env = dict(os.environ, TERM_PROGRAM="rex", TERM="xterm", HOME=self.home,
                   REX_THEME_HUB=hub, XDG_CACHE_HOME=os.path.join(self.home, "cache"), **extra)
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.execvpe("zsh", ["zsh", "-f", "-i"], env)
        self.pump(0.5)
        self.send(f"bindkey {'-v' if keymap == 'vi' else '-e'}; ".encode()
                  + b"dump() { print -rn -- $BUFFER > ~/line }; zle -N dump; "
                  b"for m in emacs viins vicmd; do bindkey -M $m '^X' dump; done\r")
        self.pump(0.5)
        self.send(f"source {HOOK}\r".encode())
        self.pump(1.0)

    def send(self, data):
        os.write(self.fd, data)

    def pump(self, t):
        end = time.time() + t
        while time.time() < end:
            r, _, _ = select.select([self.fd], [], [], 0.02)
            if r:
                try:
                    self.out.extend(os.read(self.fd, 4096))
                except OSError:
                    return
            # `CSI 0 c` is DA1 asked by a program, not by the hook (`CSI c`).
            while self.out.count(b"\x1b[0c") > self.answered_da1:
                self.answered_da1 += 1
                time.sleep(0.05)
                self.send(DA1)
            while self.out.count(QUERY) > self.answered:
                self.answered += 1
                if self.interrupt:
                    time.sleep(0.15)
                    self.send(b"\x03")
                    time.sleep(0.15)
                time.sleep(self.delay)
                self.send(self.scheme + DA1)

    def read(self, name):
        try:
            with open(os.path.join(self.home, name)) as f:
                return f.read()
        except OSError:
            return ""

    def line(self):
        self.send(b"\x18")
        self.pump(0.5)
        return self.read("line")

    def modes(self):
        return self.read("hub.calls").split()

    def close(self):
        try:
            os.kill(self.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        os.waitpid(self.pid, 0)


# Each case returns [(name, ok, detail shown on failure)].

def case_reply(name, reply, delay):
    out = run(reply, delay)
    ok = "TYPED-nope\r\n" in out and "command not found" not in out
    return [(f"{name}: typed keys intact, no reply bytes run", ok, f"tail: {out[-300:]!r}")]


def type_ahead(typed):
    """Type while a command runs, in a terminal that turns light meanwhile."""
    s = Session()
    s.send(b"sleep 0.5\r")
    time.sleep(0.1)
    s.scheme = LIGHT
    s.send(typed)
    s.pump(2.0)
    line = s.line()
    s.close()
    return s, line


def case_full_line():
    s, line = type_ahead(b"touch ~/ran\r")
    ran = os.path.exists(os.path.join(s.home, "ran"))
    return [("full line typed ahead runs", ran and line == "", f"ran={ran}, left on the line: {line!r}"),
            ("full line typed ahead: theme change still lands", s.modes()[-1:] == ["light"],
             f"hub modes: {s.modes()}")]


def case_text(name, text):
    s, line = type_ahead(text.encode())
    return [(f"{name} typed ahead stays intact", line == text,
             f"got {len(line)} chars (want {len(text)}), ends {line[-20:]!r}"),
            (f"{name} typed ahead: theme change still lands", s.modes()[-1:] == ["light"],
             f"hub modes: {s.modes()}")]


def case_leftover(name, keymap, command=b"true", check_theme=False, **settings):
    """Run a command whose prompt gets odd replies, then type on that prompt."""
    s = Session(keymap)
    s.scheme = LIGHT
    for key, value in settings.items():
        setattr(s, key, value)
    s.send(command + b"\r")
    s.pump(2.5)
    s.send(b"echo after")
    s.pump(0.3)
    line = s.line()
    s.close()
    results = [(f"{name} ({keymap}): nothing typed at the prompt", line == "echo after", f"line: {line!r}")]
    if check_theme:
        results.append((f"{name} ({keymap}): theme change still lands", s.modes()[-1:] == ["light"],
                        f"hub modes: {s.modes()}"))
    return results


def case_nvim():
    s = Session(NVIM="/tmp/nvim.sock")
    s.send(b"true\r")
    s.pump(0.5)
    s.close()
    asked = s.out.count(QUERY)
    return [("inside Neovim's :terminal: never asks for the scheme", asked == 0, f"asked {asked} times")]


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


def case_local(name, omarchy, term_program, want_reg, want_calls):
    reg, calls = run_local(omarchy, term_program)
    return [(f"{name}: local revert registered={reg} (want {want_reg}), hub calls={calls} (want {want_calls})",
             reg == want_reg and calls == want_calls, "")]


CASES = [
    (case_reply, "prompt reply", "both", 0.0),
    (case_reply, "slow reply (0.5s)", "both", 0.5),
    (case_reply, "no scheme reply, DA1 only", "da1", 0.0),
    (case_full_line,),
    # Longer than any small read cap, shorter than the tty's 4096-byte line limit.
    (case_text, "long text", "echo " + "x" * 2000),
    (case_text, "text with backslashes", r"rg 'foo\bbar\tx\\n'"),
    (case_leftover, "reply later than the timeout", "emacs", {"delay": 1.3}),
    (case_leftover, "reply later than the timeout", "vi", {"delay": 1.3}),
    (case_leftover, "ctrl-c while asking", "emacs", {"interrupt": True}),
    (case_leftover, "ctrl-c while asking", "vi", {"interrupt": True}),
    (case_leftover, "reply meant for the last program", "emacs",
     {"command": rb"printf '\e[0c'", "check_theme": True}),
    (case_nvim,),
    (case_local, "omarchy machine, non-rex shell", True, None, "ON", 1),
    (case_local, "no omarchy dir", False, None, "OFF", 0),
    (case_local, "rex shell on an omarchy machine", True, "rex", "OFF", 0),
]


def main():
    fails = 0
    with ProcessPoolExecutor(max_workers=8) as pool:
        futures = []
        for func, *args in CASES:
            kwargs = args.pop() if args and isinstance(args[-1], dict) else {}
            futures.append(pool.submit(func, *args, **kwargs))
        for future in futures:
            for name, ok, detail in future.result():
                print(("ok  " if ok else "FAIL") + f" {name}")
                if not ok:
                    print("    ", detail)
                    fails += 1
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
