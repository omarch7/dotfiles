#!/usr/bin/env zsh
# Tests for rex-theme.zsh. Run: zsh zsh/.config/zsh/tests/rex-theme.test.zsh

here=${0:A:h}
hook=$here/../rex-theme.zsh

unset TERM_PROGRAM
source $hook

fails=0
check() {
    local name=$1 got=$2 want=$3
    if [[ $got == $want ]]; then
        print "ok   $name"
    else
        print -r -- "FAIL $name: got ${(q+)got}, want ${(q+)want}"
        (( fails++ ))
    fi
}

# --- parser ---
check "997;1 is dark" "$(_rex_theme_parse $'\e[?997;1n')" dark
check "997;2 is light" "$(_rex_theme_parse $'\e[?997;2n')" light
check "osc11 latte base is light" "$(_rex_theme_parse $'\e]11;rgb:eff1/f5f5/f9f9\e\\')" light
check "osc11 mocha base is dark (BEL)" "$(_rex_theme_parse $'\e]11;rgb:1e1e/1e1e/2e2e\a')" dark
check "osc11 2-digit channels" "$(_rex_theme_parse $'\e]11;rgb:ef/f1/f5\a')" light
check "garbage is empty" "$(_rex_theme_parse garbage)" ""
check "empty is empty" "$(_rex_theme_parse '')" ""

# --- precmd ---
tmp=$(mktemp -d)
trap 'rm -rf $tmp' EXIT
export XDG_CACHE_HOME=$tmp/cache
REX_THEME_HUB=$tmp/hub
print -r -- '#!/bin/sh
echo "$DOTFILES_THEME_MODE" >> "'$tmp'/hub.calls"' > $REX_THEME_HUB
chmod +x $REX_THEME_HUB

_rex_theme_query() { print light }
_rex_theme_precmd
check "no cache: hub called with light" "$(cat $tmp/hub.calls 2>/dev/null)" light

rm -f $tmp/hub.calls
mkdir -p $XDG_CACHE_HOME/dotfiles-theme
print latte > $XDG_CACHE_HOME/dotfiles-theme/flavor
_rex_theme_precmd
check "cache matches: hub not called" "$(cat $tmp/hub.calls 2>/dev/null)" ""

_rex_theme_query() { print dark }
_rex_theme_precmd
check "cache differs: hub called with dark" "$(cat $tmp/hub.calls 2>/dev/null)" dark

rm -f $tmp/hub.calls
rm -f $XDG_CACHE_HOME/dotfiles-theme/flavor
_rex_theme_query() { }
_rex_theme_precmd
check "no reply: hub not called" "$(cat $tmp/hub.calls 2>/dev/null)" ""

# --- registration ---
TERM_PROGRAM=rex zsh -c "source ${(q)hook}; (( \${precmd_functions[(I)_rex_theme_precmd]} ))"
check "non-interactive shell registers no hook" "$?" 1

TERM_PROGRAM=rex zsh -i -c "source ${(q)hook}; (( \${precmd_functions[(I)_rex_theme_precmd]} ))" </dev/null >/dev/null 2>&1
check "no tty on stdin registers no hook" "$?" 1

(( fails == 0 ))
