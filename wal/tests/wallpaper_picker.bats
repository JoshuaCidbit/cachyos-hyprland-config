#!/usr/bin/env bats

setup() {
    WAL_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    FIXTURES="$BATS_TEST_DIRNAME/fixtures"
    TEST_HOME="$(mktemp -d "${TMPDIR:-/tmp}/wal-picker-bats.XXXXXX")"
    export TEST_HOME WAL_ROOT FIXTURES

    export HOME="$TEST_HOME/home"
    mkdir -p "$HOME/.cache/wal" "$HOME/.config/wal" "$HOME/.config/hypr/scripts/wallpaper"

    export WAL_CONF="$TEST_HOME/wal.conf"
    : > "$WAL_CONF"
    export CURRENT_THEME_FILE="$HOME/.cache/current_theme"
    echo "matugen" > "$CURRENT_THEME_FILE"

    export WALL_DIR="$TEST_HOME/walls"
    mkdir -p "$WALL_DIR"
    : > "$WALL_DIR/Alpha.jpg"
    : > "$WALL_DIR/Beta.jpg"

    export LUCID_PALETTE="$TEST_HOME/no-lucid.json"
    export WAL_COLORS_JSON="$TEST_HOME/no-wal.json"
    export WAL_COLORS="$TEST_HOME/no-colors.sh"
    export FAVORITES_FILE="$HOME/.cache/wal/favorites"
    : > "$FAVORITES_FILE"
    export AUTO_ROTATE_FILE="$HOME/.cache/wal/auto-rotate.conf"
    echo "off" > "$AUTO_ROTATE_FILE"
    export LAST_MEDIA_FILE="$HOME/.cache/wal/last-media"
    export LAST_ROTATION_EPOCH_FILE="$HOME/.cache/wal/last-rotation-epoch"

    export WALLPAPER_LOCK="$TEST_HOME/wallpaper.lock"
    export FULLSCREEN_LOCK="$TEST_HOME/fullscreen.lock"
    export GAMEMODE_LOCK="$TEST_HOME/gamemode.lock"
    export LUCID_GAMEMODE_MARKER="$TEST_HOME/lucid-gamemode"
    export AUTO_DAEMON_LOCK="$TEST_HOME/auto-daemon.lock"
    export WAL_WATCHER_LOCK="$TEST_HOME/watcher.lock"
    export WAL_WATCHER_READY="$TEST_HOME/watcher.lock.ready"
    export WAL_WATCHER_BIN="$TEST_HOME/no-watcher"

    export WAL_BIN="$TEST_HOME/missing-wal-bin"
    export LUCID_SET_WALLPAPER="$FIXTURES/picker/bin/fake-set-wallpaper"
    export AWW_BIN="$FIXTURES/picker/bin/awww"
    export IMV_BIN="$FIXTURES/picker/bin/imv"

    export FAKE_LUCID_LOG="$TEST_HOME/lucid.log"
    export FAKE_LUCID_RC=0
    export FAKE_AWW_LOG="$TEST_HOME/awww.log"
    export FAKE_IMV_LOG="$TEST_HOME/imv.log"
    export FAKE_NOTIFY_LOG="$TEST_HOME/notify.log"
    export FAKE_HYPRCTL_LOG="$TEST_HOME/hyprctl.log"
    export FAKE_SUDO_LOG="$TEST_HOME/sudo.log"
    export FAKE_PKILL_LOG="$TEST_HOME/pkill.log"

    export ROFI_CALL_COUNT="$TEST_HOME/rofi-call-count"
    export ROFI_ARGS_LOG="$TEST_HOME/rofi-args-log.txt"
    export ROFI_SELECTED="$TEST_HOME/rofi-selected.txt"
    export FAKE_ROFI_RC=0
    export FAKE_MODE=""

    export DO_PREVIEW=false SIMPLE_MODE=false SKIP_WAL=false KILL_MODE=false
    export RESTORE_MODE=false DRY_RUN=false AUTO_MODE=false AUTO_ROTATE=off

    unset WALL_TRANSITION WALL_TRANSITION_DUR WALL_TRANSITION_ANGLE \
        WALL_TRANSITION_STEP WALL_TRANSITION_FPS MONITOR
    unset AWWW_SOCKET XDG_RUNTIME_DIR WAYLAND_DISPLAY

    export PATH="$FIXTURES/picker/bin:$FIXTURES:$PATH"
}

