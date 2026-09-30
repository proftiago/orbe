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

-- Deslizar 3 dedos na horizontal troca de workspace
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
