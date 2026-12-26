return {
    "f-person/auto-dark-mode.nvim",
    -- Under Rex (headless VPS) there's no desktop setting to read; Neovim's
    -- own terminal background detection drives catppuccin's "auto" flavour.
    cond = vim.env.TERM_PROGRAM ~= "rex",
    opts = {
        set_dark_mode = function()
            vim.api.nvim_set_option_value("background", "dark", {})
            vim.cmd.colorscheme("catppuccin")
        end,
        set_light_mode = function()
            vim.api.nvim_set_option_value("background", "light", {})
            vim.cmd.colorscheme("catppuccin")
        end,
    },
}
