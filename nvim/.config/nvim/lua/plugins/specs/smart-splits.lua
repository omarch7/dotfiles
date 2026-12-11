return {
    {
        "smart-splits-nvim/smart-splits.nvim",
        version = '^2.1.1-final',
        -- Not lazy: the Rex hand-off in at_edge must be active at startup.
        lazy = false,
        opts = {
            at_edge = function(ctx)
                -- At nvim's outer edge, move focus to the Rex pane on that side.
                -- rex focus does nothing when no pane lies that way.
                -- Prefer $REX_BIN_DIR/rex: the CLI lives in the Rex app
                -- bundle, so nvim started from an interactive shell has no
                -- "rex" on PATH even though REX_BLOCK/REX_BIN_DIR are set.
                local rex = vim.env.REX_BIN_DIR and (vim.env.REX_BIN_DIR .. "/rex") or "rex"
                if vim.env.REX_BLOCK and vim.fn.executable(rex) == 1 then
                    vim.fn.jobstart({ rex, "focus", ctx.direction }, { detach = true })
                end
            end,
            multiplexer_integration = false, -- Rex decides pane vs nvim in init.lua
        },
        config = function(_, opts)
            require("smart-splits").setup(opts)
            local ss = require("smart-splits")
            local map = vim.keymap.set
            -- move (normal mode) — mirrors the old vim-tmux-navigator C-h/j/k/l
            map("n", "<C-h>", ss.move_cursor_left, { silent = true, desc = "Move to left split / Rex pane" })
            map("n", "<C-j>", ss.move_cursor_down, { silent = true, desc = "Move to below split / Rex pane" })
            map("n", "<C-k>", ss.move_cursor_up, { silent = true, desc = "Move to above split / Rex pane" })
            map("n", "<C-l>", ss.move_cursor_right, { silent = true, desc = "Move to right split / Rex pane" })
            -- resize (normal mode)
            map("n", "<C-A-h>", ss.resize_left, { silent = true, desc = "Resize split left" })
            map("n", "<C-A-j>", ss.resize_down, { silent = true, desc = "Resize split down" })
            map("n", "<C-A-k>", ss.resize_up, { silent = true, desc = "Resize split up" })
            map("n", "<C-A-l>", ss.resize_right, { silent = true, desc = "Resize split right" })
        end,
    },
}
