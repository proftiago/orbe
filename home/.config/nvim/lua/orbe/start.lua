-- Tela inicial do Neovim (quando abre sem arquivo): um orbe sombreado na cor de
-- destaque que surge com animação, saudação e dois cartões, "Recentes" (1–5)
-- e "Ações", navegáveis com j/k, setas, Tab ou mouse; Enter abre. Em telas
-- largas o orbe fica à esquerda e os cartões à direita.
local M = {}
local ns = vim.api.nvim_create_namespace("orbe-start")
local nsSel = vim.api.nvim_create_namespace("orbe-start-sel")

local actions = {
    { "e", "\u{f15b}", "Novo arquivo", function() vim.cmd("enew | startinsert") end },
    { "f", "\u{f002}", "Buscar arquivo", function() MiniPick.builtin.files() end },
    { "g", "\u{f031}", "Buscar texto", function() MiniPick.builtin.grep_live() end },
    { "r", "\u{f1da}", "Todos os recentes", function() MiniExtra.pickers.oldfiles() end },
    { "x", "\u{f07b}", "Explorar pastas", function() MiniFiles.open() end },
    { "c", "\u{f013}", "Configurar o Neovim", function() MiniFiles.open(vim.fn.stdpath("config")) end },
    { "u", "\u{f021}", "Atualizar plugins", function() vim.pack.update() end },
    { "q", "\u{f08b}", "Sair", function() vim.cmd("qa") end },
}

local function palette()
    package.loaded["orbe.palette"] = nil
    local ok, p = pcall(require, "orbe.palette")
    return ok and p or { bg = "#000000", s0 = "#0d0d0d", s2 = "#1c1c1e", acc = "#ffffff", onAcc = "#000000",
                         fg = "#ffffff", fgDim = "#8a8a8a" }
end

local function rgb(h) return tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16) end
local function mix(a, b, t)
    local r1, g1, b1 = rgb(a)
    local r2, g2, b2 = rgb(b)
    local f = function(x, y) return math.max(0, math.min(255, math.floor(x + (y - x) * t + 0.5))) end
    return string.format("#%02x%02x%02x", f(r1, r2), f(g1, g2), f(b1, b2))
end

-- Cor de um "pixel" do orbe (nil = fora). Luz vindo de cima à esquerda;
-- grow (0–1) é o tamanho na animação de entrada, glow o brilho.
local function pixel(p, x, y, grow, glow)
    x, y = x / grow, y / grow
    local d = x * x + y * y
    if d > 1 then return nil end
    local z = math.sqrt(1 - d)
    local lam = math.max(0, x * -0.45 + y * -0.6 + z * 0.66)
    local spec = lam ^ 18
    local c = mix(mix(p.bg, p.acc, 0.1), p.acc, math.min(1, (0.12 + 0.8 * lam) * glow))
    return mix(c, "#ffffff", spec * 0.7 * glow)
end

-- Orbe em meia-célula (▀): cada caractere tem dois pixels, cima (fg) e baixo (bg)
local made = {}
local function orb(p, rows, grow, glow)
    local cols, out = rows * 2, {}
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
        local segs = {}
        for c = 0, cols - 1 do
            local x = coord(c, cols)
            local top = pixel(p, x, coord(r * 2, rows * 2), grow, glow)
            local bot = pixel(p, x, coord(r * 2 + 1, rows * 2), grow, glow)
            if top then table.insert(segs, { "▀", group(top, bot) })
            elseif bot then table.insert(segs, { "▄", group(bot, nil) })
            else table.insert(segs, { " " }) end
        end
        table.insert(out, { segs = segs })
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
    return string.format("%s, %d de %s  ·  %s", dias[t.wday], t.day, meses[t.month], os.date("%H:%M"))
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

local function width(segs)
    local w = 0
    for _, s in ipairs(segs) do w = w + vim.fn.strdisplaywidth(s[1]) end
    return w
end

local L, R = "\u{e0b6}", "\u{e0b4}"

