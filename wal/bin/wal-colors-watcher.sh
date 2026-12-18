#!/usr/bin/env bash
# wal-colors-watcher.sh — aplica la paleta pywal en cuanto wal escribe
# ~/.cache/wal/sequences: actualiza terminales abiertas, fastfetch y pywalfox.
# Instancia única por usuario mediante flock; escribe WAL_WATCHER_READY cuando
# inotifywait ya está escuchando (handshake con ensure_wal_watcher).
set -euo pipefail

WAL_DIR="${WAL_DIR:-$HOME/.cache/wal}"
SEQUENCES="$WAL_DIR/sequences"
LOCK_FILE="${WAL_WATCHER_LOCK:-${XDG_RUNTIME_DIR:-/tmp}/wal-colors-watcher.lock}"
READY_FILE="${WAL_WATCHER_READY:-${LOCK_FILE}.ready}"
FASTFETCH_GEN="${FASTFETCH_GEN:-$HOME/.config/fastfetch/gen_fastfetch.sh}"

mkdir -p "$WAL_DIR" "$(dirname "$LOCK_FILE")" "$(dirname "$READY_FILE")"

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    exit 0
fi

if ! command -v inotifywait >/dev/null 2>&1; then
    echo "wal-colors-watcher: inotifywait not found" >&2
    exit 1
fi

broadcast_sequences() {
    [[ -r "$SEQUENCES" ]] || return 0

    local tty
    while IFS= read -r tty; do
        [[ -n "$tty" && "$tty" != "?" ]] || continue
        [[ -w "/dev/$tty" ]] || continue
        cat "$SEQUENCES" > "/dev/$tty" 2>/dev/null || true
    done < <(
        ps -eo pid=,ppid=,tty=,comm= | awk '
            { comm[$1] = $4; ppid[$1] = $2; tty[$1] = $3 }
            END {
                for (pid in comm) {
                    parent = comm[ppid[pid]]
                    if ((comm[pid] == "fish" || comm[pid] == "btop") && parent == "foot" && tty[pid] ~ /^pts\//)
                        print tty[pid]
                }
            }
        ' | sort -u
    )
}

run_update() {
    # wal escribe sequences antes de terminar colors.sh/colors.json; esperamos
    # un instante para que el resto de la paleta quede asentada.
    sleep 0.12

    local theme
    theme=$(cat "$HOME/.cache/current_theme" 2>/dev/null || true)

    if [[ "$theme" == "pywal" ]]; then
        broadcast_sequences
    fi

    if [[ "$theme" == "pywal" && -x "$FASTFETCH_GEN" ]]; then
        # El recoloreado en vivo de las terminales ya abiertas lo hace
        # broadcast_sequences (OSC 4); aquí solo se regenera config.jsonc para
        # las terminales que se abran a partir de ahora.
        "$FASTFETCH_GEN" >/dev/null 2>&1 || true
    fi

    if [[ "$theme" == "pywal" ]] && command -v pywalfox >/dev/null 2>&1; then
        pywalfox update >/dev/null 2>&1 || true
    fi
}

# Estado inicial: deja fastfetch listo y, si pywal es el tema activo, empuja la
# paleta actual a las terminales abiertas.
run_update

INOTIFY_PID=""
cleanup() {
    rm -f "$READY_FILE"
    if [[ -n "$INOTIFY_PID" ]]; then
        kill "$INOTIFY_PID" 2>/dev/null || true
        wait "$INOTIFY_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'exit 0' TERM INT HUP

inotifywait -m -e close_write -e moved_to --format '%f' "$WAL_DIR" 2>/dev/null > >(
    while IFS= read -r changed; do
        [[ "$changed" == "sequences" ]] || continue
        run_update
    done
) &
INOTIFY_PID=$!

# Handshake: solo tras el primer barrido (run_update inicial + watch activo)
# marcamos el watcher como disponible para ensure_wal_watcher.
touch "$READY_FILE"
wait "$INOTIFY_PID"
