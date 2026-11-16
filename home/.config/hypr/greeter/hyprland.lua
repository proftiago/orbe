-- Hyprland só para mostrar a tela de login (greetd roda como o usuário
-- "greeter"). Abre o Quickshell do greeter e fecha quando o login termina.
-- Instalado em /etc/greetd/hyprland.lua pelo install.sh desta pasta.
hl.config({
    input = {
        kb_layout  = "br",
        kb_variant = "abnt2",
        kb_model   = "abnt2",
        numlock_by_default = true,
    },
    misc = {
        force_default_wallpaper  = 0,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
    },
    animations = { enabled = true },
})

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
-- Dell usado de ponta-cabeça (igual ao ROTATE de ~/.config/hypr/modules/monitors.lua)
hl.monitor({ output = "desc:Dell Inc. DELL P2719H 5Z6C253", mode = "preferred", position = "auto", scale = 1, transform = 2 })

-- Cursor e ícones copiados para /usr/local/share/icons pelo install.sh
hl.env("XCURSOR_PATH", "/usr/local/share/icons:/usr/share/icons")
hl.env("XCURSOR_THEME", "WhiteSur-cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")

hl.on("hyprland.start", function()
    hl.exec_cmd("qs -p /etc/greetd/quickshell; hyprctl dispatch 'hl.dsp.exit()'")
end)
