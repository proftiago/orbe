-- Cores que entendem o código (Tree-sitter): o nvim-treesitter só baixa e
-- compila as gramáticas (precisa do tree-sitter-cli); quem pinta é o próprio
-- Neovim. Atualizar as gramáticas: :TSUpdate
local M = {}

local parsers = {
    "lua", "vim", "vimdoc", "query", "markdown", "markdown_inline", "bash", "fish", "python",
    "json", "toml", "yaml", "qmljs", "css", "html", "javascript", "hyprlang", "ini", "regex",
    "diff", "gitcommit", "c",
}

function M.setup()
    vim.api.nvim_create_autocmd("PackChanged", {
        callback = function(ev)
            if ev.data.spec.name == "nvim-treesitter" and ev.data.kind == "update" then
                vim.schedule(function() vim.cmd("TSUpdate") end)
            end
        end,
    })
    vim.pack.add({ { src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" } }, { confirm = false })

    -- Sem o tree-sitter-cli não dá para compilar: fica o realce antigo
    if vim.fn.executable("tree-sitter") == 1 then
        local ts = require("nvim-treesitter")
        local have = ts.get_installed()
        local missing = vim.tbl_filter(function(p) return not vim.list_contains(have, p) end, parsers)
        if #missing > 0 then ts.install(missing) end
    end

    vim.treesitter.language.register("qmljs", "qml")
    vim.api.nvim_create_autocmd("FileType", {
        callback = function(ev)
            if pcall(vim.treesitter.start, ev.buf) then
                vim.wo[0][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
                vim.wo[0][0].foldmethod = "expr"
            end
        end,
    })
    vim.o.foldlevelstart = 99
end

return M
