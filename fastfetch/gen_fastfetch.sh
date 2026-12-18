#!/usr/bin/env bash
# Genera ~/.config/fastfetch/config.jsonc con colores por ÍNDICE 256 leídos de
# la paleta de pywal. El recoloreado en vivo de terminales ya abiertas lo hace
# wal-colors-watcher.sh (broadcast de sequences OSC 4), que solo puede repintar
# índices de paleta — con truecolor el logo quedaría congelado hasta reabrir la
# terminal. Escritura atómica: temporal + mv.
set -euo pipefail

COLORS_SH="${PYWAL_COLORS_SH:-$HOME/.cache/wal/colors.sh}"
CONFIG_FILE="${FASTFETCH_CONFIG:-$HOME/.config/fastfetch/config.jsonc}"

best_256_index() {
    local hex="$1"
    [[ "$hex" =~ ^#[0-9A-Fa-f]{6}$ ]] || return 1
    local r=$((16#${hex:1:2}))
    local g=$((16#${hex:3:2}))
    local b=$((16#${hex:5:2}))
    python3 - "$r" "$g" "$b" <<'PYEOF' 2>/dev/null
import sys
r, g, b = (int(v) for v in sys.argv[1:4])
# Base 16 de xterm: 0-15 siguen la paleta ANSI (no sirve: el broadcast OSC 4
# los recolorea igual), así que solo consideramos el cubo 16-231 y la escala
# de grises 232-255.
best_i, best_d = 16, None
for i in range(16, 232):
    qr, qg, qb = ((i - 16) // 36) * 51, (((i - 16) // 6) % 6) * 51, ((i - 16) % 6) * 51
    d = (r - qr) ** 2 + (g - qg) ** 2 + (b - qb) ** 2
    if best_d is None or d < best_d:
        best_i, best_d = i, d
gray = 8 + round((r * 299 + g * 587 + b * 114) / 1000 * 247 / 255) * 10
gray = max(232, min(255, 232 + round((0.299 * r + 0.587 * g + 0.114 * b - 8) / 10)))
dg = (r - gray) ** 2 + (g - gray) ** 2 + (b - gray) ** 2
print(gray if dg < best_d else best_i)
PYEOF
}

ansi_for_slot() {
    local slot="$1"
    local hex=""
    if [[ -r "$COLORS_SH" ]]; then
        hex=$(sed -n "s/^color${slot}=['\"]\\{0,1\\}\\(#[0-9A-Fa-f]\\{6\\}\\)['\"]\\{0,1\\}$/\\1/p" "$COLORS_SH" | head -n 1)
    fi
    if [[ -n "$hex" ]]; then
        # Mejor vecino de paleta 256 para el hex del slot: mantiene el matiz
        # del wallpaper y sigue recoloreable en vivo vía OSC 4.
        local idx
        idx=$(best_256_index "$hex") && { printf '\\u001b[38;5;%dm' "$idx"; return 0; }
    fi
    # Fallback si colors.sh no existe o no se puede parsear: el índice del slot
    # mismo (recoloreable en vivo por el broadcast de sequences).
    printf '\\u001b[38;5;%dm' "$slot"
}

C1=$(ansi_for_slot 4)    # color4
C2=$(ansi_for_slot 2)    # color2
C3=$(ansi_for_slot 3)    # color3
C4=$(ansi_for_slot 6)    # color6
RESET='\u001b[0m'

LC1D=$(ansi_for_slot 4)  # oscuro/sombra (color4)
LC1L=$(ansi_for_slot 12) # claro/vivo   (color12)
LC2D=$(ansi_for_slot 6)  # oscuro/sombra (color6)
LC2L=$(ansi_for_slot 14) # claro/vivo   (color14)

LOGO_SRC="          ${LC1L}++++++++++++${LC2L}=            \n"
LOGO_SRC+="         ${LC2L}=${LC1L}+++++++++${LC1D}*${LC1L}++    ${LC1L}++       \n"
LOGO_SRC+="        ${LC2L}==${LC1L}++${LC2L}===${LC1L}++++++              \n"
LOGO_SRC+="       ${LC2L}===${LC1L}+++                      \n"
LOGO_SRC+="     ${LC2L}===${LC1L}++++           ${LC2L}====        \n"
LOGO_SRC+="    ${LC1L}+++++++             ${LC2D}--         \n"
LOGO_SRC+="     ${LC2L}===${LC1L}+++                ${LC1L}+++     \n"
LOGO_SRC+="      ${LC1D}**${LC1L}++++               ${LC2L}====    \n"
LOGO_SRC+="       ${LC1L}++++${LC2L}=${LC1L}+${LC1D}*${LC2L}============         \n"
LOGO_SRC+="        ${LC1L}+++${LC2L}=${LC1L}++++++${LC2L}=======          \n"
LOGO_SRC+="         ${LC1L}++++++++++++${LC2L}===           ${RESET}"

mkdir -p "$(dirname "$CONFIG_FILE")"
TMP_FILE=$(mktemp "${CONFIG_FILE}.XXXXXX")
trap 'rm -f "$TMP_FILE"' EXIT

cat <<EOF > "$TMP_FILE"
{
    "\$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
    "logo": {
        "type": "data-raw",
        "source": "$LOGO_SRC"
    },
    "display": {
        "separator": "  ",
        "color": "white",
        "constants": ["\\u001b[37m", "$C1", "$C2", "$C3", "$C4"]
    },
    "modules": [
        "break",
        { "type": "custom", "key": "╭───────────────────────────────────╮" },
        { "type": "kernel", "key": "│ {\$2}{\$1}  kernel", "format": "{\$2}{release>22}{\$1} │" },
        { "type": "command", "key": "│   uptime", "text": "uptime -p | cut -d ' ' -f 2-", "format": "{>22} │" },
        { "type": "shell", "key": "│ {\$2}{\$1}  shell ", "format": "{\$2}{pretty-name>22}{\$1} │" },
        { "type": "command", "key": "│ {\$3}{\$1}  mem   ", "text": "free -m | awk 'NR==2{printf \"%.2f GiB / %.2f GiB\",\$3/1024,\$2/1024}'", "format": "{\$3}{>22}{\$1} │" },
        { "type": "packages", "key": "│   pkgs  ", "format": "{all>22} │" },
        { "type": "command", "key": "│ {\$2}{\$1}  user  ", "text": "echo \$USER", "format": "{\$2}{>22}{\$1} │" },
        { "type": "command", "key": "│   hname ", "text": "hostnamectl hostname", "format": "{>22} │" },
        { "type": "os", "key": "│ {\$4}󰻀{\$1}  distro", "format": "{\$4}{pretty-name>22}{\$1} │" },
        { "type": "custom", "key": "╰───────────────────────────────────╯" },
        "break"
    ]
}
EOF

# El recoloreado en vivo de terminales ya abiertas no va aquí: lo hace
# wal-colors-watcher.sh con el broadcast de sequences (OSC 4) a cada fish/foot.
# fastfetch --watch NO sirve para esto: es una TUI a pantalla completa y al
# correr en primer plano bloqueaba al watcher entero.
mv -f "$TMP_FILE" "$CONFIG_FILE"
trap - EXIT
