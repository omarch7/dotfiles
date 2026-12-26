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
check "osc11 latte base is light" "$(_rex_theme_parse $'\e]11;rgb:efef/f1f1/f5f5\e\\')" light
check "osc11 mocha base is dark (BEL)" "$(_rex_theme_parse $'\e]11;rgb:1e1e/1e1e/2e2e\a')" dark
check "osc11 2-digit channels" "$(_rex_theme_parse $'\e]11;rgb:ef/f1/f5\a')" light
check "garbage is empty" "$(_rex_theme_parse garbage)" ""
check "empty is empty" "$(_rex_theme_parse '')" ""

# --- query: replies are pulled out of the input, everything else goes back ---
# A fake terminal: input bytes come from a file, queries go to /dev/null.
# Typed-back text is pushed with print -z; read -z pops it for checking.
fake_query() {
    local f=$(mktemp)
    print -rn -- "$1" > $f
    REPLY=junk
    REX_THEME_TTY_IN=$f REX_THEME_TTY_OUT=/dev/null _rex_theme_query
    qmode=$REPLY
    qpushed=
    read -rz qpushed 2>/dev/null
    rm -f $f
}
fake_query $'echo TYPED-nope\e[?997;1n\e[?62;22c'
check "typed ahead with n: mode still read" "$qmode" dark
check "typed ahead with n: keys handed back" "$qpushed" "echo TYPED-nope"
fake_query $'\e[?997;2n\e[?62;22c'
check "plain reply: light" "$qmode" light
check "plain reply: nothing handed back" "$qpushed" ""
fake_query $'ls\e[?62;22c'
check "no 997, only DA1: empty mode" "$qmode" ""
check "no 997, only DA1: keys handed back" "$qpushed" "ls"
fake_query ''
check "no reply at all: empty mode" "$qmode" ""
check "no reply at all: nothing handed back" "$qpushed" ""

fake_query $'rg \'a\\bb\\tc\'\e[?997;1n\e[?62;22c'
check "backslashes typed ahead: handed back as typed" "$qpushed" "rg 'a\\bb\\tc'"
fake_query $'\e[?62;22c\e[?997;2n\e[?62;22c'
check "stale DA1 first: mode still read" "$qmode" light
check "stale DA1 first: nothing handed back" "$qpushed" ""
fake_query $'\e[?997;1n\e[?997;2n\e[?62;22c'
check "stale scheme report first: the last one wins" "$qmode" light
check "stale scheme report first: nothing handed back" "$qpushed" ""

# --- precmd ---
tmp=$(mktemp -d)
trap 'rm -rf $tmp' EXIT
export XDG_CACHE_HOME=$tmp/cache
REX_THEME_HUB=$tmp/hub
print -r -- '#!/bin/sh
echo "$DOTFILES_THEME_MODE" >> "'$tmp'/hub.calls"' > $REX_THEME_HUB
chmod +x $REX_THEME_HUB

_rex_theme_query() { REPLY=light }
_rex_theme_precmd
check "no cache: hub called with light" "$(cat $tmp/hub.calls 2>/dev/null)" light

rm -f $tmp/hub.calls
mkdir -p $XDG_CACHE_HOME/dotfiles-theme
print latte > $XDG_CACHE_HOME/dotfiles-theme/flavor
_rex_theme_precmd
check "cache matches: hub not called" "$(cat $tmp/hub.calls 2>/dev/null)" ""

_rex_theme_query() { REPLY=dark }
_rex_theme_precmd
check "cache differs: hub called with dark" "$(cat $tmp/hub.calls 2>/dev/null)" dark

rm -f $tmp/hub.calls
rm -f $XDG_CACHE_HOME/dotfiles-theme/flavor
_rex_theme_query() { REPLY= }
_rex_theme_precmd
check "no reply: hub not called" "$(cat $tmp/hub.calls 2>/dev/null)" ""

# --- local auto-revert (Omarchy machines, shells outside Rex) ---
# The stub stands in for the hub: it records the call and applies the picked
# desktop flavor (mocha) to the state file, like the real hub would.
export XDG_CACHE_HOME=$tmp/cache2
REX_THEME_HUB=$tmp/hub-revert
print -r -- '#!/bin/sh
echo run >> "'$tmp'/hub-revert.calls"
mkdir -p "'$XDG_CACHE_HOME'/dotfiles-theme"
echo mocha > "'$XDG_CACHE_HOME'/dotfiles-theme/flavor"' > $REX_THEME_HUB
chmod +x $REX_THEME_HUB

_omarchy_revert_seen=
_omarchy_revert_precmd
check "revert: first prompt calls hub" "$(cat $tmp/hub-revert.calls 2>/dev/null)" run
check "revert: seen initialized to applied flavor" "$_omarchy_revert_seen" mocha

_omarchy_revert_precmd
check "revert: steady state does not call hub" "$(wc -l < $tmp/hub-revert.calls)" 1

# A remote Rex session flips the machine-wide flavor underneath the shell.
print latte > $XDG_CACHE_HOME/dotfiles-theme/flavor
_omarchy_revert_precmd
check "revert: external flip calls hub" "$(wc -l < $tmp/hub-revert.calls)" 2
check "revert: picked theme restored" "$(cat $XDG_CACHE_HOME/dotfiles-theme/flavor)" mocha

_omarchy_revert_precmd
check "revert: quiet after the revert" "$(wc -l < $tmp/hub-revert.calls)" 2

# --- registration ---
TERM_PROGRAM=rex zsh -c "source ${(q)hook}; (( \${precmd_functions[(I)_rex_theme_precmd]} ))"
check "non-interactive shell registers no hook" "$?" 1

TERM_PROGRAM=rex zsh -i -c "source ${(q)hook}; (( \${precmd_functions[(I)_rex_theme_precmd]} ))" </dev/null >/dev/null 2>&1
check "no tty on stdin registers no hook" "$?" 1

zsh -c "source ${(q)hook}; (( \${precmd_functions[(I)_omarchy_revert_precmd]} ))"
check "non-interactive shell registers no local revert hook" "$?" 1

zsh -i -c "source ${(q)hook}; (( \${precmd_functions[(I)_omarchy_revert_precmd]} ))" </dev/null >/dev/null 2>&1
check "no tty on stdin registers no local revert hook" "$?" 1

(( fails == 0 ))
