#!/usr/bin/env bash
# Locks compartidos de wallpaper y GameMode.

GAMEMODE_LOCK="${GAMEMODE_LOCK:-/tmp/hypr-gamemode.lock}"
FULLSCREEN_LOCK="${FULLSCREEN_LOCK:-/tmp/hypr-fullscreen.lock}"
WALLPAPER_LOCK="${WALLPAPER_LOCK:-/tmp/hypr-wallpaper.lock}"
LUCID_GAMEMODE_MARKER="${LUCID_GAMEMODE_MARKER:-${XDG_RUNTIME_DIR:-/tmp}/lucid-gamemode}"
WAL_WATCHER_LOCK="${WAL_WATCHER_LOCK:-${XDG_RUNTIME_DIR:-/tmp}/wal-colors-watcher.lock}"
WAL_WATCHER_READY="${WAL_WATCHER_READY:-${WAL_WATCHER_LOCK}.ready}"

gamemode_active() {
    [[ -f "$LUCID_GAMEMODE_MARKER" || -f "$GAMEMODE_LOCK" ]]
}

sync_gamemode_lock() {
    if [[ -f "$LUCID_GAMEMODE_MARKER" ]]; then
        touch "$GAMEMODE_LOCK"
    else
        rm -f "$GAMEMODE_LOCK"
    fi
    return 0
}

fullscreen_active() {
    [[ -f "$FULLSCREEN_LOCK" ]]
}

wallpaper_locked() {
    gamemode_active || fullscreen_active
}

# Lock de aplicación de wallpaper (fd 8), reentrante por shell.
WALLPAPER_LOCK_DEPTH="${WALLPAPER_LOCK_DEPTH:-0}"
wallpaper_lock_acquire() {
    local timeout="${1:-30}"
    [[ "$timeout" =~ ^[0-9]+$ ]] || timeout=30
    if (( WALLPAPER_LOCK_DEPTH > 0 )); then
        WALLPAPER_LOCK_DEPTH=$(( WALLPAPER_LOCK_DEPTH + 1 ))
        return 0
    fi
    exec 8>"$WALLPAPER_LOCK"
    if ! flock -w "$timeout" 8; then
        exec 8>&-
        return 1
    fi
    WALLPAPER_LOCK_DEPTH=1
    return 0
}

wallpaper_lock_release() {
    if (( WALLPAPER_LOCK_DEPTH > 1 )); then
        WALLPAPER_LOCK_DEPTH=$(( WALLPAPER_LOCK_DEPTH - 1 ))
        return 0
    fi
    if (( WALLPAPER_LOCK_DEPTH == 1 )); then
        exec 8>&-
        WALLPAPER_LOCK_DEPTH=0
    fi
    return 0
}

refresh_fullscreen_lock() {
    local json count
    json="$(hyprctl clients -j 2>/dev/null)" || return 0
    count="$(jq '[.[] | select(.fullscreen > 0)] | length' <<<"$json" 2>/dev/null)" || return 0
    [[ "$count" =~ ^[0-9]+$ ]] || return 0

    if (( count > 0 )); then
        touch "$FULLSCREEN_LOCK"
    else
        rm -f "$FULLSCREEN_LOCK"
    fi
    return 0
}
