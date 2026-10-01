-- Monitores. Veja os nomes com: hyprctl monitors
--
-- Layout: a tela do notebook (eDP) fica embaixo e qualquer monitor externo
-- (HDMI, DisplayPort/USB-C) fica em cima, centralizado horizontalmente.
-- É recalculado sempre que um monitor é plugado ou desplugado.
--
-- Workspaces (1 a 5):
--   só notebook -> todos no notebook
--   com externo -> 1 no notebook, 2 a 5 no externo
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
local function assignWorkspaces(laptop, external)
    for _, r in ipairs(wsRules) do r:set_enabled(false) end
    wsRules = {}
    if not external then return end -- sem externo o Hyprland já junta tudo no notebook

    for i = 1, WORKSPACES do
        local target = (i == 1) and laptop.name or external.name
        table.insert(wsRules, hl.workspace_rule({ workspace = tostring(i), monitor = target, default = (i <= 2) }))
    end
    for _, ws in ipairs(hl.get_workspaces()) do
        -- ws.id pode ser nil enquanto um monitor recém-plugado ainda está sendo criado
        if ws.id and not ws.special and ws.id >= 1 and ws.id <= WORKSPACES then
            local target = (ws.id == 1) and laptop.name or external.name
            if not ws.monitor or ws.monitor.name ~= target then
                hl.dispatch(hl.dsp.workspace.move({ workspace = ws.id, monitor = target }))
            end
        end
    end
    -- Cada tela mostra seu workspace inicial (após as mudanças acima serem aplicadas)
    focusTimer = hl.timer(function()
        hl.dispatch(hl.dsp.focus({ workspace = 2 }))
        hl.dispatch(hl.dsp.focus({ workspace = 1 }))
    end, { timeout = 150, type = "oneshot" })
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
