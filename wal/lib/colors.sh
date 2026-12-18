#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2034
#   load_wal_colors     # expone color0..color15 al entorno actual

_COLORS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_COLORS_DIR}/locks.sh"

SDDM_CACHE_BG="${HOME}/.cache/wal/sddm_background.jpg"
SDDM_CACHE_CONF="${HOME}/.cache/wal/sddm_theme.conf"
SDDM_TPL="${HOME}/.config/wal/templates/sddm_theme.conf.tpl"
SDDM_SYNC_BIN="/usr/local/bin/sddm-pixie-sync.sh"

load_wal_colors() {
    if [[ -f "$WAL_COLORS" ]]; then
        set +u
        # shellcheck disable=SC1090
        source "$WAL_COLORS"
        set -u
    else
        # Fallback: paleta Catppuccin Mocha (16 colores + especiales)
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

# ── Paso 2: clasificación por luminancia (evita contrastes pobres) ──

_apply_hyprland() {
    if ! python3 "$HOME/.config/wal/scripts/wal-to-hyprland.py"; then
        return 0
    fi
    if gamemode_active; then
        return 0
    fi
    hyprctl reload || true
}

# Puente pywal → Lucid: convierte los 16 colores de wal en la paleta M3 que lee
# Quickshell, marca el tema activo como "pywal" y deja que apply-theme.sh
# repinte el shell y las apps que Lucid renderiza (gtk, kitty, qt6ct…).
# Silencioso si Lucid no está instalado.
_apply_lucid() {
    local gen="${HOME}/.config/lucid/gen-pywal-palette.py"
    local apply="${HOME}/.config/lucid/apply-theme.sh"
    local mode
    [[ -x "$gen" && -x "$apply" ]] || return 0
    mode=$(cat "${HOME}/.cache/current_mode" 2>/dev/null || true)
    [[ "$mode" == "light" ]] || mode="dark"
    "$gen" "$mode" >/dev/null 2>&1 || return 0
    printf 'pywal\n' > "${HOME}/.cache/current_theme"
    "$apply" pywal "$mode" >/dev/null 2>&1 || true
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

# Devuelve los N colores más frecuentes (hex), ignorando casi-negros y casi-blancos
_dominant_colors() {
    local img="$1" n="${2:-3}"
    magick "$img" -resize 200x200 -alpha off +dither -colors 12 \
        -format %c histogram:info:- 2>/dev/null \
    | sed -E 's/^ *([0-9]+): .*(#[0-9A-Fa-f]{6}).*/\1 \2/' \
    | sort -rn \
    | while read -r _ hex; do
        local r=$((16#${hex:1:2})) g=$((16#${hex:3:2})) b=$((16#${hex:5:2}))
        local lum=$(( (r*299 + g*587 + b*114) / 1000 ))
        (( lum < 35 || lum > 220 )) && continue
        echo "$hex"
    done | head -n "$n"
}

_darken_hex() {
    local hex="$1" pct="${2:-20}"
    local r=$((16#${hex:1:2} * pct / 100))
    local g=$((16#${hex:3:2} * pct / 100))
    local b=$((16#${hex:5:2} * pct / 100))
    printf '#%02X%02X%02X' "$r" "$g" "$b"
}

_apply_sddm() {
    local img="$1"

    [[ -f "$img" ]] || return 0
    [[ -f "$SDDM_TPL" ]] || return 0

    # 1. Copiar wallpaper a cache como background.jpg
    if command -v magick &>/dev/null; then
        magick "$img" -quality 90 "$SDDM_CACHE_BG" 2>/dev/null || cp -f "$img" "$SDDM_CACHE_BG"
    elif command -v convert &>/dev/null; then
        convert "$img" -quality 90 "$SDDM_CACHE_BG" 2>/dev/null || cp -f "$img" "$SDDM_CACHE_BG"
    else
        cp -f "$img" "$SDDM_CACHE_BG"
    fi

    # 2. Generar theme.conf desde la plantilla con colores de pywal16
    local -a dom
    mapfile -t dom < <(_dominant_colors "$img" 3)

    local primary="${dom[0]:-$color4}"
    local accent="${dom[1]:-$primary}"
    local bg; bg="$(_darken_hex "$primary" 20)"

    sed \
        -e "s|%PRIMARY%|${primary}|" \
        -e "s|%ACCENT%|${accent}|" \
        -e "s|%BACKGROUND%|${bg}|" \
        -e "s|%TEXT%|${foreground}|" \
        "$SDDM_TPL" > "$SDDM_CACHE_CONF"

    # 3. Sincronizar al theme real (root, sin password)
    sudo -n "$SDDM_SYNC_BIN" 2>/dev/null || true
}

# ── Paso 3: aplicar la paleta a las plantillas ──

apply_wal() {
    local target="$1"
    $SKIP_WAL && return 0
    command -v "$WAL_BIN" &>/dev/null || return 0
    [[ -f "$target" ]] || return 0

    if $DRY_RUN; then
        echo "[dry-run] pywal16: $WAL_BIN -i \"$target\" -q"
        return 0
    fi

    "$WAL_BIN" -i "$target" -q || true

    _apply_terminals
    _apply_hyprland
    _apply_kitty
    _apply_btop
    _apply_cava
    _apply_sddm "$target"
    _apply_lucid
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
