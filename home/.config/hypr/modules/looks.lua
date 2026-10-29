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
        rounding       = 20,   -- igual ao estilo "Preto puro" (ShellState.styles)
        rounding_power = 2,
        active_opacity   = 1.0,
        inactive_opacity = 0.95,
        -- Sombra larga e escura, igual em todos os lados (sem deslocamento)
        shadow = {
            enabled        = true,
            range          = 24,
            render_power   = 2,
            offset         = "0 0",
            color          = 0xf0000000,
            color_inactive = 0xa0000000,
        },
        -- Vidro no jeito do iOS: desfoque largo, cores do fundo realçadas
        -- (vibrancy) e um granulado quase invisível que tira o aspecto "plástico".
        -- Começa desligado. O estilo Vidro liga (ShellState.setStyle); o Preto
        -- puro e o Suave não pagam essas passadas na Iris Xe. Na bateria, o
        -- Orbe desliga de novo (services/Laptop.qml).
        blur = {
            enabled           = false,
            size              = 9,
            passes            = 3,
            vibrancy          = 0.3,
            vibrancy_darkness = 0.15,
            brightness        = 0.92,
            contrast          = 1.0,
            noise             = 0.012,
            popups            = true,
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
hl.curve("orbeSpring",   { type = "bezier", points = { {0.34, 1.32}, {0.64, 1} } })
hl.curve("quick",        { type = "bezier", points = { {0.15, 0}, {0.1, 1} } })

-- Molas de verdade (física: massa, rigidez e amortecimento). Amortecimento
-- abaixo do "crítico" (2·√(rigidez·massa)) dá aquele balanço no fim, como no iOS.
hl.curve("orbeMola",   { type = "spring", mass = 1, stiffness = 210, dampening = 21 })  -- leve balanço
hl.curve("orbeSuave",  { type = "spring", mass = 1, stiffness = 240, dampening = 31 })  -- sem balanço
hl.curve("orbeRapida", { type = "spring", mass = 1, stiffness = 420, dampening = 41 })  -- firme e rápida

-- Movimento do Orbe: janelas abrem e se movem com mola, fecham rápido,
-- áreas de trabalho e painéis deslizam suaves
hl.animation({ leaf = "global",      enabled = true, speed = 6,   spring = "orbeSuave" })
hl.animation({ leaf = "border",      enabled = true, speed = 5.4, spring = "orbeSuave" })
hl.animation({ leaf = "windows",     enabled = true, speed = 4.6, spring = "orbeMola" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 4.4, spring = "orbeMola",   style = "popin 86%" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 3.2, spring = "orbeRapida", style = "popin 92%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4.6, spring = "orbeMola" })
hl.animation({ leaf = "fade",        enabled = true, speed = 3.4, spring = "orbeSuave" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 3.0, spring = "orbeRapida" })
hl.animation({ leaf = "layers",      enabled = true, speed = 4.0, spring = "orbeSuave",  style = "popin 90%" })
hl.animation({ leaf = "layersOut",   enabled = true, speed = 3.4, spring = "orbeRapida", style = "fade" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 3.6, spring = "orbeSuave",  style = "slidefade 12%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3.6, spring = "orbeMola", style = "slidevert" })

-- Sem telas de "novidades" e pedidos de doação a cada atualização
hl.config({
    ecosystem = {
        no_update_news    = true,
        no_donation_nag   = true,
    },
})
