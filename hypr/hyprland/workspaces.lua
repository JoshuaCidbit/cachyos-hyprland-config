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

return M
