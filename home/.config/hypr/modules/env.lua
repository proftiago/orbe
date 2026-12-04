-- Variáveis de ambiente
-- Cursor: vem do que foi escolhido em Configurações (modules/settings.json),
-- para todos os programas da sessão nascerem com o mesmo cursor.
-- Sem escolha salva, usa o WhiteSur 24.
local function cursor_salvo()
    local ok, tema, tam = pcall(function()
        local f = io.open((os.getenv("HOME") or "") .. "/.config/hypr/modules/settings.json", "r")
        if not f then return nil end
        local s = f:read("a"); f:close()
        local c = s:match('"cursor"%s*:%s*(%b{})')
        if not c then return nil end
        return c:match('"theme"%s*:%s*"([^"]+)"'), c:match('"size"%s*:%s*(%d+)')
    end)
    if ok and tema then return tema, tam or "24" end
    return "WhiteSur-cursors", "24"
end
CURSOR_TEMA, CURSOR_TAM = cursor_salvo()
hl.env("XCURSOR_THEME", CURSOR_TEMA)
hl.env("XCURSOR_SIZE", CURSOR_TAM)
hl.env("HYPRCURSOR_SIZE", CURSOR_TAM)

-- Força apps a usarem Wayland nativo quando possível
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("SDL_VIDEODRIVER", "wayland,x11")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- Apps Qt seguem a paleta do sistema (qt6ct, gerado por scripts/apply-theme)
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Tema de ícones do Quickshell: MacTahoe na cor de destaque (scripts/apply-theme)
hl.env("QS_ICON_THEME", "MacTahoe-accent")

-- Onde o Orbe está (definido no hyprland.lua): scripts e o shell (Quickshell)
hl.env("ORBE_LIB", ORBE_LIB)
hl.env("QS_CONFIG_PATH", ORBE_SHELL)