teardown() {
    rm -rf "$TEST_HOME"
}

wait_for_file() {
    local file="$1" i
    for i in $(seq 1 40); do
        [[ -f "$file" ]] && return 0
        sleep 0.05
    done
    return 1
}

assert_log_line() {
    local file="$1" line="$2"
    if [[ ! -f "$file" ]]; then
        echo "missing log file: $file" >&2
        return 1
    fi
    if ! grep -qxF -- "$line" "$file"; then
        echo "missing line [$line] in $file" >&2
        return 1
    fi
}

@test "applies the selected image and records it as last media" {
    echo "Beta.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh"

    [ "$status" -eq 0 ]
    assert_log_line "$FAKE_LUCID_LOG" "$WALL_DIR/Beta.jpg"
    assert_log_line "$LAST_MEDIA_FILE" "$WALL_DIR/Beta.jpg"
    [ ! -e "$FAKE_NOTIFY_LOG" ]
}

@test "cancelling the picker exits 0 without applying anything" {
    : > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh"

    [ "$status" -eq 0 ]
    [ ! -e "$FAKE_LUCID_LOG" ]
    [ ! -e "$FAKE_NOTIFY_LOG" ]
}

@test "notifies and fails when the selected wallpaper does not exist" {
    echo "Ghost.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh"

    [ "$status" -eq 1 ]
    grep -qF "Archivo no encontrado: Ghost.jpg" "$FAKE_NOTIFY_LOG"
    [ ! -e "$FAKE_LUCID_LOG" ]
}

@test "notifies and fails when applying the wallpaper fails" {
    export FAKE_LUCID_RC=1
    echo "Alpha.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh"

    [ "$status" -eq 1 ]
    grep -qF "No se pudo aplicar: Alpha.jpg" "$FAKE_NOTIFY_LOG"
    [ ! -e "$LAST_MEDIA_FILE" ]
}

@test "--dry-run reports the selection without applying it" {
    echo "Alpha.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"[dry-run] set-wallpaper: $WALL_DIR/Alpha.jpg"* ]]
    [ ! -e "$FAKE_LUCID_LOG" ]
    [ ! -e "$LAST_MEDIA_FILE" ]
}

@test "--no-wal applies images directly through awww and skips wal validation" {
    echo "pywal" > "$CURRENT_THEME_FILE"
    echo "Alpha.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --no-wal

    [ "$status" -eq 0 ]
    assert_log_line "$FAKE_AWW_LOG" "img"
    assert_log_line "$FAKE_AWW_LOG" "$WALL_DIR/Alpha.jpg"
    assert_log_line "$FAKE_AWW_LOG" "--transition-type"
    assert_log_line "$FAKE_AWW_LOG" "wipe"
    assert_log_line "$LAST_MEDIA_FILE" "$WALL_DIR/Alpha.jpg"
    [ ! -e "$FAKE_LUCID_LOG" ]
}

@test "pywal theme requires a wal binary unless --no-wal is passed" {
    echo "pywal" > "$CURRENT_THEME_FILE"
    echo "Alpha.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Error: binario de pywal16 no encontrado: $WAL_BIN"* ]]
    grep -qF "Binario de pywal16 no encontrado: $WAL_BIN" "$FAKE_NOTIFY_LOG"
    [ ! -e "$ROFI_CALL_COUNT" ]
}

@test "fails early when WALL_DIR does not exist" {
    export WALL_DIR="$TEST_HOME/missing-walls"

    run "$WAL_ROOT/bin/wallpaper_picker.sh"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Error: WALL_DIR '$WALL_DIR' no existe."* ]]
    grep -qF "Directorio no encontrado: $WALL_DIR" "$FAKE_NOTIFY_LOG"
    [ ! -e "$ROFI_CALL_COUNT" ]
}

