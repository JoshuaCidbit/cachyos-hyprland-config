#!/usr/bin/env bash
# Pruebas de la paleta activa del picker.
set -uo pipefail

WAL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="${WAL_TEST_ROOT:-${TMPDIR:-/tmp}/wal-tests}/palette"
rm -rf "$BASE"
mkdir -p "$BASE/home/.cache/quickshell" "$BASE/home/.cache/wal"

export HOME="$BASE/home"
export LUCID_PALETTE="$HOME/.cache/quickshell/matugen.json"
export WAL_COLORS_JSON="$HOME/.cache/wal/colors.json"
export WAL_COLORS="$HOME/.cache/wal/colors.sh"
export CURRENT_THEME_FILE="$HOME/.cache/current_theme"

source "${WAL_ROOT}/lib/config.sh"
source "${WAL_ROOT}/lib/colors.sh"
source "${WAL_ROOT}/lib/theme.sh"
source "${WAL_ROOT}/lib/validate.sh"

PASS=0; FAIL=0
check() {
    if [[ "$2" == "$3" ]]; then
        echo "PASS: $1"; PASS=$((PASS+1))
    else
        echo "FAIL: $1 | esperado=[${2}] actual=[${3}]"; FAIL=$((FAIL+1))
    fi
}
theme_has() {
    build_grid_theme | grep -qF -- "$1" && echo true || echo false
}

cat > "$LUCID_PALETTE" <<'EOF'
{
  "surface": "#101010",
  "surface_container": "#202020",
  "on_surface": "#f0f0f0",
  "on_surface_variant": "#c0c0c0",
  "primary": "#aabbcc",
  "primary_container": "#334455",
  "on_primary_container": "#ffffff",
  "outline_variant": "#556677",
  "secondary": "#112233",
  "tertiary": "#445566",
  "error": "#ff0000"
}
EOF

echo "== P1: paleta matugen/Lucid define los roles del tema =="
load_wal_colors
check "surface"              "#101010" "$THEME_SURFACE"
check "surface_container"    "#202020" "$THEME_SURFACE_CONTAINER"
check "on_surface"           "#f0f0f0" "$THEME_ON_SURFACE"
check "on_surface_variant"   "#c0c0c0" "$THEME_ON_SURFACE_VARIANT"
check "primary"              "#aabbcc" "$THEME_PRIMARY"
check "primary_container"    "#334455" "$THEME_PRIMARY_CONTAINER"
check "outline_variant"      "#556677" "$THEME_OUTLINE_VARIANT"
check "tema: borde primario"  "true" "$(theme_has 'border-color: #aabbcc;')"
check "tema: fondo ventana"   "true" "$(theme_has 'background-color: #101010cc;')"
check "tema: fondo tarjeta"   "true" "$(theme_has 'background-color: #20202088;')"
check "tema: seleccion"       "true" "$(theme_has 'background-color: #33445566;')"
check "tema: texto"           "true" "$(theme_has 'text-color: #f0f0f0;')"
check "tema: sin fallback"    "false" "$(theme_has '#89b4fa')"

echo "== P2: el tema relee la paleta en cada apertura (claro/oscuro) =="
cat > "$LUCID_PALETTE" <<'EOF'
{
  "surface": "#fafafa",
  "surface_container": "#eeeeee",
  "on_surface": "#111111",
  "primary": "#0066cc"
}
EOF
check "tema: refleja paleta clara sin recargar" "true" "$(theme_has 'background-color: #fafafacc;')"
check "tema: borde claro"                      "true" "$(theme_has 'border-color: #0066cc;')"
check "tema: texto oscuro"                     "true" "$(theme_has 'text-color: #111111;')"

echo "== P3: fallback a colors.json de pywalfox =="
rm -f "$LUCID_PALETTE"
cat > "$WAL_COLORS_JSON" <<'EOF'
{
  "special": { "background": "#0a0a0a", "foreground": "#e0e0e0" },
  "colors": {
    "color0": "#0a0a0a", "color1": "#ff5555", "color2": "#55ff55",
    "color3": "#123456", "color4": "#222222", "color5": "#333333",
    "color7": "#e0e0e0", "color8": "#777777", "color9": "#ff0000"
  }
}
EOF
load_wal_colors
check "json: surface desde special" "#0a0a0a" "$THEME_SURFACE"
check "json: on_surface"            "#e0e0e0" "$THEME_ON_SURFACE"
check "json: primary desde color3"  "#123456" "$THEME_PRIMARY"
check "json: surface_container"     "#0a0a0a" "$THEME_SURFACE_CONTAINER"
check "json: primary_container"     "#333333" "$THEME_PRIMARY_CONTAINER"

echo "== P4: fallback a colors.sh de pywal conservando sus slots =="
rm -f "$WAL_COLORS_JSON"
cat > "$WAL_COLORS" <<'EOF'
color0="#111111"
color1="#abcdef"
color2="#222222"
color3="#fedcba"
color4="#123456"
color5="#654321"
color6="#778899"
color7="#eeeeee"
color8="#888888"
color9="#ff0000"
background="#111111"
foreground="#eeeeee"
EOF
load_wal_colors
check "sh: primary"            "#abcdef" "$THEME_PRIMARY"
check "sh: surface"            "#111111" "$THEME_SURFACE"
check "sh: on_surface"         "#eeeeee" "$THEME_ON_SURFACE"
check "sh: color4 intacto"     "#123456" "$color4"
check "sh: color6 intacto"     "#778899" "$color6"

echo "== P5: JSON inválido o hex inválido cae al siguiente fallback =="
printf '{ esto no es json' > "$LUCID_PALETTE"
load_wal_colors
check "json roto -> colors.sh" "#abcdef" "$THEME_PRIMARY"
printf '{"surface":"zzz","on_surface":"#ffffff","primary":"#00ff00"}' > "$LUCID_PALETTE"
load_wal_colors
check "hex inválido -> colors.sh" "#abcdef" "$THEME_PRIMARY"

echo "== P6: último recurso Catppuccin =="
rm -f "$LUCID_PALETTE" "$WAL_COLORS_JSON" "$WAL_COLORS"
load_wal_colors
check "fallback: surface" "#11111b" "$THEME_SURFACE"
check "fallback: primary" "#89b4fa" "$THEME_PRIMARY"
check "fallback: on_surface" "#cdd6f4" "$THEME_ON_SURFACE"

echo "== P7: validate_wal_bin solo exige wal con tema pywal =="
export WAL_BIN="$BASE/no-existe-wal"
export SKIP_WAL=false
echo "matugen" > "$CURRENT_THEME_FILE"
( validate_wal_bin ) >/dev/null 2>&1
check "matugen no exige wal" "0" "$?"
echo "pywal" > "$CURRENT_THEME_FILE"
( validate_wal_bin ) >/dev/null 2>&1
check "pywal exige wal" "1" "$?"
export SKIP_WAL=true
( validate_wal_bin ) >/dev/null 2>&1
check "--no-wal no exige wal" "0" "$?"
export SKIP_WAL=false

echo "== RESULT: palette pass=${PASS} fail=${FAIL}"
[[ $FAIL -eq 0 ]]
