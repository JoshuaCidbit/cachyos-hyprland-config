#!/usr/bin/env bash
# extra_test.sh — pruebas extra del sistema wal: gen_fastfetch (índices base
# 0-15 repintables por OSC 4), watcher (instancia única vía flock),
# restore_last_media, locks y backend awww.
# Se corre con la suite: bash wal/tests/run_tests.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WAL_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# Preferimos el gen del repo (mirror) sobre el instalado: el test valida el
# comportamiento nuevo, no una versión vieja del live.
GEN="${FASTFETCH_GEN:-$WAL_ROOT/../fastfetch/gen_fastfetch.sh}"
[[ -x "$GEN" ]] || GEN="$HOME/.config/fastfetch/gen_fastfetch.sh"

PASS=0; FAIL=0
# Patrón de escape literal tal como aparece en config.jsonc (\u001b…).
IDX_PAT_4='\u001b[38;5;4m'

check() {
    local name="$1" expected="$2" actual="$3"
    if [[ "$actual" == "$expected" ]]; then
        PASS=$(( PASS + 1 ))
        echo "PASS: $name"
    else
        FAIL=$(( FAIL + 1 ))
        echo "FAIL: $name | esperado=[$expected] actual=[$actual]"
    fi
}

WATCHER_PID=""
TEST_HOME="$(mktemp -d)"
cleanup() {
    if [[ -n "${WATCHER_PID:-}" ]]; then
        kill "$WATCHER_PID" 2>/dev/null || true
        wait "$WATCHER_PID" 2>/dev/null || true
    fi
    rm -rf "$TEST_HOME"
}
trap cleanup EXIT
mkdir -p "$TEST_HOME/.config/fastfetch" "$TEST_HOME/.cache/wal"
PYWAL_COLORS_SH="$TEST_HOME/.cache/wal/colors.sh"
FASTFETCH_CONFIG="$TEST_HOME/.config/fastfetch/config.jsonc"

gen_config() { env PYWAL_COLORS_SH="$1" FASTFETCH_CONFIG="$FASTFETCH_CONFIG" bash "$GEN"; }

echo "== F1: gen_fastfetch emite índices base 0-15 (OSC 4) =="
cat > "$PYWAL_COLORS_SH" <<'EOF'
color2='#a6e3a1'
color3='#f9e2af'
color4='#89b4fa'
color6='#94e2d5'
color12='#f5c2e7'
color14='#a6e3a1'
EOF
gen_config "$PYWAL_COLORS_SH"
# El gen no debe parsear hex: usa el índice del slot mismo (0-15), que es lo
# único que OSC 4 repinta en caliente. Verificamos el contenido exacto:
check "constants color4 -> índice 4" "true" "$([[ $(tr -d '\n' < "$FASTFETCH_CONFIG") == *'\u001b[38;5;4m'* ]] && echo true || echo false)"
check "constants color2 -> índice 2" "true" "$([[ $(tr -d '\n' < "$FASTFETCH_CONFIG") == *'\u001b[38;5;2m'* ]] && echo true || echo false)"
check "constants color6 -> índice 6" "true" "$([[ $(tr -d '\n' < "$FASTFETCH_CONFIG") == *'\u001b[38;5;6m'* ]] && echo true || echo false)"
check "logo color12 -> índice 12"    "true" "$([[ $(tr -d '\n' < "$FASTFETCH_CONFIG") == *'38;5;12m'* ]] && echo true || echo false)"
check "logo color14 -> índice 14"    "true" "$([[ $(tr -d '\n' < "$FASTFETCH_CONFIG") == *'38;5;14m'* ]] && echo true || echo false)"
check "sin truecolor en el config"   "false" "$([[ $(tr -d '\n' < "$FASTFETCH_CONFIG") == *'38;2;'* ]] && echo true || echo false)"

echo "== F2: índices base exactos de los slots pywal =="
rm -f "$PYWAL_COLORS_SH"
gen_config "$PYWAL_COLORS_SH"
bad=$(grep -oE '38;5;([0-9]+)' "$FASTFETCH_CONFIG" | sed 's/38;5;//' | sort -un | awk '$1>15' | head -1)
check "sin índices > 15" "" "$bad"
idxs=$(grep -oE '38;5;([0-9]+)' "$FASTFETCH_CONFIG" | sed 's/38;5;//' | sort -un | tr '\n' ',')
check "solo índices de slots 0-15" "2,3,4,6,12,14," "$idxs"

