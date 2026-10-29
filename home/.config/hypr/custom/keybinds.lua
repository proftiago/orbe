
-- BEGIN HYPRGROK
-- HyprGrok keybinds (absolute path). Super+Space toggles panel
-- (Super+G is used by Illogical Impulse "widget overlay").
hl.bind("SUPER + SPACE", hl.dsp.exec_cmd("/home/tiago/.local/bin/hyprgrok toggle"), { description = "HyprGrok: Toggle panel" })
hl.bind("SUPER + SHIFT + G", hl.dsp.exec_cmd("/home/tiago/.local/bin/hyprgrok session"), { description = "HyprGrok: Full Grok Build session" })
hl.bind("SUPER + ALT + G", hl.dsp.exec_cmd("/home/tiago/.local/bin/hyprgrok context"), { description = "HyprGrok: Print desktop context" })
hl.bind("SUPER + CTRL + G", hl.dsp.exec_cmd("/home/tiago/.local/bin/hyprgrok ask-window"), { description = "HyprGrok: Ask about current window" })
-- END HYPRGROK

