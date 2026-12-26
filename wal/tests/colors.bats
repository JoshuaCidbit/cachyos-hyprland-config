#!/usr/bin/env bats

setup() {
    WAL_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    FIXTURES="$BATS_TEST_DIRNAME/fixtures"
    TEST_HOME="$(mktemp -d "${TMPDIR:-/tmp}/wal-colors-bats.XXXXXX")"
    export TEST_HOME WAL_ROOT FIXTURES

    export HOME="$TEST_HOME/home"
    mkdir -p "$HOME/.cache/wal" "$HOME/.cache/quickshell" \
        "$HOME/.config/wal/scripts" "$HOME/.config/btop/themes" \
        "$HOME/.config/cava"

    # Fake binaries prevent any real notification/process/SDDM side effects.
    export PATH="$FIXTURES/picker/bin:$PATH"
    export FAKE_HYPRCTL_LOG="$TEST_HOME/hyprctl.log"
    export FAKE_SUDO_LOG="$TEST_HOME/sudo.log"
    export FAKE_PKILL_LOG="$TEST_HOME/pkill.log"

    export LUCID_PALETTE="$TEST_HOME/missing-lucid.json"
    export WAL_COLORS_JSON="$TEST_HOME/missing-wal.json"
    export WAL_COLORS="$TEST_HOME/missing-colors.sh"
    export CURRENT_THEME_FILE="$HOME/.cache/current_theme"
    export GAMEMODE_LOCK="$TEST_HOME/gamemode.lock"
    export FULLSCREEN_LOCK="$TEST_HOME/fullscreen.lock"
    export LUCID_GAMEMODE_MARKER="$TEST_HOME/lucid-gamemode"
    export WALLPAPER_LOCK="$TEST_HOME/wallpaper.lock"
    export WAL_WATCHER_LOCK="$TEST_HOME/watcher.lock"
    export WAL_WATCHER_READY="$TEST_HOME/watcher.lock.ready"
    export SKIP_WAL=false

    # shellcheck disable=SC1091
    source "$WAL_ROOT/lib/colors.sh"
}

teardown() {
    rm -rf "$TEST_HOME"
}

assert_var() {
    local name="$1" expected="$2" actual="${!1}"
    if [[ "$actual" != "$expected" ]]; then
        echo "$name: expected [$expected], got [$actual]" >&2
        return 1
    fi
}

assert_file_contains() {
    local file="$1" needle="$2"
    if [[ ! -f "$file" ]]; then
        echo "missing file: $file" >&2
        return 1
    fi
    if ! grep -qF -- "$needle" "$file"; then
        echo "missing [$needle] in $file" >&2
        return 1
    fi
}

@test "load_wal_colors loads Material roles and ANSI slots from Lucid JSON" {
    export LUCID_PALETTE="$FIXTURES/colors/lucid-palette.json"
    load_wal_colors

    assert_var THEME_SURFACE "#101112"
    assert_var THEME_SURFACE_CONTAINER "#202122"
    assert_var THEME_ON_SURFACE "#e0e1e2"
    assert_var THEME_ON_SURFACE_VARIANT "#b0b1b2"
    assert_var THEME_PRIMARY "#3050f0"
    assert_var THEME_PRIMARY_CONTAINER "#4050a0"
    assert_var THEME_ON_PRIMARY_CONTAINER "#f0f0f1"
    assert_var THEME_OUTLINE_VARIANT "#707172"

    assert_var background "#101112"
    assert_var foreground "#e0e1e2"
    assert_var color0 "#101112"
    assert_var color1 "#3050f0"
    assert_var color2 "#707172"
    assert_var color3 "#3050f0"
    assert_var color4 "#3050f0"
    assert_var color5 "#80a020"
    assert_var color6 "#c04090"
    assert_var color7 "#e0e1e2"
    assert_var color8 "#707172"
    assert_var color9 "#d03030"
    assert_var color10 "#c04090"
    assert_var color11 "#3050f0"
    assert_var color12 "#80a020"
    assert_var color13 "#c04090"
    assert_var color14 "#3050f0"
    assert_var color15 "#e0e1e2"
}