echo "== F3: fallback con colors.sh corrupto (hex inválido): el índice del slot no cambia =="
echo 'color4="zzz"' > "$PYWAL_COLORS_SH"
gen_config "$PYWAL_COLORS_SH"
check "corrupto -> índice 4"  "true" "$([[ $(tr -d '\n' < "$FASTFETCH_CONFIG") == *${IDX_PAT_4}* ]] && echo true || echo false)"
bad=$(grep -oE '38;5;([0-9]+)' "$FASTFETCH_CONFIG" | sed 's/38;5;//' | sort -un | awk '$1>15' | head -1)
check "corrupto: sin índices > 15" "" "$bad"

echo "== F4: escritura atómica (config reemplazado, sin temporales) =="
cat > "$PYWAL_COLORS_SH" <<'EOF'
color4='#89b4fa'
EOF
# El contenido es estable entre corridas; verificamos el reemplazo con el
# inode (mv rompe el enlace: el inode cambia aunque el contenido sea igual).
before_inode=$(stat -c '%i' "$FASTFETCH_CONFIG")
gen_config "$PYWAL_COLORS_SH"
check "config reescrito (inode nuevo)" "true" "$([[ $(stat -c '%i' "$FASTFETCH_CONFIG") != "$before_inode" ]] && echo true || echo false)"
check "sin temporales restantes" "0" "$(find "$TEST_HOME/.config/fastfetch" -name 'config.jsonc.*' | wc -l)"

echo "== F5: JSON válido =="
gen_config "$PYWAL_COLORS_SH"
check "json válido" "true" "$(python3 -c "import json,sys; json.load(open('$FASTFETCH_CONFIG')); print('true')" 2>/dev/null || echo false)"

echo "== W1: watcher — instancia única mediante flock =="
WATCHER="$WAL_ROOT/bin/wal-colors-watcher.sh"
[[ -x "$WATCHER" ]] || WATCHER="$HOME/.config/wal/bin/wal-colors-watcher.sh"

WAL_DIR_T="$TEST_HOME/.cache/wal"
LOCK_T="$TEST_HOME/wal-watchers.lock"
READY_T="${LOCK_T}.ready"

# Tomar el lock primero: la segunda instancia debe salir inmediatamente (rc 0).
# El holder mantiene el fd abierto mientras dormimos (flock no retiene el lock
# tras salir: hay que sostenerlo con un proceso vivo).
(
    flock 8
    sleep 4
) 8>"$LOCK_T" & LOCKHOLDER=$!
sleep 0.2

env WAL_DIR="$WAL_DIR_T" WAL_WATCHER_LOCK="$LOCK_T" WAL_WATCHER_READY="$READY_T" \
    timeout 3 "$WATCHER" >/dev/null 2>&1
rc=$?
check "segunda instancia sale sin error" "0" "$([[ $rc -eq 0 ]] && echo 0 || echo "$rc")"

kill "$LOCKHOLDER" 2>/dev/null
wait "$LOCKHOLDER" 2>/dev/null
sleep 0.2

echo "== W2: watcher — escribe READY cuando inotifywait activo =="
env WAL_DIR="$WAL_DIR_T" WAL_WATCHER_LOCK="$LOCK_T" WAL_WATCHER_READY="$READY_T" \
    "$WATCHER" >/dev/null 2>&1 &
WATCHER_PID=$!
ready_ok="false"
for _ in $(seq 1 40); do
    [[ -f "$READY_T" ]] && { ready_ok="true"; break; }
    sleep 0.1
done
check "watcher escribe READY" "true" "$ready_ok"
check "watcher sigue activo" "true" "$(kill -0 "$WATCHER_PID" 2>/dev/null && echo true || echo false)"

kill "$WATCHER_PID" 2>/dev/null || true
wait "$WATCHER_PID" 2>/dev/null || true
WATCHER_PID=""
rm -f "$READY_T"

