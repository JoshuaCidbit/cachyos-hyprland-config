#!/usr/bin/env bash
# Todo se ejecuta en un temporal (TMPDIR) con fakes; no toca la config real.

set -uo pipefail

WAL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_DIR="${WAL_AUTO_TEST_DIR:-${TMPDIR:-/tmp}/wal-auto-tests}"
rm -rf "$TEST_DIR"
mkdir -p "$TEST_DIR/wall" "$TEST_DIR/cache" "$TEST_DIR/bin"

touch "$TEST_DIR/wall/Alpha.jpg" "$TEST_DIR/wall/Beta.png"
echo "30min" > "$TEST_DIR/cache/auto-rotate.conf"

export PATH="$TEST_DIR/bin:${WAL_ROOT}/tests/fixtures:$PATH"
export AUTO_ROTATE_FILE="$TEST_DIR/cache/auto-rotate.conf"
export LAST_ROTATION_EPOCH_FILE="$TEST_DIR/cache/last-rotation-epoch"
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon.lock"
export AUTO_TICK_SECS=1
export WALL_DIR="$TEST_DIR/wall"
export LAST_MEDIA_FILE="$TEST_DIR/cache/last-media"
export FAVORITES_FILE="$TEST_DIR/cache/favorites"
export GAMEMODE_LOCK="$TEST_DIR/cache/gamemode.lock"
export LUCID_GAMEMODE_MARKER="$TEST_DIR/cache/lucid-gamemode"
export FULLSCREEN_LOCK="$TEST_DIR/cache/fullscreen.lock"
export ROFI_CALL_COUNT="$TEST_DIR/cache/rofi-count"
export ROFI_ARGS_LOG="$TEST_DIR/cache/rofi-args.txt"
export DRY_RUN=false

# Variables de color que espera build_grid_theme (solo se usa en el submenú)
export color0="#11111b" color1="#89b4fa" color2="#a6e3a1" color3="#f9e2af"
export color4="#89dceb" color5="#cba6f7" color6="#94e2d5" color7="#bac2de"

source "${WAL_ROOT}/lib/config.sh"
source "${WAL_ROOT}/lib/locks.sh"
source "${WAL_ROOT}/lib/theme.sh"
source "${WAL_ROOT}/lib/media.sh"
source "${WAL_ROOT}/lib/picker.sh"
source "${WAL_ROOT}/lib/auto.sh"

PASS=0; FAIL=0
check() {
    if [[ "$2" == "$3" ]]; then echo "PASS: $1"; PASS=$((PASS+1));
    else echo "FAIL: $1 | esperado=[${2}] actual=[${3}]"; FAIL=$((FAIL+1)); fi
}

echo "== A1: prioridad de AUTO_ROTATE =="
check "A1 default -> off" "off" "$(WAL_ROOT="$WAL_ROOT" env -u AUTO_ROTATE -u WALL_AUTO_ROTATE bash -c 'source "$WAL_ROOT/lib/config.sh"; echo "$AUTO_ROTATE"')"
check "A1 entorno AUTO_ROTATE respetado" "30min" "$(WAL_ROOT="$WAL_ROOT" AUTO_ROTATE=30min bash -c 'source "$WAL_ROOT/lib/config.sh"; echo "$AUTO_ROTATE"')"
check "A1 wal.conf WALL_AUTO_ROTATE respetado" "1h" "$(printf 'WALL_AUTO_ROTATE="1h"\n' > "$TEST_DIR/cache/wal.conf"; WAL_ROOT="$WAL_ROOT" WAL_CONF="$TEST_DIR/cache/wal.conf" bash -c 'source "$WAL_ROOT/lib/config.sh"; echo "$AUTO_ROTATE"')"
check "A1 entorno gana sobre wal.conf" "2h" "$(WAL_ROOT="$WAL_ROOT" AUTO_ROTATE=2h WAL_CONF="$TEST_DIR/cache/wal.conf" bash -c 'source "$WAL_ROOT/lib/config.sh"; echo "$AUTO_ROTATE"')"

echo "== A2: cancelar el submenú no apaga la rotación =="
echo "30min" > "$AUTO_ROTATE_FILE"
export FAKE_ROFI_RC=1
export ROFI_SELECTED="$TEST_DIR/cache/rofi-selected.txt"
echo "1 hora" > "$ROFI_SELECTED"
AUTO_ROTATE=30min
_pick_auto_interval
check "A2 archivo intacto tras Esc" "30min" "$(cat "$AUTO_ROTATE_FILE")"
check "A2 AUTO_ROTATE intacto" "30min" "$AUTO_ROTATE"
unset FAKE_ROFI_RC

