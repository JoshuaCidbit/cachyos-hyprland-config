#!/usr/bin/env bash
# Genera ~/.config/fastfetch/config.jsonc con colores por ÍNDICES BASE 0-15 de
# los slots de pywal. El recoloreado en vivo de terminales ya abiertas lo hace
# wal-colors-watcher.sh (broadcast de sequences OSC 4), que solo redefine los
# índices 0-15 — los índices extendidos 16-255 quedan congelados con el color
# con el que se imprimieron. Escritura atómica: temporal + mv.
set -euo pipefail

CONFIG_FILE="${FASTFETCH_CONFIG:-$HOME/.config/fastfetch/config.jsonc}"

# El índice del slot mismo: es el que OSC 4 repinta en caliente (pywal define
# los 16 índices 0-15 en sequences). No se parsea el hex de colors.sh: su
# matiz exacto no cabe en 0-15 y desviarse a 16-255 rompería el recoloreado.
ansi_for_slot() {
    printf '\\u001b[38;5;%dm' "$1"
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
