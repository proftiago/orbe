-- Aparência: bordas, gaps, sombras, blur e animações
hl.config({
    general = {
        gaps_in     = 8,
        gaps_out    = 16,
        border_size = 0,
        col = {
            active_border   = { colors = { C.accent, C.accent2 }, angle = 45 },
            inactive_border = C.inactive,
        },
        resize_on_border = true,
        -- Janelas flutuantes "grudam" nas bordas da tela e umas nas outras ao arrastar
        snap = { enabled = true, window_gap = 12, monitor_gap = 16, respect_gaps = true },
        allow_tearing    = false,
        layout           = "dwindle",
    },

    decoration = {
        rounding       = 16,
        rounding_power = 2,
        active_opacity   = 1.0,
        inactive_opacity = 0.95,
        -- Sombra larga, suave e deslocada para baixo: efeito de janela flutuando
        shadow = {
            enabled        = true,
            range          = 24,
            render_power   = 2,
            offset         = "0 8",
            color          = 0x80000000,
            color_inactive = 0x40000000,
        },
        blur = {
            enabled  = true,
            size     = 4,
            passes   = 2,
            vibrancy = 0.17,
        },
    },

    animations = { enabled = true },

    dwindle = { preserve_split = true },
    master  = { new_status = "master" },

    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
        disable_splash_rendering = true,
        allow_session_lock_restore = true,   -- se a tela de bloqueio cair, outra pode assumir
    },
})

-- Animações rápidas e discretas
hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
hl.curve("linear",       { type = "bezier", points = { {0, 0},    {1, 1} } })
hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5}, {0.75, 1} } })
hl.curve("quick",        { type = "bezier", points = { {0.15, 0}, {0.1, 1} } })

hl.animation({ leaf = "global",     enabled = true, speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",     enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",    enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 4.1,  bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fade",       enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",     enabled = true, speed = 3.81, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })

-- Sem telas de "novidades" e pedidos de doação a cada atualização
hl.config({
    ecosystem = {
        no_update_news    = true,
        no_donation_nag   = true,
    },
})
