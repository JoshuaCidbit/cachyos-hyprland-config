-- Special workspaces con auto-lanzado (equivalente a `caelestia toggle <name>`).
--
-- Reglas de ventana: hypr/hyprland/rules.lua (music/sysmon/communication/todo).
-- Cada toggle: si el special ya está visible -> se oculta; si la app no corre,
-- se lanza (las window rules la colocan en su special); si corre en otro
-- workspace, se trae. Sin dependencias de Caelestia ni de lucid-specials.lua.

local M = {}

-- comando a lanzar si la app no está abierta (el class debe coincidir con
-- el de rules.lua para que la window rule la mande al special correcto).
local apps = {
    sysmon        = { cmd = "foot -a btop -T btop fish -C exec btop",
                      class = { "btop" } },
    music         = { cmd = "spotify",
                      class = { "spotify" },
                      title = { "Spotify", "Spotify Free", "Spotify Premium" } },
    communication = { cmd = "vesktop",
                      class = { "vesktop", "discord", "equibop" } },
    -- todo: sin app instalada (Todoist). Sólo toggle; si algún día se instala,
    -- añadir aquí { cmd = "todoist", class = { "Todoist" } }.
}

local function lower(s)
    return string.lower(tostring(s or ""))
end

local function owns(app, w)
    local cls = lower(w.class)
    for _, c in ipairs(app.class or {}) do
        if cls ~= "" and cls == lower(c) then return true end
    end
    local title = tostring(w.initial_title or w.title or "")
    for _, t in ipairs(app.title or {}) do
        if title ~= "" and title == t then return true end
    end
    return false
end

-- devuelve una función (lo que espera hl.bind)
function M.toggle(name)
    local app = apps[name]
    local target = "special:" .. name
    return function()
        local shown = hl.get_active_special_workspace()
        if shown and shown.name == target then
            hl.dispatch(hl.dsp.workspace.toggle_special(name))
            return
        end
        hl.dispatch(hl.dsp.focus({ workspace = target }))
        if not app then return end
        local wins = hl.get_windows() or {}
        local running = false
        for _, w in ipairs(wins) do
            if owns(app, w) then
                running = true
                if not (w.workspace and w.workspace.name == target) then
                    hl.dispatch(hl.dsp.window.move({ window = w, workspace = target, follow = false }))
                end
            end
        end
        if not running then
            hl.dispatch(hl.dsp.exec_cmd(app.cmd))
        end
    end
end

return M
