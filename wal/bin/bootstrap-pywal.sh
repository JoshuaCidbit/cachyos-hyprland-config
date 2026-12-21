#!/usr/bin/env bash
# bootstrap-pywal.sh — deja el tema pywal vivo en una instalación desde cero.
#
# Sin wallpaper:
#   - siembra ~/.cache/current_theme=pywal y current_mode=dark,
#   - escribe fallbacks derivados de hypr/scheme/default.lua en los archivos
#     que se leerían antes del primer wallpaper (terminales, fuzzel, cava,
#     btop, kitty, qt6ct, fastfetch, GTK).
#
# Con una imagen (argumento o la primera de $WALL_DIR) corre además el flujo de
# set-wallpaper.sh en modo pywal — wal, gen-pywal-palette.py, apply-theme.sh,
# extras y fastfetch — y guarda el wallpaper como actual (current_wallpaper /
# last-media) para que el picker --restore y --auto lo sigan. Sin sesión
# gráfica solo se derivan los colores: el wallpaper lo pone la primera sesión.
#
# Uso:
#   bootstrap-pywal.sh                  # fallbacks + autodetección en WALL_DIR
#   bootstrap-pywal.sh <imagen>         # fallbacks + paleta completa de la imagen
#   bootstrap-pywal.sh --no-image       # solo fallbacks, nunca toca wallpapers
set -euo pipefail

HOME_DIR="${HOME}"
CACHE_DIR="${HOME_DIR}/.cache"
CONFIG_DIR="${HOME_DIR}/.config"
LUCID_DIR="${CONFIG_DIR}/lucid"
WALL_DIR="${WALL_DIR:-${HOME_DIR}/Pictures/wallpapers/1440p}"
GEN_FASTFETCH="${CONFIG_DIR}/fastfetch/gen_fastfetch.sh"

info()  { echo "[bootstrap] $*"; }
warn()  { echo "[bootstrap] AVISO: $*" >&2; }

die() { echo "[bootstrap] ERROR: $*" >&2; exit 1; }

# ── Paleta de fallback: lee hypr/scheme/default.lua ──────────────────────────
# Devuelve los valores por clave: fallback_scheme <clave>
fallback_scheme() {
    local key="$1"
    sed -n -E "s/^[[:space:]]*${key}[[:space:]]*=[[:space:]]*\"([0-9a-fA-F]{6})\"[[:space:]]*,?[[:space:]]*$/\1/p" \
        "${CONFIG_DIR}/hypr/scheme/default.lua" | head -1
}

# ── 1. Estado pywal ──────────────────────────────────────────────────────────
seed_state() {
    mkdir -p "${CACHE_DIR}/wal"
    echo "pywal" > "${CACHE_DIR}/current_theme"
    [[ -s "${CACHE_DIR}/current_mode" ]] || echo "dark" > "${CACHE_DIR}/current_mode"
    info "Tema pywal fijado (current_theme=pywal, current_mode=$(cat "${CACHE_DIR}/current_mode"))"
}