echo "== A3: 'No cambiar' escribe off; selección válida persiste =="
export FAKE_ROFI_RC=0
echo "No cambiar" > "$ROFI_SELECTED"
_pick_auto_interval
check "A3 No cambiar -> off" "off" "$(cat "$AUTO_ROTATE_FILE")"
echo "2 horas" > "$ROFI_SELECTED"
_pick_auto_interval
check "A3 2 horas -> 2h" "2h" "$(cat "$AUTO_ROTATE_FILE")"
echo "30min" > "$AUTO_ROTATE_FILE"

echo "== A4: pick_random_wallpaper =="
picked="$(pick_random_wallpaper)"
check "A4 devuelve ruta existente bajo WALL_DIR" "yes" "$([[ -f "$picked" && "$picked" == "$WALL_DIR/"* ]] && echo yes || echo no)"

echo "== A5: daemon con hot-reload, vencimiento y apply fallido =="
# apply_wallpaper fake: registra cada intento; falla el primero para probar
# que el daemon sobrevive (el entrypoint real usa set -e).
: > "$TEST_DIR/cache/apply.log"
export APPLY_LOG="$TEST_DIR/cache/apply.log"
export FAIL_FIRST_FILE="$TEST_DIR/cache/fail-first"
export FAIL_ALWAYS_FILE="$TEST_DIR/cache/fail-always"
touch "$FAIL_FIRST_FILE"
apply_wallpaper() {
    printf '%s\n' "$1" >> "$APPLY_LOG"
    if [[ -f "$FAIL_ALWAYS_FILE" ]]; then
        return 1
    fi
    if [[ -f "$FAIL_FIRST_FILE" ]]; then
        rm -f "$FAIL_FIRST_FILE"
        return 1
    fi
    return 0
}
# Arranca con off -> el daemon debe seguir vivo esperando activación.
echo "off" > "$AUTO_ROTATE_FILE"
rm -f "$LAST_ROTATION_EPOCH_FILE" "$ROFI_ARGS_LOG"
: > "$APPLY_LOG"
AUTO_ROTATE=off
run_auto_rotation &
DAEMON_PID=$!
sleep 0.4
check "A5 daemon vivo con off" "yes" "$(kill -0 "$DAEMON_PID" 2>/dev/null && echo yes || echo no)"
check "A5 no aplicó con off" "0" "$(wc -l < "$APPLY_LOG" 2>/dev/null || echo 0)"
check "A5 no abrió rofi" "no" "$([[ -f "$ROFI_ARGS_LOG" ]] && echo yes || echo no)"
# Activar en caliente escribiendo lo mismo que hace la tecla 't'
echo "30min" > "$AUTO_ROTATE_FILE"
sleep 1.5
check "A5 ancló epoch al activarse" "yes" "$([[ -f "$LAST_ROTATION_EPOCH_FILE" ]] && echo yes || echo no)"
# Forzar vencimiento y dejar que el daemon lo recoja en el siguiente tick
printf '1\n' > "$LAST_ROTATION_EPOCH_FILE"
sleep 3
check "A5 reintentó tras apply fallido" "yes" "$([[ "$(wc -l < "$APPLY_LOG" 2>/dev/null || echo 0)" -ge 2 ]] && echo yes || echo no)"
check "A5 epoch reescrito tras aplicar" "yes" "$([[ "$(cat "$LAST_ROTATION_EPOCH_FILE")" -gt 1 ]] && echo yes || echo no)"
kill "$DAEMON_PID" 2>/dev/null || true
wait "$DAEMON_PID" 2>/dev/null || true

echo "== A6: fullscreen no impide aplicar (el vídeo se pausa aparte) =="
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon-a6.lock"
rm -f "$LAST_ROTATION_EPOCH_FILE" "$FULLSCREEN_LOCK" "$GAMEMODE_LOCK" "$LUCID_GAMEMODE_MARKER"
: > "$APPLY_LOG"
echo "30min" > "$AUTO_ROTATE_FILE"
printf '1\n' > "$LAST_ROTATION_EPOCH_FILE"
touch "$FULLSCREEN_LOCK"
AUTO_ROTATE=30min
run_auto_rotation &
DAEMON_PID=$!
sleep 2.5
check "A6 aplica con fullscreen lock" "yes" "$([[ "$(wc -l < "$APPLY_LOG" 2>/dev/null || echo 0)" -ge 1 ]] && echo yes || echo no)"
kill "$DAEMON_PID" 2>/dev/null || true
wait "$DAEMON_PID" 2>/dev/null || true
rm -f "$FULLSCREEN_LOCK"

