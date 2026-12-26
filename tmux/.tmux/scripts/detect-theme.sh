#!/usr/bin/env bash
# Detect system dark/light mode and sync the catppuccin flavor across CLI tools
# (tmux, starship, bat, lsd, glow, television, btop, claude code) that aren't
# themed elsewhere.
# Supports macOS, WSL2, and native Linux (Omarchy marker + freedesktop fallback).

# Where to build a file's new content before renaming it into place. Several hubs
# can run at once (each shell's first prompt), so the name is per process, and it
# sits next to the file because a rename is only atomic within a filesystem.
tmp_beside() {
    echo "$1.dotfiles-tmp.$$"
}

# Portable in-place sed: BSD sed needs `-i ''` (and the no-space form litters
# *-e backups), GNU sed rejects the empty-suffix form entirely. Pipe through a
# temp file and replace instead, so both platforms behave identically.
sed_inplace() {
    local expr="$1" file="$2" tmp
    tmp=$(tmp_beside "$file")
    if sed -e "$expr" "$file" > "$tmp"; then
        mv "$tmp" "$file"
    else
        rm -f "$tmp"
        return 1
    fi
}

detect_mode() {
    # Explicit override: the Rex prompt hook (zsh/.config/zsh/rex-theme.zsh)
    # asks the terminal itself and passes the answer in, since a headless VPS
    # has no desktop setting to detect.
    case "${DOTFILES_THEME_MODE:-}" in
        light|dark)
            echo "$DOTFILES_THEME_MODE"
            return 0
            ;;
    esac

    case "$(uname -s)" in
        Darwin)
            # macOS: defaults returns "Dark" in dark mode, fails in light mode
            if defaults read -g AppleInterfaceStyle &>/dev/null; then
                echo "dark"
            else
                echo "light"
            fi
            ;;
        Linux)
            if grep -qi microsoft /proc/version 2>/dev/null; then
                # WSL2: query Windows registry (0 = dark, 1 = light)
                local val
                val=$(powershell.exe -NoProfile -NonInteractive -Command \
                    "Get-ItemPropertyValue -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme" 2>/dev/null | tr -d '\r')
                if [ "$val" = "0" ]; then
                    echo "dark"
                else
                    echo "light"
                fi
            elif [ -e "$HOME/.config/omarchy/current/theme/light.mode" ]; then
                # Omarchy: light themes drop a light.mode marker in the active theme dir
                echo "light"
            elif gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null | grep -qi light; then
                # Freedesktop fallback (GNOME-based DEs)
                echo "light"
            else
                echo "dark"
            fi
            ;;
        *)
            echo "dark"
            ;;
    esac
}

# glow reads a single config file whose path differs by OS. The file is untracked
# and not stow-managed, so it can be missing, empty, or lack a style line.
glow_config_path() {
    if [ "$(uname -s)" = "Darwin" ]; then
        echo "$HOME/Library/Preferences/glow/glow.yml"
    else
        echo "$HOME/.config/glow/glow.yml"
    fi
}

# Make the config's style line point at the flavor's theme JSON. Replaces an
# existing style line, appends one if absent, creates the file if missing.
# Idempotent: an already-correct file is left untouched.
sync_glow() {
    local flavor="$1" config="$2" line tmp
    line="style: \"$HOME/.config/glow/themes/catppuccin-${flavor}.json\""

    mkdir -p "$(dirname "$config")"
    touch "$config"
    if grep -qxF "$line" "$config"; then
        return 0
    fi
    # Swap or append in one pass over one read of the file: with a separate check,
    # another hub could add the line in between and leave two. awk also ends every
    # line with a newline, so a last line without one can't fuse with the append.
    tmp=$(tmp_beside "$config")
    if STYLE_LINE="$line" awk '
        /^style:/ { if (!done) print ENVIRON["STYLE_LINE"]; done = 1; next }
        { print }
        END { if (!done) print ENVIRON["STYLE_LINE"] }
    ' "$config" > "$tmp"; then
        mv "$tmp" "$config"
    else
        rm -f "$tmp"
    fi
}