echo "== R1: restore_last_media — last-media y fallback de historial =="
R1_HOME="$TEST_HOME/r1-home"
R1_LAST="$R1_HOME/.cache/wal/last-media"
R1_HIST="$R1_HOME/.cache/wal/wal"
R1_WALL="$R1_HOME/wallpapers"
mkdir -p "$(dirname "$R1_LAST")" "$R1_WALL"

restore_result() {
    env HOME="$R1_HOME" LAST_MEDIA_FILE="$R1_LAST" WAL_HISTORY="$R1_HIST" \
        WALL_DIR="$R1_WALL" WAL_WATCHER_LOCK="$R1_HOME/watcher.lock" \
        bash -c '
            source "$1/lib/backend.sh"
            apply_wallpaper() { printf "%s\n" "$1"; }
            restore_last_media
        ' _ "$WAL_ROOT"
}

img="$R1_WALL/one.jpg"; : > "$img"
printf '%s\n' "$img" > "$R1_LAST"
check "last-media válido -> aplica ese archivo" "$img" "$(restore_result)"

rm -f "$R1_LAST"
printf '%s\n' "/wallpapers/Alpha.jpg" > "$R1_HIST"
vid="$R1_WALL/Alpha.mp4"; : > "$vid"
check "last-media ausente -> fallback al vídeo homónimo" "$vid" "$(restore_result)"

rm -f "$R1_HIST"
check "sin candidato -> no aplica nada" "" "$(restore_result)"

