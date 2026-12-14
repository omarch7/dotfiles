#!/usr/bin/env bash
# Tests for glow syncing in detect-theme.sh. glow's style line must follow the
# flavor on every run, whether the config is missing, empty, stale, or current,
# and must still switch when the flavor flips. Runs on any OS. HOME and tmux are
# stubbed so nothing outside a temp dir is touched.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/detect-theme.sh"

fail=0
assert_eq() {
    if [ "$1" = "$2" ]; then
        echo "PASS: $3"
    else
        echo "FAIL: $3"
        echo "  expected: $(printf '%q' "$2")"
        echo "  got:      $(printf '%q' "$1")"
        fail=1
    fi
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp"
tmux() { return 1; }  # no tmux server: skip the tmux branch entirely

cfg="$tmp/glow.yml"
latte_line="style: \"$HOME/.config/glow/themes/catppuccin-latte.json\""
mocha_line="style: \"$HOME/.config/glow/themes/catppuccin-mocha.json\""

# 1. Empty config (the bug we hit) gets the flavor's style line
: > "$cfg"
sync_glow latte "$cfg"
assert_eq "$(cat "$cfg")" "$latte_line" "empty config -> latte style line"

# 2. Missing config is created with the style line
rm -f "$cfg"
sync_glow mocha "$cfg"
assert_eq "$(cat "$cfg")" "$mocha_line" "missing config -> created with mocha style line"

# 3. Existing style is swapped; other keys survive untouched
printf 'width: 140\n%s\npager: true\n' "$mocha_line" > "$cfg"
sync_glow latte "$cfg"
assert_eq "$(cat "$cfg")" "$(printf 'width: 140\n%s\npager: true' "$latte_line")" \
    "stale style swapped to latte, other keys preserved"

# 4. No style key at all: appended, other keys kept
printf 'width: 140\n' > "$cfg"
sync_glow latte "$cfg"
assert_eq "$(cat "$cfg")" "$(printf 'width: 140\n%s' "$latte_line")" "no style key -> appended"

# 5. Last line without newline must not fuse with the appended style line
printf 'width: 140' > "$cfg"
sync_glow latte "$cfg"
assert_eq "$(cat "$cfg")" "$(printf 'width: 140\n%s' "$latte_line")" "no trailing newline -> still separate lines"

# 6. Idempotent: a second sync with the same flavor changes nothing
before=$(cksum < "$cfg")
sync_glow latte "$cfg"
assert_eq "$(cksum < "$cfg")" "$before" "re-sync with same flavor is a no-op"

# 7. Switching back and forth keeps exactly one style line
sync_glow mocha "$cfg"
sync_glow latte "$cfg"
sync_glow mocha "$cfg"
assert_eq "$(grep -c '^style:' "$cfg")" "1" "repeated switches leave exactly one style line"
assert_eq "$(grep '^style:' "$cfg")" "$mocha_line" "after switches the style is mocha"

# 8. glow_config_path picks the OS-specific location
if [ "$(uname -s)" = "Darwin" ]; then
    expected_path="$HOME/Library/Preferences/glow/glow.yml"
else
    expected_path="$HOME/.config/glow/glow.yml"
fi
assert_eq "$(glow_config_path)" "$expected_path" "glow_config_path matches this OS"

# 9. apply_theme end-to-end: the live bug. Gate already says latte and the
#    config is empty; apply_theme must still write the style line.
mkdir -p "$HOME/.cache/dotfiles-theme"
echo latte > "$HOME/.cache/dotfiles-theme/flavor"
live_cfg="$(glow_config_path)"
mkdir -p "$(dirname "$live_cfg")"
: > "$live_cfg"
detect_mode() { echo light; }
apply_theme
assert_eq "$(cat "$live_cfg")" "$latte_line" "gate-matched run still heals empty glow config"

# 10. apply_theme switches flavor when mode flips (gate must not block it)
detect_mode() { echo dark; }
apply_theme
assert_eq "$(cat "$live_cfg")" "$mocha_line" "dark mode switches glow config to mocha"

detect_mode() { echo light; }
apply_theme
assert_eq "$(cat "$live_cfg")" "$latte_line" "light mode switches glow config back to latte"

exit $fail