@test "_palette_from_lucid supports aliases and falls back on optional or invalid fields" {
    export LUCID_PALETTE="$FIXTURES/colors/lucid-aliases.json"
    load_wal_colors

    assert_var THEME_SURFACE "#111213"
    assert_var THEME_SURFACE_CONTAINER "#212223"
    assert_var THEME_ON_SURFACE "#e1e2e3"
    assert_var THEME_ON_SURFACE_VARIANT "#e1e2e3"
    assert_var THEME_PRIMARY "#3142f3"
    assert_var THEME_PRIMARY_CONTAINER "#3142f3"
    assert_var THEME_ON_PRIMARY_CONTAINER "#f1f2f4"
    assert_var THEME_OUTLINE_VARIANT "#717273"
    assert_var color5 "#3142f3"
    assert_var color6 "#3142f3"
    assert_var color9 "#3142f3"
}

@test "_palette_from_wal_json maps pywalfox colors into roles and ANSI slots" {
    export WAL_COLORS_JSON="$FIXTURES/colors/wal-palette.json"
    load_wal_colors

    assert_var THEME_SURFACE "#101010"
    assert_var THEME_SURFACE_CONTAINER "#202020"
    assert_var THEME_ON_SURFACE "#f0f0f0"
    assert_var THEME_ON_SURFACE_VARIANT "#d0d0d0"
    assert_var THEME_PRIMARY "#1010a0"
    assert_var THEME_PRIMARY_CONTAINER "#a010a0"
    assert_var THEME_ON_PRIMARY_CONTAINER "#d0d0d0"
    assert_var THEME_OUTLINE_VARIANT "#808080"

    assert_var background "#101010"
    assert_var foreground "#f0f0f0"
    assert_var color0 "#101010"
    assert_var color1 "#1010a0"
    assert_var color2 "#808080"
    assert_var color3 "#1010a0"
    assert_var color4 "#1010a0"
    assert_var color5 "#a0a010"
    assert_var color6 "#20a010"
    assert_var color7 "#f0f0f0"
    assert_var color8 "#808080"
    assert_var color9 "#a01010"
    assert_var color10 "#20a010"
    assert_var color11 "#1010a0"
    assert_var color12 "#a0a010"
    assert_var color13 "#20a010"
    assert_var color14 "#1010a0"
    assert_var color15 "#f0f0f0"
}

@test "_palette_from_wal_json fills missing fields from the available slots" {
    export WAL_COLORS_JSON="$FIXTURES/colors/wal-fallbacks.json"
    load_wal_colors

    assert_var THEME_SURFACE "#202122"
    assert_var THEME_SURFACE_CONTAINER "#202122"
    assert_var THEME_ON_SURFACE "#e7e7e7"
    assert_var THEME_ON_SURFACE_VARIANT "#e7e7e7"
    assert_var THEME_PRIMARY "#102030"
    assert_var THEME_PRIMARY_CONTAINER "#102030"
    assert_var THEME_ON_PRIMARY_CONTAINER "#e7e7e7"
    assert_var THEME_OUTLINE_VARIANT "#e7e7e7"
    assert_var color5 "#102030"
    assert_var color6 "#102030"
    assert_var color9 "#a01010"
}

@test "_palette_from_wal_sh preserves pywal slots and derives roles" {
    export WAL_COLORS="$FIXTURES/colors/colors.sh"
    load_wal_colors

    assert_var THEME_SURFACE "#111213"
    assert_var THEME_SURFACE_CONTAINER "#111213"
    assert_var THEME_ON_SURFACE "#e1e2e3"
    assert_var THEME_ON_SURFACE_VARIANT "#e1e2e3"
    assert_var THEME_PRIMARY "#223344"
    assert_var THEME_PRIMARY_CONTAINER "#445566"
    assert_var THEME_ON_PRIMARY_CONTAINER "#e1e2e3"
    assert_var THEME_OUTLINE_VARIANT "#334455"
    assert_var background "#0a0b0c"
    assert_var foreground "#fafbfc"

    assert_var color0 "#111213"
    assert_var color1 "#223344"
    assert_var color2 "#334455"
    assert_var color3 "#445566"
    assert_var color4 "#556677"
    assert_var color5 "#667788"
    assert_var color6 "#778899"
    assert_var color7 "#e1e2e3"
    assert_var color8 "#8899aa"
    assert_var color9 "#99aabb"
    assert_var color10 "#aabbcc"
    assert_var color11 "#bbccdd"
    assert_var color12 "#ccddee"
    assert_var color13 "#ddeeff"
    assert_var color14 "#eeff00"
    assert_var color15 "#ff0011"
}

