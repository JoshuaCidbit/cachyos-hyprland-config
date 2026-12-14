#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/../lib"

# ── Cargar módulos en orden de dependencia ──
# ── 1. Configuración base (variables globales) ──
# shellcheck source=../lib/config.sh
source "${LIB_DIR}/config.sh"
source "${LIB_DIR}/locks.sh"

# ── 2. Parseo de flags (modifica DO_PREVIEW, SIMPLE_MODE, SKIP_WAL, KILL_MODE, RESTORE_MODE) ──
# shellcheck source=../lib/flags.sh
source "${LIB_DIR}/flags.sh"
parse_flags "$@"

# ── 3. Validación de entorno ──
# shellcheck source=../lib/validate.sh
source "${LIB_DIR}/validate.sh"
validate_env

# ── 4. Colores de pywal16 (expone color0..color15) ──
# shellcheck source=../lib/colors.sh
source "${LIB_DIR}/colors.sh"
load_wal_colors

# ── 5. Tema de rofi (usa color0..color7) ──
# shellcheck source=../lib/theme.sh
source "${LIB_DIR}/theme.sh"

# ── 6. Helpers de medios (get_type, get_or_create_frame, cleanup_frame_cache) ──
# shellcheck source=../lib/media.sh
source "${LIB_DIR}/media.sh"
cleanup_frame_cache

# ── 7. Gestión de backends (awww / mpvpaper) ──
# shellcheck source=../lib/backend.sh
source "${LIB_DIR}/backend.sh"

# ── 8. Picker con rofi (usa is_favorite, build_grid_theme) ──
# shellcheck source=../lib/picker.sh
source "${LIB_DIR}/picker.sh"

# ── 9. Locks y sincronización con el GameMode de Lucid ──
# shellcheck source=../lib/auto.sh
source "${LIB_DIR}/auto.sh"

ensure_awww_daemon

# ── Modo kill (fullscreen): mata mpvpaper, restaura y sale ──
# Solo mata mpvpaper; awww queda mostrando el último frame como imagen estática
if $KILL_MODE; then
    exec 8>"$WALLPAPER_LOCK"
    flock -w 10 8 || exit 0
    stop_video_backend
    show_cached_frame
    exec 8>&-
    exit 0
fi

if $AUTO_MODE; then
    run_auto_rotation
    exit 0
fi

TARGET_WALL=""

if $RESTORE_MODE; then
    if $DRY_RUN; then
        echo "[dry-run] restore via wallpaper_arbiter.sh"
        exit 0
    fi
    exec "${SCRIPT_DIR}/wallpaper_arbiter.sh"
fi

SELECTED="$(pick_wallpaper)"
[[ -z "$SELECTED" ]] && exit 0
TARGET_WALL="${WALL_DIR}/${SELECTED}"

if [[ ! -f "$TARGET_WALL" ]]; then
    notify-send -u normal "wallpaper-picker" \
        "Archivo no encontrado: $(basename "$TARGET_WALL")" 2>/dev/null || true
    exit 1
fi

TYPE="$(get_type "$TARGET_WALL")"

apply_wallpaper "$TARGET_WALL" || {
    notify-send -u normal "wallpaper-picker" \
        "No se pudo aplicar: $(basename "$TARGET_WALL")" 2>/dev/null || true
    exit 1
}

if ! $RESTORE_MODE && $DO_PREVIEW && [[ "$TYPE" == "image" ]] && command -v "$IMV_BIN" &>/dev/null; then
    "$IMV_BIN" -f -q "$TARGET_WALL" &
fi