-- Cartão de bordas arredondadas: título na borda de cima, uma linha por item
-- (ícone, nome, detalhe apagado e a tecla numa pílula à direita)
local function card(icon, title, items, inner)
    local rows = {}
    -- Nomes alinhados numa coluna, detalhes noutra
    local need, lw = 0, 0
    for _, it in ipairs(items) do lw = math.max(lw, vim.fn.strdisplaywidth(it.label)) end
    for _, it in ipairs(items) do
        it.pad = lw - vim.fn.strdisplaywidth(it.label)
        it.w = 2 + vim.fn.strdisplaywidth(it.icon) + 2 + lw
            + (it.hint and (3 + vim.fn.strdisplaywidth(it.hint)) or 0) + 3 + 2 + 3
        need = math.max(need, it.w)
    end
    inner = math.max(inner or 0, need)
    local head = "─ " .. icon .. "  " .. title .. " "
    -- O título por cima da borda, em destaque
    rows[1] = { segs = { { "╭─ ", "OrbeCardBorder" }, { icon .. "  " .. title, "OrbeCardTitle" },
        { " " .. string.rep("─", inner - vim.fn.strdisplaywidth(head)) .. "╮", "OrbeCardBorder" } } }
    table.insert(rows, { segs = { { "│" .. string.rep(" ", inner) .. "│", "OrbeCardBorder" } } })
    for _, it in ipairs(items) do
        local fill = inner - it.w
        local segs = {
            { "│", "OrbeCardBorder" },
            { "  ", nil, "from" },
            { it.icon, it.ihl or "OrbeKey" },
            { "  " },
            { it.label, "OrbeFile" },
        }
        table.insert(segs, { string.rep(" ", it.pad) })
        if it.hint then table.insert(segs, { "   " .. it.hint, "OrbeHint" }) end
        table.insert(segs, { string.rep(" ", fill + 3) })
        table.insert(segs, { L, "OrbeKeyPillEdge" })
        table.insert(segs, { it.key, "OrbeKeyPill" })
        table.insert(segs, { R, "OrbeKeyPillEdge" })
        table.insert(segs, { "  ", nil, "to" })
        table.insert(segs, { "│", "OrbeCardBorder" })
        table.insert(rows, { segs = segs, item = it })
    end
    table.insert(rows, { segs = { { "│" .. string.rep(" ", inner) .. "│", "OrbeCardBorder" } } })
    table.insert(rows, { segs = { { "╰" .. string.rep("─", inner) .. "╯", "OrbeCardBorder" } } })
    return rows, inner
end

local function text(s, hl) return { segs = { { s, hl } } } end

M.anim = 1
M.sel = 1

function M.open()
    -- Nunca desenha por cima de um desenho em andamento
    if M.busy then return end
    M.busy = true
    local ok, err = pcall(M.draw)
    M.busy = false
    if not ok then error(err, 0) end
end

