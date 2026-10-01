-- Regras de janelas e camadas
hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})

-- App de Configurações (Quickshell): flutuante, centralizado
hl.window_rule({
    name  = "settings-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Settings|Configurações)$" },   -- título segue o idioma
    float = true,
    center = true,
    size = "monitor_w*0.6 monitor_h*0.84",   -- proporcional ao monitor onde abre (820×646 no notebook, 1152×908 no externo)
})

-- Boas-vindas do Orbe (primeiro login)
hl.window_rule({
    name  = "welcome-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Welcome|Boas-vindas)$" },   -- título segue o idioma
    float = true,
    center = true,
    size = "560 520",
})

-- Cofre e editor de captura (Quickshell): flutuantes, no centro
hl.window_rule({
    name  = "vault-dialog",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Vault|Cofre)$" },   -- título segue o idioma
    float = true,
    center = true,
    size = "420 440",
})
hl.window_rule({
    name  = "shot-editor",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Capture|Captura)$" },
    float = true,
    center = true,
    size = "monitor_w*0.82 monitor_h*0.86",
})

hl.window_rule({
    name  = "notes-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Notes|Notas)$" },
    float = true,
    center = true,
    size = "monitor_w*0.72 monitor_h*0.78",
})

hl.window_rule({
    name  = "monitor-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe Monitor$" },
    float = true,
    center = true,
    size = "monitor_w*0.72 monitor_h*0.8",
})

hl.window_rule({
    name  = "music-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Music|Música)$" },
    float = true,
    center = true,
    size = "monitor_w*0.66 monitor_h*0.76",
})

hl.window_rule({
    name  = "store-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Store|Loja)$" },
    float = true,
    center = true,
    size = "monitor_w*0.72 monitor_h*0.8",
})

hl.window_rule({
    name  = "reader-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Reader|Leitor)$" },
    float = true,
    center = true,
    size = "monitor_w*0.62 monitor_h*0.88",
})

hl.window_rule({
    name  = "agenda-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Calendar|Agenda)$" },
    float = true,
    center = true,
    size = "monitor_w*0.76 monitor_h*0.84",
})

hl.window_rule({
    name  = "tasks-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Tasks|Tarefas)$" },
    float = true,
    center = true,
    size = "monitor_w*0.66 monitor_h*0.76",
})

hl.window_rule({
    name  = "photos-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Photos|Fotos)$" },
    float = true,
    center = true,
    size = "monitor_w*0.76 monitor_h*0.84",
})

-- App Arquivos (Quickshell): flutuante, centralizado
hl.window_rule({
    name  = "files-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Files|Arquivos)$" },   -- título segue o idioma
    float = true,
    center = true,
    size = "monitor_w*0.7 monitor_h*0.82",   -- proporcional ao monitor onde abre (956×630 no notebook, 1344×886 no externo)
})

-- Janelas que devem abrir flutuando
hl.window_rule({
    name  = "float-utilities",
    match = { class = "^(pavucontrol|org.pulseaudio.pavucontrol|nm-connection-editor|hyprpolkitagent)$" },
    float = true,
})

-- Blur atrás do rofi
hl.layer_rule({ name = "blur-rofi",   match = { namespace = "^rofi$" },        blur = true, ignore_alpha = 0.5 })

-- Picture-in-picture (Chrome, Firefox, Meet): janelinha flutuante no canto
-- inferior direito, por cima de tudo e em todos os workspaces
hl.window_rule({
    name  = "picture-in-picture",
    match = { title = "^(Picture[ -]in[ -][Pp]icture|Imagem em imagem)$" },
    float = true,
    pin = true,
    keep_aspect_ratio = true,
    size = "480 270",
    move = "monitor_w-window_w-24 monitor_h-window_h-24",
    no_initial_focus = true,
})

-- Estilo "Vidro" do Orbe: blur atrás da ilha, menus, notificações e janelas
-- flutuantes do shell (nos outros estilos os painéis são opacos e o blur não aparece)
hl.layer_rule({
    name  = "blur-orbe-panels",
    match = { namespace = "^(quickshell|notifications|orbe-keybinds|screenshot-preview)$" },
    blur = true,
    ignore_alpha = 0.3,
})
