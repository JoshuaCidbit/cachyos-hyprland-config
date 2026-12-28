#!/usr/bin/env bash

WAL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

source "${WAL_ROOT}/lib/config.sh"
source "${WAL_ROOT}/lib/auto.sh"
source "${WAL_ROOT}/lib/picker.sh"
source "${WAL_ROOT}/lib/theme.sh"
source "${WAL_ROOT}/lib/media.sh"
source "${WAL_ROOT}/lib/backend.sh"

WAL_TEST_ROOT="${WAL_TEST_ROOT:-${TMPDIR:-/tmp}/wal-tests}"
mkdir -p "$WAL_TEST_ROOT"

export FAVORITES_FILE=$WAL_TEST_ROOT/favorites
export WALL_DIR=$WAL_TEST_ROOT/wall
export SIMPLE_MODE=false

touch "${FAVORITES_FILE}"

PASS=0; FAIL=0
check() { # check <nombre> <esperado> <actual>
    if [[ "$2" == "$3" ]]; then
        echo "PASS: $1"; PASS=$((PASS+1))
    else
        echo "FAIL: $1 | esperado=[${2}] actual=[${3}]"; FAIL=$((FAIL+1))
    fi
}

echo "== T1: _build_prompt (prompt limpio) =="
check "prompt limpio" "select wallpaper..." "$(_build_prompt)"

echo "== T2: get_auto_interval (off / intervalos) =="
AUTO_ROTATE=off;        check "intervalo off -> 0" "0" "$(get_auto_interval)"
AUTO_ROTATE=30min;      check "intervalo 30min -> 1800" "1800" "$(get_auto_interval)"
AUTO_ROTATE=1h;          check "intervalo 1h -> 3600" "3600" "$(get_auto_interval)"
AUTO_ROTATE=2h;          check "intervalo 2h -> 7200" "7200" "$(get_auto_interval)"
AUTO_ROTATE=24h;         check "intervalo 24h -> 86400" "86400" "$(get_auto_interval)"
AUTO_ROTATE="garbage";  check "intervalo desconocido -> 0" "0" "$(get_auto_interval)"

echo "== T3: _auto_interval_label =="
AUTO_ROTATE=off;         check "label off" "off" "$(_auto_interval_label)"
AUTO_ROTATE=30min;       check "label 30min" "30 min" "$(_auto_interval_label)"
AUTO_ROTATE=1h;          check "label 1h" "1 h" "$(_auto_interval_label)"
AUTO_ROTATE=2h;          check "label 2h" "2 h" "$(_auto_interval_label)"
AUTO_ROTATE=24h;         check "label 24h" "24 h" "$(_auto_interval_label)"

echo "== T4: _timer_mesg (hora del próximo cambio) =="
AUTO_ROTATE=off;         check "timer off -> vacio" "" "$(_timer_mesg)"
AUTO_ROTATE=30min;       check "timer 30min -> HH:MM" "⏱ $(date -d "+1800 seconds" +%H:%M)" "$(_timer_mesg)"
AUTO_ROTATE=1h;          check "timer 1h -> HH:MM" "⏱ $(date -d "+3600 seconds" +%H:%M)" "$(_timer_mesg)"
AUTO_ROTATE=24h;         check "timer 24h -> HH:MM" "⏱ $(date -d "+86400 seconds" +%H:%M)" "$(_timer_mesg)"

echo "== T5: _load_auto_rotate (recarga desde archivo persistido) =="
AUTO_ROTATE=off
rm -f "${AUTO_ROTATE_FILE:-$WAL_TEST_ROOT/nope}"
check "load: sin archivo -> off" "off" "$(_load_auto_rotate; echo "${AUTO_ROTATE:-off}")"
echo "30min" > "${AUTO_ROTATE_FILE:-$WAL_TEST_ROOT/nope}"
AUTO_ROTATE=off
check "load: archivo 30min -> 30min" "30min" "$(_load_auto_rotate; echo "${AUTO_ROTATE:-off}")"
AUTO_ROTATE=30min
echo "24h" > "${AUTO_ROTATE_FILE:-$WAL_TEST_ROOT/nope}"
check "load: ya activado -> conserva 30min" "30min" "$(_load_auto_rotate; echo "${AUTO_ROTATE:-off}")"
rm -f "${AUTO_ROTATE_FILE:-$WAL_TEST_ROOT/nope}"

echo "== T6: favoritos (is_favorite / toggle_favorite) =="
AUTO_ROTATE=off
rm -f "${FAVORITES_FILE:-$WAL_TEST_ROOT/favorites}"
check "is_favorite: sin archivo -> false" "false" "$(is_favorite "Alpha.jpg" && echo true || echo false)"
toggle_favorite "Alpha.jpg"
check "toggle: agrega favorito" "true" "$(is_favorite "Alpha.jpg" && echo true || echo false)"
toggle_favorite "Alpha.jpg"
check "toggle: quita favorito" "false" "$(is_favorite "Alpha.jpg" && echo true || echo false)"

echo "== T7: apply_image pasa transición/ángulo/step/fps a awww =="
FAKE_AWW="$WAL_TEST_ROOT/fake-awww"
cat > "$FAKE_AWW" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "${FAKE_AWW_ARGS:?}"
EOF
chmod +x "$FAKE_AWW"
export FAKE_AWW_ARGS="$WAL_TEST_ROOT/awww-args"
rm -f "$FAKE_AWW_ARGS"

