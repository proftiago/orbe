-- Barra de status no estilo da ilha do Orbe: pílula do modo na cor de destaque,
-- arquivo numa pílula escura, posição à direita.
local M = {}

local modes = {
    n = { "NORMAL", "OrbeMode" }, no = { "NORMAL", "OrbeMode" },
    i = { "INSERIR", "OrbeInsert" }, ic = { "INSERIR", "OrbeInsert" },
    v = { "VISUAL", "OrbeVisual" }, V = { "V-LINHA", "OrbeVisual" }, ["\22"] = { "V-BLOCO", "OrbeVisual" },
    s = { "SELEÇÃO", "OrbeVisual" }, S = { "SELEÇÃO", "OrbeVisual" },
    R = { "SUBSTITUIR", "OrbeReplace" }, Rv = { "SUBSTITUIR", "OrbeReplace" },
    c = { "COMANDO", "OrbeCommand" }, t = { "TERMINAL", "OrbeInsert" },
}

local L, R = "", ""

local function pill(text, group, edge)
    return "%#" .. edge .. "#" .. L .. "%#" .. group .. "# " .. text .. " %#" .. edge .. "#" .. R
end

function M.render()
    if vim.bo.filetype == "orbe-start" then
        local v = vim.version()
        return "%#OrbeDim#%=Neovim " .. v.major .. "." .. v.minor .. "." .. v.patch .. "%="
    end
    local m = modes[vim.api.nvim_get_mode().mode] or modes[vim.api.nvim_get_mode().mode:sub(1, 1)] or modes.n
    local name = vim.fn.expand("%:t")
    if name == "" then name = "sem nome" end
    if _G.MiniIcons then
        local icon, ihl = MiniIcons.get("file", name)
        vim.api.nvim_set_hl(0, "OrbePillIcon", { fg = vim.api.nvim_get_hl(0, { name = ihl, link = false }).fg,
            bg = vim.api.nvim_get_hl(0, { name = "OrbePill" }).bg })
        name = "%#OrbePillIcon#" .. icon .. " %#OrbePill#" .. name
    end
    local mod = vim.bo.modified and " %#OrbeModified#●" or ""
    local ro = (vim.bo.readonly or not vim.bo.modifiable) and " %#OrbePillDim#" or ""

    local diag = {}
    for sev, sign in pairs({ [1] = "%#DiagnosticError# ", [2] = "%#DiagnosticWarn# " }) do
        local n = #vim.diagnostic.get(0, { severity = sev })
        if n > 0 then table.insert(diag, sign .. n) end
    end

    -- Ramo do git e alterações (mini.git / mini.diff)
    local git = ""
    local head = vim.b.minigit_summary and vim.b.minigit_summary.head_name
    if head and head ~= "" then
        local d = vim.b.minidiff_summary or {}
        local ch = ""
        if (d.add or 0) > 0 then ch = ch .. " %#MiniDiffSignAdd#+" .. d.add end
        if (d.change or 0) > 0 then ch = ch .. " %#MiniDiffSignChange#~" .. d.change end
        if (d.delete or 0) > 0 then ch = ch .. " %#MiniDiffSignDelete#-" .. d.delete end
        git = "%#OrbeDim# \u{e725} " .. head .. ch
    end

    -- Servidores de linguagem ligados neste arquivo (lua/orbe/lsp.lua)
    local lsp = {}
    for _, c in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do table.insert(lsp, c.name) end
    lsp = #lsp > 0 and ("%#OrbeLsp#\u{f0ad9} %#OrbeDim#" .. table.concat(lsp, " ") .. "  ") or ""

    local ft = vim.bo.filetype ~= "" and vim.bo.filetype or "texto"
    return table.concat({
        " ", pill(m[1], m[2], m[2] .. "Edge"),
        " ", "%#OrbePillEdge#" .. L .. "%#OrbePill# " .. name .. mod .. ro .. " %#OrbePillEdge#" .. R,
        git, " ", table.concat(diag, " "),
        "%#OrbeDim#%=",
        lsp, ft, "  ",
        pill("%l:%c  %p%%", "OrbePill", "OrbePillEdge"), " ",
    })
end

function M.setup()
    vim.o.statusline = "%!v:lua.require'orbe.statusline'.render()"
    vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach", "DiagnosticChanged" }, {
        callback = function() vim.schedule(function() vim.cmd.redrawstatus() end) end,
    })
end

return M
