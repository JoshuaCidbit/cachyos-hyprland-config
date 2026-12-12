#!/usr/bin/env bash
# tests/run_tests.sh — Runner de la suite de tests de wal
# ─────────────────────────────────────────────────────────────────────────────
# Tests incluidos:
#   tests/lib_test.sh       → tests unitarios de librerías (sin deps externas)
#   tests/picker_flow_test.sh → integración del picker con fake rofi
#   tests/auto_rotate_test.sh → daemon --auto (hot-reload, locks, tolerancia)
#
# Uso:
#   bash tests/run_tests.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Raíz temporal única (respeta TMPDIR), eliminada al salir
WAL_TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/wal-tests.XXXXXX")"
export WAL_TEST_ROOT
export WAL_AUTO_TEST_DIR="$WAL_TEST_ROOT/auto"
trap 'rm -rf "$WAL_TEST_ROOT"' EXIT

# Aislar HOME: sin esto la suite modificaría la config real
TEST_HOME="$WAL_TEST_ROOT/home"
mkdir -p "$TEST_HOME/.config/wal" "$TEST_HOME/.cache/wal"
# Directorio de wallpapers que asumen lib_test/picker_flow (evita ruido de find)
mkdir -p "$WAL_TEST_ROOT/wall"
: > "$TEST_HOME/.config/wal/wal.conf"
echo "off" > "$TEST_HOME/.cache/wal/auto-rotate.conf"
export HOME="$TEST_HOME"

bash "${SCRIPT_DIR}/lib_test.sh"
rc1=$?

bash "${SCRIPT_DIR}/picker_flow_test.sh"
rc2=$?

bash "${SCRIPT_DIR}/auto_rotate_test.sh"
rc3=$?

echo "== RESULT: lib=${rc1} picker_flow=${rc2} auto_rotate=${rc3}"
[[ $rc1 -eq 0 && $rc2 -eq 0 && $rc3 -eq 0 ]]
