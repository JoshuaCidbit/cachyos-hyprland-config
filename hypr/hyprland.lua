local home   = os.getenv("HOME")
local hypr   = home .. "/.config/hypr"
package.path = package.path .. ";" .. hypr .. "/?.lua"

-- Force fresh colour/variable tables on every hyprctl reload.
package.loaded["scheme.current"] = nil
package.loaded["scheme.colors"] = nil
package.loaded["variables"] = nil

-- Copy src to dst, but only if dst doesn't already exist
local function maybe_copy(src, dst)
    local out = io.open(dst)
    if out then
        out:close()
        return
    end

    local input = io.open(src, "r")
    if not input then return end

    out = io.open(dst, "w")
    if out then
        out:write(input:read("*a"))
        out:close()
    end
    input:close()
end

-- Maybe set current colours to defaults
maybe_copy(hypr .. "/scheme/default.lua", hypr .. "/scheme/current.lua")

-- Displays (Lucid Settings) manda en los monitores: su módulo pone la regla
-- wildcard y aplica en vivo ~/.config/hypr/lucid-monitors.lua (datos que
-- Displays reescribe en cada cambio) sin necesidad de recargar la config.
require("lucid.monitors")

-- Configs
require("hyprland.env")
require("hyprland.general")
require("hyprland.input")
require("hyprland.misc")
require("hyprland.animations")
require("hyprland.decoration")
require("hyprland.group")
require("hyprland.execs")
require("hyprland.rules")
require("hyprland.gestures")
require("hyprland.keybinds")
