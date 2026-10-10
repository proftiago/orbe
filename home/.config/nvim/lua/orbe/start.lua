-- Tela inicial do Neovim (quando abre sem arquivo): um orbe sombreado na cor de
-- destaque, saudação, arquivos recentes (1–5) e os atalhos.
local M = {}
local ns = vim.api.nvim_create_namespace("orbe-start")

local keys = {
    { "e", "novo", "enew | startinsert" },
    { "f", "buscar", "lua MiniPick.builtin.files()" },
    { "g", "texto", "lua MiniPick.builtin.grep_live()" },
    { "x", "pastas", "lua MiniFiles.open()" },
    { "q", "sair", "qa" },
}

local function palette()
    package.loaded["orbe.palette"] = nil
    local ok, p = pcall(require, "orbe.palette")
    return ok and p or { bg = "#000000", s0 = "#0d0d0d", s2 = "#1c1c1e", acc = "#ffffff", onAcc = "#000000", fgDim = "#8a8a8a" }
end

local function rgb(h) return tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16) end
local function mix(a, b, t)
    local r1, g1, b1 = rgb(a)
    local r2, g2, b2 = rgb(b)
    local f = function(x, y) return math.max(0, math.min(255, math.floor(x + (y - x) * t + 0.5))) end
    return string.format("#%02x%02x%02x", f(r1, r2), f(g1, g2), f(b1, b2))
end

-- Cor de um "pixel" do orbe (nil = fora). Luz vindo de cima à esquerda.
local function pixel(p, x, y)
    local d = x * x + y * y
    if d > 1 then return nil end
    local z = math.sqrt(1 - d)
    local lam = math.max(0, x * -0.45 + y * -0.6 + z * 0.66)
    local spec = lam ^ 18
    local c = mix(mix(p.bg, p.acc, 0.1), p.acc, math.min(1, 0.12 + 0.8 * lam))
    return mix(c, "#ffffff", spec * 0.7)
end