echo "== A6b: GameMode pospone la rotación =="
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon-a6b.lock"
rm -f "$LAST_ROTATION_EPOCH_FILE"
: > "$APPLY_LOG"
printf '1\n' > "$LAST_ROTATION_EPOCH_FILE"
touch "$GAMEMODE_LOCK"
AUTO_ROTATE=30min
run_auto_rotation &
DAEMON_PID=$!
sleep 2.5
check "A6b sin apply con GameMode" "0" "$(wc -l < "$APPLY_LOG" 2>/dev/null || echo 0)"
kill "$DAEMON_PID" 2>/dev/null || true
wait "$DAEMON_PID" 2>/dev/null || true
rm -f "$GAMEMODE_LOCK"

echo "== A7: --auto no llama a rofi (entrypoint con fakes) =="
echo "off" > "$AUTO_ROTATE_FILE"
rm -f "$ROFI_ARGS_LOG"
# El entrypoint valida el entorno; se le da un fake de wal/colors para que
# llegue a la rama --auto sin tocar nada real.
export WAL_BIN=true
export AUTO_ROTATE=off
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon2.lock"
timeout 2 env \
    AUTO_ROTATE_FILE="$AUTO_ROTATE_FILE" AUTO_DAEMON_LOCK="$AUTO_DAEMON_LOCK" \
    AUTO_TICK_SECS=1 LAST_ROTATION_EPOCH_FILE="$TEST_DIR/cache/epoch2" \
    WALL_DIR="$WALL_DIR" WAL_BIN=true FRAME_CACHE="$TEST_DIR/cache/frames" \
    PATH="$PATH" ROFI_ARGS_LOG="$ROFI_ARGS_LOG" ROFI_CALL_COUNT="$ROFI_CALL_COUNT" \
    WAL_ROOT="$WAL_ROOT" \
    bash -c 'source "$WAL_ROOT/lib/colors.sh"; exec "$WAL_ROOT/bin/wallpaper_picker.sh" --auto' \
    >/dev/null 2>&1 || true
check "A7 rofi jamás invocado por --auto" "no" "$([[ -f "$ROFI_ARGS_LOG" ]] && echo yes || echo no)"

export RESTORE_LOG="$TEST_DIR/cache/restore.log"
restore_last_media() {
    printf 'restore\n' >> "$RESTORE_LOG"
    return 0
}

reset_daemon_state() {
    : > "$APPLY_LOG"
    : > "$RESTORE_LOG"
    rm -f "$FAIL_ALWAYS_FILE" "$FULLSCREEN_LOCK" "$GAMEMODE_LOCK" "$LUCID_GAMEMODE_MARKER"
}

echo "== A8: arranque con rotación vencida rota sin restaurar el viejo =="
reset_daemon_state
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon-a8.lock"
echo "30min" > "$AUTO_ROTATE_FILE"
printf '1\n' > "$LAST_ROTATION_EPOCH_FILE"
AUTO_ROTATE=30min
run_auto_rotation &
DAEMON_PID=$!
sleep 1.0
check "A8 aplica wallpaper al arrancar vencido" "yes" "$([[ "$(wc -l < "$APPLY_LOG")" -ge 1 ]] && echo yes || echo no)"
check "A8 no restaura el wallpaper viejo" "0" "$(wc -l < "$RESTORE_LOG")"
check "A8 epoch actualizado" "yes" "$([[ "$(cat "$LAST_ROTATION_EPOCH_FILE")" -gt 1 ]] && echo yes || echo no)"
kill "$DAEMON_PID" 2>/dev/null || true
wait "$DAEMON_PID" 2>/dev/null || true