# Evitar efectos reales (daemon/pkill de mpvpaper) y usar el binario falso
stop_video_backend() { :; }
ensure_awww_daemon() { return 0; }
export AWW_BIN="$FAKE_AWW"
export TRANSITION="wipe" TRANSITION_DUR=1 TRANSITION_ANGLE=45
export TRANSITION_STEP=90 TRANSITION_FPS=60
export DRY_RUN=false
img="$WAL_TEST_ROOT/fake-wallpaper.jpg"; : > "$img"
apply_image "$img"
args="$(tr '\n' ' ' < "$FAKE_AWW_ARGS" 2>/dev/null || true)"
check "apply_image: --transition-type wipe"      "true" "$([[ $args == *"--transition-type wipe"* ]] && echo true || echo false)"
check "apply_image: --transition-angle 45"       "true" "$([[ $args == *"--transition-angle 45"* ]] && echo true || echo false)"
check "apply_image: --transition-step 90"        "true" "$([[ $args == *"--transition-step 90"* ]] && echo true || echo false)"
check "apply_image: --transition-fps 60"         "true" "$([[ $args == *"--transition-fps 60"* ]] && echo true || echo false)"

echo "== T8: apply_video (fullscreen/locked) usa corte seco, no fundido =="
FRAME_CACHE="$WAL_TEST_ROOT/frames"
mkdir -p "$FRAME_CACHE"
: > "$FRAME_CACHE/fake-clip.png"        # frame ya cacheado -> no invoca ffmpeg
rm -f "$FAKE_AWW_ARGS"
wallpaper_locked() { return 0; }        # simular fullscreen/GameMode
vid="$WAL_TEST_ROOT/fake-clip.mp4"; : > "$vid"
apply_video "$vid"; rc=$?
args_v="$(tr '\n' ' ' < "$FAKE_AWW_ARGS" 2>/dev/null || true)"
check "apply_video locked: rc 0"                       "0"     "$rc"
check "apply_video locked: deja el frame (awww img)"   "true"  "$([[ $args_v == *"fake-clip.png"* ]] && echo true || echo false)"
check "apply_video locked: --transition-type none"     "true"  "$([[ $args_v == *"--transition-type none"* ]] && echo true || echo false)"
check "apply_video locked: sin fade"                   "false" "$([[ $args_v == *"fade"* ]] && echo true || echo false)"
check "apply_video locked: sin --transition-duration"  "false" "$([[ $args_v == *"--transition-duration"* ]] && echo true || echo false)"

echo "== T9: apply_wallpaper delega en set-wallpaper.sh de Lucid =="
FAKE_LUCID="$WAL_TEST_ROOT/fake-lucid-set-wallpaper"
LUCID_LOG="$WAL_TEST_ROOT/lucid-calls"
cat > "$FAKE_LUCID" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$1" >> "${FAKE_LUCID_LOG:?}"
EOF
chmod +x "$FAKE_LUCID"
export FAKE_LUCID_LOG="$LUCID_LOG"
rm -f "$FAKE_LUCID_LOG"
export LUCID_SET_WALLPAPER="$FAKE_LUCID"
export LAST_MEDIA_FILE="$WAL_TEST_ROOT/last-media"
export WALLPAPER_LOCK="$WAL_TEST_ROOT/wallpaper.lock"
export HOME="$WAL_TEST_ROOT/home"
mkdir -p "$HOME/.cache/wal"
export SKIP_WAL=false
export DRY_RUN=false
apply_wallpaper "$img"; rc=$?
check "apply_wallpaper: delega en set-wallpaper.sh" "0" "$rc"
check "apply_wallpaper: set-wallpaper.sh recibe la ruta" "$img" "$(cat "$FAKE_LUCID_LOG" 2>/dev/null || true)"
check "apply_wallpaper: actualiza last-media" "$img" "$(cat "$LAST_MEDIA_FILE" 2>/dev/null || true)"
rm -f "$FAKE_LUCID_LOG"
export DRY_RUN=true
apply_wallpaper "$img" >/dev/null
check "apply_wallpaper: --dry-run no invoca set-wallpaper.sh" "false" "$([[ -f "$FAKE_LUCID_LOG" ]] && echo true || echo false)"
export DRY_RUN=false

echo "== T10: apply_wallpaper solo arranca el watcher de pywal con tema pywal =="
WATCHER_LOG="$WAL_TEST_ROOT/watcher-calls"
ensure_wal_watcher() { printf 'called\n' >> "$WATCHER_LOG"; return 0; }
apply_wal_extras() { return 0; }
rm -f "$WATCHER_LOG"
echo "matugen" > "${CURRENT_THEME_FILE:-$HOME/.cache/current_theme}"
apply_wallpaper "$img" >/dev/null
check "tema matugen: no arranca watcher pywal" "false" "$([[ -f "$WATCHER_LOG" ]] && echo true || echo false)"
echo "pywal" > "${CURRENT_THEME_FILE:-$HOME/.cache/current_theme}"
apply_wallpaper "$img" >/dev/null
check "tema pywal: arranca watcher pywal" "true" "$([[ -f "$WATCHER_LOG" ]] && echo true || echo false)"

echo "== RESULT: lib_test pass=${PASS} fail=${FAIL}"
[[ $FAIL -eq 0 ]]
