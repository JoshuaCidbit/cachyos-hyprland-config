-- Navegación de workspaces "activos" (con ventanas).
--
-- Lucid bar marca 1..N como persistentes (puntos fijos), así que el selector
-- nativo `e+1`/`e-1` recorre también vacíos. SUPER+Tab / SUPER+Shift+Tab usan
-- esto para saltar sólo a workspaces ocupados (comportamiento esperado).

local M = {}

local function occupied()
    local list = {}
    for _, w in ipairs(hl.get_workspaces() or {}) do
        if not w.special and type(w.id) == "number" and w.id >= 0 and (w.windows or 0) > 0 then
            list[#list + 1] = w.id
        end
    end
    table.sort(list)
    return list
end

local function current_id()
    local a = hl.get_active_workspace()
    if a and not a.special and type(a.id) == "number" then return a.id end
    return nil
end

function M.next()
    return function()
        local list = occupied()
        if #list == 0 then return end
        local cur = current_id()
        local target = list[1]
        if cur then
            for _, id in ipairs(list) do
                if id > cur then target = id; break end
            end
        end
        hl.dispatch(hl.dsp.focus({ workspace = target }))
    end
end

function M.prev()
    return function()
        local list = occupied()
        if #list == 0 then return end
        local cur = current_id()
        local target = list[#list]
        if cur then
            for i = #list, 1, -1 do
                if list[i] < cur then target = list[i]; break end
            end
        end
        hl.dispatch(hl.dsp.focus({ workspace = target }))
    end
end

-- ── Anclaje de workspaces a monitores ──────────────────────────────────────
--
-- El workspace N vive en el monitor N, contando las pantallas de mayor a
-- menor área (la principal — la de mayor resolución — es el 1). El resto de
-- workspaces no tienen regla: abren en el monitor que tenga el foco, igual
-- que los specials. Si un monitor no está enchufado, su regla no matchea y
-- ese workspace también sigue al foco.
--
-- Recalculado en cada carga de config, así que no hay descripciones fijadas:
-- en otra máquina con otras pantallas, la misma regla vale.

-- monitores de mayor a menor área (empate: el que está más a la izquierda)
local function anchored_monitors()
    local list = {}
    for _, mon in ipairs(hl.get_monitors() or {}) do
        if not mon.is_mirror then
            list[#list + 1] = mon
        end
    end
    table.sort(list, function(a, b)
        local area_a = (a.width or 0) * (a.height or 0)
        local area_b = (b.width or 0) * (b.height or 0)
        if area_a ~= area_b then return area_a > area_b end
        return (a.x or 0) < (b.x or 0)
    end)
    return list
end

local function anchor_rules()
    for i, mon in ipairs(anchored_monitors()) do
        local output = mon.description and mon.description ~= "" and ("desc:" .. mon.description) or mon.name
        hl.workspace_rule({
            workspace = tostring(i),
            monitor   = output,
            default   = true,
        })
    end
end

anchor_rules()

-- un monitor enchufado en caliente recupera sus workspaces: los que su regla
-- le asigna y que hayan acabado en otra pantalla vuelven a su dueño, y si el
-- nuevo muestra el workspace vacío de otro, abre el suyo más bajo
hl.on("monitor.added", function()
    local by_output, first_ws = {}, {}
    for i, mon in ipairs(anchored_monitors()) do
        local key = (mon.description and mon.description ~= "") and ("desc:" .. mon.description) or mon.name
        by_output[key] = mon.name
        first_ws[mon.name] = i
    end
    for _, ws in ipairs(hl.get_workspaces() or {}) do
        if not ws.special and type(ws.id) == "number" and ws.id >= 1 then
            local mon_name = by_output[tostring(ws.id)]
            if mon_name and ws.monitor and ws.monitor.name ~= mon_name then
                pcall(hl.dispatch, hl.dsp.workspace.move({ workspace = ws.id, monitor = mon_name }))
            end
        end
    end
    for _, mon in ipairs(hl.get_monitors() or {}) do
        local active = mon.active_workspace
        if first_ws[mon.name] and active and active.is_empty and active.id ~= first_ws[mon.name] then
            pcall(function() mon:set_workspace({ workspace = first_ws[mon.name] }) end)
        end
    end
end)

return M
