-- Programas iniciados junto com o Hyprland
hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user start hyprpolkitagent") -- janelas de senha (polkit)
    hl.exec_cmd("awww-daemon")                            -- papel de parede (transições suaves; restaura o último)
    hl.exec_cmd(ORBE_LIB .. "/live-wallpaper restore")  -- wallpaper animado (se estava ligado)
    hl.exec_cmd(ORBE_LIB .. "/orbe-first-wall")        -- conta nova: papel de parede do Orbe e um baixado
    hl.exec_cmd("kdeconnectd")                            -- celular (KDE Connect): notificações, bateria, arquivos
    hl.exec_cmd("hypridle")                               -- bloqueio/suspensão por inatividade
    hl.exec_cmd(ORBE_LIB .. "/orbe-shell")  -- barra, OSD e notificações (Quickshell)
    hl.exec_cmd("wl-paste --type text  --watch cliphist store") -- histórico da área de transferência
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd(ORBE_LIB .. "/orbe-conversas --hidden")  -- WhatsApp/Telegram em segundo plano (notificações)
end)
