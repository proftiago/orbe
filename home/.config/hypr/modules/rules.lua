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

-- Boas-vindas do Orbe (primeiro login)
hl.window_rule({
    name  = "welcome-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Welcome|Boas-vindas)$" },   -- título segue o idioma
    float = true,
    center = true,
    size = "560 520",
})

-- Apps do Orbe (Arquivos, Configurações, Notas, Agenda, Fotos…): sem regra,
-- abrem como qualquer app (ocupam a área de trabalho ou se encaixam ao lado
-- das outras janelas). Só as caixas de diálogo flutuam:
-- Cofre (rosto/senha)
hl.window_rule({
    name  = "vault-dialog",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Vault|Cofre)$" },   -- título segue o idioma
    float = true,
    center = true,
    size = "420 440",
})

-- Calculadora: pequena e flutuando (larga, ela mostra a parte científica)
hl.window_rule({
    name  = "calc-app",
    match = { class = "^org\\.quickshell$", title = "^Orbe (Calculator|Calculadora)$" },   -- título segue o idioma
    float = true,
    center = true,
    size = "400 640",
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

-- O blur fica ligado na tomada por causa do Zen. As outras janelas não
-- desfocam: o Preto puro continua nítido e a Iris Xe só trabalha atrás do Zen.
hl.window_rule({
    name  = "no-blur-apps",
    match = { class = ".*" },
    no_blur = true,
})
hl.window_rule({
    name  = "zen-blur",
    match = { class = "^zen$" },
    no_blur = false,
    xray = true,
})
-- Correio e Conversas: fundo translúcido COM desfoque (vidro fosco); letras sólidas
hl.window_rule({
    name  = "vidro-fosco-apps",
    match = { class = "^orbe-(correio|conversas)$" },
    no_blur = false,
    opacity = "1 override 1 override",
})

-- Caderno e Gestão: janelas próprias (Qt, ~/.local/share/orbe/vidro) com fundo
-- translúcido igual ao terminal — papel de parede nítido, só escurecido (sem
-- desfoque); letras sólidas. Sempre opacas a 100% (sem o apagado de inativa).
hl.window_rule({
    name  = "caderno-vidro",
    match = { class = "^orbe-(caderno|gestao|navegador)$" },
    no_blur = true,
    opacity = "1 override 1 override",
})
-- Versão antiga (web app do Chrome), se ainda for aberta: vidro de inativa.
hl.window_rule({
    name  = "caderno-vidro-chrome",
    match = { class = "^chrome-caderno-tiago\\.netlify\\.app__-Default$" },
    no_blur = false,
    opacity = "0.95 override 0.95 override",
})

-- Estilo "Vidro" do Orbe: blur atrás da ilha, menus, notificações e janelas
-- flutuantes do shell (nos outros estilos os painéis são opacos e o blur não aparece)
hl.layer_rule({
    name  = "blur-orbe-panels",
    match = { namespace = "^(quickshell|notifications|orbe-keybinds|screenshot-preview|orbe-dock)$" },
    blur = true,
    ignore_alpha = 0.3,
})

-- Orbe Navegador: "janela rápida" para links vindos de outros apps (estilo Little Arc)
hl.window_rule({
    name   = "orbe-navegador-rapida",
    match  = { class = "^orbe-navegador$", title = "^Orbe · janela rápida$" },
    float  = true,
    center = true,
    size   = "1040 720",
})

-- Console do Claude (orbe-console): vive num workspace especial próprio
hl.window_rule({
    name      = "orbe-console",
    match     = { class = "^orbe-console$" },
    float     = true,
    size      = "(monitor_w*0.8) (monitor_h*0.6)",
    move      = "(monitor_w*0.1) (monitor_h*0.04)",
    workspace = "special:console silent",
})

-- Máquina virtual do Windows: a janela (virt-viewer) abre sempre na workspace 5
hl.window_rule({
    name  = "windows-vm-ws5",
    match = { class = "^(virt-viewer|remote-viewer)$" },
    workspace = "5",
})
