#!/usr/bin/env bash

# Último instante (epoch) en que se aplicó un wallpaper por la rotación
LAST_ROTATION_EPOCH=""
# Archivo donde se persiste el epoch (para que el timer sea persistente
# y calcule "desde ahora" solo en la primera ejecución)
LAST_ROTATION_EPOCH_FILE="${LAST_ROTATION_EPOCH_FILE:-${HOME}/.cache/wal/last-rotation-epoch}"
# Lock de singletón del daemon (fd 7: apply_wallpaper usa 8)
AUTO_DAEMON_LOCK="${AUTO_DAEMON_LOCK:-/tmp/hypr-wallpaper-auto.lock}"
AUTO_TICK_SECS="${AUTO_TICK_SECS:-30}"
AUTO_QUICK_RETRY_MAX="${AUTO_QUICK_RETRY_MAX:-3}"


# Si se usa standalone, asegurar que locks.sh esté disponible
if ! declare -F gamemode_active >/dev/null 2>&1; then
    source "$(dirname "${BASH_SOURCE[0]}")/locks.sh"
fi

_valid_epoch() {
    local value="${1:-}"
    value="${value//$'\r'/}"
    value="${value//[[:space:]]/}"
    [[ "$value" =~ ^[0-9]+$ ]] || return 1
    (( ${#value} <= 12 )) || return 1
    (( 10#$value > 0 ))
}

_read_rotation_epoch() {
    local value=""
    if [[ -n "${LAST_ROTATION_EPOCH:-}" ]]; then
        value="$LAST_ROTATION_EPOCH"
    elif [[ -f "$LAST_ROTATION_EPOCH_FILE" ]]; then
        value="$(cat "$LAST_ROTATION_EPOCH_FILE" 2>/dev/null || true)"
    fi
    value="${value//$'\r'/}"
    value="${value//[[:space:]]/}"
    if _valid_epoch "$value"; then
        printf '%s\n' "$value"
        return 0
    fi
    return 1
}

if [[ -z "${LAST_ROTATION_EPOCH:-}" ]]; then
    LAST_ROTATION_EPOCH="$(_read_rotation_epoch 2>/dev/null || true)"
fi
if ! _valid_epoch "${LAST_ROTATION_EPOCH:-}"; then
    LAST_ROTATION_EPOCH=""
fi

get_auto_interval() {
    case "${AUTO_ROTATE:-off}" in
        off|"")        echo 0 ;;
        30min|30)      echo 1800 ;;
        1h|1|60)       echo 3600 ;;
        2h|2|120)      echo 7200 ;;
        24h|24|1440)   echo 86400 ;;
        *)             echo 0 ;;
    esac
}

_auto_interval_label() {
    case "${AUTO_ROTATE:-off}" in
        30min)  echo "30 min" ;;
        1h)     echo "1 h" ;;
        2h)     echo "2 h" ;;
        24h)    echo "24 h" ;;
        *)      echo "off" ;;
    esac
}

# Devuelve el texto del timer para el picker (barra -mesg de rofi):
#   - ""              → rotación desactivada (no se muestra)
#   - "⏱ HH:MM"      → falta >= 1 hora para el próximo cambio (formato 24h)
#   - "⏱ N min"      → falta < 1 hora (se muestra en minutos)
_timer_mesg() {
    local interval
    interval="$(get_auto_interval)"
    if (( interval <= 0 )); then
        printf ""
        return 0
    fi
    local last_epoch next_epoch next_h next_m
    last_epoch="$(_read_rotation_epoch 2>/dev/null || true)"
    _valid_epoch "$last_epoch" || last_epoch="$(date +%s)"
    next_epoch=$(( 10#$last_epoch + interval ))
    if (( interval >= 3600 )); then
        next_h="$(date -d "@${next_epoch}" +%H)"
        next_m="$(date -d "@${next_epoch}" +%M)"
        printf "⏱ %02d:%02d" "$next_h" "$next_m"
    else
        printf "⏱ %d min" "$(( interval / 60 ))"
    fi
}

_pick_auto_interval() {
    local choice rc=0
    choice="$(printf 'No cambiar\n30 min\n1 hora\n2 horas\n24 horas\n' | \
        rofi -dmenu -i -p "Intervalo de rotacion:" -theme-str "$(build_grid_theme)" -click-to-exit \
        -me-select-entry "" -me-accept-entry "MousePrimary" 2>/dev/null)" || rc=$?
    if (( rc != 0 )); then
        return 0
    fi
    case "$choice" in
        "No cambiar") AUTO_ROTATE="off" ;;
        "30 min")     AUTO_ROTATE="30min" ;;
        "1 hora")     AUTO_ROTATE="1h" ;;
        "2 horas")    AUTO_ROTATE="2h" ;;
        "24 horas")   AUTO_ROTATE="24h" ;;
        *)            return 0 ;;
    esac
    # Persistir el intervalo elegido para que el timer lo muestre en el picker
    if [[ -n "${AUTO_ROTATE_FILE:-}" ]]; then
        mkdir -p "$(dirname "$AUTO_ROTATE_FILE")" 2>/dev/null || true
        printf '%s\n' "$AUTO_ROTATE" > "$AUTO_ROTATE_FILE"
    fi
    return 0
}

