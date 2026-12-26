# Prompt-driven theme sync, two sides of the same hub:
#
# - Rex (e.g. a headless box reached through Rex): follow the Rex client's
#   light/dark appearance. Before each prompt, ask the terminal for its color
#   scheme, and when it differs from the last applied flavor, run the theme
#   hub (detect-theme.sh) with that mode forced.
# - Omarchy machines, shells outside Rex: the desktop theme is picked by
#   hand, and a remote Rex session flips the machine-wide flavor to the
#   connecting device's appearance. Revert to the picked theme at the prompt
#   (first prompt syncs once; later prompts act when the flavor changed
#   underneath the shell).
#
# Source from ~/.zshrc:
#   [ -f ~/.config/zsh/rex-theme.zsh ] && source ~/.config/zsh/rex-theme.zsh

: ${REX_THEME_HUB:=$HOME/.tmux/scripts/detect-theme.sh}

# Map a terminal reply to light/dark. Prints nothing for anything else.
#   CSI ? 997 ; 1 n  -> dark,  CSI ? 997 ; 2 n -> light   (color-scheme report)
#   OSC 11 ; rgb:R/G/B (BEL or ST)  -> by luminance        (background color)
_rex_theme_parse() {
    local reply=$1
    case $reply in
        $'\e[?997;1n') print dark; return ;;
        $'\e[?997;2n') print light; return ;;
    esac
    if [[ $reply =~ $'^\e\\]11;rgb:([0-9a-fA-F]+)/([0-9a-fA-F]+)/([0-9a-fA-F]+)(\a|\e\\\\)$' ]]; then
        local -a ch=("${match[@]:0:3}")
        local c i v lum
        local -a rgb
        for c in $ch; do
            # Scale 1-4 hex digits to 0-255.
            v=$(( 16#$c ))
            (( v = v * 255 / (16 ** ${#c} - 1) ))
            rgb+=($v)
        done
        (( lum = 2126 * rgb[1] + 7152 * rgb[2] + 722 * rgb[3] ))
        if (( lum > 127 * 10000 )); then print light; else print dark; fi
    fi
}

# Ask the terminal for its color scheme; sets REPLY to light, dark, or empty.
# Runs in the current shell (no subshell) so print -z can reach the line editor.
#
# precmd fires right after a command exits, so keys typed during that command
# are still queued ahead of the reply. The scheme query is followed by DA1
# (CSI c), which every terminal answers, as an end marker: read until the DA1
# reply, pull the terminal's replies out, and hand everything else back to the
# line editor with print -z so no typed key is lost or run as a command.
# print -z can't submit a line, though, so when a full one (with its Enter) is
# already waiting, skip the query: zle runs the line, the next prompt asks.
# Rex also answers OSC 11, but the scheme report is enough, so only it is sent.
_rex_theme_query() {
    local in=${REX_THEME_TTY_IN:-/dev/tty} out=${REX_THEME_TTY_OUT:-/dev/tty}
    local buf= c fd t=1
    local -a ready
    REPLY=
    # The tty is still in canonical mode here, so it only polls as readable once
    # a whole line is queued.
    [[ $in == /dev/tty ]] && zmodload zsh/zselect 2>/dev/null &&
        zselect -t 0 -a ready -r 0 2>/dev/null && return
    { printf '\e[?996n\e[c' >$out } 2>/dev/null || return
    # Plain read -k reads the terminal in raw mode; with -u it would read in
    # canonical mode and wait for a newline. The fd is only for test input.
    local -a src=()
    if [[ $in != /dev/tty ]]; then
        { exec {fd}<$in } 2>/dev/null || return
        src=(-u $fd)
    fi
    while read -rs -t $t -k 1 $src c 2>/dev/null; do
        buf+=$c
        # DA1 ends the read as soon as it lands, so a generous wait costs nothing
        # with a terminal that answers; only a silent one waits it out. No size
        # cap: stopping short would leave the replies to be typed at the prompt.
        [[ $c == c && $buf =~ $'\e\\[\\?[0-9;]*c' ]] || continue
        [[ $buf =~ $'\e\\[\\?997;[12]n' ]] && break
        # DA1 without a scheme report: the terminal has none, or this answers the
        # program that just exited and ours is still coming. Wait briefly.
        t=0.2
    done
    [[ -n $fd ]] && exec {fd}<&-
    local rest=$buf mode=
    # Strip every reply, not just the first: the exited program may have left some
    # behind. The last scheme report is the current one.
    while [[ $rest =~ $'\e\\[\\?997;[12]n' ]]; do
        mode=$(_rex_theme_parse "$MATCH")
        rest=${rest/"$MATCH"/}
    done
    while [[ $rest =~ $'\e\\[\\?[0-9;]*c' ]]; do
        rest=${rest/"$MATCH"/}
    done
    [[ -n $rest ]] && print -rzn -- "$rest"
    REPLY=$mode
}

# Swallow a terminal reply that reaches the line editor: one that came after the
# query timed out, or after Ctrl-C cut it short. Bound to the replies' common
# prefix (CSI ?), which no key sends; reads on to the reply's final byte.
_rex_theme_drop_reply() {
    local c
    while read -rs -t 0.2 -k 1 c && [[ $c != [@-~] ]]; do :; done
}

_rex_theme_precmd() {
    local mode flavor state current=
    _rex_theme_query
    mode=$REPLY
    case $mode in
        light) flavor=latte ;;
        dark) flavor=mocha ;;
        *) return ;;
    esac
    state=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-theme/flavor
    [[ -r $state ]] && current=$(<$state)
    [[ $current == $flavor ]] && return
    DOTFILES_THEME_MODE=$mode $REX_THEME_HUB >/dev/null 2>&1
}

# Not inside Neovim's :terminal: it inherits TERM_PROGRAM, but Neovim answers the
# query from its own 'background', not from the Rex client's appearance.
if [[ $TERM_PROGRAM == rex && -z $NVIM && -o interactive && -t 0 ]]; then
    autoload -Uz add-zsh-hook
    add-zsh-hook precmd _rex_theme_precmd
    zle -N _rex_theme_drop_reply
    for _rex_theme_keymap in emacs viins vicmd; do
        bindkey -M $_rex_theme_keymap '\e[?' _rex_theme_drop_reply
    done
    unset _rex_theme_keymap
fi

# --- local auto-revert (Omarchy machines, shells outside Rex) ---
# The hub re-detects from the light.mode marker / gsettings when run without
# an override, so calling it puts the manually picked desktop theme back.
# The first prompt of a shell syncs once (covers a shell opened after a
# remote flip); later prompts only act when the state file changed
# underneath (a remote Rex session flipped the flavor), which is a read with
# no fork. Gated on ~/.config/omarchy so headless boxes and macOS/WSL stay
# untouched.

_omarchy_revert_seen=

_omarchy_revert_precmd() {
    local state=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-theme/flavor
    local current=
    [[ -r $state ]] && current=$(<$state)
    if [[ -z $_omarchy_revert_seen || $current != $_omarchy_revert_seen ]]; then
        $REX_THEME_HUB >/dev/null 2>&1
        # Re-read: the hub may have just reverted the flavor to the picked
        # theme, and that is what the next prompt should compare against.
        current=
        [[ -r $state ]] && current=$(<$state)
        _omarchy_revert_seen=$current
    fi
}

if [[ $TERM_PROGRAM != rex && -o interactive && -t 0 && -d $HOME/.config/omarchy ]]; then
    autoload -Uz add-zsh-hook
    add-zsh-hook precmd _omarchy_revert_precmd
fi
