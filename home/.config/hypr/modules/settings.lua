-- Gerado pelo app Configurações (hypr/scripts/hyprsettings.py) a partir do
-- settings.json. Não edite à mão: é reescrito a cada mudança. Para voltar
-- tudo ao que está nos outros módulos, apague settings.json e settings.lua.

HYPR_SETTINGS = {
    monitors = {
        ["HDMI-A-1"] = { mode = "1920x1080@60.00", scale = 1.0, position = "1366x0" },
        ["eDP-1"] = { mode = "1366x768@60.00", scale = 1.0, position = "0x156" },
    },
}

hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60.00", position = "1366x0", scale = 1.0 })
hl.monitor({ output = "eDP-1", mode = "1366x768@60.00", position = "0x156", scale = 1.0 })
hl.config({ cursor = { hide_on_key_press = false } })
hl.config({ cursor = { inactive_timeout = 0 } })
hl.config({ decoration = { active_opacity = 1 } })
hl.config({ decoration = { blur = { enabled = true } } })
hl.config({ decoration = { blur = { passes = 6 } } })
hl.config({ decoration = { blur = { size = 9 } } })
hl.config({ decoration = { blur = { vibrancy = 0.47 } } })
hl.config({ decoration = { inactive_opacity = 0.95 } })
hl.config({ decoration = { rounding = 20 } })
hl.config({ decoration = { shadow = { color = 0xe7000000 } } })
hl.config({ decoration = { shadow = { offset = "0 1" } } })
hl.config({ decoration = { shadow = { range = 26 } } })
hl.config({ decoration = { shadow = { render_power = 4 } } })
hl.config({ general = { border_size = 0 } })
hl.config({ general = { gaps_in = 8 } })
hl.config({ general = { gaps_out = 16 } })

hl.env("XCURSOR_THEME", "Oxygen-White-Animado")
hl.env("XCURSOR_SIZE", "32")
hl.env("HYPRCURSOR_SIZE", "32")

hl.env("QS_ICON_THEME", "Liquid-Glass-Dark")
