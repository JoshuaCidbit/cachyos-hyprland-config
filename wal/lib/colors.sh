#!/usr/bin/env bash
#   load_wal_colors     # carga la paleta activa (roles Material + color0..15)

_COLORS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=locks.sh
source "${_COLORS_DIR}/locks.sh"

# Los colores se exponen al entorno del llamador (source).
# shellcheck disable=SC2034
_palette_hex() {
    [[ "${1:-}" =~ ^#[0-9a-fA-F]{6}$ ]]
}

_palette_roles() {
    THEME_SURFACE="$1"
    THEME_SURFACE_CONTAINER="$2"
    THEME_ON_SURFACE="$3"
    THEME_ON_SURFACE_VARIANT="$4"
    THEME_PRIMARY="$5"
    THEME_PRIMARY_CONTAINER="$6"
    THEME_ON_PRIMARY_CONTAINER="$7"
    THEME_OUTLINE_VARIANT="$8"
}

# Publica roles Material y slots ANSI para los extras de pywal.
_palette_apply_material() {
    local surface="$1" surface_container="$2" on_surface="$3"
    local on_surface_variant="$4" primary="$5" primary_container="$6"
    local on_primary_container="$7" outline_variant="$8"
    local secondary="$9" tertiary="${10}" error="${11}"

    _palette_hex "$surface" && _palette_hex "$on_surface" && _palette_hex "$primary" \
        || return 1
    _palette_hex "$surface_container" || surface_container="$surface"
    _palette_hex "$on_surface_variant" || on_surface_variant="$on_surface"
    _palette_hex "$primary_container" || primary_container="$primary"
    _palette_hex "$on_primary_container" || on_primary_container="$on_surface"
    _palette_hex "$outline_variant" || outline_variant="$surface_container"
    _palette_hex "$secondary" || secondary="$primary"
    _palette_hex "$tertiary" || tertiary="$primary"
    _palette_hex "$error" || error="$primary"

    _palette_roles "$surface" "$surface_container" "$on_surface" \
        "$on_surface_variant" "$primary" "$primary_container" \
        "$on_primary_container" "$outline_variant"

    background="$surface"
    foreground="$on_surface"
    color0="$surface"
    color1="$primary"
    color2="$outline_variant"
    color3="$primary"
    color4="$primary"
    color5="$secondary"
    color6="$tertiary"
    color7="$on_surface"
    color8="$outline_variant"
    color9="$error"
    color10="$tertiary"
    color11="$primary"
    color12="$secondary"
    color13="$tertiary"
    color14="$primary"
    color15="$on_surface"
}

_palette_from_lucid() {
    local file="$1"
    local line s sc os osv p pc opc ov sec ter err
    [[ -f "$file" ]] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    line="$(jq -r '
        def h: if type == "string" and test("^#[0-9a-fA-F]{6}$") then . else "-" end;
        [
          ((.surface // .background // "") | h),
          ((.surface_container // .surface_container_low // .surface // .background // "") | h),
          ((.on_surface // .foreground // "") | h),
          ((.on_surface_variant // .on_surface // .foreground // "") | h),
          ((.primary // "") | h),
          ((.primary_container // .primary // "") | h),
          ((.on_primary_container // .on_primary // .on_surface // .foreground // "") | h),
          ((.outline_variant // .outline // .surface_variant // "") | h),
          ((.secondary // .primary // "") | h),
          ((.tertiary // .primary // "") | h),
          ((.error // .primary // "") | h)
        ] | @tsv' "$file" 2>/dev/null)" || return 1
    [[ -n "$line" ]] || return 1
    IFS=$'\t' read -r s sc os osv p pc opc ov sec ter err <<< "$line"
    _palette_apply_material "$s" "$sc" "$os" "$osv" "$p" "$pc" "$opc" \
        "$ov" "$sec" "$ter" "$err"
}

_palette_from_wal_json() {
    local file="$1"
    local line s sc os osv p pc opc ov sec ter err
    [[ -f "$file" ]] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    line="$(jq -r '
        def h: if type == "string" and test("^#[0-9a-fA-F]{6}$") then . else "-" end;
        (.colors // {}) as $c | (.special // {}) as $s |
        [
          (($s.background // $c.color0 // "") | h),
          (($c.color0 // "") | h),
          (($s.foreground // $c.color7 // "") | h),
          (($c.color7 // "") | h),
          (($c.color3 // $c.color1 // "") | h),
          (($c.color5 // $c.color3 // $c.color1 // "") | h),
          (($c.color7 // "") | h),
          (($c.color8 // $c.color7 // "") | h),
          (($c.color4 // $c.color3 // "") | h),
          (($c.color2 // $c.color3 // "") | h),
          (($c.color1 // $c.color9 // $c.color3 // "") | h)
        ] | @tsv' "$file" 2>/dev/null)" || return 1
    [[ -n "$line" ]] || return 1
    IFS=$'\t' read -r s sc os osv p pc opc ov sec ter err <<< "$line"
    _palette_apply_material "$s" "$sc" "$os" "$osv" "$p" "$pc" "$opc" \
        "$ov" "$sec" "$ter" "$err"
}

# Conserva los slots originales: _apply_sddm depende de ellos.
_palette_from_wal_sh() {
    local file="$1"
    [[ -f "$file" ]] || return 1
    set +u
    # colors.sh de pywal define las suyas propias; el shellcheck no puede
    # seguir un path dinámico (SC1090 es inevitable aquí).
    # shellcheck disable=SC1090
    if ! source "$file" >/dev/null 2>&1; then
        set -u
        return 1
    fi
    set -u

    local s="${color0:-}" os="${color7:-}"
    _palette_hex "$s" && _palette_hex "$os" || return 1

    local p="${color1:-}"; _palette_hex "$p" || p="$os"
    local sc="$s" osv="$os"
    local pc="${color3:-}"; _palette_hex "$pc" || pc="$p"
    local opc="$os"
    local ov="${color2:-}"; _palette_hex "$ov" || ov="$sc"
    local bg="${background:-}"; _palette_hex "$bg" || bg="$s"
    local fg="${foreground:-}"; _palette_hex "$fg" || fg="$os"

    background="$bg"
    foreground="$fg"
    _palette_roles "$s" "$sc" "$os" "$osv" "$p" "$pc" "$opc" "$ov"
}

_palette_fallback() {
    color0="#11111b"
    color1="#89b4fa"
    color2="#cdd6f4"
    color3="#f9e2af"
    color4="#89b4fa"
    color5="#cba6f7"
    color6="#94e2d5"
    color7="#cdd6f4"
    color8="#a6adc8"
    color9="#f38ba8"
    color10="#89dceb"
    color11="#b4befe"
    color12="#f5c2e7"
    color13="#fab387"
    color14="#a6e3a1"
    color15="#cba6f7"
    background="#11111b"
    foreground="#cdd6f4"
    _palette_roles "$color0" "$color0" "$color7" "$color7" \
        "$color1" "$color3" "$color7" "$color2"
}

load_wal_colors() {
    if _palette_from_lucid "${LUCID_PALETTE:-${HOME}/.cache/quickshell/matugen.json}"; then
        return 0
    fi
    if _palette_from_wal_json "${WAL_COLORS_JSON:-${HOME}/.cache/wal/colors.json}"; then
        return 0
    fi
    if _palette_from_wal_sh "${WAL_COLORS:-${HOME}/.cache/wal/colors.sh}"; then
        return 0
    fi
    _palette_fallback
}

# Extras que no cubre el watcher de sequences.

_apply_hyprland() {
    if ! python3 "$HOME/.config/wal/scripts/wal-to-hyprland.py"; then
        return 0
    fi
    if gamemode_active; then
        return 0
    fi
    hyprctl reload || true
}

_apply_terminals() {
    local foot_src="${HOME}/.cache/wal/colors-foot-dark.ini"
    local fuzzel_src="${HOME}/.cache/wal/colors-fuzzel.ini"

    if [[ -f "$foot_src" ]]; then
        install -Dm644 "$foot_src" "${HOME}/.config/foot/colors-pywal.ini"
    fi
    if [[ -f "$fuzzel_src" ]]; then
        install -Dm644 "$fuzzel_src" "${HOME}/.config/fuzzel/colors-pywal.ini"
    fi
}

_apply_kitty() {
    command -v kitty &>/dev/null || return 0
    [[ -S /tmp/kitty ]] || return 0
    kitty @ --to unix:/tmp/kitty set-colors -a ~/.cache/wal/colors-kitty.conf
}

_apply_btop() {
    local src="${HOME}/.cache/wal/colors-btop.theme"
    local dst="${HOME}/.config/btop/themes/pywal.theme"
    [[ -f "$src" ]] || return 0
    ln -sf "$src" "$dst"
    pkill -SIGUSR2 btop || true
}

_apply_cava() {
    local src="${HOME}/.cache/wal/colors-cava.ini"
    [[ -f "$src" ]] || return 0
    cp "$src" "${HOME}/.config/cava/config"
    pkill -SIGUSR1 cava || true
}

_apply_sddm() {
    local wal_dir="${HOME}/.cache/wal"
    local tpl="${wal_dir}/sddm_theme.conf.tpl"
    local conf="${wal_dir}/sddm_theme.conf"
    local bg="${wal_dir}/sddm_background.jpg"
    local sync_bin="/usr/local/bin/sddm-pixie-sync.sh"
    local img=""
    local tmp=""

    [[ -f "$tpl" ]] || return 0

    # Colores actuales de pywal (color4/color6/background/foreground).
    WAL_COLORS="${WAL_COLORS:-${wal_dir}/colors.sh}" load_wal_colors

    # La plantilla trae marcadores %PRIMARY% etc.; se renderiza antes de
    # dejarla en sddm_theme.conf (si no los tuviera, queda igual que copiarla).
    tmp=$(mktemp "${wal_dir}/.sddm_theme.XXXXXX") || return 0
    if sed \
        -e "s/%PRIMARY%/${color4}/" \
        -e "s/%ACCENT%/${color6}/" \
        -e "s/%BACKGROUND%/${background}/" \
        -e "s/%TEXT%/${foreground}/" \
        "$tpl" > "$tmp"; then
        chmod 644 "$tmp" 2>/dev/null || true
        mv -f "$tmp" "$conf" || rm -f "$tmp"
    else
        rm -f "$tmp"
    fi

    # Wallpaper actual: primero el estado de Lucid, luego el historial de wal.
    if [[ -r "${HOME}/.cache/current_wallpaper" ]]; then
        IFS= read -r img < "${HOME}/.cache/current_wallpaper" || true
    fi
    if [[ -z "$img" || ! -f "$img" ]]; then
        img=""
        if [[ -r "${wal_dir}/wal" ]]; then
            IFS= read -r img < "${wal_dir}/wal" || true
        fi
    fi
    if [[ -n "$img" && -f "$img" ]]; then
        tmp="${wal_dir}/.sddm_background.$$.jpg"
        if command -v magick >/dev/null 2>&1; then
            magick "$img" -auto-orient -strip -quality 90 "$tmp" 2>/dev/null \
                || cp -f "$img" "$tmp" || true
        elif command -v convert >/dev/null 2>&1; then
            convert "$img" -auto-orient -strip -quality 90 "$tmp" 2>/dev/null \
                || cp -f "$img" "$tmp" || true
        else
            cp -f "$img" "$tmp" || true
        fi
        if [[ -f "$tmp" ]]; then
            chmod 644 "$tmp" 2>/dev/null || true
            mv -f "$tmp" "$bg" || rm -f "$tmp"
        fi
    fi

    if [[ -x "$sync_bin" ]]; then
        sudo -n "$sync_bin" >/dev/null 2>&1 || true
    fi
    return 0
}

# Extras propios de wal que Lucid no repinta. Se llaman después de que
# set-wallpaper.sh haya derivado la paleta, solo si el tema activo es pywal.
# La terminal viva, fastfetch y pywalfox los actualiza wal-colors-watcher.sh
# en cuanto wal escribe sequences; aquí solo queda lo que no cubre el watcher.
apply_wal_extras() {
    local theme
    $SKIP_WAL && return 0
    theme=$(cat "${HOME}/.cache/current_theme" 2>/dev/null || true)
    [[ "$theme" == "pywal" ]] || return 0
    _apply_terminals
    _apply_hyprland
    _apply_kitty
    _apply_btop
    _apply_cava
    _apply_sddm
}
