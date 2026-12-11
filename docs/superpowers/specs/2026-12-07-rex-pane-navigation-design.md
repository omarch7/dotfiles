# Rex pane navigation: nvim-aware Ctrl-hjkl and prefix escape

**Date:** 2026-12-07
**Status:** Draft, awaiting approval (not committed)
**Size:** Small change

## Intent

Move pane navigation from Herdr to Rex with the same muscle memory. Herdr and tmux are no longer used, so nothing here keeps them working or avoids conflicts with them.

Two shortcuts migrate:

1. **Ctrl-h/j/k/l**: move between nvim splits and, at nvim's outer edge, into the adjacent Rex pane. If the focused pane isn't nvim, move the Rex pane directly.
2. **Ctrl-s then h/j/k/l**: always move the Rex pane, ignoring nvim. This is the escape hatch.

Resize (Ctrl-Alt-hjkl) is deferred to a later change.

## Goals

- Ctrl-hjkl behaves as the Herdr setup did (`herdr/.config/herdr/scripts/nav.sh` plus `lua/smart-splits/mux/herdr.lua`), for movement only.
- Nvim launched outside Rex behaves as plain smart-splits with no errors.

## Non-goals

- Resize (Ctrl-Alt-hjkl), including across the nvim/Rex boundary. Deferred.
- Tabs (`alt+1..9`, `ctrl+tab`), workspaces, agent navigation, swap, and copy mode.
- `<C-\>` (previous pane).
- Changes to the `herdr/` and `tmux/` packages.

## Anti-goals

- Ctrl-hjkl leaking into a shell or other program when Rex should have moved the pane.

## Constraints

- Rex 1.0.x with a Mac client.
- The Rex config lives at `/Users/oc/.config/rex/init.lua`, outside the dotfiles repo.
- smart-splits.nvim v2.1.1-final. It calls the multiplexer only when the cursor is at nvim's edge. With `multiplexer_integration = false` and an `at_edge` function, it calls that function with `ctx.direction`.
- `rex focus <dir>` does nothing when no pane lies in that direction, so nvim needs no Rex layout information.

## Approach

**Chosen: Rex decides, nvim stays in charge of its splits.**

- A Lua key function in Rex checks whether the focused pane runs nvim, then either passes the key through or moves the pane. This replaces `nav.sh`. Returning `false` sends the key to the terminal, below the binding layer, so there is no loop.
- smart-splits keeps moves inside nvim. At nvim's outer edge, its `at_edge` function runs `rex focus`.

Rejected:

- **Port `herdr.lua` into a Rex backend.** smart-splits would need an edge query, and the Rex API has none. I'd have to parse `session.view`, which is more code and more fragile.
- **Drop smart-splits.** That loses behavior the current config relies on.

## Design

### Rex (`init.lua`)

- `is_nvim()`: read `rex.block.call("com.superlogical.terminal", "process")`. The result is `nvim` if the `foreground` process's `name`, `argv0`, or the basename of `invoked_path` matches `^n?vim$`. Matching only `name` is not enough: Claude Code's binary reports as `2.1.337`.
- `ctrl+h/j/k/l`: if `is_nvim()`, return `false` so the key reaches nvim. Otherwise call `session.focus_direction` with `wrap = false` and return `true`.
- `ctrl+s>h/j/k/l`: bind to the `pane.focus` action with `{direction, wrap = false}`. No nvim check. `wrap` must be set explicitly, because the client action defaults to wrapping.
- Leave every other binding unchanged, including the existing `ctrl+alt+shift+h/j/k/l` resize bindings (`init.lua:12-21`). They keep working as before and are out of scope.

### nvim (`lua/plugins/specs/smart-splits.lua`)

- `multiplexer_integration = false`.
- `at_edge = function(ctx)`: if `$REX_BLOCK` is set, run `rex focus <ctx.direction>` with `jobstart` and `detach = true`. Otherwise do nothing.
- Resize maps (`<C-A-h/j/k/l>`) stay as they are. Without a multiplexer they resize only nvim's own splits. Crossing into Rex for resize is part of the deferred work.
- Delete `lua/smart-splits/mux/herdr.lua`.
- Terminal-mode maps in `lua/core/keymaps.lua:65-68` stay as they are, because they call the same smart-splits functions.

### Packaging (my call)

- Move the Rex config into the dotfiles repo as `rex/.config/rex/init.lua`, stowed like the other packages. The existing file is backed up before stow replaces it.

## Behavior

| Focus | Key | Result |
|---|---|---|
| nvim, several splits | Ctrl-h/j/k/l | Moves between nvim splits. Rex is not involved. |
| nvim at outer edge, Rex pane beside it | Ctrl-h/j/k/l | Focus moves to that Rex pane. |
| nvim at outer edge, no Rex pane there | Ctrl-h/j/k/l | Nothing happens. |
| Shell or other program | Ctrl-h/j/k/l | Rex moves the pane. The key is not sent. |
| Any | Ctrl-s then h/j/k/l | Moves the Rex pane, no wrap, regardless of nvim. |
| nvim outside Rex | Ctrl-hjkl | Plain smart-splits. No errors. |

## Known trade-offs

- Ctrl-l no longer clears the screen in a shell pane, and Ctrl-h no longer sends backspace there. Herdr had the same behavior.
- A floating nvim window at the edge may not hand off to Rex. smart-splits' floating-window path calls the multiplexer directly. I'll accept this unless testing shows it matters.
- Resize no longer crosses from nvim into Rex until the deferred work lands.

## Open items for the plan (verify first)

1. Process detection: with nvim running in a pane, `rex block call process` reports `nvim` in `foreground.name` or `argv0`.
2. Pass-through: with nvim focused, Ctrl-h reaches nvim once and doesn't loop.
3. `ctx.block_id` in a key handler is the focused block.
4. The at-edge hand-off works with `multiplexer_integration = false` in nvim with two splits.

## Approval

Once this is approved, the next step is the implementation plan (writing-plans). Nothing gets built or committed until then.