# ── 2. Fallbacks de apps antes del primer wallpaper ──────────────────────────
# Cada writer escribe su archivo solo si aún no existe; así esta función es
# idempotente y nunca pisa una paleta real derivada de un wallpaper.
write_fallbacks() {
    local bg fg c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15
    bg="$(fallback_scheme background)"
    fg="$(fallback_scheme onSurface)"
    c1="$(fallback_scheme term1)";  c2="$(fallback_scheme term2)"
    c3="$(fallback_scheme term3)";  c4="$(fallback_scheme term4)"
    c5="$(fallback_scheme term5)";  c6="$(fallback_scheme term6)"
    c7="$(fallback_scheme term7)";  c8="$(fallback_scheme term8)"
    c9="$(fallback_scheme term9)";  c10="$(fallback_scheme term10)"
    c11="$(fallback_scheme term11)"; c12="$(fallback_scheme term12)"
    c13="$(fallback_scheme term13)"; c14="$(fallback_scheme term14)"
    c15="$(fallback_scheme term15)"

    # kitty: solo si no hay ninguna (wal escribe la suya con -t)
    local kitty_dst="${CACHE_DIR}/wal/colors-kitty.conf"
    if [[ -n "$c1" && ! -s "$kitty_dst" ]]; then
        {
            echo "background ${bg:-#11111b}"
            echo "foreground ${fg:-#cdd6f4}"
            local i color
            for i in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
                case "$i" in
                    0) color="$(fallback_scheme term0)" ;;
                    1) color="$c1" ;;  2) color="$c2" ;;  3) color="$c3" ;;
                    4) color="$c4" ;;  5) color="$c5" ;;  6) color="$c6" ;;
                    7) color="$c7" ;;  8) color="$c8" ;;  9) color="$c9" ;;
                    10) color="$c10" ;; 11) color="$c11" ;; 12) color="$c12" ;;
                    13) color="$c13" ;; 14) color="$c14" ;; 15) color="$c15" ;;
                esac
                [[ -n "$color" ]] || color="#808080"
                printf 'color%s %s\n' "$i" "$color"
            done
            echo "cursor ${fg:-#cdd6f4}"
            echo "cursor_text_color ${bg:-#11111b}"
        } > "$kitty_dst"
        info "kitty fallback → ${kitty_dst}"
    fi

    # foot (mismo formato que wal colors-foot-dark.ini)
    local foot_dst="${CONFIG_DIR}/foot/colors-pywal.ini"
    if [[ -n "$bg" && ! -e "$foot_dst" ]]; then
        mkdir -p "$(dirname "$foot_dst")"
        {
            echo "[colors-dark]"
            echo "background=${bg}"
            echo "foreground=${fg}"
            local i
            for i in 0 1 2 3 4 5 6 7; do
                local c
                case "$i" in
                    0) c="$(fallback_scheme term0)" ;; 1) c="$c1" ;; 2) c="$c2" ;;
                    3) c="$c3" ;; 4) c="$c4" ;; 5) c="$c5" ;; 6) c="$c6" ;; 7) c="$c7" ;;
                esac
                printf 'regular%s=%s\n' "$i" "${c:-808080}"
            done
            for i in 8 9 10 11 12 13 14 15; do
                local c
                case "$i" in
                    8) c="$c8" ;; 9) c="$c9" ;; 10) c="$c10" ;; 11) c="$c11" ;;
                    12) c="$c12" ;; 13) c="$c13" ;; 14) c="$c14" ;; 15) c="$c15" ;;
                esac
                printf 'bright%s=%s\n' $((i - 8)) "${c:-808080}"
            done
        } > "$foot_dst"
        info "foot fallback → ${foot_dst}"
    fi

    # fuzzel (mismas claves que el template colors-fuzzel.ini de wal)
    local fuzzel_dst="${CONFIG_DIR}/fuzzel/colors-pywal.ini"
    if [[ -n "$bg" && ! -e "$fuzzel_dst" ]]; then
        mkdir -p "$(dirname "$fuzzel_dst")"
        {
            echo "background=${bg}f0"
            echo "text=${fg}"
            echo "match=${c4:-$fg}"
            echo "selection=${c8:-$bg}"
            echo "selection-text=${fg}"
            echo "selection-match=${c4:-$fg}"
            echo "border=${c4:-$fg}"
        } > "$fuzzel_dst"
        info "fuzzel fallback → ${fuzzel_dst}"
    fi

    # cava
    local cava_dst="${CONFIG_DIR}/cava/config"
    if [[ -n "$c1" && ! -e "$cava_dst" ]]; then
        mkdir -p "$(dirname "$cava_dst")"
        {
            echo "[general]"
            echo "bars = 0"
            echo "bar_width = 2"
            echo ""
            echo "[color]"
            echo "background = ${bg:-#11111b}"
            echo "foreground = ${c9:-$c1}"
        } > "$cava_dst"
        info "cava fallback → ${cava_dst}"
    fi

    # btop
    local btop_dst="${CONFIG_DIR}/btop/themes/pywal.theme"
    if [[ -n "$c1" && ! -e "$btop_dst" ]]; then
        mkdir -p "$(dirname "$btop_dst")"
        {
            echo "# Fallback derivado de hypr/scheme/default.lua"
            echo "theme[main_fg]=\"${fg:-#cdd6f4}\""
            echo "theme[main_bg]=\"${bg:-#11111b}\""
            echo "theme[hi_fg]=\"${c4:-#89b4fa}\""
            echo "theme[title_hi]=\"${c4:-#89b4fa}\""
            echo "theme[proc_misc]=\"${c2:-$c1}\""
            echo "theme[cpu_cpu]=\"${c4:-#89b4fa}\""
            echo "theme[graph_line]=\"${c6:-$c1}\""
            echo "theme[mem_chart]=\"${c6:-$c1}\""
            echo "theme[net_graph]=\"${c6:-$c1}\""
            echo "theme[temp_start]=\"${c2:-$c1}\""
            echo "theme[temp_mid]=\"${c3:-$c1}\""
            echo "theme[temp_end]=\"${c1:-#89b4fa}\""
        } > "$btop_dst"
        info "btop fallback → ${btop_dst}"
    fi

    # kitty glass: kitty.conf hace include de este archivo
    local glass_dst="${CONFIG_DIR}/kitty/lucid-glass.conf"
    if [[ ! -e "$glass_dst" ]]; then
        printf '# bootstrap: sin ajuste todavía; opacity la escribe el slider Glass\nopacity 1.0\n' > "$glass_dst"
        info "kitty glass fallback → ${glass_dst}"
    fi

    # qt6ct
    local qt_dst="${CONFIG_DIR}/qt6ct/colors/lucid.conf"
    if [[ ! -e "$qt_dst" ]]; then
        mkdir -p "$(dirname "$qt_dst")"
        {
            echo "[ColorScheme]"
            echo "name=Lucid"
            echo "background=\"${bg:-#11111b}\""
            echo "foreground=\"${fg:-#cdd6f4}\""
            echo "window=\"${bg:-#11111b}\""
            echo "windowText=\"${fg:-#cdd6f4}\""
            echo "base=\"${bg:-#11111b}\""
            echo "text=\"${fg:-#cdd6f4}\""
            echo "button=\"${c8:-$bg}\""
            echo "buttonText=\"${fg:-#cdd6f4}\""
            echo "highlight=\"${c4:-#89b4fa}\""
            echo "highlightedText=\"${bg:-#11111b}\""
            echo "link=\"${c4:-#89b4fa}\""
        } > "$qt_dst"
        info "qt6ct fallback → ${qt_dst}"
    fi

    # GTK
    local gtk_dirs=("${CONFIG_DIR}/gtk-3.0" "${CONFIG_DIR}/gtk-4.0")
    local d
    for d in "${gtk_dirs[@]}"; do
        local gtk_dst="${d}/colors.css"
        if [[ -n "$bg" && ! -e "$gtk_dst" ]]; then
            mkdir -p "$d"
            {
                echo "@define-color accent_color #${c4:-89b4fa};"
                echo "@define-color accent_fg_color ${bg:-#11111b};"
                echo "@define-color accent_bg_color #${c4:-89b4fa};"
                echo "@define-color window_bg_color ${bg:-#11111b};"
                echo "@define-color window_fg_color ${fg:-#cdd6f4};"
                echo "@define-color headerbar_bg_color ${bg:-#11111b};"
                echo "@define-color headerbar_fg_color ${fg:-#cdd6f4};"
                echo "@define-color popover_bg_color ${bg:-#11111b};"
                echo "@define-color popover_fg_color ${fg:-#cdd6f4};"
                echo "@define-color view_bg_color ${bg:-#11111b};"
                echo "@define-color view_fg_color ${fg:-#cdd6f4};"
                echo "@define-color card_bg_color ${bg:-#11111b};"
                echo "@define-color card_fg_color ${fg:-#cdd6f4};"
                echo "@define-color sidebar_bg_color @window_bg_color;"
                echo "@define-color sidebar_fg_color @window_fg_color;"
                echo "@define-color sidebar_border_color @window_bg_color;"
                echo "@define-color sidebar_backdrop_color @window_bg_color;"
                echo "@define-color theme_selected_bg_color alpha(@accent_color, 0.15);"
                echo "@define-color theme_selected_fg_color @primary;"
            } > "$gtk_dst"
            info "GTK fallback → ${gtk_dst}"
        fi
    done

    # fastfetch (si aún no hay config)
    if [[ -x "$GEN_FASTFETCH" && ! -e "${CONFIG_DIR}/fastfetch/config.jsonc" ]]; then
        "$GEN_FASTFETCH" >/dev/null 2>&1 || warn "gen_fastfetch.sh falló (config.jsonc no escrito)"
    fi
}

