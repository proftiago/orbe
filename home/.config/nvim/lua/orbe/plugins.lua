-- Plugins: só o mini.nvim (um repositório, vários módulos pequenos), instalado
-- pelo vim.pack que já vem no Neovim. Atualizar: :lua vim.pack.update()
vim.pack.add({ "https://github.com/nvim-mini/mini.nvim" }, { confirm = false })

-- Ícones de arquivo (barra, abas, explorador, buscador)
require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons()

-- Animações: cursor, rolagem e janelas, rápidas como as molas do Orbe
local animate = require("mini.animate")
animate.setup({
    cursor = { timing = animate.gen_timing.exponential({ easing = "out", duration = 140, unit = "total" }) },
    scroll = { timing = animate.gen_timing.exponential({ easing = "out", duration = 120, unit = "total" }) },
    resize = { timing = animate.gen_timing.exponential({ easing = "out", duration = 120, unit = "total" }) },
    open = { enable = false },
    close = { enable = false },
})

-- Linha do bloco (escopo) atual, desenhada com animação
require("mini.indentscope").setup({
    symbol = "│",
    draw = { delay = 60, animation = require("mini.indentscope").gen_animation.quadratic({ easing = "out", duration = 12, unit = "step" }) },
    options = { try_as_border = true },
})

-- Sublinha as outras ocorrências da palavra sob o cursor
require("mini.cursorword").setup({ delay = 250 })

-- Cores escritas no texto (#ff453a) aparecem pintadas; TODO/FIXME em destaque
local hip = require("mini.hipatterns")
hip.setup({
    highlighters = {
        hex = hip.gen_highlighter.hex_color({ style = "inline", inline_text = "● " }),
        todo = { pattern = "%f[%w]()TODO()%f[%W]", group = "MiniHipatternsTodo" },
        fixme = { pattern = "%f[%w]()FIXME()%f[%W]", group = "MiniHipatternsFixme" },
        nota = { pattern = "%f[%w]()NOTA()%f[%W]", group = "MiniHipatternsNote" },
    },
})

-- Git: ramo na barra e marcas de alteração na lateral
require("mini.git").setup()
require("mini.diff").setup({ view = { style = "sign", signs = { add = "▎", change = "▎", delete = "▁" } } })

-- Pares automáticos de () [] {} "" e surround (sa, sd, sr)
require("mini.pairs").setup()
require("mini.surround").setup()

-- Notificações em balão no canto
require("mini.notify").setup({
    window = { config = { border = "rounded" }, winblend = 0, max_width_share = 0.4 },
    lsp_progress = { enable = false },
})
vim.notify = MiniNotify.make_notify()

-- Buscador (arquivos, recentes, texto) e explorador de arquivos flutuantes
require("mini.pick").setup({
    window = {
        prompt_prefix = "\u{f002}  ",
        config = function()
            local h = math.floor(vim.o.lines * 0.5)
            local w = math.floor(vim.o.columns * 0.55)
            return { anchor = "NW", height = h, width = w, row = math.floor((vim.o.lines - h) / 2),
                     col = math.floor((vim.o.columns - w) / 2), border = "rounded" }
        end,
    },
})
vim.ui.select = MiniPick.ui_select
require("mini.extra").setup()
require("mini.files").setup({
    windows = { preview = true, width_focus = 30, width_preview = 50 },
    options = { use_as_default_explorer = true },
})

-- Ajuda de atalhos: aperte Espaço e espere
local clue = require("mini.clue")
clue.setup({
    triggers = {
        { mode = "n", keys = "<Leader>" }, { mode = "x", keys = "<Leader>" },
        { mode = "n", keys = "g" }, { mode = "x", keys = "g" },
        { mode = "n", keys = "<C-w>" }, { mode = "n", keys = "z" },
        { mode = "n", keys = "[" }, { mode = "n", keys = "]" },
        { mode = "n", keys = "'" }, { mode = "n", keys = "`" },
        { mode = "n", keys = '"' }, { mode = "i", keys = "<C-r>" },
    },
    clues = {
        clue.gen_clues.g(), clue.gen_clues.windows(), clue.gen_clues.z(),
        clue.gen_clues.marks(), clue.gen_clues.registers(), clue.gen_clues.square_brackets(),
    },
    window = { delay = 300, config = { width = "auto", border = "rounded" } },
})

-- Atalhos dos módulos
local map = vim.keymap.set
map("n", "<leader>f", function() MiniPick.builtin.files() end, { desc = "Buscar arquivo" })
map("n", "<leader>r", function() MiniExtra.pickers.oldfiles() end, { desc = "Arquivos recentes" })
map("n", "<leader>g", function() MiniPick.builtin.grep_live() end, { desc = "Buscar texto" })
map("n", "<leader>b", function() MiniPick.builtin.buffers() end, { desc = "Arquivos abertos" })
map("n", "<leader>h", function() MiniPick.builtin.help() end, { desc = "Ajuda" })
map("n", "<leader>e", function()
    local f = vim.api.nvim_buf_get_name(0)
    MiniFiles.open(vim.uv.fs_stat(f) and f or nil)
end, { desc = "Explorar pasta" })
map("n", "<leader>d", function() MiniDiff.toggle_overlay() end, { desc = "Ver alterações (git)" })
map("n", "<leader>n", function() MiniNotify.show_history() end, { desc = "Notificações" })
map("n", "<Tab>", "<cmd>bnext<cr>", { desc = "Próximo arquivo" })
map("n", "<S-Tab>", "<cmd>bprevious<cr>", { desc = "Arquivo anterior" })
map("n", "<leader>x", function() require("mini.bufremove").delete() end, { desc = "Fechar arquivo" })
require("mini.bufremove").setup()
