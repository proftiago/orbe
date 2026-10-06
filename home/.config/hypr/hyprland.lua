-- ~/.config/hypr/hyprland.lua
-- Configuração principal do Hyprland (0.56+, Lua).
-- Cada área fica em um módulo separado em ./modules/
-- Recarregue com SUPER + SHIFT + R (ou automaticamente ao salvar).

require("modules.colors")
require("modules.monitors")
require("modules.env")
require("modules.autostart")
require("modules.looks")
require("modules.input")
require("modules.binds")
require("modules.rules")

-- Ajustes feitos pelo app Configurações (quickshell/settings). Fica por último
-- para valer sobre os módulos acima. pcall: sem o arquivo, segue normal.
pcall(require, "modules.settings")

-- Estilo do sistema (Orbe ou Mac), gerado por scripts/orbe-style
pcall(require, "modules.style")
