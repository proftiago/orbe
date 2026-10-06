-- Gerado por hypr/scripts/orbe-style (estilo Mac): não editar à mão.
pcall(hl.plugin.load, "/home/tiago/.local/lib/hyprland/hyprbars.so")
hl.config({
    decoration = {
        rounding = 12,
        rounding_power = 2.4,
        inactive_opacity = 1.0,
        shadow = { range = 32, render_power = 3, offset = "0 12" },
        blur = { size = 10, passes = 3, vibrancy = 0.22 },
    },
    general = { gaps_in = 6, gaps_out = 12 },
    plugin = {
        hyprbars = {
            enabled = true,
            bar_height = 30,
            bar_color = "rgb(282828)",
            ["col.text"] = "rgb(d5c4a1)",
            bar_text_font = "Rubik",
            bar_text_size = 11,
            bar_text_weight = "medium",
            bar_text_align = "center",
            bar_buttons_alignment = "left",
            bar_padding = 12,
            bar_button_padding = 8,
            bar_part_of_window = true,
            bar_precedence_over_border = true,
            bar_blur = true,
            icon_on_hover = true,
            inactive_button_color = "rgb(45403d)",
            on_double_click = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\" })'",
        },
    },
})
if hl.plugin.hyprbars then
    hl.plugin.hyprbars.add_button({ bg_color = "rgb(28c840)", fg_color = "rgb(003d00)", size = 13, icon = "󰊓", action = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\" })'" })
    hl.plugin.hyprbars.add_button({ bg_color = "rgb(febc2e)", fg_color = "rgb(5a3a00)", size = 13, icon = "󰍴", action = "hyprctl dispatch 'hl.dsp.window.move({ workspace = \"special:minimizado\", follow = false })'" })
    hl.plugin.hyprbars.add_button({ bg_color = "rgb(ff5f57)", fg_color = "rgb(4d0000)", size = 13, icon = "󰅖", action = "hyprctl dispatch 'hl.dsp.window.close()'" })
end
-- Sem barra nas janelas do próprio shell, nas flutuantes pequenas e em tela cheia
pcall(hl.window_rule, { name = "orbe-mac-sem-barra", match = { class = "^(org.quickshell|quickshell)$", float = true }, ["hyprbars:no_bar"] = true })
-- Abrir e minimizar como o gênio do macOS
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 4.4, bezier = "orbeSpring",   style = "gnomed" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3.0, bezier = "easeOutQuint", style = "gnomed" })
