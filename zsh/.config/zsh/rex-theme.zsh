# Rex theme sync: inside Rex on a headless box, follow the Rex client's
# light/dark appearance. Before each prompt, ask the terminal for its color
# scheme, and when it differs from the last applied flavor, run the theme hub
# (detect-theme.sh) with that mode forced.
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

# Ask the terminal for its color scheme. Reads one char at a time and stops at
# the reply terminator, so keys typed ahead aren't swallowed past the reply.
# Rex answers CSI ? 996 n but not OSC 11, so only the former is sent.
_rex_theme_query() {
    local saved reply= c
    saved=$(stty -g </dev/tty 2>/dev/null) || return
    stty -echo -icanon </dev/tty 2>/dev/null
    printf '\e[?996n' >/dev/tty
    while read -rs -t 0.1 -k 1 c </dev/tty; do
        reply+=$c
        [[ $c == n ]] && break
        (( ${#reply} > 16 )) && break
    done
    stty $saved </dev/tty 2>/dev/null
    _rex_theme_parse "$reply"
}

_rex_theme_precmd() {
    local mode flavor state current=
    mode=$(_rex_theme_query)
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

if [[ $TERM_PROGRAM == rex && -o interactive && -t 0 ]]; then
    autoload -Uz add-zsh-hook
    add-zsh-hook precmd _rex_theme_precmd
fi
