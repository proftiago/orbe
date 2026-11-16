-- Atalhos de teclado
local mod         = "SUPER"
local terminal    = "kitty"
local scripts     = ORBE_LIB .. "/"

-- Apps
hl.bind(mod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + E",      hl.dsp.exec_cmd(scripts .. "files-open")) -- app Arquivos
hl.bind(mod .. " + space",  hl.dsp.exec_cmd("qs ipc call island launcher")) -- lançador na ilha
hl.bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd("qs ipc call island clipboard"))   -- histórico da área de transferência na ilha
hl.bind(mod .. " + period",    hl.dsp.exec_cmd("qs ipc call island emoji"))   -- seletor de emojis na ilha
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("qs ipc call island system"))   -- monitor do sistema na ilha
hl.bind(mod .. " + K",        hl.dsp.exec_cmd("qs ipc call keybinds toggle"))   -- guia de atalhos
hl.bind(mod .. " + Tab",      hl.dsp.exec_cmd("qs ipc call overview toggle"))   -- visão geral das áreas de trabalho
hl.bind(mod .. " + SHIFT + D", hl.dsp.exec_cmd("qs ipc call dock toggle"))   -- mostrar/esconder a barra de apps
hl.bind(mod .. " + N",        hl.dsp.exec_cmd("qs ipc call notes toggle"))   -- notas
hl.bind(mod .. " + SHIFT + N", hl.dsp.exec_cmd("qs ipc call notes quick"))   -- nota rápida pela ilha
hl.bind(mod .. " + C",        hl.dsp.exec_cmd("qs ipc call calc toggle"))   -- calculadora
hl.bind(mod .. " + SHIFT + C", hl.dsp.exec_cmd(scripts .. "orbe-caderno capturar"))   -- Caderno: captura rápida (tarefa, nota)
hl.bind(mod .. " + T",        hl.dsp.exec_cmd("qs ipc call island themes"))   -- temas na ilha (o seletor grande abre pelo botão do painel)
hl.bind(mod .. " + M",        hl.dsp.exec_cmd(scripts .. "orbe-conversas"))   -- Orbe Conversas (WhatsApp, Telegram…)
hl.bind(mod .. " + A",        hl.dsp.exec_cmd("qs ipc call aulas toggle"))   -- Orbe Aulas: alunos e cobrança
hl.bind(mod .. " + B",        hl.dsp.exec_cmd("qs ipc call quadro toggle"))   -- Orbe Quadro: quadro branco
hl.bind(mod .. " + R",        hl.dsp.exec_cmd("qs ipc call gravador toggle"))   -- Orbe Gravador: gravar a aula

-- Ditado
hl.bind(mod .. " + G",        hl.dsp.exec_cmd(scripts .. "orbe-dictate press"))   -- ditar: segure para falar, ou toque para começar e toque para colar
hl.bind(mod .. " + G",        hl.dsp.exec_cmd(scripts .. "orbe-dictate release"), { release = true })   -- só com Super: sem isso o "g" comum some ao digitar
hl.bind(mod .. " + apostrophe", hl.dsp.exec_cmd(scripts .. "orbe-console"))   -- console do Claude (desce do topo)

-- Aula
hl.bind(mod .. " + D",     hl.dsp.exec_cmd("qs ipc call annotate toggle"))   -- caneta na tela (de novo: parar de desenhar)
hl.bind(mod .. " + Z",     hl.dsp.exec_cmd("qs ipc call zoom toggle"))   -- lupa
hl.bind(mod .. " + equal", hl.dsp.exec_cmd("qs ipc call zoom zoomIn"), { repeating = true })   -- aproximar a lupa
hl.bind(mod .. " + minus", hl.dsp.exec_cmd("qs ipc call zoom zoomOut"), { repeating = true })   -- afastar a lupa
hl.bind(mod .. " + SHIFT + P", hl.dsp.exec_cmd("qs ipc call display toggle"))   -- monitor externo: duplicar ou estender

