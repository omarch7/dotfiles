# Rex Theme Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Inside Rex on the Ubuntu VPS, make the CLI tools and Neovim follow the Rex client's light/dark appearance (latte/mocha).

**Architecture:** A zsh `precmd` hook, active only when `TERM_PROGRAM=rex`, asks the terminal for its color scheme. On a change it calls the existing hub `tmux/.tmux/scripts/detect-theme.sh` with a new `DOTFILES_THEME_MODE` override. Under Rex, Neovim drops `auto-dark-mode.nvim` and relies on its own terminal background detection.

**Tech Stack:** bash (hub), zsh 5.9 (hook), Neovim 0.12 + lazy.nvim + catppuccin, GNU stow.

**Spec:** `docs/superpowers/specs/2026-12-06-rex-theme-sync-design.md`

## Global Constraints

- The hub stays the single place that applies themes. Behavior on Omarchy, macOS and WSL is unchanged when `DOTFILES_THEME_MODE` is unset.
- Flavor mapping: `light` → `latte`, `dark` → `mocha`.
- Cache file: `${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-theme/flavor` (same file the hub already writes).
- Terminal query read timeout ≈ 100 ms. No reply means do nothing.
- The hook does nothing unless `TERM_PROGRAM=rex` and the shell is interactive with a tty.
- `~/.zshrc` is untracked: the only change there is the manual line `[ -f ~/.config/zsh/rex-theme.zsh ] && source ~/.config/zsh/rex-theme.zsh`, documented in the README.

## Review Focus

