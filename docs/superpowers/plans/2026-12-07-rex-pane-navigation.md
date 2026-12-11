# Rex Pane Navigation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ctrl-h/j/k/l move between nvim splits and, at nvim's outer edge, into the adjacent Rex pane; Ctrl-s then h/j/k/l always moves the Rex pane. Replaces the Herdr setup for movement only.

**Architecture:** A Lua key function in Rex (`init.lua`) checks whether the focused pane runs nvim. If it does, it returns `false` so the key reaches nvim. Otherwise it moves the Rex pane. smart-splits.nvim keeps moves inside nvim with `multiplexer_integration = false`, and its `at_edge` function runs `rex focus <direction>` at nvim's outer edge.

**Tech Stack:** Rex 1.0.x (Lua key bindings, `rex` CLI), Neovim with smart-splits.nvim v2.1.1-final, GNU Stow.

**Spec:** `docs/superpowers/specs/2026-12-07-rex-pane-navigation-design.md`

## Global Constraints

- Rex 1.0.x with a Mac client. Config lives at `rex/.config/rex/init.lua` in the dotfiles repo, stowed to `~/.config/rex/init.lua`.
- Bindings added: `ctrl+h`, `ctrl+j`, `ctrl+k`, `ctrl+l`, `ctrl+s>h`, `ctrl+s>j`, `ctrl+s>k`, `ctrl+s>l`.
- Both focus calls use `wrap = false`.
- nvim detection matches `^n?vim$` against `foreground.name`, `foreground.argv0`, and the basename of `foreground.invoked_path`.
- smart-splits.nvim v2.1.1-final, `multiplexer_integration = false`.
- Hand-off command: `rex focus <direction>`, where direction is `left`, `right`, `up`, or `down`.
- Resize (`ctrl+alt+shift+h/j/k/l` in Rex, `<C-A-h/j/k/l>` in nvim) is unchanged in this plan.
- Do not stage, commit, or push. Do not change Remote Control, and do not touch the `herdr/` or `tmux/` packages.
- Change the live `~/.config/rex/init.lua` only in Task 6.

## Review Focus

1. nvim started through a symlink with another name (e.g., `vi`): the resolved `name` still matches, so Ctrl-h reaches nvim. Test: Task 6, T8.
2. nvim outside Rex (`REX_BLOCK` unset): no error, plain smart-splits. Test: Task 3, step 2.
3. `rex` missing from `PATH` inside nvim: no error. Test: Task 3, step 3.
4. nvim at its outer edge with no Rex pane on that side: nothing moves, no wrap, no error. Test: Task 6, T3.
5. nvim `:terminal` split running a program: Ctrl-h still goes to nvim, not Rex. Test: Task 6, T5.

---

### Task 1: Confirm runtime facts in the Rex CLI (no repo changes)

**Files:** none

**Interfaces:**
- Consumes: the `rex` CLI and the Rex server already running.
- Produces: confirmed facts used by Task 2: `process` returns `foreground` with `name`, `argv0`, and `invoked_path`; `rex.call("block.method", ...)` accepts full IDs.

- [ ] **Step 1: Start nvim in a new Rex tab and read its foreground process**

Run:
```sh
created=$(rex window new Probe --json -- nvim /tmp/rex-probe.txt) || exit
probe_block=$(printf '%s' "$created" | jq -er '.block_ids[0]') || exit
session_id=$(rex whoami --json | jq -er '.session_id') || exit
rex block call -b "$probe_block" process | jq '.foreground | {name, argv0, invoked_path}'
```
Expected: `name` is `nvim`, and `argv0` or `invoked_path` ends in `nvim`.

- [ ] **Step 2: Confirm a symlink named `vi` still reports `nvim`**

Run:
```sh
mkdir -p /tmp/rex-probe && ln -sf "$(command -v nvim)" /tmp/rex-probe/vi
created=$(rex window new ProbeVi --json -- /tmp/rex-probe/vi /tmp/rex-probe/vi.txt) || exit
vi_block=$(printf '%s' "$created" | jq -er '.block_ids[0]') || exit
rex block call -b "$vi_block" process | jq '.foreground | {name, argv0, invoked_path}'
```
Expected: `name` is `nvim`. `invoked_path` ends in `/vi`. The pattern `^n?vim$` matches `name`, so detection works.

- [ ] **Step 3: Confirm the `block.method` call shape used by the key function**

Run:
```sh
rex api call block.method "$(jq -n --arg s "$session_id" --arg b "$probe_block" '{session_id:$s, block_id:$b, method:"process"}')" | jq '.foreground.name'
```
Expected: `"nvim"`. The result matches `rex block call -b "$probe_block" process`.

- [ ] **Step 4: Close the probe tabs**

