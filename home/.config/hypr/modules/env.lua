-- Variáveis de ambiente
hl.env("XCURSOR_THEME", "WhiteSur-cursors")  -- cursor estilo macOS (WhiteSur)
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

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