# Elige un wallpaper aleatorio (evita repetir el ultimo elegido)
pick_random_wallpaper() {
    local -a candidates=()
    local f
    while IFS= read -r f; do
        [[ -n "${f:-}" ]] || continue
        candidates+=( "$f" )
    done < <(find "$WALL_DIR" -maxdepth 1 -type f \( "${_WALL_EXTS[@]}" \) | sort)

    if [[ ${#candidates[@]} -eq 0 ]]; then
        return 1
    fi

    local pick=""
    local last_used=""
    if [[ -f "${LAST_MEDIA_FILE:-}" ]]; then
        last_used="$(cat "${LAST_MEDIA_FILE:-}" 2>/dev/null || true)"
    fi

    local i
    for ((i = 0; i < 20; i++)); do
        pick="${candidates[$((RANDOM % ${#candidates[@]}))]}"
        if [[ "$pick" != "$last_used" ]]; then
            break
        fi
    done

    printf '%s\n' "$pick"
}

_record_rotation_epoch() {
    LAST_ROTATION_EPOCH="$(date +%s)"
    mkdir -p "$(dirname "$LAST_ROTATION_EPOCH_FILE")" 2>/dev/null || true
    printf '%s\n' "$LAST_ROTATION_EPOCH" > "$LAST_ROTATION_EPOCH_FILE"
}

_auto_startup_restore() {
    # Restaura el último wallpaper una vez al arrancar.
    if declare -F restore_last_media >/dev/null 2>&1; then
        restore_last_media || true
    fi
    return 0
}

# Bucle principal de rotacion: aplica un wallpaper aleatorio al vencer el intervalo
run_auto_rotation() {
    if [[ "$DRY_RUN" == "true" ]]; then
        return 0
    fi

    exec 7>"$AUTO_DAEMON_LOCK"
    flock -n 7 || return 0

    local tick="${AUTO_TICK_SECS:-30}"
    [[ "$tick" =~ ^[0-9]+$ ]] && (( tick > 0 )) || tick=30
    local quick_max="${AUTO_QUICK_RETRY_MAX:-3}"
    [[ "$quick_max" =~ ^[0-9]+$ ]] || quick_max=3

    local interval last_epoch now due sleep_for name path
    local restore_pending=true quick_retries=0 delay
    while true; do
        if [[ -f "${AUTO_ROTATE_FILE:-}" ]]; then
            AUTO_ROTATE="$(cat "${AUTO_ROTATE_FILE}" 2>/dev/null || echo off)"
        fi
        # Relee el epoch desde disco.
        LAST_ROTATION_EPOCH=""
        if [[ -f "$LAST_ROTATION_EPOCH_FILE" ]]; then
            LAST_ROTATION_EPOCH="$(cat "$LAST_ROTATION_EPOCH_FILE" 2>/dev/null || true)"
        fi
        _valid_epoch "${LAST_ROTATION_EPOCH:-}" || LAST_ROTATION_EPOCH=""
        interval="$(get_auto_interval)"

        if (( interval <= 0 )); then
            if $restore_pending; then
                _auto_startup_restore
                restore_pending=false
            fi
            quick_retries=0
            sleep "$tick"
            continue
        fi

        now="$(date +%s)"
        last_epoch="${LAST_ROTATION_EPOCH:-}"
        if ! _valid_epoch "$last_epoch"; then
            # Epoch inválido: restaurar y anclar.
            if $restore_pending; then
                _auto_startup_restore
                restore_pending=false
            fi
            _record_rotation_epoch
            quick_retries=0
            sleep "$tick"
            continue
        fi

        last_epoch=$(( 10#$last_epoch ))
        due=$(( last_epoch + interval ))
        if (( now < due )); then
            if $restore_pending; then
                _auto_startup_restore
                restore_pending=false
            fi
            quick_retries=0
            sleep_for=$(( due - now ))
            (( sleep_for > tick )) && sleep_for="$tick"
            sleep "$sleep_for"
            continue
        fi

        # GameMode sí pospone la rotación hasta desactivarse, para no meter
        # ffmpeg/colores a mitad de una sesión de juego. Fullscreen no bloquea:
        # el vídeo ya queda pausado por LiveWall y el cambio solo actualiza el
        # frame estático y la paleta.
        if gamemode_active; then
            if $restore_pending; then
                _auto_startup_restore
                restore_pending=false
            fi
            quick_retries=0
            sleep "$tick"
            continue
        fi

        # Rotar sin restaurar antes.
        restore_pending=false

        name="$(pick_random_wallpaper)" || name=""
        [[ -n "$name" ]] || { quick_retries=0; sleep "$tick"; continue; }
        path="$name"
        [[ -f "$path" ]] || { quick_retries=0; sleep "$tick"; continue; }

        # Un fallo puntual no debe matar el daemon (el entrypoint usa set -e).
        if apply_wallpaper "$path"; then
            _record_rotation_epoch
            quick_retries=0
            continue
        fi

        quick_retries=$(( quick_retries + 1 ))
        if (( quick_retries <= quick_max )); then
            if (( quick_retries == 1 )); then delay=1; else delay=2; fi
            (( delay > tick )) && delay="$tick"
            sleep "$delay"
        else
            # Volver al tick normal.
            quick_retries=0
            sleep "$tick"
        fi
    done
}