echo "== L1: lock de wallpaper reentrante (arbiter no se autobloquea) =="
LOCK_T2="$TEST_HOME/wallpaper.lock"
start_ns=$(date +%s%N)
lock_out=$(env WALLPAPER_LOCK="$LOCK_T2" bash -c '
    source "$1/lib/locks.sh"
    wallpaper_lock_acquire 2 || exit 1
    if flock -n "$WALLPAPER_LOCK" true 2>/dev/null; then
        echo unheld; exit 3
    fi
    wallpaper_lock_acquire 2 || exit 2
    wallpaper_lock_acquire 2 || exit 2
    wallpaper_lock_release
    wallpaper_lock_release
    wallpaper_lock_release
    if flock -n "$WALLPAPER_LOCK" true 2>/dev/null; then
        echo ok
    else
        echo locked
    fi
' _ "$WAL_ROOT")
end_ns=$(date +%s%N)
elapsed_ms=$(( (end_ns - start_ns) / 1000000 ))
check "L1 anidado adquiere sin bloquear" "ok" "$lock_out"
check "L1 sin espera de timeout (<1000 ms)" "yes" "$([[ $elapsed_ms -lt 1000 ]] && echo yes || echo no)"

echo "== L2: wallpaper_arbiter restaura sin autobloquearse en el lock =="
ARB_HOME="$TEST_HOME/arb-home"
ARB_BIN="$TEST_HOME/arb-bin"
mkdir -p "$ARB_HOME" "$ARB_BIN"
ARB_IMG="$TEST_HOME/arb-wall.jpg"
: > "$ARB_IMG"
ARB_SET_LOG="$TEST_HOME/arb-set.log"
ARB_SET="$ARB_BIN/fake-set-wallpaper"
cat > "$ARB_SET" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$1" >> "$ARB_SET_LOG"
exit 0
EOF
chmod +x "$ARB_SET"
cat > "$ARB_BIN/hyprctl" <<'EOF'
#!/usr/bin/env bash
echo '[]'
EOF
chmod +x "$ARB_BIN/hyprctl"
printf '%s\n' "$ARB_IMG" > "$ARB_HOME/last-media"
start_ns=$(date +%s%N)
env PATH="$ARB_BIN:$PATH" HOME="$ARB_HOME" \
    WAL_CONF="$ARB_HOME/no-wal.conf" \
    WALLPAPER_LOCK="$ARB_HOME/wallpaper.lock" \
    FULLSCREEN_LOCK="$ARB_HOME/fullscreen.lock" \
    GAMEMODE_LOCK="$ARB_HOME/gamemode.lock" \
    LUCID_GAMEMODE_MARKER="$ARB_HOME/lucid-gamemode" \
    LAST_MEDIA_FILE="$ARB_HOME/last-media" \
    LUCID_SET_WALLPAPER="$ARB_SET" \
    ARB_SET_LOG="$ARB_SET_LOG" \
    WAL_WATCHER_BIN="$ARB_HOME/no-watcher" \
    WAL_COLORS="$ARB_HOME/no-colors.sh" \
    timeout 5 "$WAL_ROOT/bin/wallpaper_arbiter.sh" >/dev/null 2>&1
rc=$?
end_ns=$(date +%s%N)
elapsed_ms=$(( (end_ns - start_ns) / 1000000 ))
check "L2 arbiter termina sin timeout" "0" "$rc"
check "L2 arbiter aplicó el último wallpaper" "$ARB_IMG" "$(cat "$ARB_SET_LOG" 2>/dev/null || true)"
check "L2 arbiter sin espera de 30 s (<3000 ms)" "yes" "$([[ $elapsed_ms -lt 3000 ]] && echo yes || echo no)"

echo "== B1: ensure_awww_daemon espera a que el backend esté listo =="
AWWW_SOCK_T="$TEST_HOME/awww-test.sock"
python3 - "$AWWW_SOCK_T" <<'PY'
import socket, sys
s = socket.socket(socket.AF_UNIX)
s.bind(sys.argv[1])
s.close()
PY
FAKE_PGREP_DIR="$TEST_HOME/fake-pgrep"
mkdir -p "$FAKE_PGREP_DIR"
cat > "$FAKE_PGREP_DIR/pgrep" <<'EOF'
#!/usr/bin/env bash
n="$(cat "$PGREP_COUNT" 2>/dev/null || echo 0)"
n=$((n + 1))
printf '%s\n' "$n" > "$PGREP_COUNT"
(( n < 4 )) && exit 1
exit 0
EOF
chmod +x "$FAKE_PGREP_DIR/pgrep"
PGC="$TEST_HOME/pgrep-count"
mkdir -p "$TEST_HOME/bin-awww"
cat > "$TEST_HOME/bin-awww/true-awww-daemon" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$TEST_HOME/bin-awww/true-awww-daemon"
env PATH="$FAKE_PGREP_DIR:$PATH" PGREP_COUNT="$PGC" \
    AWWW_SOCKET="$AWWW_SOCK_T" AWWW_DAEMON_NAME=fake-awww \
    AWWW_DAEMON_BIN="$TEST_HOME/bin-awww/true-awww-daemon" \
    AWWW_READY_TIMEOUT_TICKS=20 \
    bash -c 'source "$1/lib/backend.sh"; ensure_awww_daemon' _ "$WAL_ROOT" >/dev/null 2>&1
rc=$?
check "B1 espera varios polls hasta estar listo" "0" "$rc"
check "B1 sondeó al menos 3 veces antes de listo" "yes" "$([[ "$(cat "$PGC" 2>/dev/null || echo 0)" -ge 3 ]] && echo yes || echo no)"

echo "== B2: ensure_awww_daemon acota la espera si nunca está listo =="
start_ns=$(date +%s%N)
env PATH="$PATH" AWWW_SOCKET="$TEST_HOME/never.sock" \
    AWWW_DAEMON_NAME=awww-absent-test-name \
    AWWW_DAEMON_BIN="$TEST_HOME/bin-awww/true-awww-daemon" \
    AWWW_READY_TIMEOUT_TICKS=2 \
    bash -c 'source "$1/lib/backend.sh"; ensure_awww_daemon' _ "$WAL_ROOT" >/dev/null 2>&1
rc=$?
end_ns=$(date +%s%N)
elapsed_ms=$(( (end_ns - start_ns) / 1000000 ))
check "B2 devuelve fallo si no está listo" "yes" "$([[ $rc -ne 0 ]] && echo yes || echo no)"
check "B2 espera acotada (<1500 ms)" "yes" "$([[ $elapsed_ms -lt 1500 ]] && echo yes || echo no)"

echo
echo "== RESULT: extra_test pass=$PASS fail=$FAIL"
[[ $FAIL -eq 0 ]]
