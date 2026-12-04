-- Programas iniciados junto com o Hyprland.
-- A página Máquina desliga um item criando um arquivo em
-- ~/.config/orbe/startup-off/<id>. Na próxima entrada esse comando não roda.
local function session_off(id)
    local ok, off = pcall(function()
        local home = os.getenv("HOME") or ""
        local f = io.open(home .. "/.config/orbe/startup-off/" .. id, "r")
        if not f then return false end
        f:close()
        return true
    end)
    return ok and off or false
end

local function session_start(id, cmd)
    if not session_off(id) then hl.exec_cmd(cmd) end
end

hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl setcursor " .. CURSOR_TEMA .. " " .. CURSOR_TAM)  -- reaplica o cursor salvo
    session_start("polkit", "systemctl --user start hyprpolkitagent") -- janelas de senha
    session_start("wallpaper", "awww-daemon")                          -- papel de parede
    session_start("livewall", ORBE_LIB .. "/live-wallpaper restore")   -- wallpaper animado
    session_start("firstwall", ORBE_LIB .. "/orbe-first-wall")         -- conta nova
    session_start("kdeconnect", "kdeconnectd")                         -- celular
    session_start("idle", "hypridle")                                  -- bloqueio por inatividade
    hl.exec_cmd(ORBE_LIB .. "/orbe-shell")                             -- barra: sempre
    session_start("cliphist", "wl-paste --type text  --watch cliphist store")
    session_start("cliphist", "wl-paste --type image --watch cliphist store")
    session_start("conversas", ORBE_LIB .. "/orbe-conversas --hidden")
    session_start("correio", ORBE_LIB .. "/orbe-correio --hidden")       -- avisos de e-mail novo
end)
