#!/usr/bin/env bash
#   load_wal_colors     # expone color0..color15 al entorno actual

_COLORS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=locks.sh
source "${_COLORS_DIR}/locks.sh"

# Los colores de fallback se exponen al entorno del llamador (lib cargada con
# source): el linter los ve "sin uso" en todo el archivo.
# shellcheck disable=SC2034
load_wal_colors() {
    if [[ -f "$WAL_COLORS" ]]; then
        set +u
        # colors.sh de pywal define las suyas propias; el shellcheck no puede
        # seguir un path dinámico (SC1090 es inevitable aquí).
        # shellcheck disable=SC1090
        source "$WAL_COLORS"
        set -u
    else
        # Fallback: paleta Catppuccin Mocha (16 colores + especiales).
        color0="#11111b"
        color1="#89b4fa"
        color2="#cdd6f4"
        color3="#f9e2af"
        color4="#89b4fa"
        color5="#cba6f7"
        color6="#94e2d5"
        color7="#cdd6f4"
        color8="#a6adc8"
        color9="#f38ba8"
        color10="#89dceb"
        color11="#b4befe"
        color12="#f5c2e7"
        color13="#fab387"
        color14="#a6e3a1"
        color15="#cba6f7"
        background="#11111b"
        foreground="#cdd6f4"
    fi
}

# Extras que no cubre el watcher de sequences.

_apply_hyprland() {
    if ! python3 "$HOME/.config/wal/scripts/wal-to-hyprland.py"; then
        return 0
    fi
    if gamemode_active; then
        return 0
    fi
    hyprctl reload || true
}

_apply_terminals() {
    local foot_src="${HOME}/.cache/wal/colors-foot-dark.ini"
    local fuzzel_src="${HOME}/.cache/wal/colors-fuzzel.ini"

    if [[ -f "$foot_src" ]]; then
        install -Dm644 "$foot_src" "${HOME}/.config/foot/colors-pywal.ini"
    fi
    if [[ -f "$fuzzel_src" ]]; then
        install -Dm644 "$fuzzel_src" "${HOME}/.config/fuzzel/colors-pywal.ini"
    fi
}

_apply_kitty() {
    command -v kitty &>/dev/null || return 0
    [[ -S /tmp/kitty ]] || return 0
    kitty @ --to unix:/tmp/kitty set-colors -a ~/.cache/wal/colors-kitty.conf
}

_apply_btop() {
    local src="${HOME}/.cache/wal/colors-btop.theme"
    local dst="${HOME}/.config/btop/themes/pywal.theme"
    [[ -f "$src" ]] || return 0
    ln -sf "$src" "$dst"
    pkill -SIGUSR2 btop || true
}

_apply_cava() {
    local src="${HOME}/.cache/wal/colors-cava.ini"
    [[ -f "$src" ]] || return 0
    cp "$src" "${HOME}/.config/cava/config"
    pkill -SIGUSR1 cava || true
}

# Extras propios de wal que Lucid no repinta. Se llaman después de que
# set-wallpaper.sh haya derivado la paleta, solo si el tema activo es pywal.
# La terminal viva, fastfetch y pywalfox los actualiza wal-colors-watcher.sh
# en cuanto wal escribe sequences; aquí solo queda lo que no cubre el watcher.
apply_wal_extras() {
    local theme
    $SKIP_WAL && return 0
    theme=$(cat "${HOME}/.cache/current_theme" 2>/dev/null || true)
    [[ "$theme" == "pywal" ]] || return 0
    _apply_terminals
    _apply_hyprland
    _apply_kitty
    _apply_btop
    _apply_cava
}