apply_theme() {
    local mode flavor state_file current

    mode=$(detect_mode)
    if [ "$mode" = "light" ]; then
        flavor="latte"
    else
        flavor="mocha"
    fi

    # glow runs before the gate below on purpose: a missing or empty glow config
    # must heal even when the flavor is unchanged. It is idempotent, so running
    # it every time is cheap.
    sync_glow "$flavor" "$(glow_config_path)"

    # Gate so we don't re-apply needlessly. The state file keeps this correct when
    # triggered by the Omarchy theme-set hook, which has no attached client/server.
    # But a fresh tmux server reloads the hardcoded @catppuccin_flavor default from
    # tmux.conf, which the cache can't see — so when a server is running we also
    # reconcile against its live flavor and re-apply if it has drifted.
    state_file="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-theme/flavor"
    current=""
    [ -f "$state_file" ] && current=$(cat "$state_file")
    if [ "$current" = "$flavor" ]; then
        if tmux info &>/dev/null; then
            [ "$(tmux show-option -gqv @catppuccin_flavor)" = "$flavor" ] && return 0
        else
            return 0
        fi
    fi

    # --- tmux (only when a server is running) ---
    if tmux info &>/dev/null; then
        # Unset all catppuccin-generated options so the -o flag doesn't skip them.
        # This covers @thm_* (palette), @_ctp_* (internals), @catppuccin_status_*
        # (compiled modules), and @catppuccin_*_color (module accent colors).
        #
        # EXCEPT @catppuccin_window_(current_)number_color: these hold our custom
        # Claude-state formulas (set in tmux.conf, reference @thm_* live so they
        # still track the flavor). Catppuccin bakes them into window-status-format
        # at load via set -ogq, so if we unset them here the plugin re-creates them
        # at its stock defaults and the Claude window-number indicator is lost on
        # every flavor switch (it only survived on the boot flavor, mocha).
        tmux show-options -g \
            | awk '/^@(thm_|_ctp_|catppuccin_status_|catppuccin_[a-z_]+_color )/ \
                   && $1 !~ /^@catppuccin_window_(current_)?number_color$/ {print $1}' \
            | while read -r opt; do
                tmux set -gu "$opt"
            done

        tmux set -g @catppuccin_flavor "$flavor"
        bash ~/.tmux/plugins/tmux/catppuccin.tmux
        tmux source ~/.tmux/scripts/status.conf
        # Re-run plugin scripts to replace #{battery_percentage} etc. with #(script) calls
        bash ~/.tmux/plugins/tmux-battery/battery.tmux
        bash ~/.tmux/plugins/tmux-cpu/cpu.tmux
    fi

    # --- starship ---
    starship_config="$HOME/.config/starship.toml"
    starship_source="$HOME/.config/starship-${flavor}.toml"
    if [ -f "$starship_source" ]; then
        ln -sf "$starship_source" "$starship_config"
    fi

    # --- lsd ---
    lsd_theme="$HOME/.config/lsd/themes/catppuccin-${flavor}/colors.yaml"
    if [ -f "$lsd_theme" ]; then
        cp "$lsd_theme" "$HOME/.config/lsd/colors.yaml"
    fi

    # --- bat ---
    bat_config="$HOME/.config/bat/config"
    if [ -f "$bat_config" ]; then
        # Capitalize first letter: mocha -> Mocha, latte -> Latte
        bat_flavor="$(echo "$flavor" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')"
        sed_inplace "s/--theme=\"Catppuccin .*\"/--theme=\"Catppuccin ${bat_flavor}\"/" "$bat_config"
    fi

    # --- claude code: one stable custom theme ("catppuccin"). Claude Code
    # live-reloads a running session when the SELECTED theme file's content
    # changes but its name stays the same; a theme-key change in
    # settings.json only reaches new sessions. So: copy the active flavor's
    # palette onto the stable slug with the name pinned, and point
    # settings.json at it once. ---
    claude_flavor="$HOME/.claude/themes/catppuccin-${flavor}.json"
    claude_theme="$HOME/.claude/themes/catppuccin.json"
    if [ -f "$claude_flavor" ] && command -v jq &>/dev/null; then
        claude_tmp=$(tmp_beside "$claude_theme")
        if jq '.name = "Catppuccin"' "$claude_flavor" > "$claude_tmp" 2>/dev/null; then
            mv "$claude_tmp" "$claude_theme"
        else
            rm -f "$claude_tmp"
        fi
    fi
    claude_settings="$HOME/.claude/settings.json"
    if [ -f "$claude_settings" ] && command -v jq &>/dev/null; then
        # mktemp keeps the copy private (0600): settings can hold credentials.
        claude_tmp=$(mktemp "$claude_settings.dotfiles-tmp.XXXXXX")
        if jq --arg theme "custom:catppuccin" '.theme = $theme' "$claude_settings" >"$claude_tmp" 2>/dev/null; then
            mv "$claude_tmp" "$claude_settings"
        else
            rm -f "$claude_tmp"
        fi
    fi

    # --- television (random accent; skipped on Linux, not installed there) ---
    if [ "$(uname -s)" != "Linux" ]; then
        tv_config="$HOME/.config/television/config.toml"
        if [ -f "$tv_config" ]; then
            accents=(blue flamingo green lavender maroon mauve peach pink red rosewater sapphire sky teal yellow)
            accent="${accents[$((RANDOM % ${#accents[@]}))]}"
            sed_inplace "s/theme = \"catppuccin-[a-z]*-[a-z]*\"/theme = \"catppuccin-${flavor}-${accent}\"/" "$tv_config"
        fi
    fi

    # --- btop (macOS only; skipped on Linux where Omarchy manages the theme) ---
    if [ "$(uname -s)" = "Darwin" ] && command -v btop &>/dev/null; then
        btop_theme_dir="$HOME/.config/btop/themes"
        btop_theme_file="${btop_theme_dir}/catppuccin-${flavor}.theme"
        btop_link="${btop_theme_dir}/current.theme"
        if [ -f "$btop_theme_file" ]; then
            ln -sf "$btop_theme_file" "$btop_link"
        fi
    fi

    # Persist the applied flavor for the next run's gate.
    mkdir -p "$(dirname "$state_file")"
    echo "$flavor" > "$state_file"
}

# Run only when executed directly (sourcing for tests must have no side effects).
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    apply_theme
fi
