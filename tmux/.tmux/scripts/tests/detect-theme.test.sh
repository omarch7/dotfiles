#!/usr/bin/env bash
# Tests for detect-theme.sh's detect_mode. Sourcing the script has no side
# effects (apply_theme only runs when it is executed directly).
# Run: bash tmux/.tmux/scripts/tests/detect-theme.test.sh

# shellcheck source=../detect-theme.sh
source "$(dirname "${BASH_SOURCE[0]}")/../detect-theme.sh"

fails=0
check() {
    local name="$1" got="$2" want="$3"
    if [ "$got" = "$want" ]; then
        echo "ok   $name"
    else
        echo "FAIL $name: got '$got', want '$want'"
        fails=$((fails + 1))
    fi
}

unset DOTFILES_THEME_MODE
native=$(detect_mode)

check "override light" "$(DOTFILES_THEME_MODE=light detect_mode)" "light"
check "override dark" "$(DOTFILES_THEME_MODE=dark detect_mode)" "dark"
check "bogus override falls through" "$(DOTFILES_THEME_MODE=bogus detect_mode)" "$native"

[ "$fails" -eq 0 ]
