-- Abas no topo: os arquivos abertos como pílulas (a atual na cor de destaque).
-- Só aparece com dois ou mais arquivos abertos.
local M = {}
local L, R = "\u{e0b6}", "\u{e0b4}"

local function listed()
    return vim.tbl_filter(function(b)
        return vim.bo[b].buflisted and vim.bo[b].filetype ~= "orbe-start"
    end, vim.api.nvim_list_bufs())
end

function M.render()
    local cur = vim.api.nvim_get_current_buf()
    local parts = { " " }
    for _, b in ipairs(listed()) do
        local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t")
        if name == "" then name = "sem nome" end
        local icon = _G.MiniIcons and MiniIcons.get("file", name) or ""
        local mod = vim.bo[b].modified and " ●" or ""
        local g = b == cur and "OrbeTabSel" or "OrbeTab"
        table.insert(parts, "%" .. b .. "@v:lua.require'orbe.tabline'.click@"
            .. "%#" .. g .. "Edge#" .. L .. "%#" .. g .. "#" .. icon .. " " .. name .. mod
            .. "%#" .. g .. "Edge#" .. R .. "%X ")
    end
    return table.concat(parts) .. "%#TabLineFill#"
end

function M.click(b) vim.api.nvim_set_current_buf(b) end

function M.setup()
    vim.o.tabline = "%!v:lua.require'orbe.tabline'.render()"
    local function update() vim.o.showtabline = #listed() > 1 and 2 or 0 end
    vim.api.nvim_create_autocmd({ "BufAdd", "BufDelete", "BufWipeout", "BufEnter", "VimEnter" }, {
        callback = function() vim.schedule(update) end,
    })
end

return M
