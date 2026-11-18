-- Teclado, mouse e touchpad
hl.config({
    input = {
        kb_layout  = "br",
        kb_variant = "abnt2",
        kb_model   = "abnt2",
        numlock_by_default = true,

        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll       = true,
            tap_to_click         = true,
            disable_while_typing = true,
        },
    },
})

-- Gestos do touchpad (parecidos com os do Mac). A pinça é com 3 dedos para não
-- brigar com o zoom de 2 dedos do navegador e do leitor de PDF.
local function run(cmd) return { finish = function() hl.exec_cmd(cmd) end } end
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })             -- troca de área de trabalho
hl.gesture({ fingers = 3, direction = "up",    action = run("qs ipc call overview toggle") }) -- visão geral das janelas
hl.gesture({ fingers = 3, direction = "down",  action = run("qs ipc call island launcher") }) -- busca de apps
hl.gesture({ fingers = 4, direction = "up",    action = "fullscreen" })                 -- tela cheia na janela atual
hl.gesture({ fingers = 4, direction = "down",  action = "special", workspace_name = "magic" }) -- área "rascunho" (Super + S)
hl.gesture({ fingers = 3, direction = "pinch", action = "cursorZoom", zoom_level = 2 })  -- lupa

-- O mouse fica onde está ao focar janelas (clique na dock, alt-tab, atalhos):
-- sem isso o Hyprland leva o cursor para o centro da janela
hl.config({ cursor = { no_warps = true } })