Run:
```sh
rex window close "$(rex block inspect -b "$probe_block" --json | jq -r '.block.window_id')"
rex window close "$(rex block inspect -b "$vi_block" --json | jq -r '.block.window_id')"
```
Expected: both tabs close with no error.

---

### Task 2: Write the Rex config in the dotfiles repo

**Files:**
- Create: `rex/.config/rex/init.lua`

**Interfaces:**
- Consumes: the Rex Lua API: `rex.bind(key, fn)`, `rex.bind(key, action, args)`, `rex.call(method, args)` returning `result, err`, and `rex.session.focus_direction(args)`. The key function receives `ctx` with `ctx.session_id` and `ctx.block_id`.
- Produces: `is_nvim_process(fg) -> boolean` and `nav_key(key, direction)` (both local to the file). Bindings `ctrl+h/j/k/l` and `ctrl+s>h/j/k/l`.

- [ ] **Step 1: Copy the live config into the repo**

Run:
```sh
mkdir -p /Users/oc/dotfiles/rex/.config/rex
cp /Users/oc/.config/rex/init.lua /Users/oc/dotfiles/rex/.config/rex/init.lua
```
Expected: the file exists in the repo, identical to the live file.

- [ ] **Step 2: Append the navigation block to the end of the file**

Keep every existing line unchanged, including the `ctrl+alt+shift` resize bindings. Append:

```lua
-- Pane navigation shared with nvim. See docs/superpowers/specs/2026-12-07-rex-pane-navigation-design.md.
-- Ctrl-h/j/k/l: when the focused pane runs nvim, return false so the key reaches nvim.
-- smart-splits moves within nvim and hands off to Rex at its edge. Otherwise move the Rex pane.
local function is_nvim_process(fg)
  if fg == nil then return false end
  local invoked = fg.invoked_path and fg.invoked_path:match("([^/]+)$") or nil
  local candidates = { fg.name, fg.argv0, invoked }
  for i = 1, 3 do
    local n = candidates[i]
    if n and n:match("^n?vim$") then return true end
  end
  return false
end

local function nvim_focused(ctx)
  local res = rex.call("block.method", {
    session_id = ctx.session_id,
    block_id = ctx.block_id,
    method = "process",
  })
  return res ~= nil and is_nvim_process(res.foreground)
end

local function nav_key(key, direction)
  rex.bind(key, function(ctx, ev)
    if nvim_focused(ctx) then return false end
    rex.session.focus_direction({ direction = direction, wrap = false })
    return true
  end)
end

nav_key("ctrl+h", "left")
nav_key("ctrl+j", "down")
nav_key("ctrl+k", "up")
nav_key("ctrl+l", "right")

-- Escape hatch: always move the Rex pane, ignoring nvim.
rex.bind("ctrl+s>h", "pane.focus", { direction = "left", wrap = false })
rex.bind("ctrl+s>j", "pane.focus", { direction = "down", wrap = false })
rex.bind("ctrl+s>k", "pane.focus", { direction = "up", wrap = false })
rex.bind("ctrl+s>l", "pane.focus", { direction = "right", wrap = false })
```

- [ ] **Step 3: Check the Lua syntax if a checker is installed**

Run:
```sh
command -v luac >/dev/null && luac -p /Users/oc/dotfiles/rex/.config/rex/init.lua && echo "syntax ok" || echo "no luac; syntax is checked in Task 6, step 4"
```
Expected: `syntax ok`, or the fallback message. Either way, Task 6 runs `rex config check`.

---

### Task 3: Hand off from nvim to Rex at the outer edge

**Files:**
- Modify: `nvim/.config/nvim/lua/plugins/specs/smart-splits.lua:3-11` (the `opts` block and its comment lines 4-6)

**Interfaces:**
- Consumes: smart-splits' `at_edge` function contract: called with `ctx` where `ctx.direction` is `left`, `right`, `up`, or `down`. Called only when the cursor is at nvim's outer edge and the multiplexer returned no move.
- Produces: `at_edge(ctx)` that runs `rex focus <ctx.direction>` when `$REX_BLOCK` is set and `rex` is executable.

- [ ] **Step 1: Confirm smart-splits' direction values**

Run:
```sh
grep -n "left\|right\|up\|down" /Users/oc/.local/share/nvim/lazy/smart-splits.nvim/lua/smart-splits/types.lua | head -10
```
Expected: the `Direction` values are the lowercase strings `left`, `right`, `up`, `down`. If they differ, stop and report.

- [ ] **Step 2: Replace the `opts` block**

Replace the comment on lines 4-6 and the `opts` block (lines 8-11) with:

