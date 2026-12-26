#!/usr/bin/env bash
# Backends awww (imagen/frame), mpvpaper (vídeo heredado) y Lucid
# set-wallpaper. Requiere que el llamador haya cargado config.sh (variables
# globales) y locks.sh (locks compartidos).

_BACKEND_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=locks.sh
source "${_BACKEND_DIR}/locks.sh"
# shellcheck source=media.sh
source "${_BACKEND_DIR}/media.sh"

if ! declare -F apply_wal_extras >/dev/null 2>&1; then
    # shellcheck source=colors.sh
    source "${_BACKEND_DIR}/colors.sh"
fi

AWWW_DAEMON_BIN="${AWWW_DAEMON_BIN:-awww-daemon}"
AWWW_DAEMON_NAME="${AWWW_DAEMON_NAME:-awww-daemon}"
AWWW_SOCKET="${AWWW_SOCKET:-}"
AWWW_READY_TIMEOUT_TICKS="${AWWW_READY_TIMEOUT_TICKS:-50}"
MPVPAPER_BIN="${MPVPAPER_BIN:-mpvpaper}"
LAST_MEDIA_FILE="${LAST_MEDIA_FILE:-${HOME}/.cache/wal/last-media}"
MPVPAPER_LOG="${MPVPAPER_LOG:-${HOME}/.cache/wal/mpvpaper.log}"
LUCID_SET_WALLPAPER="${LUCID_SET_WALLPAPER:-${HOME}/.config/hypr/scripts/wallpaper/set-wallpaper.sh}"
WAL_WATCHER_BIN="${WAL_WATCHER_BIN:-${HOME}/.config/wal/bin/wal-colors-watcher.sh}"

: "${TRANSITION:=wipe}"
: "${TRANSITION_DUR:=1}"
: "${TRANSITION_ANGLE:=45}"
: "${TRANSITION_STEP:=90}"
: "${TRANSITION_FPS:=60}"
: "${MONITOR:=*}"
: "${AWW_BIN:=awww}"

_awww_socket_path() {
    if [[ -n "${AWWW_SOCKET:-}" ]]; then
        printf '%s\n' "$AWWW_SOCKET"
        return 0
    fi
    if [[ -n "${XDG_RUNTIME_DIR:-}" && -n "${WAYLAND_DISPLAY:-}" ]]; then
        printf '%s/%s-awww-daemon.sock\n' "$XDG_RUNTIME_DIR" "$WAYLAND_DISPLAY"
        return 0
    fi
    return 1
}

_awww_daemon_ready() {
    pgrep -x "$AWWW_DAEMON_NAME" >/dev/null 2>&1 || return 1
    local sock
    if sock="$(_awww_socket_path)"; then
        [[ -S "$sock" ]] || return 1
    fi
    return 0
}

ensure_awww_daemon() {
    if _awww_daemon_ready; then
        return 0
    fi

    if ! pgrep -x "$AWWW_DAEMON_NAME" >/dev/null 2>&1; then
        mkdir -p "$(dirname "$LAST_MEDIA_FILE")"
        setsid -f "$AWWW_DAEMON_BIN" >/dev/null 2>&1 8>&- 9>&- || true
    fi

    # Espera acotada a que awww esté listo.
    local waited=0 limit="${AWWW_READY_TIMEOUT_TICKS:-50}"
    [[ "$limit" =~ ^[0-9]+$ ]] && (( limit > 0 )) || limit=50
    while (( waited < limit )); do
        if _awww_daemon_ready; then
            return 0
        fi
        sleep 0.1
        waited=$(( waited + 1 ))
    done
    return 1
}

ensure_wal_watcher() {
    [[ -x "$WAL_WATCHER_BIN" ]] || return 0
    local ready="$WAL_WATCHER_READY"
    mkdir -p "$(dirname "$WAL_WATCHER_LOCK")" "$(dirname "$ready")"

    local waited=0

    # Otra llamada puede estar arrancando el watcher: esperamos su marca de
    # listo en vez de asumir que el lock ya implica inotifywait activo.
    if ! flock -n "$WAL_WATCHER_LOCK" true 2>/dev/null; then
        while (( waited < 30 )); do
            [[ -f "$ready" ]] && return 0
            sleep 0.05
            waited=$(( waited + 1 ))
        done
        echo "ensure_wal_watcher: el watcher no quedó listo a tiempo" >&2
        return 1
    fi

    rm -f "$ready"
    setsid -f "$WAL_WATCHER_BIN" >/dev/null 2>&1 8>&- 9>&- || true

    waited=0
    while (( waited < 30 )); do
        if [[ -f "$ready" ]] && ! flock -n "$WAL_WATCHER_LOCK" true 2>/dev/null; then
            return 0
        fi
        sleep 0.05
        waited=$(( waited + 1 ))
    done
    echo "ensure_wal_watcher: el watcher no quedó listo a tiempo" >&2
    return 1
}

stop_video_backend() {
    local pid
    while read -r pid; do
        [[ -n "$pid" ]] || continue
        pkill -TERM -P "$pid" 2>/dev/null || true
        kill -TERM "$pid" 2>/dev/null || true
    done < <(pgrep -x mpvpaper 2>/dev/null || true)

    sleep 0.3

    while read -r pid; do
        [[ -n "$pid" ]] || continue
        pkill -KILL -P "$pid" 2>/dev/null || true
        kill -KILL "$pid" 2>/dev/null || true
    done < <(pgrep -x mpvpaper 2>/dev/null || true)
}

