-- Monitores. Veja os nomes com: hyprctl monitors
--
-- Layout: a tela do notebook (eDP) fica embaixo e qualquer monitor externo
-- (HDMI, DisplayPort/USB-C) fica em cima, centralizado horizontalmente.
-- É recalculado sempre que um monitor é plugado ou desplugado.
--
-- Workspaces: cada tela tem os seus (Super+1 a 5 valem para a tela em foco)
--   notebook -> ids 1 a 5
--   externo  -> ids 6 a 10
--   sem externo, as janelas de 6 a 10 voltam para 1 a 5 no notebook
--
-- Duplicar (apresentar): o externo mostra o mesmo que o notebook. Alterna com
-- ORBE_DISPLAY("mirror" | "extend") (botão "Tela externa" do menu rápido,
-- SUPER + SHIFT + P); volta a estender sozinho quando o monitor sai.

local LAPTOP = os.getenv("HYPR_LAPTOP_OUTPUT") or "^eDP" -- padrão Lua do nome da tela interna

-- Regras base: resolução preferida de cada tela
hl.monitor({ output = "eDP-1", mode = "preferred", position = "0x0", scale = 1 })
hl.monitor({ output = "",      mode = "preferred", position = "auto", scale = "auto" })

-- Tamanho lógico (já considerando a escala)
local function logical(m)
    return math.floor(m.width / m.scale + 0.5), math.floor(m.height / m.scale + 0.5)
end

local WORKSPACES = 5
local wsRules = {}
local focusTimer -- guardado para o timer não ser coletado pelo GC antes de disparar

-- Fixa cada workspace no monitor certo e move os que já existem
local function moveWindow(w, ws)
    hl.dispatch(hl.dsp.window.move({ window = "address:" .. w.address, workspace = ws, follow = false }))
end

local function assignWorkspaces(laptop, external)
    for _, r in ipairs(wsRules) do r:set_enabled(false) end
    wsRules = {}
    if not external then
        -- As janelas do externo voltam para o número equivalente do notebook
        for _, w in ipairs(hl.get_windows()) do
            local id = w.workspace and w.workspace.id
            if id and id > WORKSPACES and id <= 2 * WORKSPACES then moveWindow(w, id - WORKSPACES) end
        end
        return
    end

    -- Quem estava no externo com número do notebook passa para o número certo,
    -- e cada tela continua mostrando o que já mostrava
    local showLaptop, showExternal = 1, WORKSPACES + 1
    local la = laptop.active_workspace and laptop.active_workspace.id
    local ea = external.active_workspace and external.active_workspace.id
    if la and la >= 1 and la <= WORKSPACES then showLaptop = la end
    if ea and ea >= 1 and ea <= WORKSPACES then showExternal = ea + WORKSPACES
    elseif ea and ea > WORKSPACES and ea <= 2 * WORKSPACES then showExternal = ea end
    for _, w in ipairs(hl.get_windows()) do
        local id = w.workspace and w.workspace.id
        if id and id >= 1 and id <= WORKSPACES and w.workspace.monitor and w.workspace.monitor.name == external.name then
            moveWindow(w, id + WORKSPACES)
        end
    end

    for i = 1, 2 * WORKSPACES do
        local target = (i <= WORKSPACES) and laptop.name or external.name
        table.insert(wsRules, hl.workspace_rule({ workspace = tostring(i), monitor = target, default = (i == 1 or i == WORKSPACES + 1) }))
    end
    for _, ws in ipairs(hl.get_workspaces()) do
        -- ws.id pode ser nil enquanto um monitor recém-plugado ainda está sendo criado
        if ws.id and not ws.special and ws.id >= 1 and ws.id <= 2 * WORKSPACES then
            local target = (ws.id <= WORKSPACES) and laptop.name or external.name
            if not ws.monitor or ws.monitor.name ~= target then
                hl.dispatch(hl.dsp.workspace.move({ workspace = ws.id, monitor = target }))
            end
        end
    end
    -- Cada tela mostra seu workspace (após as mudanças acima serem aplicadas)
    focusTimer = hl.timer(function()
        hl.dispatch(hl.dsp.focus({ workspace = showExternal }))
        hl.dispatch(hl.dsp.focus({ workspace = showLaptop }))
    end, { timeout = 150, type = "oneshot" })
end

-- Workspace real do número n na tela em foco (Super+n)
function ORBE_WS(n)
    local m = hl.get_active_monitor()
    local mons = hl.get_monitors()
    if m and #mons > 1 and not ORBE_MIRROR and not m.name:match(LAPTOP) then return n + WORKSPACES end
    return n
end

ORBE_MIRROR = false
local mirrorOut = nil   -- o externo que está duplicando (pode sumir da lista de monitores)
local rearrangeTimer

local function arrange()
    local laptop, external
    for _, m in ipairs(hl.get_monitors()) do
        if m.name:match(LAPTOP) then
            laptop = laptop or m
        else
            external = external or m   -- inclusive se estiver duplicando
        end
    end
    if not laptop then return end

    -- Duplicar: o externo espelha o notebook; tudo fica no notebook
    if ORBE_MIRROR and (external or mirrorOut) then
        mirrorOut = external and external.name or mirrorOut
        hl.monitor({ output = mirrorOut, mode = "preferred", position = "auto", scale = 1, mirror = laptop.name })
        assignWorkspaces(laptop, nil)
        return
    end
    -- Saindo do duplicar: desfaz o espelho e arruma de novo quando ele voltar à lista
    if mirrorOut then
        local out = mirrorOut
        mirrorOut = nil
        hl.monitor({ output = out, mode = "preferred", position = "0x0", scale = 1, mirror = "none" })
        rearrangeTimer = hl.timer(arrange, { timeout = 400, type = "oneshot" })
        return
    end

    -- Telas ajustadas no app Configurações (modules/settings.lua) ficam como
    -- foram escolhidas; o layout automático abaixo só vale sem ajustes
    local saved = (HYPR_SETTINGS and HYPR_SETTINGS.monitors) or {}
    if next(saved) then
        for _, m in ipairs(hl.get_monitors()) do
            local s = saved[m.name]
            if s then
                hl.monitor({ output = m.name, mode = s.mode, position = s.position, scale = s.scale })
            end
        end
        assignWorkspaces(laptop, external)
        return
    end

    if not external then
        hl.monitor({ output = laptop.name, mode = "preferred", position = "0x0", scale = laptop.scale })
        assignWorkspaces(laptop, nil)
        return
    end

    local ew, eh = logical(external)
    local lw     = logical(laptop)

    -- Externo no topo (0,0); notebook logo abaixo, centralizado
    hl.monitor({ output = external.name, mode = "preferred", position = "0x0", scale = external.scale })
    hl.monitor({ output = laptop.name,   mode = "preferred",
                 position = math.floor((ew - lw) / 2) .. "x" .. eh, scale = laptop.scale })
    assignWorkspaces(laptop, external)
end

function ORBE_DISPLAY(mode)
    ORBE_MIRROR = (mode == "mirror")
    arrange()
end

hl.on("hyprland.start",  arrange)
hl.on("monitor.added",   arrange)
hl.on("monitor.removed", function()
    ORBE_MIRROR = false   -- tirou o monitor: volta a estender da próxima vez
    mirrorOut = nil
    arrange()
end)
