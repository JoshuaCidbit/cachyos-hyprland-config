#!/usr/bin/env bash
# tests/picker_flow_test.sh — Tests de integración del picker con fake rofi
# ─────────────────────────────────────────────────────────────────────────────
# Escenarios:
#   F1: flujo completo de rotación (t -> submenu 30min -> picker final con -mesg)
#   F2: picker carga intervalo persistido desde AUTO_ROTATE_FILE
#   F3: sin intervalo activo -> picker sin -mesg
#   F4: tecla f -> __TOGGLE__ -> refrescar -> Enter aplica

WAL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

source "${WAL_ROOT}/lib/config.sh"
source "${WAL_ROOT}/lib/colors.sh"
source "${WAL_ROOT}/lib/media.sh"
source "${WAL_ROOT}/lib/picker.sh"
source "${WAL_ROOT}/lib/auto.sh"
source "${WAL_ROOT}/lib/theme.sh"

export PATH="${WAL_ROOT}/tests/fixtures:$PATH"

WAL_TEST_ROOT="${WAL_TEST_ROOT:-${TMPDIR:-/tmp}/wal-tests}"
mkdir -p "$WAL_TEST_ROOT"
export ROFI_CALL_COUNT="$WAL_TEST_ROOT/rofi-call-count"
export ROFI_ARGS_LOG="$WAL_TEST_ROOT/rofi-args-log.txt"
export ROFI_SELECTED="$WAL_TEST_ROOT/rofi-selected.txt"

export FAVORITES_FILE=$WAL_TEST_ROOT/favorites
export WALL_DIR=$WAL_TEST_ROOT/wall
export FAKE_ROFI_RC=0
SIMPLE_MODE=false

PASS=0; FAIL=0
check() {
    if [[ "$2" == "$3" ]]; then echo "PASS: $1"; PASS=$((PASS+1));
    else echo "FAIL: $1 | esperado=[${2}] actual=[${3}]"; FAIL=$((FAIL+1)); fi
}
has_mgrep() { grep -q -- -mesg "$1" 2>/dev/null && echo yes || echo no; }

reset_all() {
    rm -f "$WAL_TEST_ROOT/rofi-call-count" "$WAL_TEST_ROOT/rofi-args-log.txt" "$WAL_TEST_ROOT/rofi-selected.txt" "$WAL_TEST_ROOT/dispatch-out.txt"
    echo "Alpha.jpg" > "$WAL_TEST_ROOT/rofi-selected.txt"
    rm -f "${AUTO_ROTATE_FILE:-$WAL_TEST_ROOT/nope}"
}

echo "== F1: flujo completo de rotacion (t -> submenu 30min -> picker final con -mesg) =="
reset_all
export FAKE_MODE=time
AUTO_ROTATE=off
pick_wallpaper > "$WAL_TEST_ROOT/dispatch-out.txt"
check "F1 out (timer->submenu->aplica)" "Alpha.jpg" "$(cat "$WAL_TEST_ROOT/dispatch-out.txt")"
check "F1 archivo persiste intervalo" "30min" "$(cat "${AUTO_ROTATE_FILE:-$WAL_TEST_ROOT/nope}")"
check "F1 -mesg en picker final (rotacion activa)" "yes" "$(has_mgrep "$WAL_TEST_ROOT/rofi-args-log.txt")"

echo "== F2: picker carga intervalo persistido desde archivo =="
reset_all
export FAKE_MODE=""
AUTO_ROTATE=off
echo "30min" > "${AUTO_ROTATE_FILE:-$WAL_TEST_ROOT/nope}"
rm -f "$WAL_TEST_ROOT/rofi-args-log.txt"
out2="$(_pick_grid "todos")"
check "F2 out (seleccion desde picker)" "Alpha.jpg" "$out2"
check "F2 -mesg presente (timer cargado desde archivo)" "yes" "$(has_mgrep "$WAL_TEST_ROOT/rofi-args-log.txt")"

echo "== F3: sin intervalo activo -> picker sin -mesg =="
reset_all
export FAKE_MODE=""
AUTO_ROTATE=off
rm -f "$WAL_TEST_ROOT/rofi-args-log.txt"
out3="$(_pick_grid "todos")"
check "F3 out" "Alpha.jpg" "$out3"
check "F3 -mesg ausente (rotacion off)" "no" "$(has_mgrep "$WAL_TEST_ROOT/rofi-args-log.txt")"

echo "== F4: flujo f -> __TOGGLE__ -> refrescar -> Enter aplica =="
reset_all
export FAKE_MODE=f
AUTO_ROTATE=off
echo "Beta.jpg" > "$WAL_TEST_ROOT/favs"
echo "Beta.jpg" > "$WAL_TEST_ROOT/rofi-selected.txt"
out4="$(pick_wallpaper)"
check "F4 out (f->toggle->refresh->aplica Beta)" "Beta.jpg" "$out4"

echo "== RESULT: picker_flow pass=${PASS} fail=${FAIL}"
[[ $FAIL -eq 0 ]]