show_cached_frame() {
    local path="" frame=""
    [[ -f "$LAST_MEDIA_FILE" ]] || return 0
    IFS= read -r path < "$LAST_MEDIA_FILE" || true
    [[ -n "$path" && -f "$path" ]] || return 0

    case "$(get_type "$path")" in
        image) frame="$path" ;;
        gif|video) frame="$(get_or_create_frame "$path" 2>/dev/null || true)" ;;
        *) return 0 ;;
    esac
    [[ -n "$frame" && -f "$frame" ]] || return 0

    ensure_awww_daemon || return 0
    "$AWW_BIN" img "$frame" --transition-type none 2>/dev/null || true
}

apply_image() {
    local path="$1"
    if [[ "${DRY_RUN:-false}" == "true" ]]; then
        echo "[dry-run] apply_image: $path"
        return 0
    fi
    [[ -f "$path" ]] || return 1

    stop_video_backend
    ensure_awww_daemon || return 1

    local -a targs=(
        img "$path"
        --transition-type "$TRANSITION"
        --transition-duration "$TRANSITION_DUR"
    )
    if [[ "$TRANSITION" == "wipe" || "$TRANSITION" == "wave" ]]; then
        targs+=(--transition-angle "$TRANSITION_ANGLE")
    fi
    targs+=(--transition-step "$TRANSITION_STEP")
    targs+=(--transition-fps "$TRANSITION_FPS")
    "$AWW_BIN" "${targs[@]}" 2>/dev/null
}

apply_video() {
    local path="$1"
    if [[ "${DRY_RUN:-false}" == "true" ]]; then
        echo "[dry-run] apply_video: $path"
        return 0
    fi
    [[ -f "$path" ]] || return 1

    local frame
    frame="$(get_or_create_frame "$path" 2>/dev/null || true)"
    if [[ -n "$frame" && -f "$frame" ]]; then
        ensure_awww_daemon || true
        "$AWW_BIN" img "$frame" --transition-type none 2>/dev/null || true
        sleep 0.1
    fi

    if wallpaper_locked; then
        return 0
    fi

    stop_video_backend
    mkdir -p "$(dirname "$MPVPAPER_LOG")"
    setsid -f "$MPVPAPER_BIN" -o "no-audio --hwdec=vaapi --loop-file=inf" \
        "$MONITOR" "$path" >"$MPVPAPER_LOG" 2>&1 8>&- 9>&-

    local waited=0
    while (( waited < 30 )); do
        if pgrep -x mpvpaper >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.1
        waited=$(( waited + 1 ))
    done
    return 1
}

apply_wallpaper() {
    local path="$1"
    local type
    [[ -f "$path" ]] || return 1
    type="$(get_type "$path")"
    [[ -n "$type" && "$type" != "unknown" ]] || return 1

    if [[ "${DRY_RUN:-false}" == "true" ]]; then
        echo "[dry-run] set-wallpaper: $path"
        return 0
    fi
    [[ -x "$LUCID_SET_WALLPAPER" ]] || return 1

    wallpaper_lock_acquire 30 || return 1

    local rc=0
    if [[ "${SKIP_WAL:-false}" == "true" ]]; then
        case "$type" in
            image) apply_image "$path" || rc=1 ;;
            gif|video) apply_video "$path" || rc=1 ;;
        esac
    else
        # Lucid gestiona el vídeo con LiveWall; detener mpvpaper heredado
        stop_video_backend
        local theme=""
        theme=$(cat "${CURRENT_THEME_FILE:-${HOME}/.cache/current_theme}" 2>/dev/null || true)
        if [[ "$theme" == "pywal" ]]; then
            # El watcher debe estar escuchando antes de que wal escriba sequences
            ensure_wal_watcher || echo "warning: wal-colors-watcher no arrancó a tiempo" >&2
        fi
        # set-wallpaper.sh actualiza wallpaper, estado y paleta
        "$LUCID_SET_WALLPAPER" "$path" || rc=1
    fi

    if (( rc == 0 )); then
        mkdir -p "$(dirname "$LAST_MEDIA_FILE")"
        printf '%s\n' "$path" > "${LAST_MEDIA_FILE}.$$"
        mv -f "${LAST_MEDIA_FILE}.$$" "$LAST_MEDIA_FILE"
        apply_wal_extras || true
    fi

    wallpaper_lock_release
    return "$rc"
}

restore_last_media() {
    local path="" last="" base="" stem="" candidate=""
    local wal_history="${WAL_HISTORY:-$HOME/.cache/wal/wal}"
    local wall_dir="${WALL_DIR:-$HOME/Pictures/wallpapers/1440p}"
    local last_media="${LAST_MEDIA_FILE:-$HOME/.cache/wal/last-media}"

    if [[ -f "$last_media" ]]; then
        IFS= read -r path < "$last_media" || true
    fi

    if [[ -z "$path" || ! -f "$path" ]]; then
        if [[ -f "$wal_history" ]]; then
            last="$(cat "$wal_history" 2>/dev/null || true)"
            base="$(basename "$last")"
            stem="${base%.*}"
            candidate="$(find "$wall_dir" -maxdepth 1 -type f \( \
                -iname "${stem}.mp4" -o -iname "${stem}.webm" -o \
                -iname "${stem}.mkv" -o -iname "${stem}.gif" \
            \) -print -quit 2>/dev/null || true)"
            [[ -n "$candidate" ]] && path="$candidate"
        fi
    fi

    [[ -n "$path" && -f "$path" ]] || return 0
    apply_wallpaper "$path" || true
}

apply_last_wallpaper() {
    restore_last_media
}
