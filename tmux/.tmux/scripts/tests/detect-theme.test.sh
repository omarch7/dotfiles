#!/usr/bin/env bash
# Tests for detect-theme.sh's detect_mode and for hubs running at the same time
# (several shells drawing their first prompt). Sourcing the script has no side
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

# --- several hubs at once ---
# Each hub is its own bash process, as in real use. Stubbed tools sleep to force
# the bad interleaving: the second hub starts writing between the first one's
# write and its rename.
hub="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/detect-theme.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
in_hub() {
    env -u TMUX HOME="$tmp" XDG_CACHE_HOME="$tmp/.cache" DOTFILES_THEME_MODE=light \
        bash -c 'source "$1"; tmux() { return 1; }; eval "$2"' _ "$hub" "$1"
}

cfg="$tmp/config"
printf 'theme mocha\nkeep me\n' > "$cfg"
in_hub 'sed() { command sed "$@"; sleep 0.4; }; sed_inplace s/mocha/latte/ "$HOME/config"' 2>/dev/null &
sleep 0.15
in_hub 'sed() { sleep 0.6; command sed "$@"; }; sed_inplace s/mocha/latte/ "$HOME/config"' 2>/dev/null &
wait
check "two hubs editing one config: nothing lost" "$(cat "$cfg")" "$(printf 'theme latte\nkeep me')"

# The first hub looks at the config, then the second one adds the style line
# before the first one gets to write.
printf 'width: 80\n' > "$cfg"
in_hub 'tail() { sleep 0.4; command tail "$@"; }; awk() { sleep 0.4; command awk "$@"; }
        sync_glow latte "$HOME/config"' &
sleep 0.15
in_hub 'sync_glow latte "$HOME/config"' &
wait
check "two hubs adding glow's style: one style line" "$(grep -c '^style:' "$cfg")" 1
check "two hubs adding glow's style: other keys kept" "$(grep -c '^width: 80$' "$cfg")" 1

if command -v jq >/dev/null; then
    mkdir -p "$tmp/.claude/themes"
    echo '{"name":"latte"}' > "$tmp/.claude/themes/catppuccin-latte.json"
    echo '{"keep":"me"}' > "$tmp/.claude/settings.json"
    in_hub 'jq() { command jq "$@"; local rc=$?; sleep 0.4; return $rc; }; apply_theme' 2>/dev/null &
    first=$!
    sleep 0.15
    in_hub 'jq() { sleep 1.5; command jq "$@"; }; apply_theme' 2>/dev/null &
    wait "$first"
    check "claude theme is whole while another hub writes it" \
        "$(jq -r .name "$tmp/.claude/themes/catppuccin.json")" "Catppuccin"
    wait

    # A rename is only atomic within a filesystem; from $TMPDIR it can be a copy,
    # and a hub reading settings.json halfway through it writes back an empty file.
    rm -rf "$tmp/.cache"
    in_hub 'mv() { [ "$(dirname "$1")" = "$(dirname "$2")" ] || echo "$2" >> "$HOME/crossed"
                   command mv "$@"; }; apply_theme'
    check "files are only replaced from their own directory" "$(cat "$tmp/crossed" 2>/dev/null)" ""
    check "claude settings: other keys kept" "$(jq -r .keep "$tmp/.claude/settings.json")" "me"
fi

[ "$fails" -eq 0 ]