```lua
        -- Not lazy: the Rex hand-off in at_edge must be active at startup.
        lazy = false,
        opts = {
            at_edge = function(ctx)
                -- At nvim's outer edge, move focus to the Rex pane on that side.
                -- rex focus does nothing when no pane lies that way.
                if vim.env.REX_BLOCK and vim.fn.executable("rex") == 1 then
                    vim.fn.jobstart({ "rex", "focus", ctx.direction }, { detach = true })
                end
            end,
            multiplexer_integration = false, -- Rex decides pane vs nvim in init.lua
        },
```

Keep `version = '^2.1.1-final'` and the `config` function unchanged.

- [ ] **Step 3: Verify nvim starts cleanly, and that the no-Rex paths are silent**

Run:
```sh
NVIM="$(command -v nvim)"
"$NVIM" --headless -c "qa!"; echo "startup exit: $?"
env -u REX_BLOCK "$NVIM" --headless -c "lua require('smart-splits').move_cursor_left()" -c "qa!"; echo "outside rex exit: $?"
env PATH=/usr/bin:/bin REX_BLOCK=block:test "$NVIM" --headless -c "lua require('smart-splits').move_cursor_left()" -c "qa!"; echo "rex missing from PATH exit: $?"
```
Expected: each command exits `0` and prints no error text.

Note: `lazy.nvim` may need network access on first run. If the first command prints a lazy sync message, rerun it after the sync finishes.

---

### Task 4: Remove the Herdr multiplexer backend and Herdr wording in nvim

**Files:**
- Delete: `nvim/.config/nvim/lua/smart-splits/mux/herdr.lua`
- Modify: `nvim/.config/nvim/lua/plugins/specs/smart-splits.lua` (the four move-map `desc` strings, lines 17-20)
- Modify: `nvim/.config/nvim/lua/core/keymaps.lua:65-68` (the four terminal-mode `desc` strings)

**Interfaces:**
- Consumes: nothing from earlier tasks beyond Task 3's `multiplexer_integration = false`, which makes the backend unused.
- Produces: no Herdr references under `nvim/.config/nvim/lua`.

- [ ] **Step 1: Delete the backend file and remove empty directories**

Run:
```sh
rm /Users/oc/dotfiles/nvim/.config/nvim/lua/smart-splits/mux/herdr.lua
find /Users/oc/dotfiles/nvim/.config/nvim/lua/smart-splits -type d -empty -delete
```
Expected: the file is gone. Empty directories are removed.

- [ ] **Step 2: Update the move-map descriptions**

In both `smart-splits.lua` (lines 17-20) and `keymaps.lua` (lines 65-68), replace `herdr pane` with `Rex pane`. For example:
`desc = "Move to left split / Rex pane"`.

- [ ] **Step 3: Verify no Herdr references remain in the nvim config**

Run:
```sh
grep -rn -i "herdr" /Users/oc/dotfiles/nvim/.config/nvim/lua; echo "matches: $?"
```
Expected: no output, and `matches: 1`.

- [ ] **Step 4: Verify nvim still starts cleanly**

Run: `"$(command -v nvim)" --headless -c "qa!"; echo "exit: $?"`
Expected: `exit: 0` with no error text.

---

### Task 5: Update the docs that describe nvim navigation

**Files:**
- Modify: `README.md` (lines 50, 86, 197, 225, and the stow list near line 380)
- Modify: `CLAUDE.md` (lines 60-63)

**Interfaces:**
- Consumes: the final behaviour from Tasks 2-4.
- Produces: docs that match the new setup.

- [ ] **Step 1: Update the README**

- Line 50: change `vim-tmux-navigator.lua  # Tmux integration` to `smart-splits.lua  # Split navigation, hands off to Rex at the edge`.
- Lines 86 and 197: change the vim-tmux-navigator bullets to describe smart-splits.nvim, with Ctrl-hjkl moving between nvim splits and Rex panes.
- Line 225: change the vim-tmux-navigator note to: "Ctrl-h/j/k/l moves between nvim splits and, at the edge, into the adjacent Rex pane."
- Near line 380: add `stow rex` to the stow command list.
- Add a short "Rex Configuration" section after the Herdr section. It should say the config is `rex/.config/rex/init.lua`, that it maps Ctrl-hjkl and Ctrl-s then hjkl, and that it links to the spec.

- [ ] **Step 2: Update CLAUDE.md**

Replace lines 60-63 with text saying smart-splits.nvim handles split navigation. At nvim's outer edge it runs `rex focus`, so Ctrl-h/j/k/l moves into the adjacent Rex pane. Resize (`C-A-h/j/k/l`) stays within nvim for now.

- [ ] **Step 3: Verify no stale references remain**