@test "_palette_from_wal_sh falls back when optional slots are missing or invalid" {
    export WAL_COLORS="$FIXTURES/colors/colors-minimal.sh"
    load_wal_colors

    assert_var THEME_SURFACE "#111213"
    assert_var THEME_SURFACE_CONTAINER "#111213"
    assert_var THEME_ON_SURFACE "#e1e2e3"
    assert_var THEME_ON_SURFACE_VARIANT "#e1e2e3"
    assert_var THEME_PRIMARY "#223344"
    assert_var THEME_PRIMARY_CONTAINER "#223344"
    assert_var THEME_ON_PRIMARY_CONTAINER "#e1e2e3"
    assert_var THEME_OUTLINE_VARIANT "#111213"
    assert_var background "#111213"
    assert_var foreground "#e1e2e3"
}

@test "load_wal_colors uses the Catppuccin fallback when every source is unavailable" {
    export WAL_COLORS="$FIXTURES/colors/colors-invalid.sh"
    load_wal_colors

    assert_var THEME_SURFACE "#11111b"
    assert_var THEME_SURFACE_CONTAINER "#11111b"
    assert_var THEME_ON_SURFACE "#cdd6f4"
    assert_var THEME_ON_SURFACE_VARIANT "#cdd6f4"
    assert_var THEME_PRIMARY "#89b4fa"
    assert_var THEME_PRIMARY_CONTAINER "#f9e2af"
    assert_var THEME_ON_PRIMARY_CONTAINER "#cdd6f4"
    assert_var THEME_OUTLINE_VARIANT "#cdd6f4"
    assert_var background "#11111b"
    assert_var foreground "#cdd6f4"
    assert_var color6 "#94e2d5"
    assert_var color9 "#f38ba8"
    assert_var color15 "#cba6f7"
}

@test "load_wal_colors resolves sources in priority order" {
    export LUCID_PALETTE="$FIXTURES/colors/lucid-palette.json"
    export WAL_COLORS_JSON="$FIXTURES/colors/wal-palette.json"
    export WAL_COLORS="$FIXTURES/colors/colors.sh"

    load_wal_colors
    assert_var THEME_PRIMARY "#3050f0"

    export LUCID_PALETTE="$TEST_HOME/missing-lucid.json"
    load_wal_colors
    assert_var THEME_PRIMARY "#1010a0"

    export WAL_COLORS_JSON="$TEST_HOME/missing-wal.json"
    load_wal_colors
    assert_var THEME_PRIMARY "#223344"
}

@test "load_wal_colors reads the default HOME paths when env overrides are unset" {
    unset LUCID_PALETTE WAL_COLORS_JSON WAL_COLORS
    cp "$FIXTURES/colors/lucid-palette.json" "$HOME/.cache/quickshell/matugen.json"

    load_wal_colors
    assert_var THEME_SURFACE "#101112"
    assert_var THEME_PRIMARY "#3050f0"
}

@test "_palette_hex accepts only #RRGGBB values" {
    _palette_hex "#012345"
    _palette_hex "#abcdef"
    _palette_hex "#ABCDEF"
    _palette_hex "#a1B2c3"

    local invalid
    for invalid in "" "abc" "#abc" "abcdef" "#1234567" "#12345g"; do
        if _palette_hex "$invalid"; then
            echo "unexpected valid hex: [$invalid]" >&2
            return 1
        fi
    done
}

@test "_palette_apply_material rejects invalid required colors" {
    if _palette_apply_material "#111111" "#222222" "bad" "#333333" "#444444"; then
        echo "expected failure for invalid on_surface" >&2
        return 1
    fi
    if _palette_apply_material "bad" "#222222" "#333333" "#444444" "#555555"; then
        echo "expected failure for invalid surface" >&2
        return 1
    fi
    if _palette_apply_material "#111111" "#222222" "#333333" "#444444" "bad"; then
        echo "expected failure for invalid primary" >&2
        return 1
    fi
}

