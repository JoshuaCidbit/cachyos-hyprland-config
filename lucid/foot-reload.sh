#!/usr/bin/env bash
# foot-reload.sh — recolorea las ventanas de foot abiertas con la paleta activa.
#
# Emite OSC 4/10/11/12/17/19 directamente al PTY de cada proceso descendiente
# de foot. La paleta y el modo (dark/light) se leen del include generado por
# matugen (~/.config/foot/colors-matugen.ini), así que un render nuevo se
# refleja en caliente sin cerrar ni reiniciar foot.
set -euo pipefail

CONFIG="${HOME}/.config/foot/colors-matugen.ini"
MODE=""
DRY_RUN=0

usage() {
    cat <<'EOF'
usage: foot-reload.sh [--mode dark|light] [--config PATH] [--dry-run]

Recolorea en caliente las terminales foot abiertas mediante OSC.
  --mode      fuerza dark o light (por defecto, initial-color-theme del include)
  --config    include de colores generado por matugen
  --dry-run   muestra modo, PTYs y tamaño del payload sin escribir
EOF
}

while (( $# )); do
    case "$1" in
    --mode)
        [[ $# -ge 2 ]] || { usage >&2; exit 2; }
        MODE="$2"
        shift 2
        ;;
    --config)
        [[ $# -ge 2 ]] || { usage >&2; exit 2; }
        CONFIG="${2/#\~/$HOME}"
        shift 2
        ;;
    --dry-run)
        DRY_RUN=1
        shift
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        echo "foot-reload: opción desconocida: $1" >&2
        usage >&2
        exit 2
        ;;
    esac
done

if [[ -n "$MODE" && "$MODE" != dark && "$MODE" != light ]]; then
    echo "foot-reload: --mode debe ser dark o light (recibido: $MODE)" >&2
    exit 2
fi

if [[ ! -r "$CONFIG" ]]; then
    echo "foot-reload: no se puede leer $CONFIG" >&2
    exit 1
fi

python3 - "$CONFIG" "$MODE" "$DRY_RUN" <<'PY'
import errno
import os
import re
import sys

config_path, mode_override, dry_run = sys.argv[1], sys.argv[2], sys.argv[3] == "1"

sections = {"main": {}, "colors-dark": {}, "colors-light": {}}
section = None
try:
    with open(config_path, encoding="utf-8") as fh:
        for raw in fh:
            line = raw.strip()
            if not line or line.startswith("#") or line.startswith(";"):
                continue
            if line.startswith("[") and line.endswith("]"):
                name = line[1:-1].strip()
                section = name if name in sections else None
                continue
            if section is None or "=" not in line:
                continue
            key, value = line.split("=", 1)
            sections[section][key.strip()] = value.strip()
except OSError as exc:
    print(f"foot-reload: no se puede leer {config_path}: {exc}", file=sys.stderr)
    sys.exit(1)

mode = mode_override or sections["main"].get("initial-color-theme", "")
if not mode:
    try:
        mode = open(os.path.expanduser("~/.cache/current_mode"), encoding="utf-8").read().strip()
    except OSError:
        mode = "dark"
if mode not in ("dark", "light"):
    print(f"foot-reload: modo inválido: {mode}", file=sys.stderr)
    sys.exit(2)

colors = sections["colors-" + mode]
if not colors:
    print(f"foot-reload: falta la sección [colors-{mode}] en {config_path}", file=sys.stderr)
    sys.exit(1)


def hex_color(key, default=None):
    value = colors.get(key, default)
    if value is None:
        raise SystemExit(f"foot-reload: falta {key} en [colors-{mode}]")
    value = value.strip().lstrip("#").lower()
    if not re.fullmatch(r"[0-9a-f]{6}", value):
        raise SystemExit(f"foot-reload: color inválido para {key}: {value!r}")
    return value


def rgb(value):
    return f"rgb:{value[0:2]}/{value[2:4]}/{value[4:6]}"


regular = [hex_color(f"regular{i}") for i in range(8)]
bright = [hex_color(f"bright{i}") for i in range(8)]
foreground = hex_color("foreground")
background = hex_color("background")
selection_bg = hex_color("selection-background", colors.get("selection-background", bright[0]))
selection_fg = hex_color("selection-foreground", colors.get("selection-foreground", foreground))

cursor_tokens = colors.get("cursor", "").split()
cursor = cursor_tokens[1] if len(cursor_tokens) >= 2 else (cursor_tokens[0] if cursor_tokens else foreground)
if not re.fullmatch(r"[0-9a-f]{6}", cursor.lstrip("#").lower()):
    cursor = foreground
else:
    cursor = cursor.strip().lstrip("#").lower()

try:
    alpha = float(colors.get("alpha", "0.78"))
except ValueError:
    alpha = 0.78
alpha = min(1.0, max(0.0, alpha))
alpha_byte = int(alpha * 255 + 0.5)

esc, st = "\x1b", "\x1b\\"
parts = []
for i, value in enumerate(regular):
    parts.append(f"{esc}]4;{i};{rgb(value)}{st}")
for i, value in enumerate(bright):
    parts.append(f"{esc}]4;{i + 8};{rgb(value)}{st}")
parts.append(f"{esc}]10;{rgb(foreground)}{st}")
parts.append(f"{esc}]11;rgba:{background[0:2]}/{background[2:4]}/{background[4:6]}/{alpha_byte:02x}{st}")
parts.append(f"{esc}]12;{rgb(cursor)}{st}")
parts.append(f"{esc}]17;{rgb(selection_bg)}{st}")
parts.append(f"{esc}]19;{rgb(selection_fg)}{st}")
payload = "".join(parts).encode("ascii")


def proc_table():
    table = {}
    try:
        names = os.listdir("/proc")
    except OSError:
        return table
    for name in names:
        if not name.isdigit():
            continue
        try:
            stat = open(f"/proc/{name}/stat", encoding="utf-8", errors="replace").read()
            left, right = stat.find("("), stat.rfind(")")
            comm = stat[left + 1:right]
            fields = stat[right + 2:].split()
            ppid = int(fields[1])
            tty_nr = int(fields[4])
        except (OSError, ValueError, IndexError):
            continue
        table[int(name)] = (comm, ppid, tty_nr)
    return table


def tty_path(tty_nr):
    if not tty_nr:
        return None
    major = (tty_nr >> 8) & 0xFFF
    minor = (tty_nr & 0xFF) | ((tty_nr >> 12) & 0xFFF00)
    if 136 <= major <= 143:
        return f"/dev/pts/{(major - 136) * 256 + minor}"
    return None


procs = proc_table()
targets = set()
for pid, (comm, ppid, tty_nr) in procs.items():
    path = tty_path(tty_nr)
    if not path:
        continue
    parent = ppid
    seen = set()
    is_descendant = False
    while parent in procs and parent > 1 and parent not in seen:
        seen.add(parent)
        parent_comm, grandparent, _ = procs[parent]
        if parent_comm in ("foot", "footclient"):
            is_descendant = True
            break
        parent = grandparent
    if is_descendant:
        targets.add(path)

targets = sorted(targets, key=lambda p: int(p.rsplit("/", 1)[1]))

if dry_run:
    print(f"mode={mode}")
    print(f"alpha_byte={alpha_byte:02x}")
    print(f"payload_bytes={len(payload)}")
    for path in targets:
        print(f"pty={path}")
    sys.exit(0)

failures = 0
for path in targets:
    if not os.path.exists(path):
        continue
    try:
        fd = os.open(path, os.O_WRONLY | os.O_NOCTTY | os.O_NONBLOCK)
    except OSError as exc:
        failures += 1
        print(f"foot-reload: no se puede abrir {path}: {exc}", file=sys.stderr)
        continue
    try:
        view = memoryview(payload)
        while view:
            try:
                written = os.write(fd, view)
            except BlockingIOError:
                break
            except OSError as exc:
                if exc.errno not in (errno.EAGAIN, errno.EWOULDBLOCK):
                    failures += 1
                    print(f"foot-reload: error escribiendo en {path}: {exc}", file=sys.stderr)
                break
            if written <= 0:
                break
            view = view[written:]
    finally:
        os.close(fd)
    print(f"reloaded={path}")

sys.exit(1 if failures else 0)
PY
