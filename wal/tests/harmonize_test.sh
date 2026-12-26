#!/usr/bin/env bash
# Pruebas de armonización de acentos (lucid/harmonize-scheme.py).
# Corre sin tocar la paleta viva: los paths reales se sombrean con HOME falso.
PASS=0; FAIL=0

check() { # check <nombre> <esperado> <obtenido>
    if [[ "$2" == "$3" ]]; then
        PASS=$((PASS + 1))
    else
        FAIL=$((FAIL + 1))
        printf 'FAIL %s: esperado %s, obtenido %s\n' "$1" "$2" "$3"
    fi
}

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HARMONIZE="$HERE/../../lucid/harmonize-scheme.py"
[[ -f "$HARMONIZE" ]] || HARMONIZE="$HOME/.config/lucid/harmonize-scheme.py"
[[ -f "$HARMONIZE" ]] || { echo "harmonize-scheme.py no encontrado" >&2; exit 1; }
command -v matugen >/dev/null || { echo "matugen no disponible, pruebas de armonización omitidas" >&2; exit 0; }
command -v jq >/dev/null || { echo "jq no disponible" >&2; exit 1; }
python3 -c 'import PIL' 2>/dev/null || { echo "PIL no disponible, pruebas de armonización omitidas" >&2; exit 0; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME/.config/quickshell/lucidprefs"
printf '{"matugenScheme":"scheme-fidelity","matugenContrast":0}' > "$HOME/.config/quickshell/lucidprefs/prefs.json"

# matugen asks interactively which stop to seed from when several tie; the
# tests always say which one they mean with --source-color-index
# neutro con parches: fondo gris, panel gris y parches rojo/amarillo pequeños
python3 - "$TMP" <<'PY'
import sys
from PIL import Image, ImageDraw
im = Image.new("RGB", (640, 360), (48, 49, 54))
d = ImageDraw.Draw(im)
d.rectangle([430, 80, 620, 150], fill=(232, 52, 37))    # rojo
d.rectangle([430, 170, 620, 240], fill=(247, 181, 0))   # amarillo
d.rectangle([40, 80, 200, 240], fill=(94, 104, 122))    # panel gris
im.save(sys.argv[1] + "/neutral-accents.png")
PY

# gris puro: sin croma en ningún píxel
python3 - "$TMP" <<'PY'
import sys
from PIL import Image
Image.new("RGB", (320, 200), (60, 60, 62)).save(sys.argv[1] + "/pure-grey.png")
PY

# multicolor: dos acentos dominantes y separados
python3 - "$TMP" <<'PY'
import sys
from PIL import Image, ImageDraw
im = Image.new("RGB", (640, 360), (24, 26, 34))
d = ImageDraw.Draw(im)
d.rectangle([40, 80, 300, 280], fill=(0, 110, 130))     # teal grande
d.rectangle([340, 80, 600, 280], fill=(190, 60, 40))    # ladrillo grande
im.save(sys.argv[1] + "/multicolour.png")
PY

# los roles base de cada imagen, vía matugen. el índice 0 es la paleta que
# set-wallpaper.sh realmente escribiría (sin preferencias del test encima);
# el gris puro no da cuatro paradas, así que ahí el primero que conteste
matugen image "$TMP/neutral-accents.png" --source-color-index 0 -t scheme-fidelity -m dark --contrast 0 --dry-run --json hex -q > "$TMP/base.json" 2>/dev/null
for i in 0 1 2 3; do
    matugen image "$TMP/pure-grey.png" --source-color-index "$i" -t scheme-fidelity -m dark --contrast 0 --dry-run --json hex -q > "$TMP/grey.json" 2>/dev/null && break
done
matugen image "$TMP/multicolour.png" --source-color-index 0 -t scheme-fidelity -m dark --contrast 0 --dry-run --json hex -q > "$TMP/multi.json" 2>/dev/null

# harmonize directo, sin pasar por el CLI (el CLI lo llama render-templates.sh)
harmonize_file() { # <in.json> <imagen> <out.json>
    python3 - "$HARMONIZE" "$1" "$2" "$3" <<'PY'
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("h", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
data = json.load(open(sys.argv[2]))
data["image"] = sys.argv[3]
m.harmonize(data, data["colors"])
json.dump(data, open(sys.argv[4], "w"), indent=2)
PY
}

role() { # <json> <rol>
    jq -r --arg r "$2" '.colors[$r].default.color // ""' "$1"
}

# H1: imagen neutra con parches -> primary toma el parche más fuerte
harmonize_file "$TMP/base.json" "$TMP/neutral-accents.png" "$TMP/out.json"
check "H1 primary no neutro" 1 "$(role "$TMP/out.json" primary | python3 -c 'import colorsys,sys
h = sys.stdin.read().strip()
r, g, b = (int(h[i:i+2], 16) / 255 for i in (1, 3, 5))
print(1 if max(r, g, b) - min(r, g, b) > 0.25 else 0)')"

# H2: superficies intactas (siguen las de matugen, no las del parche)
check "H2 surface intacta" "$(role "$TMP/base.json" surface)" "$(role "$TMP/out.json" surface)"
check "H2 surface_container_high intacta" "$(role "$TMP/base.json" surface_container_high)" "$(role "$TMP/out.json" surface_container_high)"
check "H2 outline_variant intacta" "$(role "$TMP/base.json" outline_variant)" "$(role "$TMP/out.json" outline_variant)"

# H3: secondary intacta (el acento entra por primary, no por secondary)
check "H3 secondary intacta" "$(role "$TMP/base.json" secondary)" "$(role "$TMP/out.json" secondary)"

# H4: el terciario sí cambia cuando hay segundo parche
check "H4 tertiary cambia" 1 "$([[ "$(role "$TMP/base.json" tertiary)" != "$(role "$TMP/out.json" tertiary)" ]] && echo 1)"

# H5: imagen gris pura -> nada cambia
harmonize_file "$TMP/grey.json" "$TMP/pure-grey.png" "$TMP/grey-out.json"
check "H5 gris: primary intacto" "$(role "$TMP/grey.json" primary)" "$(role "$TMP/grey-out.json" primary)"
check "H5 gris: tertiary intacto" "$(role "$TMP/grey.json" tertiary)" "$(role "$TMP/grey-out.json" tertiary)"
check "H5 gris: surface intacta" "$(role "$TMP/grey.json" surface)" "$(role "$TMP/grey-out.json" surface)"

# H6: imagen multicolor (dos acentos dominantes separados) -> spare_voices responde
harmonize_file "$TMP/multi.json" "$TMP/multicolour.png" "$TMP/multi-out.json"
check "H6 multicolor: primary intacto" "$(role "$TMP/multi.json" primary)" "$(role "$TMP/multi-out.json" primary)"
check "H6 multicolor: secondary cambia" 1 "$([[ "$(role "$TMP/multi.json" secondary)" != "$(role "$TMP/multi-out.json" secondary)" ]] && echo 1)"
check "H6 multicolor: tertiary cambia" 1 "$([[ "$(role "$TMP/multi.json" tertiary)" != "$(role "$TMP/multi-out.json" tertiary)" ]] && echo 1)"

# H7: LUCID_HARMONIZE=0 deja la paleta tal cual (vía CLI)
LUCID_HARMONIZE=0 python3 "$HARMONIZE" "$TMP/multi.json" "$TMP/noharm.json" >/dev/null 2>&1
check "H7 off: primary intacto" "$(role "$TMP/multi.json" primary)" "$(role "$TMP/noharm.json" primary)"

echo "== RESULT: harmonize pass=${PASS} fail=${FAIL}"
[[ $FAIL -eq 0 ]]
