# Omar's Dotfiles

This repository contains my personal dotfiles, including configurations for Neovim, tmux, and Starship designed for a productive development environment.

## Neovim Configuration

My Neovim setup is designed to be modular, performant, and feature-rich. It uses [lazy.nvim](https://github.com/folke/lazy.nvim) as the plugin manager.

### Structure

Files live inside a stow package (`nvim/.config/nvim/`) so they map to `~/.config/nvim/` when stowed.

```
nvim/.config/nvim/
├── init.lua              # Main entry point
├── lazy-lock.json        # Plugin version lock file
├── lsp/                 # Language Server Protocol configurations
└── lua/
    ├── core/             # Core configuration
    │   ├── autocmds.lua  # Autocommands
    │   ├── keymaps.lua   # Key mappings
    │   └── options.lua   # Neovim options
    └── plugins/          # Plugin configuration
        ├── init.lua      # Plugin loader
        └── specs/        # Plugin specifications
            ├── auto-dark-mode.lua  # Auto light/dark mode switcher
            ├── blink.lua           # Completion engine
            ├── catppuccin.lua      # Colorscheme
            ├── comment.lua         # Comment utilities
            ├── conform.lua         # Code formatter
            ├── copilot.lua         # GitHub Copilot
            ├── dap-ui.lua          # Debug UI
            ├── dap.lua             # Debug adapter
            ├── fzf-lua.lua         # FZF integration
            ├── gitools.lua         # Git tools
            ├── gitsigns.lua        # Git signs
            ├── img-clip.lua        # Image clipboard
            ├── lspconfig.lua       # LSP configuration
            ├── lualine.lua         # Status line
            ├── mason.lua           # LSP/DAP installer
            ├── noice.lua           # Command/message/UI
            ├── octo.lua            # GitHub PRs & issues
            ├── render-markdown.lua # Markdown rendering
            ├── snacks.lua          # Snacks.nvim utilities
            ├── telescope.lua       # Fuzzy finder
            ├── treesitter.lua      # Syntax highlighting
            ├── ufo.lua             # Folding
            ├── vim-bookmarks.lua   # Bookmarks
            ├── vim-test.lua        # Testing
            ├── smart-splits.lua  # Split navigation, hands off to Rex at the edge
            └── which-key.lua       # Key helper
```

### Key Features

- **Modular Organization**: Configuration is split into logical components
- **Lazy Loading**: Plugins are loaded only when needed for faster startup
- **LSP Integration**: Full Language Server Protocol support via Mason and lspconfig
- **Treesitter**: Enhanced syntax highlighting and code navigation with support for lua, python, rust, yaml, sql, toml and more
- **Snacks.nvim**: Modern UI toolkit providing file explorer, picker (files/grep/references/diagnostics), terminal, LazyGit, Git browse, and more
- **Blink.cmp**: Fast completion engine with LSP, path, snippets, and buffer sources
- **Formatting**: conform.nvim for fast, async code formatting across languages
- **Code Folding**: nvim-ufo for smart folding with LSP and indent providers
- **Git Integration**: Seamless Git workflow with Gitsigns, DiffView, Snacks Git Browse/LazyGit, and Octo for GitHub PRs/issues
- **Modern UI**: Noice.nvim for cleaner cmdline, messages, and notifications
- **Theme Awareness**: Auto Dark Mode switches between light/dark variants with the system
- **AI Assistance**: GitHub Copilot for AI-powered code suggestions
- **Debugging**: DAP (Debug Adapter Protocol) integration with rich UI and extensive keymappings
- **Testing**: vim-test integration with custom keybindings for various test workflows
- **Tmux Integration**: Seamless navigation between Neovim and tmux panes

### Notable Plugins

- **UI & Appearance**
  - **Catppuccin**: Modern colorscheme with Treesitter and completion support
  - **Auto Dark Mode**: Follows the system's light/dark preference
  - **Lualine**: Customized status line with time display and modern separators
  - **Noice.nvim**: Replaces the default cmdline, messages, and popupmenu UI
  - **Snacks.nvim**: Dashboard, notifications, file explorer, pickers, terminal, and modern UI components
  - **render-markdown.nvim**: Pretty in-buffer Markdown rendering

- **Editor Enhancements**
  - **Blink.cmp**: Advanced completion with intelligent delays and cmdline support
  - **conform.nvim**: Async, multi-language code formatting
  - **nvim-ufo**: Smart code folding with LSP integration
  - **smart-splits.nvim**: Ctrl-h/j/k/l navigation between Neovim splits and adjacent Rex panes
  - **Comment.nvim**: Easy code commenting
  - **vim-bookmarks**: Persistent file bookmarks
  - **which-key.nvim**: Discoverable keybinding hints
  - **img-clip.nvim**: Paste images from the clipboard into Markdown/notes

- **Development Tools**
  - **Mason**: Automatic LSP/DAP server installation
  - **nvim-lspconfig**: LSP configuration for multiple languages
  - **Snacks Picker**: Fast file finding and grep with hidden file support
  - **fzf-lua**: Powerful fzf-based pickers
  - **Telescope**: Extensible fuzzy finder for additional workflows

- **Git Tools**
  - **Gitsigns**: Inline git status, hunk preview, and reset
  - **DiffView**: Visual diff comparison and file history
  - **Snacks Git**: Git browse and LazyGit integration
  - **Octo.nvim**: Review and manage GitHub PRs and issues from Neovim

- **AI Integration**
  - **GitHub Copilot**: AI-powered code suggestions

### Key Keybindings

**Note**: Leader key is set to `<Space>`

#### LSP & Editing
- `<leader>F`: Format code
- `<leader>rn`: Rename symbol
- `<leader>ca`: Code action
- `<leader>K`: Hover documentation
- `<leader>fb`: Go to definition

#### File Navigation (Snacks)
- `<leader><leader>`: Smart picker (context-aware)
- `<leader>ff`: Find files
- `<leader>fg`: Grep text in files
- `<leader>fr`: LSP references
- `<leader>e`: Toggle file explorer
- `<leader>sd`: Show diagnostics (workspace)
- `<leader>sD`: Show diagnostics (buffer)

#### Git (Snacks & Gitsigns)
- `<leader>gg`: LazyGit integration
- `<leader>gB`: Git browse (open in browser)
- `<leader>ghpr`: GitHub PR picker
- `<leader>gp`: Preview hunk
- `<leader>gr`: Reset hunk
- `[c`: Previous hunk
- `]c`: Next hunk

#### DiffView
- `<leader>gvm`: DiffView against master
- `<leader>gv1`: DiffView against HEAD~1
- `<leader>gv2`: DiffView against HEAD~2
- `<leader>gvc`: Close DiffView
- `<leader>gvh`: File history

#### Terminal
- `<C-/>`: Toggle terminal

#### Testing
- `<leader>tf`: Run test file
- `<leader>ts`: Run test suite
- `<leader>tn`: Run nearest test
- `<leader>tl`: Run last test

#### Debugging (DAP)
- `<leader>dd`: Start/continue debugging
- `<leader>dt`: Terminate debugging session
- `<leader>db`: Toggle breakpoint
- `<leader>do`: Step over
- `<leader>du`: Step out
- `<leader>di`: Step into
- `<leader>de`: Open REPL
- `<leader>dui`: Toggle DAP UI
- `<leader>due`: Evaluate expression
- `<leader>dc`: DAP commands (Telescope)
- `<leader>dv`: DAP variables (Telescope)
- `<leader>df`: DAP frames (Telescope)

#### Code Folding
- `zR`: Open all folds
- `zM`: Close all folds

#### Tmux Navigation
- `<C-h>`: Navigate left (works in both Neovim and tmux)
- `<C-j>`: Navigate down
- `<C-k>`: Navigate up
- `<C-l>`: Navigate right
- `<C-\>`: Navigate to previous pane

## Tmux Configuration

My tmux setup is designed for seamless integration with Neovim and features a modern, visually appealing interface.

### Key Features

- **Prefix Key**: `<C-s>` (Control + s) for all tmux commands
- **Mouse Support**: Disabled for keyboard-focused workflow
- **Vi Mode**: Vi-style key bindings in copy mode
- **True Color Support**: 256-color terminal with RGB support
- **Top Status Bar**: Status bar positioned at the top
- **Catppuccin Mocha Theme**: Matching Neovim colorscheme for visual consistency
- **Auto Theme Detection**: Dynamically switches theme on client focus/attach
- **Window Renumbering**: Automatic window renumbering on close
- **1-based Indexing**: Windows and panes start at index 1

### Plugins (via TPM)

- **tmux-sensible**: Sensible default settings
- **smart-splits.nvim**: Ctrl-h/j/k/l navigation between Neovim splits and adjacent Rex panes
- **tmux-fzf-url**: FZF-based URL picker
- **tmux-fzf**: FZF integration for tmux
- **tmux-cpu**: CPU usage monitoring
- **tmux-battery**: Battery status display
- **catppuccin/tmux**: Beautiful Catppuccin Mocha theme

### Status Bar Modules

The status bar includes:
- Application name
- CPU usage
- Session name
- System uptime
- Battery status

### Key Bindings

- `<C-s>r`: Reload tmux configuration
- `<C-s>h`: Select left pane
- `<C-s>j`: Select down pane
- `<C-s>k`: Select up pane
- `<C-s>l`: Select right pane
- `Alt+1-9`: Switch to window 1-9
- `Alt+Left/Right`: Navigate to previous/next window
- `Alt+Shift+Left/Right`: Swap window with previous/next
- `Ctrl+Alt+Shift+h/j/k/l`: Resize pane by 5 cells

**Note**: Ctrl-h/j/k/l moves between nvim splits and, at the edge, into the adjacent Rex pane.

### Claude Code Attention Indicators

When running multiple Claude Code sessions across panes and windows, tmux surfaces what each one is doing at a glance with a three-state colour:

| State | Pane border | Window number | When |
|-------|-------------|---------------|------|
| **Needs a decision** | red `󰂟` bell | red (`@thm_red`) | Claude is waiting for a permission prompt |
| **Running** | yellow `󰑮` figure | yellow (`@thm_yellow`) | Claude is actively working |
| **Idle / done** | none | normal | turn finished or waiting idle |

A window's number reflects the highest-priority state among its panes (attention > running > idle), so a window with any pane awaiting a decision shows red even if other panes are merely running.

These are driven by Claude Code hooks that set per-pane (`@claude_state`) and per-window (`@claude_win`) tmux options via a single script in the `claude` stow package, symlinked into `~/.claude/hooks/`:

```
claude/.claude/
├── hooks/
│   └── claude-tmux-state.sh  # <attention|running|idle> — sets pane + window state
└── settings.hooks.json       # Reference registration snippet (see below)
```

The script is wired to five hook events: `Notification` → attention, `UserPromptSubmit`/`PostToolUse` → running, `Stop`/`SessionStart` → idle. (`PostToolUse` is what recovers a pane from red back to yellow once you grant a permission.) The `Notification` event fires for both permission prompts and idle "waiting for input" nudges, so the script reads `notification_type` from the payload and only goes red for an actual `permission_prompt`. It also guards on `$TMUX_PANE` round-tripping to itself, so background tasks, agent teammates, and detached sessions can't pollute the focused pane.

**Setup** (one-time, because the hook registration must live in `~/.claude/settings.json`, which is intentionally untracked since it holds secrets):

1. `stow claude` to symlink the script into `~/.claude/hooks/`
2. Merge the `hooks` block from `claude/.claude/settings.hooks.json` into your `~/.claude/settings.json`
3. Reload tmux (`<C-s>r`) and open `/hooks` in Claude Code (or restart it) to load the registration

### Claude Code Model Hint

The status line (`claude/.claude/scripts/context-bar.sh`) shows the current effort next to the model (`Sonnet 5.5 · high`) and, after the context bar, a hint for the best model tier and effort for the work so far. A local [Open-Jev](https://github.com/Zefan-Cai/Open-Jev) model makes the call from a short summary of the session: recent prompts, Claude's last reply, files touched, failures. You still switch with `/model` and `/effort`.

| Hint | Colour | Meaning |
|------|--------|---------|
| `✓ (Sonnet, GLM, DeepSeek) · high` | green | You're on the recommended class and effort |
| `⇡ (Sonnet, GLM, DeepSeek) · high` | amber | Step up one notch |
| `⇡⇡ (Opus, Kimi Pro) · high` | red | Big step up (Haiku-class → Opus-class, or low → xhigh) |
| `⇣ (Haiku, GLM Flash) · low` | dim blue | Could go cheaper (kept quiet: switching mid-session drops the prompt cache) |
| any | gray | The backend isn't confident (each backend has its own confidence floor) |

The hint speaks in the three classes the decision model ranks — haiku, sonnet, opus — with the effort recommendation as the headline; which concrete model fills the class is your call. Non-Anthropic models the hint recognises (the router's DeepSeek, GLM, Kimi, GPT families) join by being *classed*, so the hint works while you run them.

It recalculates once per finished turn, in the background, and smooths across turns so it doesn't flip-flop. It hides itself when the Jev backend is unreachable, on local providers, before the first turn ends, and on model ids it can't class.

**Setup:** add `"refreshInterval": 5` to the `statusLine` block in `~/.claude/settings.json`. Claude Code only redraws the status line on events, so without a timer a recommendation that takes Open-Jev longer than ~0.6 s wouldn't appear until your next prompt.

- **Backends:** pick with `JEV_BACKEND`; all three speak the same `/v1/systemone` API.
  - `open-jev` (default): local Open-Jev at `OPENJEV_URL` (default `http://127.0.0.1:8791/v1/systemone`), e.g. `python -m jev.server --checkpoint ./checkpoints/open-jev-9b/package/checkpoint --port 8791` from the Open-Jev repo
  - `typesafe`: hosted [TypeSafe Jev](https://typesafe.ai) at `https://api.typesafe.ai/v1/systemone` (override with `TYPESAFE_URL`). Needs `TYPESAFE_API_KEY`; without it the hint hides.
  - `router`: an AI Model Router's decision model `Joey 1` at `AI_MODEL_ROUTER_URL` (full endpoint URL, default `ANTHROPIC_BASE_URL` + `/v1/systemone`). Needs `AI_MODEL_ROUTER_API_KEY` (falls back to `ANTHROPIC_AUTH_TOKEN`); without it the hint hides.
- **Model:** `JEV_MODEL` sets the model id sent with each request: `jev-latest` (TypeSafe default), a pinned `jev-1.13.0`, `jev-preview`, `Joey 1` (router default), or your Open-Jev checkpoint name. Export these where Claude Code starts (shell profile or the `env` block in `~/.claude/settings.json`); the status line picks them up on its next redraw.
- **Effort thresholds:** the low/medium/high/xhigh boundaries depend on the backend. Open-Jev's are tuned for its compressed scores (`0.65,1.10,1.40`); TypeSafe and the router start at plain rounding (`0.5,1.5,2.5`), not tuned yet. Override either with `JEV_EFFORT_THRESHOLDS=a,b,c`.
- **Model classes:** the hint classes the current model into haiku/sonnet/opus — by name for Claude models, via a built-in table for the router's other families. Override or extend any entry with `JEV_MODEL_CLASSES="Name=class,..."` (e.g. `"DeepSeek V4 Pro=opus"`); unknown models hide the hint.
- **Code:** `claude/.claude/scripts/model_hint/` (Python 3 stdlib only); per-session cache in `~/.cache/claude-statusline/model-hint/`
- **Tests:** `cd claude/.claude/scripts/model_hint && python3 -m unittest discover -s tests -t .`
- **Tuning:** `python3 claude/.claude/scripts/model_hint replay <transcript.jsonl> [--lean] [--no-stability]` prints per-turn picks and how often the hint changed; add `--backend typesafe --model jev-1.14.0` to compare backends or models; see `docs/superpowers/reports/2026-10-21-model-hint-tuning.md`

## Starship Configuration

A custom [Starship](https://starship.rs/) prompt configuration with Catppuccin Mocha theming is included.

### Structure

Files live inside a stow package (`starship/.config/`) so they map to `~/.config/` when stowed.

```
starship/.config/
└── starship.toml       # Starship prompt configuration
```

### Key Features

- **Catppuccin Mocha Palette**: Custom color palette matching the Neovim and tmux theme
- **Frappe Palette Support**: Includes Catppuccin Frappe for alternative theming
- **Custom Character**: Colored prompt symbols with Catppuccin peach accents
- **Git Branch Display**: Bold mauve git branch style
- **Directory Truncation**: Truncated directory paths for cleaner prompts
- **VimCMD Support**: Custom symbol for vim command mode (works with zsh-vi-mode)

## System Theme Switching

`tmux/.tmux/scripts/detect-theme.sh` is the hub: it detects light/dark (macOS, WSL2, and Omarchy's `light.mode` marker) and syncs the catppuccin flavor across tmux, starship, lsd, bat, glow, Claude Code, television, and btop. A state file gates re-runs, so repeat fires are free.

Triggers: tmux load and `client-focus-in`, Omarchy's `theme-set` hook (`omarchy/.config/omarchy/hooks/theme-set.d/`), and on macOS a stow-managed launchd agent (`launchd/Library/LaunchAgents/local.oc.dotfiles-theme.plist`) running [dark-notify](https://github.com/cormacrelf/dark-notify) — needed because Herdr replaced tmux there, so nothing else re-fires the script when macOS appearance changes. On any machine reached through Rex (a headless VPS, for example), a zsh prompt hook (`zsh/.config/zsh/rex-theme.zsh`) asks the Rex terminal for its color scheme (`CSI ? 996 n`) before each prompt and, when it differs from the last applied flavor, runs the hub with `DOTFILES_THEME_MODE=light|dark`; Rex clients push their OS-matched latte/mocha theme into the server-side terminal, so the machine follows whichever device you're on, from the next prompt. The same snippet covers Omarchy machines from the other side: interactive shells outside Rex there re-sync the flavor to the manually picked desktop theme — at the shell's first prompt, and whenever the state file changes underneath (a remote Rex session flipped it) — so the desktop gets its own theme back once a local shell draws a prompt; until then it keeps the connecting device's theme. macOS has no such revert for shells outside Rex yet. Neovim inside Rex skips `auto-dark-mode.nvim` and reads the terminal background itself at startup, which catppuccin's `auto` flavour follows.

Per-tool notes: starship switches via a script-owned `~/.config/starship.toml` symlink between the tracked `starship-latte.toml`/`starship-mocha.toml` (no tracked file is ever mutated); glow's theme JSONs are tracked in the `glow` package while its live config stays untracked and sed-swapped; bat works the same way: the `bat` package tracks the Catppuccin Latte/Mocha `.tmTheme` files, and the untracked `~/.config/bat/config` holds a `--theme="Catppuccin Mocha"` line the script rewrites; Herdr switches its own UI via `theme.auto_switch` in its config, following the host terminal's appearance report; Claude Code sessions run on one stable custom theme (`custom:catppuccin`) whose palette file the script rewrites in place — Claude Code live-reloads a running session when the selected theme's content changes under a stable name (a `theme` settings change only reaches new sessions).

## Herdr Configuration

A [Herdr](https://herdr.dev/) configuration that mirrors the tmux keybindings (prefix, splits, pane navigation, and tab switching) for the terminal workspace manager.

### Structure

Files live inside a stow package (`herdr/.config/herdr/`) so they map to `~/.config/herdr/` when stowed. Only the config and helper scripts are tracked (`config.toml`, `scripts/nav.sh`); Herdr's runtime state (sockets, logs, `session.json`) is gitignored and stays out of the repo.

```
herdr/.config/herdr/
├── config.toml         # Herdr keybindings
└── scripts/
    └── nav.sh          # nvim <-> herdr seamless navigation/resize helper
```

### Key Features

- **`Ctrl-s` Prefix**: Matches the tmux prefix (`set -g prefix C-s`)
- **tmux-style Splits**: `prefix+%` for side-by-side, `prefix+"` for stacked
- **Vim-style Pane Navigation**: `prefix+h/j/k/l` to focus panes left/down/up/right
- **Tab Switching**: `Alt+1..9` to jump to a tab, `Alt+←/→` to cycle, `prefix+,` to rename

## Rex Configuration

Rex configuration lives in `rex/.config/rex/init.lua` and is installed with `stow rex`.

- **Ctrl-h/j/k/l**: move between nvim splits and, at nvim's outer edge, into the adjacent Rex pane. In other programs, move the Rex pane directly.
- **Ctrl-s then h/j/k/l**: always move the Rex pane, ignoring nvim.

See the [Rex pane navigation design](docs/superpowers/specs/2026-12-07-rex-pane-navigation-design.md) for the behavior and trade-offs.

## Installation

This repository is organized as a [GNU Stow](https://www.gnu.org/software/stow/) package layout. Each top-level directory (`nvim`, `tmux`, `starship`, `herdr`) mirrors the file tree that should appear in `$HOME`, so `stow` will create the appropriate symlinks for you.

1. Install GNU Stow:
   ```bash
   # Arch
   sudo pacman -S stow

   # Debian/Ubuntu
   sudo apt install stow

   # macOS
   brew install stow
   ```

2. Clone this repository into your home directory:
   ```bash
   gh repo clone omarch7/dotfiles ~/.dotfiles
   ```

3. Stow the configurations from inside the repository:
   ```bash
   cd ~/.dotfiles

   # Neovim configuration → ~/.config/nvim
   stow nvim

   # Tmux configuration → ~/.tmux.conf and ~/.tmux/
   stow tmux

   # Starship configuration → ~/.config/starship.toml
   stow starship

   # Herdr configuration → ~/.config/herdr/ (config.toml + scripts/nav.sh)
   stow herdr

   # Rex configuration → ~/.config/rex/init.lua
   stow rex

   # Glow theme definitions → ~/.config/glow/themes/
   stow glow

   # zsh snippets → ~/.config/zsh/ (prompt theme sync: Rex device-following
   # on headless boxes, Omarchy local auto-revert)
   stow zsh

   # bat catppuccin themes → ~/.config/bat/themes/ (--no-folding keeps
   # ~/.config/bat a real dir, so the untracked config stays out of the repo)
   stow --no-folding bat
   bat cache --build   # `batcat cache --build` on Ubuntu

   # macOS only: launchd agent that syncs themes on appearance change
   # (requires: brew install cormacrelf/tap/dark-notify)
   stow launchd
   ```

   On macOS, also load the theme-sync agent once:
   ```bash
   launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/local.oc.dotfiles-theme.plist
   ```

   For the prompt theme hook (Rex device-following and Omarchy local
   auto-revert), also add this line to `~/.zshrc` (it's untracked):
   ```bash
   [ -f ~/.config/zsh/rex-theme.zsh ] && source ~/.config/zsh/rex-theme.zsh
   ```

   To remove the symlinks later, run `stow -D <package>` from the same directory.

4. Install Neovim plugins:
   - Launch Neovim, and lazy.nvim will automatically install all configured plugins

5. Install tmux plugins (optional):
   ```bash
   # Install TPM (Tmux Plugin Manager)
   git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm

   # Launch tmux and press <C-s>I (Control+s then Shift+i) to install plugins
   ```

## Customization

Feel free to fork this repository and customize it to your needs. The modular structure makes it easy to add, remove, or modify components.

## License

This project is open source and available under the [MIT License](LICENSE).
