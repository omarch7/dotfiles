# Rex theme sync on the Linux VPS: design

## Intent

Theme switching already works on Omarchy and macOS. On the Ubuntu cloud VPS it
doesn't, so CLI tools there are always mocha. The user now reaches the VPS
through **Rex**, a client/server multiplexer that replaced tmux and herdr
there. They use the iPhone app and Rex.app. Each Rex client follows its OS's
light/dark setting and pushes the user's catppuccin latte or mocha colors into
the server-side terminal (`com.superlogical.terminal.set_theme`, which carries
a `scheme` of `light` or `dark`). The VPS should follow the theme of the Rex
terminal it's running in.

## Goals

- Inside Rex on the VPS, starship, bat, lsd, glow and Claude Code switch
  between latte and mocha to match the Rex client's appearance.
- Neovim opened inside Rex starts with the matching background.
- `tmux/.tmux/scripts/detect-theme.sh` stays the single place that applies
  themes. Its existing triggers on Omarchy, macOS and WSL stay as they are.
- The prompt hook runs on every machine reached through Rex, desktops included.
  On Omarchy, local shells then restore the picked desktop theme at their next
  prompt (added after the first version). macOS has no such revert yet.

## Non-goals

- Instant switching for an already-open prompt. A change lands at the next
  prompt.
- Separate themes per Rex block. Config files are shared across the VPS, so
  the most recent prompt wins.
- A background service, or watching `rex events`.

## Approaches

1. **Check at each prompt (chosen).** A zsh `precmd` hook asks the terminal
   for its scheme and runs the hub script only when the answer differs from
   the cached flavor. Smallest change, and it reuses the whole hub.
2. **Background watcher.** A systemd user service listens to `rex events` and
   runs the hub on a theme change. Changes would be live, but we haven't
   confirmed that Rex reports theme changes as events, and it adds a service.
3. **Per-shell environment variables.** Each shell sets `STARSHIP_CONFIG`,
   `BAT_THEME` and so on from its own terminal. Each block would get the right
   theme, but glow, lsd and Claude Code read shared files anyway, and this
   breaks from how the hub works.

The user picked 1.

## Design

**Mode override in the hub.** `detect_mode` honors `DOTFILES_THEME_MODE`
(`light` or `dark`) before any platform detection. The other triggers don't
set it, so they behave as before.

**Prompt hook** (new tracked file `zsh/.config/zsh/rex-theme.zsh`, stow
package `zsh`):

- Does nothing unless `TERM_PROGRAM=rex`.
- In `precmd`, queries the terminal on its tty:
  - First, the color-scheme report: send `CSI ? 996 n`; the reply
    `CSI ? 997 ; 1 n` means dark and `; 2 n` means light.
  - If there's no reply, fall back to the OSC 11 background query and
    compute luminance from `rgb:RRRR/GGGG/BBBB`.
  - Short read timeout (about 100 ms). No reply means do nothing.
- Maps the answer to latte or mocha and compares it with
  `${XDG_CACHE_HOME:-~/.cache}/dotfiles-theme/flavor`. Only on a mismatch does
  it run `DOTFILES_THEME_MODE=<mode> ~/.tmux/scripts/detect-theme.sh`, so most
  prompts cost one terminal query and no fork.
- `~/.zshrc` isn't tracked, so it needs one manual line:
  `[ -f ~/.config/zsh/rex-theme.zsh ] && source ~/.config/zsh/rex-theme.zsh`.
  Document this in the README install steps.

**Neovim.** `auto-dark-mode.nvim` reads the desktop setting (D-Bus/gsettings),
which a headless VPS doesn't have. Under `TERM_PROGRAM=rex`, disable it and
rely on Neovim's own OSC 11 background detection. Re-apply `catppuccin` from
an `OptionSet background` autocmd so the flavor tracks the background.

**Docs.** Add Rex as a trigger in the README's "System Theme Switching"
section.

## Constraints and risks

- **Unverified:** that Rex answers the `996` and/or OSC 11 query. Before
  building, check by hand in a Rex shell. If neither answers, stop and come
  back to the user.
- Typing ahead: precmd fires right after a command exits, so keys typed during
  that command sit in the tty buffer ahead of the reply. (The first version
  assumed precmd was idle; the final review proved it ate keys and ran reply
  bytes as commands.) The query is followed by DA1 (`CSI c`) as an end marker;
  the hook reads up to the DA1 reply, removes the terminal's replies, and hands
  the remaining keys back with `print -z`. `print -z` can't submit a line, so
  when a full line is already waiting the hook skips the query and lets it run;
  the next prompt asks instead. A reply that still reaches the line editor (after
  the timeout or a Ctrl-C) is swallowed by a widget bound to `CSI ?`.
- Neovim's `:terminal` inherits `TERM_PROGRAM=rex` but answers from its own
  `background`, so the hook stays off when `$NVIM` is set.
- Several shells can run the hub at once. It builds each edited config in a
  per-process file next to the target and renames it into place.

## Left to the builder

- The exact zsh query and parse code, and the luminance threshold.
- Whether Neovim live-updates on a theme change while open. Fine if it only
  picks up the theme at startup.
- Tests: `detect-theme.sh` is sourceable without side effects, so a small
  shell test of the `DOTFILES_THEME_MODE` override is enough.