1. **Typing ahead at the prompt.** The query must not eat typed keys. Read only until the reply terminator, and when a reply is malformed, return empty instead of reading more. (Task 3 parser test: garbage input → empty.)
2. **No reply** (e.g. ssh'd from Rex into another host, or Rex ignores a query). The prompt must not hang beyond the timeout, and nothing changes. (Task 3 test: precmd with a query that returns empty doesn't call the hub.)
3. **First run with no cache file.** It must apply the theme, not error. (Task 3 test: missing cache plus a reply → hub called.)
4. **Non-interactive zsh** (`zsh -c`, Claude Code's shell commands, scripts) under `TERM_PROGRAM=rex`. It must not query or register the hook. (Task 3 test: sourcing in a non-interactive shell adds no `precmd` function.)
5. **Mid-gray backgrounds from OSC 11.** The luminance threshold must classify catppuccin latte `#eff1f5` as light and mocha `#1e1e2e` as dark. (Task 3 parser tests.)

---

### Task 1: Probe that Rex answers the scheme queries (gate)

**Files:** none (findings go in the commit message of Task 3, or the run stops).

- [ ] **Step 1: Run the probe inside a real Rex terminal**

The query needs a Rex tty. Claude's Bash tool has none, so run it in a new Rex block and capture the output:

```bash
cat > /tmp/claude-1000/s/550275323128/scratchpad/rex-probe.zsh <<'EOF'
exec </dev/tty; stty -echo -icanon
printf '\e[?996n'; r1=''; read -rs -t 0.3 -k 16 r1
printf '\e]11;?\e\\'; r2=''; read -rs -t 0.3 -k 40 r2
stty sane
print -r -- "996:${(q+)r1}" > /tmp/claude-1000/s/550275323128/scratchpad/rex-probe.out
print -r -- "osc11:${(q+)r2}" >> /tmp/claude-1000/s/550275323128/scratchpad/rex-probe.out
EOF
rex run -s brave-savanna -- zsh /tmp/claude-1000/s/550275323128/scratchpad/rex-probe.zsh; sleep 1; cat /tmp/claude-1000/s/550275323128/scratchpad/rex-probe.out
```

(Adjust `rex run` flags per `rex run --help` if needed. If no Rex session exists, ask the user to run `zsh /tmp/claude-1000/s/550275323128/scratchpad/rex-probe.zsh` in a Rex shell on their phone.)

Expected: `996:` shows `\e[?997;1n` or `;2n`, and/or `osc11:` shows `\e]11;rgb:…`.

- [ ] **Step 2: Decide**

If neither query got a reply, **stop and report to the user**. The design depends on one of them. Note which query works, and the exact reply bytes, for Task 3.

---

### Task 2: `DOTFILES_THEME_MODE` override in the hub

**Files:**
- Modify: `tmux/.tmux/scripts/detect-theme.sh` (`detect_mode`, top of the function)
- Create: `tmux/.tmux/scripts/tests/detect-theme.test.sh`

**Interfaces:**
- Produces: `DOTFILES_THEME_MODE=light|dark detect-theme.sh` forces that mode. Any other value, or unset, falls through to the existing detection.

- [ ] **Step 1: Write the failing test** `tmux/.tmux/scripts/tests/detect-theme.test.sh` (bash, exits non-zero on failure). It sources `../detect-theme.sh` (sourcing has no side effects) and asserts:
  - `DOTFILES_THEME_MODE=light detect_mode` → `light`
  - `DOTFILES_THEME_MODE=dark detect_mode` → `dark`
  - `DOTFILES_THEME_MODE=bogus detect_mode` → the same output as with the variable unset

- [ ] **Step 2: Run it and confirm it fails**

Run: `bash tmux/.tmux/scripts/tests/detect-theme.test.sh`
Expected: FAIL on the `light` case (this VPS falls back to `dark`).

- [ ] **Step 3: Implement.** At the start of `detect_mode`, if `DOTFILES_THEME_MODE` is `light` or `dark`, echo it and return. Add a comment line naming the Rex prompt hook as the caller.

- [ ] **Step 4: Run it and confirm it passes**

Run: `bash tmux/.tmux/scripts/tests/detect-theme.test.sh`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add tmux/.tmux/scripts/detect-theme.sh tmux/.tmux/scripts/tests/detect-theme.test.sh
git commit -m "feat(theming): DOTFILES_THEME_MODE override for detect-theme"
```

---

### Task 3: Rex prompt hook

**Files:**
- Create: `zsh/.config/zsh/rex-theme.zsh` (new stow package `zsh`)
- Create: `zsh/.config/zsh/tests/rex-theme.test.zsh`
- Modify: `README.md`: stow step (`stow zsh` plus the manual `~/.zshrc` line), and a Rex trigger sentence in "System Theme Switching"

**Interfaces:**
- Consumes: the `DOTFILES_THEME_MODE` override from Task 2.
- Produces (zsh functions in `rex-theme.zsh`):
  - `_rex_theme_parse <reply>`: prints `light`, `dark`, or nothing. Pure, no I/O.
  - `_rex_theme_query`: writes the query or queries Task 1 found working to the tty, reads with the ≈100 ms timeout, and prints `_rex_theme_parse` of the reply.
  - `_rex_theme_precmd`: maps mode to flavor, compares with the cache file, and on mismatch runs `DOTFILES_THEME_MODE=<mode> "$REX_THEME_HUB"`.
  - `REX_THEME_HUB`: defaults to `$HOME/.tmux/scripts/detect-theme.sh`; tests override it.
  - Registration via `add-zsh-hook precmd _rex_theme_precmd`, only when `[[ $TERM_PROGRAM == rex && -o interactive && -t 0 ]]`.

- [ ] **Step 1: Write the failing tests** in `zsh/.config/zsh/tests/rex-theme.test.zsh` (zsh, exits non-zero on failure). Source the hook with `TERM_PROGRAM` unset (so nothing registers), then assert:
  - `_rex_theme_parse $'\e[?997;1n'` → `dark`
  - `_rex_theme_parse $'\e[?997;2n'` → `light`
  - `_rex_theme_parse $'\e]11;rgb:eff1/f5f5/f9f9\e\\'` → `light` (latte base)
  - `_rex_theme_parse $'\e]11;rgb:1e1e/1e1e/2e2e\a'` → `dark` (mocha base, BEL terminator)
  - `_rex_theme_parse 'garbage'` and `_rex_theme_parse ''` → empty
  - precmd, with `_rex_theme_query` stubbed to print `light`, `XDG_CACHE_HOME` set to a temp dir with no cache file, and `REX_THEME_HUB` set to a stub that records `$DOTFILES_THEME_MODE` → stub called with `light`
  - the same setup, but the cache file already says `latte` → stub not called
  - `_rex_theme_query` stubbed to print nothing → stub not called
  - `TERM_PROGRAM=rex zsh -c 'source zsh/.config/zsh/rex-theme.zsh; (( ${precmd_functions[(I)_rex_theme_precmd]} ))'` exits non-zero (no hook in a non-interactive shell)

- [ ] **Step 2: Run them and confirm they fail**

Run: `zsh zsh/.config/zsh/tests/rex-theme.test.zsh`
Expected: FAIL (file not found or functions undefined).

- [ ] **Step 3: Implement `rex-theme.zsh`**

For OSC 11, take the high byte of each 16-bit channel (or scale 1–4 hex digits to 0–255). Treat relative luminance `0.2126R + 0.7152G + 0.0722B` above 127 as light. In `_rex_theme_query`, save and restore `stty` and read only until the reply terminator (`n`, `\a` or `ST`), so typed keys aren't swallowed beyond the reply.

- [ ] **Step 4: Run the tests and confirm they pass**

Run: `zsh zsh/.config/zsh/tests/rex-theme.test.zsh`
Expected: PASS

- [ ] **Step 5: Install and try it live**

Run: `cd ~/dev/dotfiles && stow zsh`. Add the `source` line to `~/.zshrc`. Then, in a Rex shell, toggle the phone's appearance and press Enter. Expected: `readlink ~/.config/starship.toml` points at `starship-latte.toml` in light mode and `starship-mocha.toml` in dark mode, and the cache file matches. If you can't toggle it yourself, ask the user to check.

- [ ] **Step 6: Commit**

```bash
git add zsh README.md
git commit -m "feat(theming): sync catppuccin flavor from the Rex terminal at each prompt"
```

---

### Task 4: Neovim under Rex

**Files:**
- Modify: `nvim/.config/nvim/lua/plugins/specs/auto-dark-mode.lua` (add `cond = vim.env.TERM_PROGRAM ~= "rex"`)
- Modify: `nvim/.config/nvim/lua/plugins/specs/catppuccin.lua` (under Rex, an `OptionSet background` autocmd that runs `colorscheme catppuccin`; `flavour = "auto"` already maps background to latte/mocha)
- Modify: `README.md`: one clause in "System Theme Switching" saying Neovim follows the terminal background under Rex

**Interfaces:**
- Consumes: nothing from earlier tasks. Neovim reads the Rex terminal's background itself, through OSC 11.

- [ ] **Step 1: Check the plugin is skipped**

Run: `TERM_PROGRAM=rex nvim --headless "+lua print(require('lazy.core.config').plugins['auto-dark-mode.nvim']._.cond)" +qa`
Expected: `false`. Without `TERM_PROGRAM=rex`, expect anything other than `false`.

- [ ] **Step 2: Check the autocmd re-themes**

Run: `TERM_PROGRAM=rex nvim --headless "+set background=light" "+lua print(vim.g.colors_name, require('catppuccin').flavour)" +qa`
Expected: `catppuccin latte`. If catppuccin already re-themes on a background change without the autocmd, drop the autocmd and keep only the `cond`.

- [ ] **Step 3: Try it live in Rex.** Open `nvim` in a Rex shell with the phone in light mode. Expected: latte. Note whether it switches while open after toggling. Either result is acceptable per the spec; record which one in the commit message.

- [ ] **Step 4: Commit**

```bash
git add nvim README.md
git commit -m "feat(nvim): follow the Rex terminal background instead of auto-dark-mode"
```