# ── 3. Paleta del shell (Lucid) de fallback ──────────────────────────────────
# El shell de Lucid lee themes/pywal/quickshell.json; si no existe usa su
# default hasta el primer wallpaper.
ensure_shell_palette() {
    [[ -f "${LUCID_DIR}/themes/pywal/quickshell.json" ]] && return 0
    warn "Lucid no trae themes/pywal/quickshell.json; el shell usará su default hasta el primer wallpaper"
}

# ── 4. Paleta completa con imagen ────────────────────────────────────────────
apply_with_image() {
    local image="$1"

    [[ -f "$image" ]] || die "no existe la imagen: $image"

    # wal: -n no toca el wallpaper; -s -t -e -q como set-wallpaper.sh
    command -v wal >/dev/null 2>&1 || die "wal (python-pywal16) no está instalado"
    info "wal -i ${image} ..."
    wal -i "$image" -n -s -t -e -q || warn "wal falló; sigo con lo que dejó"

    # paleta Material 3 del shell
    if [[ -x "${LUCID_DIR}/gen-pywal-palette.py" ]]; then
        info "gen-pywal-palette.py dark ..."
        "${LUCID_DIR}/gen-pywal-palette.py" dark >/dev/null 2>&1 \
            || warn "gen-pywal-palette.py falló"
    fi

    # apps (kitty, GTK, VSCodium, starship…)
    if [[ -x "${LUCID_DIR}/apply-theme.sh" ]]; then
        info "apply-theme.sh --apps-only pywal dark ..."
        "${LUCID_DIR}/apply-theme.sh" --apps-only pywal dark >/dev/null 2>&1 \
            || warn "apply-theme.sh falló"
    fi

    # terminals, hyprland, kitty vivo, btop, cava
    if [[ -f "${CONFIG_DIR}/wal/lib/colors.sh" ]]; then
        # flags del picker que apply_wal_extras espera definidas
        # shellcheck disable=SC2034
        SKIP_WAL=false DO_PREVIEW=false SIMPLE_MODE=false
        # shellcheck disable=SC2034
        KILL_MODE=false RESTORE_MODE=false DRY_RUN=false AUTO_MODE=false
        # shellcheck disable=SC1090
        source "${CONFIG_DIR}/wal/lib/locks.sh" 2>/dev/null || true
        # shellcheck disable=SC1090
        source "${CONFIG_DIR}/wal/lib/colors.sh" 2>/dev/null || true
        if declare -F apply_wal_extras >/dev/null 2>&1; then
            info "apply_wal_extras ..."
            apply_wal_extras || true
        fi
    fi

    # fastfetch
    if [[ -x "$GEN_FASTFETCH" ]]; then
        "$GEN_FASTFETCH" >/dev/null 2>&1 || true
    fi

    # estado de "wallpaper actual" para --restore / --auto
    mkdir -p "${CACHE_DIR}/wal"
    printf '%s\n' "$image" > "${CACHE_DIR}/wal/last-media"
    printf '%s\n' "$image" > "${CACHE_DIR}/current_wallpaper"
    rm -f "${CACHE_DIR}/current_live_wallpaper"
    info "wallpaper actual guardado: ${image}"
}

# ── main ─────────────────────────────────────────────────────────────────────
NO_IMAGE=0
IMAGE=""
case "${1:-}" in
    --no-image) NO_IMAGE=1 ;;
    "") ;;
    *) IMAGE="$1" ;;
esac

seed_state
ensure_shell_palette

# Si no se pidió imagen, la primera de WALL_DIR sirve para arrancar coloreado.
if [[ -z "$IMAGE" && "$NO_IMAGE" -eq 0 ]]; then
    IMAGE="$(find "$WALL_DIR" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) \
        2>/dev/null | sort | head -1 || true)"
    [[ -n "$IMAGE" ]] && info "wallpaper detectado en ${WALL_DIR}: $(basename "$IMAGE")"
fi

write_fallbacks

if [[ -n "$IMAGE" ]]; then
    apply_with_image "$IMAGE"
else
    info "Sin wallpaper todavía: fallbacks listos. Cuando añadas imágenes a"
    info "${WALL_DIR} (o las elijas con el picker), los colores se derivarán solos."
fi

info "Bootstrap pywal terminado."