Run:
```sh
grep -n -i "vim-tmux-navigator\|mux/herdr\|herdr pane" /Users/oc/dotfiles/README.md /Users/oc/dotfiles/CLAUDE.md; echo "matches: $?"
```
Expected: no output, and `matches: 1`.

---

### Task 6: Deploy the Rex config and verify the behaviour

**Files:**
- Replace: `/Users/oc/.config/rex/init.lua` with a stow symlink to `rex/.config/rex/init.lua`
- Create (backup): `/Users/oc/.config/rex-backup-2026-12-07/init.lua`

**Interfaces:**
- Consumes: Task 2's `init.lua` and Task 3's nvim config.
- Produces: the live Rex config, loaded and checked.

- [ ] **Step 1: Back up the live config**

Run:
```sh
mkdir -p /Users/oc/.config/rex-backup-2026-12-07
cp /Users/oc/.config/rex/init.lua /Users/oc/.config/rex-backup-2026-12-07/init.lua
```
Expected: the backup exists.

- [ ] **Step 2: Confirm the repo copy only adds lines**

Run: `diff /Users/oc/.config/rex-backup-2026-12-07/init.lua /Users/oc/dotfiles/rex/.config/rex/init.lua | grep '^<' ; echo "removed lines above (should be none)"`
Expected: no lines starting with `<`. Only additions (`>`) are allowed.

- [ ] **Step 3: Replace the live file with a stow link**

Run:
```sh
rm /Users/oc/.config/rex/init.lua
cd /Users/oc/dotfiles && stow -n -v rex && stow rex
ls -l /Users/oc/.config/rex/init.lua
```
Expected: `stow -n -v rex` prints the planned links with no conflicts. The `ls` output shows a symlink into `/Users/oc/dotfiles/rex/.config/rex/init.lua`.

- [ ] **Step 4: Check the config loads**

Run: `rex config check`
Expected: no errors.

- [ ] **Step 5: Reload and confirm the bindings**

In the Rex app, press `ctrl+s` then `r`. Then run:
```sh
rex keymap | grep -E "ctrl\+(h|j|k|l)|ctrl\+s h|ctrl\+s j|ctrl\+s k|ctrl\+s l"
rex keymap | tail -5
```
Expected: eight new rows with `init.lua` as the source. The keymap shows no diagnostics.

- [ ] **Step 6: Behaviour tests in the Rex app (run by the user)**

Each test needs the Rex app focused. For each one, check the focused pane with `rex session inspect --json` before and after the key press.

- **T1:** nvim with two vertical splits, focus on the left split, press Ctrl-l. Expected: focus moves to the right nvim split. The Rex focused pane doesn't change.
- **T2:** nvim on the right split, with a Rex shell pane to its right, press Ctrl-l. Expected: the Rex focused pane moves to the shell pane.
- **T3 (Review Focus 4):** nvim on its right edge with no Rex pane to the right. Press Ctrl-l. Expected: nothing moves, no error, no wrap to the left.
- **T4:** shell pane beside nvim, focus the shell, press Ctrl-h. Expected: Rex focus moves to nvim. The key doesn't appear in the shell.
- **T5 (Review Focus 5):** nvim with a `:terminal` split running a shell, focus that terminal split, press Ctrl-h. Expected: nvim's split moves, and the Rex pane doesn't change.
- **T6:** nvim with two splits, focus on either one, press Ctrl-s then h with a Rex pane on the left. Expected: the Rex pane on the left gets focus, regardless of nvim splits.
- **T7:** nvim started in a plain Terminal.app window outside Rex, press Ctrl-h. Expected: nvim split moves, with no error output.
- **T8 (Review Focus 1):** nvim started as `/tmp/rex-probe/vi`, with a split and a Rex pane to its left, press Ctrl-h at the nvim split edge. Expected: nvim handles the key and the Rex pane doesn't move (because nvim has a split to move to). Repeat at the edge to confirm the Rex pane moves.

Report each result as pass or fail. For any fail, include what you saw.

---

### Task 7: Hand back for review and commit approval

**Files:** none

- [ ] **Step 1: Show the changed files**

Run: `git -C /Users/oc/dotfiles status --short`
Expected: new `rex/`, `docs/superpowers/specs/2026-12-07-rex-pane-navigation-design.md`, and `docs/superpowers/plans/2026-12-07-rex-pane-navigation.md`. Modified `nvim/.config/nvim/lua/...`, `README.md`, `CLAUDE.md`. Deleted `nvim/.config/nvim/lua/smart-splits/mux/herdr.lua`.

- [ ] **Step 2: Stop**

Do not stage or commit. Report the test results from Task 6. Ask for two things before committing: the JIRA ticket for the branch name (`{hotfix|patch|minor|major|feature}/{JIRA-TICKET}-{short-description}`), and whether to commit and open a PR now.