@test "_palette_apply_material fills every optional role and slot with fallbacks" {
    _palette_apply_material "#111111" "bad" "#eeeeee" "bad" "#445566" \
        "bad" "bad" "bad" "bad" "bad" "bad"

    assert_var THEME_SURFACE "#111111"
    assert_var THEME_SURFACE_CONTAINER "#111111"
    assert_var THEME_ON_SURFACE "#eeeeee"
    assert_var THEME_ON_SURFACE_VARIANT "#eeeeee"
    assert_var THEME_PRIMARY "#445566"
    assert_var THEME_PRIMARY_CONTAINER "#445566"
    assert_var THEME_ON_PRIMARY_CONTAINER "#eeeeee"
    assert_var THEME_OUTLINE_VARIANT "#111111"
    assert_var background "#111111"
    assert_var foreground "#eeeeee"
    assert_var color1 "#445566"
    assert_var color2 "#111111"
    assert_var color5 "#445566"
    assert_var color6 "#445566"
    assert_var color9 "#445566"
    assert_var color15 "#eeeeee"
}

@test "palette parsers fail cleanly on missing or malformed files" {
    export LUCID_PALETTE="$FIXTURES/colors/malformed.json"
    export WAL_COLORS_JSON="$FIXTURES/colors/malformed.json"

    if _palette_from_lucid "$TEST_HOME/missing.json"; then
        echo "missing Lucid JSON should fail" >&2
        return 1
    fi
    if _palette_from_lucid "$LUCID_PALETTE"; then
        echo "malformed Lucid JSON should fail" >&2
        return 1
    fi
    if _palette_from_wal_json "$WAL_COLORS_JSON"; then
        echo "malformed wal JSON should fail" >&2
        return 1
    fi
    if _palette_from_wal_sh "$TEST_HOME/missing.sh"; then
        echo "missing colors.sh should fail" >&2
        return 1
    fi
    if _palette_from_wal_sh "$FIXTURES/colors/colors-invalid.sh"; then
        echo "colors.sh with invalid color0 should fail" >&2
        return 1
    fi
}

@test "apply_wal_extras only dispatches extras for theme pywal and when WAL is enabled" {
    local log="$TEST_HOME/extras.log"
    _apply_terminals() { echo terminals >> "$log"; }
    _apply_hyprland() { echo hyprland >> "$log"; }
    _apply_kitty() { echo kitty >> "$log"; }
    _apply_btop() { echo btop >> "$log"; }
    _apply_cava() { echo cava >> "$log"; }
    _apply_sddm() { echo sddm >> "$log"; }

    echo matugen > "$CURRENT_THEME_FILE"
    apply_wal_extras
    [[ ! -e "$log" ]]

    echo pywal > "$CURRENT_THEME_FILE"
    export SKIP_WAL=true
    apply_wal_extras
    [[ ! -e "$log" ]]

    export SKIP_WAL=false
    apply_wal_extras
    local expected
    expected=$'terminals\nhyprland\nkitty\nbtop\ncava\nsddm'
    [[ "$(cat "$log")" == "$expected" ]]
}

@test "_apply_terminals installs foot and fuzzel pywal snippets" {
    cp "$FIXTURES/colors/colors-foot-dark.ini" "$HOME/.cache/wal/colors-foot-dark.ini"
    cp "$FIXTURES/colors/colors-fuzzel.ini" "$HOME/.cache/wal/colors-fuzzel.ini"

    _apply_terminals

    cmp -s "$FIXTURES/colors/colors-foot-dark.ini" "$HOME/.config/foot/colors-pywal.ini"
    cmp -s "$FIXTURES/colors/colors-fuzzel.ini" "$HOME/.config/fuzzel/colors-pywal.ini"
}