@test "--kill shows the cached frame and exits without opening the picker" {
    printf '%s\n' "$WALL_DIR/Alpha.jpg" > "$LAST_MEDIA_FILE"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --kill

    [ "$status" -eq 0 ]
    assert_log_line "$FAKE_AWW_LOG" "img"
    assert_log_line "$FAKE_AWW_LOG" "$WALL_DIR/Alpha.jpg"
    assert_log_line "$FAKE_AWW_LOG" "none"
    [ ! -e "$ROFI_CALL_COUNT" ]
    [ ! -e "$FAKE_LUCID_LOG" ]
}

@test "--auto --dry-run exits without touching the picker or backends" {
    echo "Alpha.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --auto --dry-run

    [ "$status" -eq 0 ]
    [ ! -e "$ROFI_CALL_COUNT" ]
    [ ! -e "$FAKE_LUCID_LOG" ]
    [ ! -e "$FAKE_AWW_LOG" ]
}

@test "--restore --dry-run reports the arbiter handoff without applying" {
    run "$WAL_ROOT/bin/wallpaper_picker.sh" --restore --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"[dry-run] restore via wallpaper_arbiter.sh"* ]]
    [ ! -e "$ROFI_CALL_COUNT" ]
    [ ! -e "$FAKE_LUCID_LOG" ]
}

@test "--restore execs the arbiter and reapplies the last media" {
    printf '%s\n' "$WALL_DIR/Alpha.jpg" > "$LAST_MEDIA_FILE"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --restore

    [ "$status" -eq 0 ]
    assert_log_line "$FAKE_LUCID_LOG" "$WALL_DIR/Alpha.jpg"
    [ ! -e "$ROFI_CALL_COUNT" ]
}

@test "--preview launches imv for static images" {
    echo "Alpha.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --preview --dry-run

    [ "$status" -eq 0 ]
    wait_for_file "$FAKE_IMV_LOG"
    assert_log_line "$FAKE_IMV_LOG" "-f"
    assert_log_line "$FAKE_IMV_LOG" "-q"
    assert_log_line "$FAKE_IMV_LOG" "$WALL_DIR/Alpha.jpg"
}

@test "--preview does not launch imv for videos" {
    : > "$WALL_DIR/Clip.mp4"
    echo "Clip.mp4" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --preview --dry-run

    [ "$status" -eq 0 ]
    sleep 0.1
    [ ! -e "$FAKE_IMV_LOG" ]
}

@test "--simple uses the plain rofi list picker" {
    echo "Beta.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --simple

    [ "$status" -eq 0 ]
    assert_log_line "$FAKE_LUCID_LOG" "$WALL_DIR/Beta.jpg"
    assert_log_line "$ROFI_ARGS_LOG" "-p"
    assert_log_line "$ROFI_ARGS_LOG" "Selecciona fondo:"
    if grep -qxF -- "-theme-str" "$ROFI_ARGS_LOG"; then
        echo "simple picker should not pass a grid theme" >&2
        return 1
    fi
}

@test "picker theme uses the active Lucid palette" {
    export LUCID_PALETTE="$FIXTURES/colors/lucid-palette.json"
    echo "Alpha.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --dry-run

    [ "$status" -eq 0 ]
    grep -qF "#3050f0" "$ROFI_ARGS_LOG"
    grep -qF "#101112" "$ROFI_ARGS_LOG"
}

@test "favorite marker from the picker is stripped before applying" {
    printf 'Beta.jpg\n' > "$FAVORITES_FILE"
    echo "*Beta.jpg" > "$ROFI_SELECTED"

    run "$WAL_ROOT/bin/wallpaper_picker.sh" --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"[dry-run] set-wallpaper: $WALL_DIR/Beta.jpg"* ]]
    [[ "$output" != *"*Beta.jpg"* ]]
}
