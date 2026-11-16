-- ~/.config/hypr/hyprland.lua
-- Configuração principal do Hyprland (0.56+, Lua).
-- Cada área fica em um módulo separado em ./modules/
-- Recarregue com SUPER + SHIFT + R (ou automaticamente ao salvar).

-- Onde o Orbe está: na home (desenvolvimento) ou instalado por pacote
-- (/usr/lib/orbe e /usr/share/orbe/shell). Os módulos usam ORBE_LIB.
local HOME = os.getenv("HOME")
local function exists(p) local f = io.open(p, "r"); if f then f:close() return true end return false end

-- Camadas: os módulos do usuário (~/.config/hypr/modules) valem por cima dos
-- padrões que vêm junto deste arquivo (no pacote: /usr/share/orbe/hypr).
local HERE = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or (HOME .. "/.config/hypr")
local layers = HOME .. "/.config/hypr/?.lua;" .. HERE .. "/?.lua;"
if package.path:sub(1, #layers) ~= layers then package.path = layers .. package.path end
ORBE_LIB   = os.getenv("ORBE_LIB") or (exists(HOME .. "/.config/hypr/scripts/orbe-shell") and HOME .. "/.config/hypr/scripts" or "/usr/lib/orbe")
ORBE_SHELL = os.getenv("QS_CONFIG_PATH") or (exists(HOME .. "/.config/quickshell/shell.qml") and HOME .. "/.config/quickshell" or "/usr/share/orbe/shell")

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

-- Monitores girados (ROTATE em modules/monitors.lua): vale sobre o settings.lua
if ORBE_ROTATE_APPLY then pcall(ORBE_ROTATE_APPLY) end
