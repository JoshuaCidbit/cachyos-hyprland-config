#!/usr/bin/env bash
# Pruebas de bin/toggle_wallpaper.sh en un temporal, con un hyprctl falso.
set -uo pipefail
WAL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOGGLE="${WAL_ROOT}/bin/toggle_wallpaper.sh"
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/toggle-wallpaper-test.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT

HOME_DIR="$TEST_DIR/home"
XDG_CONFIG_DIR="$TEST_DIR/config"
RUNTIME_DIR="$TEST_DIR/runtime"
BIN_DIR="$TEST_DIR/bin"
mkdir -p "$HOME_DIR/.cache" "$XDG_CONFIG_DIR/quickshell" "$RUNTIME_DIR" "$BIN_DIR"

cat > "$BIN_DIR/hyprctl" <<'EOF'
#!/usr/bin/env bash
cat "${FAKE_HYPRCTL_JSON:?}"
EOF
chmod +x "$BIN_DIR/hyprctl"

SHELL_KEY="$(printf '%s' "$XDG_CONFIG_DIR/quickshell" | md5sum | cut -c1-8)"
PAUSED_FILE="$RUNTIME_DIR/lucid-live-$SHELL_KEY.paused"
LIVE_FILE="$HOME_DIR/.cache/current_live_wallpaper"
PREFS_FILE="$XDG_CONFIG_DIR/quickshell/lucidprefs/prefs.json"
VIDEO="$TEST_DIR/video.mp4"
FRAME="$TEST_DIR/frame.jpg"
NO_FULLSCREEN="$TEST_DIR/no-fullscreen.json"
FULLSCREEN="$TEST_DIR/fullscreen.json"
: > "$VIDEO"
: > "$FRAME"
printf '[]\n' > "$NO_FULLSCREEN"
printf '[{"class":"game","fullscreen":2}]\n' > "$FULLSCREEN"

PASS=0; FAIL=0
check() {
    if [[ "$2" == "$3" ]]; then
        echo "PASS: $1"; PASS=$((PASS+1))
    else
        echo "FAIL: $1 | esperado=[${2}] actual=[${3}]"; FAIL=$((FAIL+1))
    fi
}
run_toggle() {
    env -u LUCID_LIVE_PAUSED_FILE HOME="$HOME_DIR" \
        XDG_CONFIG_HOME="$XDG_CONFIG_DIR" XDG_RUNTIME_DIR="$RUNTIME_DIR" \
        PATH="$BIN_DIR:$PATH" FAKE_HYPRCTL_JSON="$1" "$TOGGLE"
}
paused_state() {
    if [[ -r "$PAUSED_FILE" ]]; then
        tr -d '[:space:]' < "$PAUSED_FILE"
    else
        echo "missing"
    fi
}

echo "== P1: pausa con live wallpaper activo =="
rm -f "$PAUSED_FILE"
printf '%s\n%s\n' "$VIDEO" "$FRAME" > "$LIVE_FILE"
run_toggle "$NO_FULLSCREEN"
check "escribe estado 1 al pausar" "1" "$(paused_state)"
check "el estado existe como archivo" "yes" "$([[ -f "$PAUSED_FILE" ]] && echo yes || echo no)"

echo "== P2: reanudación normal sin fullscreen =="
run_toggle "$NO_FULLSCREEN"
check "escribe estado 0 al reanudar" "0" "$(paused_state)"
check "el estado sigue existiendo" "yes" "$([[ -f "$PAUSED_FILE" ]] && echo yes || echo no)"

echo "== P3: intento de reanudación con fullscreen =="
run_toggle "$NO_FULLSCREEN"
check "pausa previa escrita" "1" "$(paused_state)"
run_toggle "$FULLSCREEN"
check "fullscreen bloquea reanudación y conserva 1" "1" "$(paused_state)"
run_toggle "$NO_FULLSCREEN"
check "sin fullscreen reanuda a 0" "0" "$(paused_state)"

echo "== P4: ida y vuelta pausar -> reanudar -> pausar -> reanudar =="
run_toggle "$NO_FULLSCREEN"
check "ida: pausa 1" "1" "$(paused_state)"
run_toggle "$NO_FULLSCREEN"
check "vuelta: reanuda 0" "0" "$(paused_state)"
run_toggle "$NO_FULLSCREEN"
check "segunda ida: pausa 1" "1" "$(paused_state)"
run_toggle "$NO_FULLSCREEN"
check "segunda vuelta: reanuda 0" "0" "$(paused_state)"

echo "== P5: idempotencia con wallpapers estáticos =="
rm -f "$PAUSED_FILE"
printf '\n%s\n' "$FRAME" > "$LIVE_FILE"
run_toggle "$NO_FULLSCREEN"
check "estático escribe 0 sin pausar (1er intento)" "0" "$(paused_state)"
run_toggle "$NO_FULLSCREEN"
check "estático se mantiene en 0 (2º intento)" "0" "$(paused_state)"
printf '%s\n%s\n' "$TEST_DIR/missing.mp4" "$FRAME" > "$LIVE_FILE"
run_toggle "$NO_FULLSCREEN"
check "vídeo inexistente no pausa (sigue 0)" "0" "$(paused_state)"

echo "== P6: live wallpapers desactivado en ajustes =="
printf '%s\n%s\n' "$VIDEO" "$FRAME" > "$LIVE_FILE"
mkdir -p "$(dirname "$PREFS_FILE")"
printf '{"liveWallpapers":false}\n' > "$PREFS_FILE"
run_toggle "$NO_FULLSCREEN"
check "ajuste desactivado no pausa (sigue 0)" "0" "$(paused_state)"

echo "== RESULT: toggle_wallpaper pass=${PASS} fail=${FAIL}"
[[ $FAIL -eq 0 ]]