function M.draw()
    local buf = vim.api.nvim_get_current_buf()
    local win = vim.api.nvim_get_current_win()
    local W, H = vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)
    local p = palette()
    local hl = function(n, s) vim.api.nvim_set_hl(0, n, s) end
    hl("OrbeKeyPill", { fg = p.onAcc, bg = p.acc, bold = true })
    hl("OrbeKeyPillEdge", { fg = p.acc })
    hl("OrbeCardBorder", { fg = mix(p.bg, p.acc, 0.35) })
    hl("OrbeCardTitle", { fg = p.acc, bold = true })
    hl("OrbeStartSel", { bg = mix(p.bg, p.acc, 0.2) })
    hl("OrbeStartBar", { fg = p.acc, bold = true })
    hl("OrbeHiddenCursor", { blend = 100, nocombine = true })

    -- Cartões
    local recItems = {}
    M.files = recent(5)
    for i, f in ipairs(M.files) do
        local icon, ihl = "•", "OrbeHint"
        if _G.MiniIcons then icon, ihl = MiniIcons.get("file", f) end
        local dir = vim.fn.fnamemodify(f, ":~:h")
        if vim.fn.strchars(dir) > 30 then dir = "…" .. vim.fn.strcharpart(dir, vim.fn.strchars(dir) - 29) end
        recItems[i] = { icon = icon, ihl = ihl, label = vim.fn.fnamemodify(f, ":t"), hint = dir, key = tostring(i),
                        run = function() vim.cmd.edit(vim.fn.fnameescape(f)) end }
    end
    local actItems = {}
    for i, a in ipairs(actions) do
        actItems[i] = { icon = a[2], label = a[3], key = a[1], run = a[4] }
    end
    -- Os dois cartões com a mesma largura
    local _, w1 = card("", "", recItems)
    local _, w2 = card("", "", actItems)
    local inner = math.max(w1, w2, 44)
    local cards = {}
    if #recItems > 0 then
        for _, r in ipairs((card("\u{f1da}", "Recentes", recItems, inner))) do table.insert(cards, r) end
        table.insert(cards, text(""))
    end
    for _, r in ipairs((card("\u{f0e7}", "Ações", actItems, inner))) do table.insert(cards, r) end

    -- Cabeçalho: saudação, data e pasta atual (com o ramo do git). Lido uma
    -- vez só: os quadros da animação só redesenham
    local info = M.info
    if not info then
        local branch = vim.trim(vim.fn.system({ "git", "-C", vim.fn.getcwd(), "branch", "--show-current" }))
        if vim.v.shell_error ~= 0 then branch = "" end
        local plugins = #vim.fn.globpath(vim.fn.stdpath("data") .. "/site/pack/core/opt", "*", false, true)
        info = { greeting = greeting(), branch = branch, plugins = plugins }
        M.info = info
    end
    local head = {}
    local g, d, branch = info.greeting, today(), info.branch
    local cwd = vim.fn.fnamemodify(vim.fn.getcwd(), ":~")
    table.insert(head, text(g, "OrbeLogo"))
    table.insert(head, text(d, "OrbeHint"))
    table.insert(head, { segs = { { "\u{f07c}  ", "OrbeKey" }, { cwd, "OrbeHint" },
        branch ~= "" and { "   \u{e725} " .. branch, "OrbeHint" } or nil } })

    -- Rodapé: versão, plugins e tempo de abertura
    local v = vim.version()
    local foot = string.format("\u{f0e7} %s ms   ·   \u{f1e6} %d plugins   ·   Neovim %d.%d.%d",
        M.ms or "?", info.plugins, v.major, v.minor, v.patch)

    local side = W >= 120
    local avail = side and (H - 6) or (H - #cards - #head - 6)
    local size = avail >= 22 and 11 or avail >= 16 and 8 or avail >= 12 and 6 or 0
    if side then size = math.min(size, math.max(0, #cards - #head - 2)) end
    local ease = 1 - (1 - M.anim) ^ 3
    local orbRows = size > 0 and orb(p, size, 0.35 + 0.65 * ease, 0.25 + 0.75 * ease) or {}

    -- Monta as linhas (cada uma = lista de pedaços {texto, grupo, marca})
    local rows = {}
    if side then
        local left = {}
        for _, r in ipairs(orbRows) do table.insert(left, r) end
        if #orbRows > 0 then table.insert(left, text("")) end
        for _, r in ipairs(head) do table.insert(left, r) end
        local lw = 0
        for _, r in ipairs(left) do lw = math.max(lw, width(r.segs)) end
        local n = math.max(#left, #cards)
        local lofs = math.floor((n - #left) / 2)
        local rofs = math.floor((n - #cards) / 2)
        for i = 1, n do
            local l = left[i - lofs]
            local r = cards[i - rofs]
            local segs = {}
            local lsegs = l and l.segs or {}
            -- Coluna da esquerda centralizada nela mesma
            local pad = math.floor((lw - width(lsegs)) / 2)
            table.insert(segs, { string.rep(" ", pad) })
            for _, s in ipairs(lsegs) do table.insert(segs, s) end
            table.insert(segs, { string.rep(" ", lw - pad - width(lsegs) + 8) })
            for _, s in ipairs(r and r.segs or {}) do table.insert(segs, s) end
            table.insert(rows, { segs = segs, item = r and r.item })
        end
    else
        -- Orbe e saudação centralizados sozinhos, acima dos cartões
        for _, r in ipairs(orbRows) do r.center = true; table.insert(rows, r) end
        if #orbRows > 0 then table.insert(rows, text("")) end
        for _, r in ipairs(head) do r.center = true; table.insert(rows, r) end
        table.insert(rows, text(""))
        for _, r in ipairs(cards) do table.insert(rows, r) end
    end
    table.insert(rows, text(""))
    table.insert(rows, text(foot, "OrbeHint"))

    -- Centraliza (o bloco inteiro alinhado pela linha mais larga)
    local bw = 0
    for i = 1, #rows - 1 do if not rows[i].center then bw = math.max(bw, width(rows[i].segs)) end end
    local left0 = math.max(0, math.floor((W - bw) / 2))
    local lines, marks, sel = {}, {}, {}
    for _ = 1, math.max(0, math.floor((H - #rows) / 2)) do table.insert(lines, "") end
    for i, r in ipairs(rows) do
        local pad = left0
        if i == #rows or r.center then pad = math.max(0, math.floor((W - width(r.segs)) / 2)) end
        local line = string.rep(" ", pad)
        local from, to
        for _, s in ipairs(r.segs) do
            local st = #line
            line = line .. s[1]
            if s[2] then table.insert(marks, { #lines, st, #line, s[2] }) end
            if s[3] == "from" then from = st elseif s[3] == "to" then to = #line end
        end
        table.insert(lines, line)
        if r.item then table.insert(sel, { line = #lines - 1, from = from, to = to, item = r.item }) end
    end
    M.items = sel
    M.sel = math.max(1, math.min(M.sel, #sel))

    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, m in ipairs(marks) do
        vim.api.nvim_buf_set_extmark(buf, ns, m[1], m[2], { end_col = m[3], hl_group = m[4] })
    end
    vim.bo[buf].modifiable = false
    M.highlight(buf)

    if vim.b[buf].orbe_start then return end
    vim.b[buf].orbe_start = true

    local bo, wo = vim.bo[buf], vim.wo[win][0]    -- [0]: só neste buffer (como :setlocal)
    bo.modified, bo.buftype, bo.bufhidden, bo.swapfile = false, "nofile", "wipe", false
    bo.filetype = "orbe-start"
    wo.number, wo.relativenumber, wo.cursorline, wo.signcolumn, wo.list = false, false, false, "no", false
    wo.foldcolumn, wo.statuscolumn = "0", ""
    vim.b[buf].miniindentscope_disable = true
    vim.b[buf].minicursorword_disable = true
    vim.b[buf].minianimate_disable = true

    local o = { buffer = buf, nowait = true, silent = true }
    local map = function(lhs, fn) vim.keymap.set("n", lhs, fn, o) end
    for _, it in ipairs(M.items) do map(it.item.key, it.item.run) end
    for _, k in ipairs({ "j", "<Down>", "<Tab>" }) do map(k, function() M.move(buf, 1) end) end
    for _, k in ipairs({ "k", "<Up>", "<S-Tab>" }) do map(k, function() M.move(buf, -1) end) end
    for _, k in ipairs({ "<CR>", "l", "<Right>" }) do map(k, function() M.items[M.sel].item.run() end) end
    map("<LeftMouse>", function()
        local mp = vim.fn.getmousepos()
        for i, it in ipairs(M.items) do
            if it.line == mp.line - 1 then
                M.sel = i
                M.highlight(buf)
                vim.schedule(it.item.run)
                return
            end
        end
    end)
    map("<MouseMove>", function()
        local mp = vim.fn.getmousepos()
        for i, it in ipairs(M.items) do
            if it.line == mp.line - 1 and i ~= M.sel then M.sel = i; M.highlight(buf) end
        end
    end)

    -- Cursor escondido (e o mouse acendendo os itens) enquanto a tela inicial
    -- está à vista
    local saved = { vim.o.guicursor, vim.o.mousemoveevent }
    local function enter()
        vim.o.guicursor = "a:OrbeHiddenCursor"
        vim.o.mousemoveevent = true
        if M.stale then M.stale = false; vim.schedule(M.open) end
    end
    enter()
    vim.api.nvim_create_autocmd("BufEnter", { buffer = buf, callback = enter })
    vim.api.nvim_create_autocmd({ "BufLeave", "BufWipeout" }, {
        buffer = buf, callback = function() vim.o.guicursor, vim.o.mousemoveevent = saved[1], saved[2] end,
    })

    vim.api.nvim_create_autocmd("VimResized", {
        buffer = buf,
        callback = function() if vim.api.nvim_get_current_buf() == buf then M.open() end end,
    })
end

-- Item escolhido: fundo na cor de destaque e uma barrinha à esquerda
function M.highlight(buf)
    vim.api.nvim_buf_clear_namespace(buf, nsSel, 0, -1)
    local it = M.items and M.items[M.sel]
    if not it then return end
    vim.api.nvim_buf_set_extmark(buf, nsSel, it.line, it.from, { end_col = it.to, hl_group = "OrbeStartSel", priority = 50 })
    vim.api.nvim_buf_set_extmark(buf, nsSel, it.line, it.from, {
        virt_text = { { "▌", "OrbeStartBar" } }, virt_text_pos = "overlay", priority = 300 })
    pcall(vim.api.nvim_win_set_cursor, 0, { it.line + 1, it.from })
end

function M.move(buf, d)
    if not M.items or #M.items == 0 then return end
    M.sel = (M.sel - 1 + d) % #M.items + 1
    M.highlight(buf)
end

-- Entrada: o orbe cresce e acende em ~300 ms. Se outra janela abrir no meio
-- (buscador, arquivo), a animação para e o orbe é redesenhado inteiro na volta.
function M.intro()
    local buf = vim.api.nvim_get_current_buf()
    local frames, k = 14, 0
    local t = vim.uv.new_timer()
    local function finish()
        if not t:is_closing() then t:stop(); t:close() end
        M.anim = 1
    end
    M.anim = 0
    M.open()
    t:start(0, 22, vim.schedule_wrap(function()
        if t:is_closing() then return end
        if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_get_current_buf() ~= buf then
            finish()
            M.stale = true
            return
        end
        k = k + 1
        M.anim = math.min(1, k / frames)
        M.open()
        if k >= frames then finish() end
    end))
end

function M.setup()
    vim.api.nvim_create_autocmd("VimEnter", {
        once = true,
        callback = function()
            if vim.g.orbe_t0 then M.ms = math.floor((vim.uv.hrtime() - vim.g.orbe_t0) / 1e6) end
            if vim.fn.argc() == 0 and vim.api.nvim_buf_get_name(0) == "" and vim.fn.line("$") == 1
                and vim.fn.getline(1) == "" and not vim.bo.modified then
                M.intro()
            end
        end,
    })
    -- Trocou o tema: redesenha o orbe com a cor nova
    vim.api.nvim_create_autocmd("ColorScheme", {
        callback = function() if vim.bo.filetype == "orbe-start" then M.open() end end,
    })
end

return M