echo "== A9: arranque con rotación vigente restaura una sola vez =="
reset_daemon_state
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon-a9.lock"
echo "30min" > "$AUTO_ROTATE_FILE"
date +%s > "$LAST_ROTATION_EPOCH_FILE"
AUTO_ROTATE=30min
run_auto_rotation &
DAEMON_PID=$!
sleep 1.6
check "A9 restaura una sola vez" "1" "$(wc -l < "$RESTORE_LOG")"
check "A9 no aplica wallpaper todavía" "0" "$(wc -l < "$APPLY_LOG")"
kill "$DAEMON_PID" 2>/dev/null || true
wait "$DAEMON_PID" 2>/dev/null || true

echo "== A10: arranque con rotación off restaura una sola vez =="
reset_daemon_state
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon-a10.lock"
echo "off" > "$AUTO_ROTATE_FILE"
rm -f "$LAST_ROTATION_EPOCH_FILE"
AUTO_ROTATE=off
run_auto_rotation &
DAEMON_PID=$!
sleep 1.4
check "A10 restaura una sola vez con off" "1" "$(wc -l < "$RESTORE_LOG")"
check "A10 no aplica con off" "0" "$(wc -l < "$APPLY_LOG")"
kill "$DAEMON_PID" 2>/dev/null || true
wait "$DAEMON_PID" 2>/dev/null || true

echo "== A11: epoch ausente/vacío/corrupto/negativo se ancla sin romper =="
check "A11 _valid_epoch acepta numérico" "yes" "$(_valid_epoch 1770000000 && echo yes || echo no)"
check "A11 _valid_epoch rechaza vacío" "no" "$(_valid_epoch "" && echo yes || echo no)"
check "A11 _valid_epoch rechaza texto" "no" "$(_valid_epoch abc && echo yes || echo no)"
check "A11 _valid_epoch rechaza negativo" "no" "$(_valid_epoch -5 && echo yes || echo no)"
check "A11 _valid_epoch rechaza cero" "no" "$(_valid_epoch 0 && echo yes || echo no)"
a11_idx=0
for variant in missing empty text negative; do
    a11_idx=$((a11_idx + 1))
    reset_daemon_state
    export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon-a11-${a11_idx}.lock"
    echo "30min" > "$AUTO_ROTATE_FILE"
    case "$variant" in
        missing)  rm -f "$LAST_ROTATION_EPOCH_FILE" ;;
        empty)    : > "$LAST_ROTATION_EPOCH_FILE" ;;
        text)     printf 'abc\n' > "$LAST_ROTATION_EPOCH_FILE" ;;
        negative) printf '%s\n' '-5' > "$LAST_ROTATION_EPOCH_FILE" ;;
    esac
    AUTO_ROTATE=30min
    run_auto_rotation &
    DAEMON_PID=$!
    sleep 0.7
    check "A11 [$variant] restaura lo anterior" "1" "$(wc -l < "$RESTORE_LOG")"
    check "A11 [$variant] no rota con epoch inválido" "0" "$(wc -l < "$APPLY_LOG")"
    anchored="$(cat "$LAST_ROTATION_EPOCH_FILE" 2>/dev/null || true)"
    check "A11 [$variant] ancla epoch numérico" "yes" "$([[ "$anchored" =~ ^[0-9]+$ && "$anchored" -gt 0 ]] && echo yes || echo no)"
    kill "$DAEMON_PID" 2>/dev/null || true
    wait "$DAEMON_PID" 2>/dev/null || true
done

echo "== A12: reintentos rápidos acotados antes del tick normal =="
reset_daemon_state
export AUTO_DAEMON_LOCK="$TEST_DIR/cache/daemon-a12.lock"
echo "30min" > "$AUTO_ROTATE_FILE"
printf '1\n' > "$LAST_ROTATION_EPOCH_FILE"
touch "$FAIL_ALWAYS_FILE"
AUTO_ROTATE=30min AUTO_TICK_SECS=30
run_auto_rotation &
DAEMON_PID=$!
sleep 6.5
attempts="$(wc -l < "$APPLY_LOG")"
check "A12 máximo 3 reintentos rápidos (4 intentos)" "4" "$attempts"
check "A12 no restaura mientras reintenta rotar" "0" "$(wc -l < "$RESTORE_LOG")"
sleep 1.2
check "A12 tras agotar reintentos vuelve al tick" "4" "$(wc -l < "$APPLY_LOG")"
kill "$DAEMON_PID" 2>/dev/null || true
wait "$DAEMON_PID" 2>/dev/null || true
rm -f "$FAIL_ALWAYS_FILE"

echo "== RESULT: auto_rotate pass=${PASS} fail=${FAIL}"
[[ $FAIL -eq 0 ]]