-- Orbe em meia-célula (▀): cada caractere tem dois pixels, cima (fg) e baixo (bg)
local function orb(p, rows)
    local cols, out, made = rows * 2, {}, {}
    local function group(fg, bg)
        local name = "OrbeOrb" .. (fg or "#none"):sub(2) .. (bg or "#none"):sub(2)
        if not made[name] then
            vim.api.nvim_set_hl(0, name, { fg = fg, bg = bg })
            made[name] = true
        end
        return name
    end
    local function coord(i, n) return (i + 0.5) / n * 2.3 - 1.15 end
    for r = 0, rows - 1 do
        local line, marks = "", {}
        for c = 0, cols - 1 do
            local x = coord(c, cols)
            local top, bot = pixel(p, x, coord(r * 2, rows * 2)), pixel(p, x, coord(r * 2 + 1, rows * 2))
            local ch, hl = " ", nil
            if top then ch, hl = "▀", group(top, bot)
            elseif bot then ch, hl = "▄", group(bot, nil) end
            local s = #line
            line = line .. ch
            if hl then table.insert(marks, { s, #line, hl }) end
        end
        table.insert(out, { line, marks })
    end
    return out
end

local function greeting()
    local h = tonumber(os.date("%H"))
    local hi = h < 12 and "Bom dia" or h < 18 and "Boa tarde" or "Boa noite"
    local gecos = vim.fn.system({ "getent", "passwd", vim.env.USER or "" }):match("^[^:]*:[^:]*:[^:]*:[^:]*:([^:,]*)") or ""
    local name = gecos:match("^(%S+)") or ""
    return name ~= "" and (hi .. ", " .. name) or hi
end

local function today()
    local dias = { "domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado" }
    local meses = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto",
                    "setembro", "outubro", "novembro", "dezembro" }
    local t = os.date("*t")
    return string.format("%s, %d de %s", dias[t.wday], t.day, meses[t.month])
end

local function recent(n)
    local out = {}
    for _, f in ipairs(vim.v.oldfiles) do
        if #out >= n then break end
        if vim.fn.filereadable(f) == 1 and not f:match("^/tmp/") and not f:match("/%.git/") then
            table.insert(out, f)
        end
    end
    return out
end

function M.open()
    local buf = vim.api.nvim_get_current_buf()
    local win = vim.api.nvim_get_current_win()
    local W, H = vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)
    local p = palette()
    vim.api.nvim_set_hl(0, "OrbeKeyPill", { fg = p.onAcc, bg = p.acc, bold = true })
    vim.api.nvim_set_hl(0, "OrbeKeyPillEdge", { fg = p.acc })

    -- Linhas: {texto, marcas {início, fim, grupo}}; centralizadas depois
    local rows = {}
    local function add(text, marks) table.insert(rows, { text or "", marks or {} }) end

    local size = H >= 38 and 11 or H >= 30 and 8 or H >= 24 and 6 or 0
    if size > 0 then
        for _, l in ipairs(orb(p, size)) do add(l[1], l[2]) end
        add()
    end
    local g, d = greeting(), today()
    add(g, { { 0, #g, "OrbeLogo" } })
    add(d, { { 0, #d, "OrbeHint" } })
    add()

    local files = recent(5)
    M.files = {}
    if #files > 0 then
        local items, nw, dw = {}, 0, 0
        for i, f in ipairs(files) do
            local icon, ihl = "•", "OrbeHint"
            if _G.MiniIcons then icon, ihl = MiniIcons.get("file", f) end
            local name = vim.fn.fnamemodify(f, ":t")
            local dir = vim.fn.fnamemodify(f, ":~:h")
            if vim.fn.strchars(dir) > 28 then dir = "…" .. vim.fn.strcharpart(dir, vim.fn.strchars(dir) - 27) end
            items[i] = { icon = icon, ihl = ihl, name = name, dir = dir }
            nw = math.max(nw, vim.fn.strdisplaywidth(name))
            dw = math.max(dw, vim.fn.strdisplaywidth(dir))
            M.files[i] = f
        end
        for i, it in ipairs(items) do
            local head = string.format("%d  %s  ", i, it.icon)
            local text = head .. it.name .. string.rep(" ", nw - vim.fn.strdisplaywidth(it.name) + 4) .. it.dir
                .. string.rep(" ", dw - vim.fn.strdisplaywidth(it.dir))
            add(text, {
                { 0, 1, "OrbeKey" },
                { 3, 3 + #it.icon, it.ihl },
                { #head, #head + #it.name, "OrbeFile" },
                { #head + #it.name, #text, "OrbeHint" },
            })
        end
        add()
    end

    -- Atalhos em pílulas, numa linha só
    local line, marks = "", {}
    local L, R = "\u{e0b6}", "\u{e0b4}"
    for i, k in ipairs(keys) do
        if i > 1 then line = line .. "    " end
        local s = #line
        line = line .. L .. k[1] .. R
        table.insert(marks, { s, s + #L, "OrbeKeyPillEdge" })
        table.insert(marks, { s + #L, s + #L + 1, "OrbeKeyPill" })
        table.insert(marks, { s + #L + 1, #line, "OrbeKeyPillEdge" })
        local t = " " .. k[2]
        line = line .. t
        table.insert(marks, { #line - #t, #line, "OrbeHint" })
    end
    add(line, marks)

    local lines, place = {}, {}
    for _ = 1, math.max(0, math.floor((H - #rows) / 2)) do table.insert(lines, "") end
    for _, r in ipairs(rows) do
        local pad = math.max(0, math.floor((W - vim.fn.strdisplaywidth(r[1])) / 2))
        table.insert(lines, string.rep(" ", pad) .. r[1])
        table.insert(place, { #lines - 1, pad, r[2] })
    end

    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, pl in ipairs(place) do
        for _, m in ipairs(pl[3]) do
            vim.api.nvim_buf_set_extmark(buf, ns, pl[1], pl[2] + m[1], { end_col = pl[2] + m[2], hl_group = m[3] })
        end
    end

    local bo, wo = vim.bo[buf], vim.wo[win][0]    -- [0]: só neste buffer (como :setlocal)
    bo.modifiable, bo.modified, bo.buftype, bo.bufhidden, bo.swapfile = false, false, "nofile", "wipe", false
    bo.filetype = "orbe-start"
    wo.number, wo.relativenumber, wo.cursorline, wo.signcolumn, wo.list = false, false, false, "no", false
    vim.b[buf].miniindentscope_disable = true
    vim.b[buf].minicursorword_disable = true
    vim.b[buf].minianimate_disable = true
    local o = { buffer = buf, nowait = true, silent = true }
    for _, k in ipairs(keys) do vim.keymap.set("n", k[1], "<cmd>" .. k[3] .. "<cr>", o) end
    for i, f in pairs(M.files) do
        vim.keymap.set("n", tostring(i), function() vim.cmd.edit(vim.fn.fnameescape(f)) end, o)
    end
    vim.keymap.set("n", "r", function() MiniExtra.pickers.oldfiles() end, o)
    pcall(vim.api.nvim_win_set_cursor, win, { 1, 0 })

    if not vim.b[buf].orbe_resize then
        vim.b[buf].orbe_resize = true
        vim.api.nvim_create_autocmd("VimResized", {
            buffer = buf,
            callback = function() if vim.api.nvim_get_current_buf() == buf then M.open() end end,
        })
    end
end

function M.setup()
    vim.api.nvim_create_autocmd("VimEnter", {
        once = true,
        callback = function()
            if vim.fn.argc() == 0 and vim.api.nvim_buf_get_name(0) == "" and vim.fn.line("$") == 1
                and vim.fn.getline(1) == "" and not vim.bo.modified then
                M.open()
            end
        end,
    })
    -- Trocou o tema: redesenha o orbe com a cor nova
    vim.api.nvim_create_autocmd("ColorScheme", {
        callback = function() if vim.bo.filetype == "orbe-start" then M.open() end end,
    })
end

return M
