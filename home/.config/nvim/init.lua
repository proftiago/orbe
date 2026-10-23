-- Neovim do Orbe: cores do tema atual do Orbe (colors/orbe.lua), barra de
-- status no estilo da ilha (lua/orbe/statusline.lua) e tela inicial
-- (lua/orbe/start.lua). Plugins: mini.nvim (lua/orbe/plugins.lua) e as gramáticas
-- do Tree-sitter (lua/orbe/treesitter.lua); LSP e autocompletar em lua/orbe/lsp.lua.

vim.g.orbe_t0 = vim.uv.hrtime()   -- tempo de abertura (tela inicial)
vim.g.mapleader = " "
vim.g.maplocalleader = " "

local o = vim.opt
o.termguicolors = true
o.number = true
o.cursorline = true
o.signcolumn = "yes"
o.mouse = "a"
o.clipboard = "unnamedplus"
o.expandtab = true
o.shiftwidth = 4
o.tabstop = 4
o.smartindent = true
o.ignorecase = true
o.smartcase = true
o.undofile = true
o.scrolloff = 6
o.splitright = true
o.splitbelow = true
o.wrap = true
o.linebreak = true
o.breakindent = true
o.showmode = false
o.laststatus = 3
o.cmdheight = 0
o.pumheight = 12
o.smoothscroll = true
o.updatetime = 300
o.winborder = "rounded"
o.fillchars = { eob = " ", vert = "│", fold = " " }
o.list = true
o.listchars = { tab = "→ ", trail = "·", nbsp = "␣" }
o.spelllang = { "pt_br", "en" }
o.guicursor = "n-v-c:block,i-ci-ve:ver25,r-cr-o:hor20,a:blinkwait700-blinkoff400-blinkon250"

-- Linha de comando e mensagens novas do Neovim 0.12 (sem "Pressione ENTER")
pcall(function()
    require("vim._core.ui2").enable({ msg = { targets = "msg", msg = { timeout = 3000 } } })
end)

vim.cmd.colorscheme("orbe")
require("orbe.plugins")
require("orbe.treesitter").setup()
require("orbe.lsp").setup()
require("orbe.statusline").setup()
require("orbe.tabline").setup()
require("orbe.start").setup()

-- Troca de tema no Orbe: o orbe-theme regrava lua/orbe/palette.lua e o Neovim
-- aberto se repinta sozinho.
do
    local dir = vim.fn.stdpath("config") .. "/lua/orbe"
    local watch, pending = vim.uv.new_fs_event(), false
    if watch then
        watch:start(dir, {}, function(_, fname)
            if fname ~= "palette.lua" or pending then return end
            pending = true
            vim.defer_fn(function()
                pending = false
                vim.cmd.colorscheme("orbe")
                vim.cmd.redrawstatus()
            end, 150)
        end)
    end
end

-- Atalhos
local map = vim.keymap.set
map("n", "<Esc>", "<cmd>nohlsearch<cr>")
map("n", "<leader>w", "<cmd>write<cr>", { desc = "Salvar" })
map("n", "<leader>q", "<cmd>quit<cr>", { desc = "Fechar" })
map("n", "<leader>s", "<cmd>setlocal spell!<cr>", { desc = "Corretor ortográfico" })
map("n", "<C-h>", "<C-w>h")
map("n", "<C-j>", "<C-w>j")
map("n", "<C-k>", "<C-w>k")
map("n", "<C-l>", "<C-w>l")
map("v", "<", "<gv")
map("v", ">", ">gv")

-- Destaca o que foi copiado
vim.api.nvim_create_autocmd("TextYankPost", {
    callback = function() vim.hl.on_yank({ higroup = "Visual", timeout = 180 }) end,
})

-- Volta para a última posição ao reabrir um arquivo
vim.api.nvim_create_autocmd("BufReadPost", {
    callback = function(ev)
        local mark = vim.api.nvim_buf_get_mark(ev.buf, '"')
        if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(ev.buf) then
            pcall(vim.api.nvim_win_set_cursor, 0, mark)
        end
    end,
})
