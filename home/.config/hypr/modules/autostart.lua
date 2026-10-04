-- Programas iniciados junto com o Hyprland
hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user start hyprpolkitagent") -- janelas de senha (polkit)
    hl.exec_cmd("awww-daemon")                            -- papel de parede (transições suaves; restaura o último)
    hl.exec_cmd(os.getenv("HOME") .. "/.config/hypr/scripts/live-wallpaper restore")  -- wallpaper animado (se estava ligado)
    hl.exec_cmd("kdeconnectd")                            -- celular (KDE Connect): notificações, bateria, arquivos
    hl.exec_cmd("hypridle")                               -- bloqueio/suspensão por inatividade
    hl.exec_cmd(os.getenv("HOME") .. "/.config/hypr/scripts/orbe-shell")  -- barra, OSD e notificações (Quickshell)
    hl.exec_cmd("wl-paste --type text  --watch cliphist store") -- histórico da área de transferência
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd(os.getenv("HOME") .. "/.config/hypr/scripts/orbe-conversas --hidden")  -- WhatsApp/Telegram em segundo plano (notificações)
end)
