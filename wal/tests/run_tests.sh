#!/usr/bin/env bash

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

bash "${SCRIPT_DIR}/extra_test.sh"
rc4=$?

bash "${SCRIPT_DIR}/toggle_wallpaper_test.sh"
rc5=$?

bash "${SCRIPT_DIR}/palette_test.sh"
rc6=$?

bash "${SCRIPT_DIR}/harmonize_test.sh"
rc7=$?

echo "== RESULT: lib=${rc1} picker_flow=${rc2} auto_rotate=${rc3} extra=${rc4} toggle_wallpaper=${rc5} palette=${rc6} harmonize=${rc7}"
[[ $rc1 -eq 0 && $rc2 -eq 0 && $rc3 -eq 0 && $rc4 -eq 0 && $rc5 -eq 0 && $rc6 -eq 0 && $rc7 -eq 0 ]]
