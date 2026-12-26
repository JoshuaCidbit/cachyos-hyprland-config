#!/usr/bin/env bash
# Tema de rofi a partir de la paleta activa (lib/colors.sh).

if ! declare -F load_wal_colors >/dev/null 2>&1; then
    # shellcheck source=colors.sh
    source "$(dirname "${BASH_SOURCE[0]}")/colors.sh"
fi

# ── Tema de rofi ──

build_grid_theme() {
    load_wal_colors
    cat <<EOF
* {
    font: "JetBrainsMono Nerd Font 11";
}
window {
    width: 820px;
    height: 700px;
    anchor: center;
    location: center;
    border: 2px;
    border-radius: 22px;
    border-color: ${THEME_PRIMARY};
    background-color: ${THEME_SURFACE}cc;
    padding: 18px;
}
mainbox {
    background-color: transparent;
    spacing: 10px;
    children: [ inputbar, message, listview ];
}
inputbar {
    padding: 12px 16px;
    border-radius: 16px;
    background-color: ${THEME_SURFACE_CONTAINER}88;
    children: [ entry ];
}
prompt {
    enabled: false;
    text-color: ${THEME_PRIMARY};
    background-color: transparent;
    margin: 0px 8px 0px 0px;
}
entry {
    placeholder: "Search wallpaper...";
    placeholder-color: ${THEME_ON_SURFACE_VARIANT}66;
    text-color: ${THEME_ON_SURFACE};
    background-color: transparent;
}
message {
    enabled: true;
    padding: 8px 16px;
    margin: 0px 0px 0px 0px;
    text-color: ${THEME_PRIMARY};
    background-color: transparent;
    horizontal-align: 0.5;
    border: 0;
    border-radius: 0;
}
textbox {
    text-color: ${THEME_PRIMARY};
}
listview {
    columns: 3;
    lines: 2;
    flow: horizontal;
    fixed-height: true;
    fixed-columns: true;
    cycle: false;
    scrollbar: false;
    spacing: 16px;
    background-color: transparent;
}
element {
    orientation: vertical;
    padding: 10px;
    spacing: 10px;
    border-radius: 18px;
    background-color: ${THEME_SURFACE_CONTAINER}88;
    border: 2px;
    border-color: ${THEME_OUTLINE_VARIANT}44;
}
element normal.normal,
element normal.active,
element normal.urgent,
element alternate.normal,
element alternate.active,
element alternate.urgent {
    background-color: ${THEME_SURFACE_CONTAINER}88;
    border: 2px;
    border-color: ${THEME_OUTLINE_VARIANT}44;
}
element selected.normal,
element selected.active,
element selected.urgent {
    background-color: ${THEME_PRIMARY_CONTAINER}66;
    border: 2px;
    border-color: ${THEME_PRIMARY};
}
element-icon {
    size: 210px;
    horizontal-align: 0.5;
    vertical-align: 0.5;
    border-radius: 14px;
    background-color: transparent;
}
element-text {
    horizontal-align: 0.5;
    text-color: ${THEME_ON_SURFACE};
    background-color: transparent;
}
EOF
}