@test "_apply_btop symlinks its palette and _apply_cava copies its config" {
    cp "$FIXTURES/colors/colors-btop.theme" "$HOME/.cache/wal/colors-btop.theme"
    cp "$FIXTURES/colors/colors-cava.ini" "$HOME/.cache/wal/colors-cava.ini"

    _apply_btop
    _apply_cava

    [[ -L "$HOME/.config/btop/themes/pywal.theme" ]]
    [[ "$(readlink -f "$HOME/.config/btop/themes/pywal.theme")" == "$HOME/.cache/wal/colors-btop.theme" ]]
    cmp -s "$FIXTURES/colors/colors-cava.ini" "$HOME/.config/cava/config"
    assert_file_contains "$FAKE_PKILL_LOG" "-SIGUSR2"
    assert_file_contains "$FAKE_PKILL_LOG" "-SIGUSR1"
}

@test "_apply_hyprland reloads only when the converter succeeds and GameMode is off" {
    cp "$FIXTURES/colors/wal-to-hyprland.py" "$HOME/.config/wal/scripts/wal-to-hyprland.py"

    _apply_hyprland
    assert_file_contains "$FAKE_HYPRCTL_LOG" "reload"

    rm -f "$FAKE_HYPRCTL_LOG"
    touch "$LUCID_GAMEMODE_MARKER"
    _apply_hyprland
    [[ ! -e "$FAKE_HYPRCTL_LOG" ]]

    rm -f "$LUCID_GAMEMODE_MARKER" "$HOME/.config/wal/scripts/wal-to-hyprland.py"
    _apply_hyprland
    [[ ! -e "$FAKE_HYPRCTL_LOG" ]]
}

@test "_apply_sddm renders the template and copies the Lucid current wallpaper" {
    cp "$FIXTURES/colors/sddm_theme.conf.tpl" "$HOME/.cache/wal/sddm_theme.conf.tpl"
    cp "$FIXTURES/colors/wal-palette.json" "$HOME/.cache/wal/colors.json"
    export WAL_COLORS_JSON="$HOME/.cache/wal/colors.json"

    cp "$FIXTURES/colors/wallpaper.jpg" "$TEST_HOME/current.jpg"
    printf '%s\n' "$TEST_HOME/current.jpg" > "$HOME/.cache/current_wallpaper"

    _apply_sddm

    local conf="$HOME/.cache/wal/sddm_theme.conf"
    assert_file_contains "$conf" "primary=#1010a0"
    assert_file_contains "$conf" "accent=#20a010"
    assert_file_contains "$conf" "background=#101010"
    assert_file_contains "$conf" "text=#f0f0f0"
    cmp -s "$TEST_HOME/current.jpg" "$HOME/.cache/wal/sddm_background.jpg"
    [[ -z "$(find "$HOME/.cache/wal" -maxdepth 1 -name '.sddm_theme.*' -print -quit)" ]]
}

@test "_apply_sddm falls back to the wal history wallpaper when Lucid state is unavailable" {
    cp "$FIXTURES/colors/sddm_theme.conf.tpl" "$HOME/.cache/wal/sddm_theme.conf.tpl"
    cp "$FIXTURES/colors/wal-palette.json" "$HOME/.cache/wal/colors.json"
    export WAL_COLORS_JSON="$HOME/.cache/wal/colors.json"

    printf 'history-wallpaper-bytes\n' > "$TEST_HOME/history.jpg"
    printf '%s\n' "$TEST_HOME/history.jpg" > "$HOME/.cache/wal/wal"

    _apply_sddm

    cmp -s "$TEST_HOME/history.jpg" "$HOME/.cache/wal/sddm_background.jpg"
}

@test "_apply_sddm is a no-op when the SDDM template is absent" {
    cp "$FIXTURES/colors/wal-palette.json" "$HOME/.cache/wal/colors.json"
    export WAL_COLORS_JSON="$HOME/.cache/wal/colors.json"
    cp "$FIXTURES/colors/wallpaper.jpg" "$TEST_HOME/current.jpg"
    printf '%s\n' "$TEST_HOME/current.jpg" > "$HOME/.cache/current_wallpaper"

    _apply_sddm

    [[ ! -e "$HOME/.cache/wal/sddm_theme.conf" ]]
    [[ ! -e "$HOME/.cache/wal/sddm_background.jpg" ]]
}