-- Janelas
hl.bind(mod .. " + W",     hl.dsp.window.close())
hl.bind(mod .. " + V",     hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + F",     hl.dsp.window.fullscreen())
hl.bind(mod .. " + P",     hl.dsp.window.pseudo())
hl.bind(mod .. " + J",     hl.dsp.layout("togglesplit"))
hl.bind(mod .. " + O",     hl.dsp.exec_cmd(scripts .. "orbe-pip"))   -- picture-in-picture: janela no canto, por cima de tudo

-- Sessão
hl.bind(mod .. " + L",          hl.dsp.exec_cmd("loginctl lock-session"))
hl.bind(mod .. " + Escape",     hl.dsp.exec_cmd("qs ipc call island power"))   -- menu de energia na ilha
hl.bind(mod .. " + SHIFT + R",  hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mod .. " + SHIFT + E",  hl.dsp.exit())

-- Papel de parede aleatório do Wallhaven
hl.bind("ALT + SHIFT + comma", hl.dsp.exec_cmd(scripts .. "wallhaven.sh"))
hl.bind("ALT + SHIFT + less",  hl.dsp.exec_cmd(scripts .. "wallhaven.sh")) -- ABNT2: Shift+vírgula = <

-- Capturas de tela
hl.bind("Print",               hl.dsp.exec_cmd(scripts .. "screenshot.sh area"))
hl.bind("SHIFT + Print",       hl.dsp.exec_cmd(scripts .. "screenshot.sh full"))
hl.bind("CTRL + Print",        hl.dsp.exec_cmd("qs ipc call recorder toggle"))   -- gravar a tela (de novo para parar)
hl.bind("CTRL + SHIFT + Print", hl.dsp.exec_cmd("qs ipc call recorder area"))   -- gravar uma área
hl.bind(mod .. " + SHIFT + T",  hl.dsp.exec_cmd(scripts .. "orbe-ocr"))   -- copiar o texto de uma área da tela

-- Foco: setas
hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Workspaces 1-5
for i = 1, 5 do
    hl.bind(mod .. " + " .. i,         function() hl.dispatch(hl.dsp.focus({ workspace = ORBE_WS(i) })) end)
    hl.bind(mod .. " + SHIFT + " .. i, function() hl.dispatch(hl.dsp.window.move({ workspace = ORBE_WS(i) })) end)
end

-- Mandar a janela para a outra tela, no workspace que ela está mostrando
local function toOtherMonitor()
    local cur = hl.get_active_monitor()
    for _, m in ipairs(hl.get_monitors()) do
        if cur and m.name ~= cur.name and m.active_workspace then
            hl.dispatch(hl.dsp.window.move({ workspace = m.active_workspace.id }))
            return
        end
    end
end
hl.bind(mod .. " + SHIFT + up",   toOtherMonitor)
hl.bind(mod .. " + SHIFT + down", toOtherMonitor)

-- Layout do workspace atual: lado a lado (dwindle) ou em rolagem (scrolling)
local layoutRules = {}
hl.bind(mod .. " + SHIFT + L", function()
    local ws = hl.get_active_workspace()
    if not ws or not ws.id or ws.special then return end
    local nextLayout = (ws.tiled_layout == "scrolling") and "dwindle" or "scrolling"
    if layoutRules[ws.id] then layoutRules[ws.id]:set_enabled(false) end
    layoutRules[ws.id] = hl.workspace_rule({ workspace = tostring(ws.id), layout = nextLayout })
    hl.dispatch(hl.dsp.exec_cmd("notify-send -a Orbe -t 1500 Layout " .. (nextLayout == "scrolling" and "Rolagem" or "'Lado a lado'")))
end)

-- Scratchpad
hl.bind(mod .. " + S",         hl.dsp.workspace.toggle_special("magic"))
hl.bind(mod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Rolar entre os workspaces do monitor atual
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "m-1" }))

-- Mover/redimensionar com mouse
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Teclas multimídia
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+ && qs ipc call osd brightness"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%- && qs ipc call osd brightness"), { locked = true, repeating = true })
-- Caps Lock / Num Lock: aviso na ilha (sem consumir a tecla). O estado é lido
-- depois que a tecla é solta (Osd.qml); bind de soltura não dispara no Caps_Lock
hl.bind("Caps_Lock", hl.dsp.exec_cmd("qs ipc call osd lockKey caps"), { locked = true, non_consuming = true })
hl.bind("Num_Lock",  hl.dsp.exec_cmd("qs ipc call osd lockKey num"),  { locked = true, non_consuming = true })
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })

-- Alt+Tab estilo macOS (seletor de janelas na ilha): segure Alt e aperte Tab
-- para escolher (Shift+Tab volta); soltar o Alt troca, Esc cancela.
-- Enquanto o seletor está aberto, o teclado fica no submapa "switcher".
local function switcher(step)
    return function()
        hl.dispatch(hl.dsp.submap("switcher"))
        hl.dispatch(hl.dsp.exec_cmd("qs ipc call island switcher " .. step))
    end
end
local function switcherDone(commit)
    return function()
        hl.dispatch(hl.dsp.submap("reset"))
        hl.dispatch(hl.dsp.exec_cmd("qs ipc call island switcherDone " .. commit))
    end
end
hl.bind("ALT + Tab",         switcher(1))
hl.bind("ALT + SHIFT + Tab", switcher(-1))
hl.define_submap("switcher", function()
    hl.bind("ALT + Tab",         hl.dsp.exec_cmd("qs ipc call island switcher 1"),  { repeating = true })
    hl.bind("ALT + SHIFT + Tab", hl.dsp.exec_cmd("qs ipc call island switcher -1"), { repeating = true })
    hl.bind("ALT + right",       hl.dsp.exec_cmd("qs ipc call island switcher 1"),  { repeating = true })
    hl.bind("ALT + left",        hl.dsp.exec_cmd("qs ipc call island switcher -1"), { repeating = true })
    hl.bind("ALT + Alt_L",       switcherDone(1), { release = true })
    hl.bind("Alt_L",             switcherDone(1), { release = true })
    hl.bind("ALT + Escape",      switcherDone(0))
    hl.bind("Escape",            switcherDone(0))
end)

-- Encaixe de janelas (scripts/snap): metades, tela toda, centro; ↓ volta ao lado a lado
hl.bind(mod .. " + CTRL + left",  hl.dsp.exec_cmd(scripts .. "snap left"))
hl.bind(mod .. " + CTRL + right", hl.dsp.exec_cmd(scripts .. "snap right"))
hl.bind(mod .. " + CTRL + up",    hl.dsp.exec_cmd(scripts .. "snap up"))
hl.bind(mod .. " + CTRL + down",  hl.dsp.exec_cmd(scripts .. "snap down"))
hl.bind(mod .. " + CTRL + C",     hl.dsp.exec_cmd(scripts .. "snap center"))
