-- Migrated from ~/.tmux.conf and ~/.config/herdr/config.toml.
-- Keys bound by both tmux and Herdr are not written here, except ctrl+s>,
-- (rename tab), which is the replacement you approved.

-- ~/.tmux.conf:3
rex.bind("ctrl+s>r", "client.config.reload")

-- ~/.tmux.conf:5
rex.bind("ctrl+s>ctrl+space", "pane.send_key", { key = "ctrl+s" })

-- ~/.tmux.conf:23
rex.bind("ctrl+alt+shift+h", "pane.resize", { amount = 5, direction = "left" })

-- ~/.tmux.conf:24
rex.bind("ctrl+alt+shift+j", "pane.resize", { amount = 5, direction = "down" })

-- ~/.tmux.conf:25
rex.bind("ctrl+alt+shift+k", "pane.resize", { amount = 5, direction = "up" })

-- ~/.tmux.conf:26
rex.bind("ctrl+alt+shift+l", "pane.resize", { amount = 5, direction = "right" })

-- ~/.tmux.conf:55 and ~/.config/herdr/config.toml:28 (approved replacement)
rex.bind("ctrl+s>,", "client.tab.rename")

-- ~/.config/herdr/config.toml:33
rex.bind("alt+shift+left", "session.previous")

-- ~/.config/herdr/config.toml:34
rex.bind("alt+shift+right", "session.next")

-- Added by Rex's prefix rule, not from a source line
rex.bind("ctrl+s>ctrl+s", "pane.send_key", { key = "ctrl+s" })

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
