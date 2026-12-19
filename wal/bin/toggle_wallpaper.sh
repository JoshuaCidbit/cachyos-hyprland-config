#!/usr/bin/env bash
set -euo pipefail

# Pausa/reanuda el wallpaper animado de Lucid (LiveWall.qml).
# El estado manual es un archivo de sesión que LiveWall vigila con FileView:
# "1" detiene LiveShell, "0" lo relanza. El archivo no se borra nunca, solo
# cambia su contenido, para que FileView vea siempre el cambio.
# Al pausar se detiene LiveShell en seco y queda el primer frame de awww.
# Al reanudar solo se pasa a "0" si Hyprland no tiene ninguna ventana en
# fullscreen; no se usan los locks heredados de mpvpaper.

HOME_DIR="${HOME:?}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME_DIR/.config}"
SHELL_DIR="${LUCID_SHELL_DIR:-$CONFIG_DIR/quickshell}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
SHELL_KEY="$(printf '%s' "$SHELL_DIR" | md5sum | cut -c1-8)"
PAUSED_FILE="${LUCID_LIVE_PAUSED_FILE:-$RUNTIME_DIR/lucid-live-$SHELL_KEY.paused}"
CURRENT_LIVE_FILE="${CURRENT_LIVE_WALLPAPER_FILE:-$HOME_DIR/.cache/current_live_wallpaper}"
PREFS_FILE="${LUCID_PREFS_FILE:-$SHELL_DIR/lucidprefs/prefs.json}"

live_wallpaper_active() {
    local path=""

    if [[ -r "$PREFS_FILE" ]] && command -v jq >/dev/null 2>&1; then
        if [[ "$(jq -r 'if has("liveWallpapers") then .liveWallpapers else true end' "$PREFS_FILE" 2>/dev/null || echo true)" == "false" ]]; then
            return 1
        fi
    fi

    [[ -r "$CURRENT_LIVE_FILE" ]] || return 1
    IFS= read -r path < "$CURRENT_LIVE_FILE" || true
    [[ -n "$path" && -f "$path" ]]
}

fullscreen_active() {
    local json count

    # Sin forma de consultar a Hyprland, se impide reanudar (fail-safe).
    command -v hyprctl >/dev/null 2>&1 || return 0
    command -v jq >/dev/null 2>&1 || return 0
    json="$(hyprctl clients -j 2>/dev/null)" || return 0
    count="$(jq '[.[] | select(.fullscreen > 0)] | length' <<<"$json" 2>/dev/null)" || return 0
    [[ "$count" =~ ^[0-9]+$ ]] || return 0
    (( count > 0 ))
}

read_paused_state() {
    local state=""
    if [[ -r "$PAUSED_FILE" ]]; then
        IFS= read -r state < "$PAUSED_FILE" || true
    fi
    if [[ "$state" == "1" ]]; then
        echo "1"
    else
        echo "0"
    fi
}

write_paused_state() {
    mkdir -p "$(dirname "$PAUSED_FILE")"
    printf '%s\n' "$1" > "$PAUSED_FILE"
}

if [[ "$(read_paused_state)" == "1" ]]; then
    if fullscreen_active; then
        exit 0
    fi
    write_paused_state 0
    exit 0
fi

if ! live_wallpaper_active; then
    # para que el archivo exista siempre; un estático nunca queda en pausa
    if [[ ! -e "$PAUSED_FILE" ]]; then
        write_paused_state 0
    fi
    exit 0
fi

write_paused_state 1
