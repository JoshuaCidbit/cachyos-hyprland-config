#!/usr/bin/env bash
set -euo pipefail

WAL_LIB="${HOME}/.config/wal/lib"
ARBITER="${HOME}/.config/wal/bin/wallpaper_arbiter.sh"

source "${WAL_LIB}/locks.sh"

notify() {
    notify-send "Gamemode" "$1" 2>/dev/null || true
}

# Lucid's own game mode (the same one its tile and widgets run): animations,
# blur, shadows, rounding and gaps off, the previous values kept inside
# hyprland and put back after, so turning it off needs no reload (which would
# reset the keyboard layout). The marker in XDG_RUNTIME_DIR is what the shell
# reads, and what our own wallpaper lock follows.
enable_lucid() {
    hyprctl eval 'LucidGameMode = LucidGameMode or {} for _, k in ipairs({ "animations.enabled", "decoration.blur.enabled", "decoration.shadow.enabled", "decoration.rounding", "general.gaps_in", "general.gaps_out" }) do if LucidGameMode[k] == nil then local ok, v = pcall(hl.get_config, k) if ok then LucidGameMode[k] = v end end end hl.config({ ["animations.enabled"] = false, ["decoration.blur.enabled"] = false, ["decoration.shadow.enabled"] = false, ["decoration.rounding"] = 0, ["general.gaps_in"] = 0, ["general.gaps_out"] = 0 })' >/dev/null 2>&1 \
        && touch "${LUCID_GAMEMODE_MARKER}"
}

disable_lucid() {
    rm -f "${LUCID_GAMEMODE_MARKER}"
    hyprctl eval 'if LucidGameMode then for k, v in pairs(LucidGameMode) do pcall(hl.config, { [k] = v }) end LucidGameMode = nil end' >/dev/null 2>&1
}

sync_gamemode_lock

if gamemode_active; then
    if disable_lucid; then
        rm -f "${GAMEMODE_LOCK}"
        notify "OFF"
    fi
else
    if enable_lucid; then
        touch "${GAMEMODE_LOCK}"
        notify "ON"
    else
        touch "${GAMEMODE_LOCK}"
        notify "ON (failed)"
    fi
fi

"$ARBITER" >/dev/null 2>&1 || true
