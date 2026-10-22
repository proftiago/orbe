-- orbe-spin: atalhos do Orbe (hypr/modules/binds.lua) no Minflair.
-- Copiado por ~/Orbe/spin/build.sh. Os comentários "-- ## Seção" e "-- # Descrição"
-- alimentam o guia de atalhos (Super+K). Apps que só existem no shell do Orbe
-- (Notas, Aulas, Quadro, Gravador, caneta, lupa, Alt+Tab da ilha) ficam de fora.
local mainMod = "SUPER"
local terminal = "kitty"
local scripts = os.getenv("HOME") .. "/.config/hypr/scripts/"
local spin = "$HOME/.config/orbe-spin/"

local function widget(id)
	return hl.dsp.exec_cmd("socat - UNIX-CONNECT:/tmp/quickshell_" .. id)
end

-- ## Apps

-- # Terminal
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(terminal))
-- # Pasta pessoal
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("xdg-open " .. os.getenv("HOME")))
-- # Lançador de apps
hl.bind(mainMod .. " + space", widget("launcher"))
-- # Histórico da área de transferência
hl.bind(mainMod .. " + SHIFT + V", widget("clipboard"))
-- # Painel do sistema
hl.bind("CTRL + SHIFT + Escape", widget("dashboard"))
-- # Guia de atalhos
hl.bind(mainMod .. " + K", widget("minflair_keybinds"))
-- # Papéis de parede e cores
hl.bind(mainMod .. " + T", widget("wallpaper"))
-- # Orbe Conversas
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd(scripts .. "orbe-conversas"))
-- # Configurações do Minflair
hl.bind(mainMod .. " + I", widget("minflair_settings"))
-- # Central de controle
hl.bind("CTRL + ALT + S", widget("controlCenter"))
-- # Notificações
hl.bind("CTRL + ALT + N", widget("notificationsCenter"))
-- # Música
hl.bind("CTRL + ALT + M", widget("music"))
-- # Pacotes
hl.bind("CTRL + ALT + P", widget("packagemanager"))

-- ## Aula

-- # Monitor externo: duplicar ou estender
hl.bind(mainMod .. " + SHIFT + P", function()
	ORBE_DISPLAY(ORBE_MIRROR and "extend" or "mirror")
end)

-- ## Janelas

-- # Fechar janela
hl.bind(mainMod .. " + W", hl.dsp.window.close())
-- # Flutuar / encaixar
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
-- # Tela cheia
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())
-- # Pseudo-tiling
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
-- # Inverter divisão
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))
-- # Encaixar à esquerda
hl.bind(mainMod .. " + CTRL + left", hl.dsp.exec_cmd(scripts .. "snap left"))
-- # Encaixar à direita
hl.bind(mainMod .. " + CTRL + right", hl.dsp.exec_cmd(scripts .. "snap right"))
-- # Maximizar
hl.bind(mainMod .. " + CTRL + up", hl.dsp.exec_cmd(scripts .. "snap up"))
-- # Voltar ao lado a lado
hl.bind(mainMod .. " + CTRL + down", hl.dsp.exec_cmd(scripts .. "snap down"))
-- # Centralizar
hl.bind(mainMod .. " + CTRL + C", hl.dsp.exec_cmd(scripts .. "snap center"))
-- # Mover janela com o mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
-- # Redimensionar com o mouse
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- ## Sessão

-- # Bloquear a tela
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("loginctl lock-session"))
-- # Menu de energia
hl.bind(mainMod .. " + Escape", widget("powerMenu"))
-- # Recarregar o Hyprland
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("hyprctl reload"))
-- # Sair da sessão
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exit())

-- ## Capturas

-- # Captura e gravação de tela
hl.bind("Print", widget("screenshot"))
-- # Captura da tela inteira
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(scripts .. "screenshot.sh full"))
-- # Gravar a tela
hl.bind("CTRL + Print", widget("screenshot"))
-- # Copiar texto de uma área (OCR)
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd(scripts .. "orbe-ocr"))
-- # Papel de parede aleatório (Wallhaven)
hl.bind("ALT + SHIFT + comma", hl.dsp.exec_cmd(scripts .. "wallhaven.sh"))
hl.bind("ALT + SHIFT + less", hl.dsp.exec_cmd(scripts .. "wallhaven.sh"))

-- ## Áreas de trabalho

-- # Mudar o foco (setas)
hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }))
-- # Ir para a área (1–5)
hl.bind(mainMod .. " + 1", hl.dsp.focus({ workspace = 1 }))
hl.bind(mainMod .. " + 2", hl.dsp.focus({ workspace = 2 }))
hl.bind(mainMod .. " + 3", hl.dsp.focus({ workspace = 3 }))
hl.bind(mainMod .. " + 4", hl.dsp.focus({ workspace = 4 }))
hl.bind(mainMod .. " + 5", hl.dsp.focus({ workspace = 5 }))
-- # Mandar a janela para a área (1–5)
hl.bind(mainMod .. " + SHIFT + 1", hl.dsp.window.move({ workspace = 1 }))
hl.bind(mainMod .. " + SHIFT + 2", hl.dsp.window.move({ workspace = 2 }))
hl.bind(mainMod .. " + SHIFT + 3", hl.dsp.window.move({ workspace = 3 }))
hl.bind(mainMod .. " + SHIFT + 4", hl.dsp.window.move({ workspace = 4 }))
hl.bind(mainMod .. " + SHIFT + 5", hl.dsp.window.move({ workspace = 5 }))
-- # Rascunho (scratchpad)
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"))
-- # Mandar para o rascunho
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))
-- # Rolar entre as áreas
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "m-1" }))

-- ## Teclas do teclado

-- # Aviso de Caps Lock
hl.bind("Caps_Lock", hl.dsp.exec_cmd(spin .. "hypr/scripts/keyboard_lock.sh caps"), { non_consuming = true, locked = true })
-- # Aviso de Num Lock
hl.bind("Num_Lock", hl.dsp.exec_cmd(spin .. "hypr/scripts/keyboard_lock.sh num"), { non_consuming = true, locked = true })
-- # Aumentar volume
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(spin .. "hypr/scripts/volume.sh up"), { repeating = true, locked = true })
-- # Diminuir volume
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(spin .. "hypr/scripts/volume.sh down"), { repeating = true, locked = true })
-- # Silenciar
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(spin .. "hypr/scripts/volume.sh mute"), { locked = true })
-- # Silenciar microfone
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd(spin .. "hypr/scripts/volume.sh mic-mute"), { locked = true })
-- # Aumentar brilho
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(spin .. "hypr/scripts/brightness.sh up"), { repeating = true, locked = true })
-- # Diminuir brilho
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(spin .. "hypr/scripts/brightness.sh down"), { repeating = true, locked = true })
-- # Tocar / pausar
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(spin .. "hypr/scripts/media_player.sh play-pause"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(spin .. "hypr/scripts/media_player.sh play-pause"), { locked = true })
-- # Próxima música
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(spin .. "hypr/scripts/media_player.sh next"), { locked = true })
-- # Música anterior
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(spin .. "hypr/scripts/media_player.sh prev"), { locked = true })
-- # Ligar / desligar o touchpad
hl.bind("XF86TouchpadToggle", hl.dsp.exec_cmd(spin .. "hypr/scripts/touchpad.sh toggle"), { locked = true })
