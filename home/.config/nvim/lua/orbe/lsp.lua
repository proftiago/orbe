-- Inteligência de código: servidores de linguagem (LSP) do Neovim 0.12, sem
-- plugin. Só liga o servidor que estiver instalado. Autocompletar pelo
-- mini.completion, erros na lateral/fim da linha e formatar ao salvar.
local M = {}

local servers = {
    lua_ls = {
        cmd = { "lua-language-server" },
        filetypes = { "lua" },
        root_markers = { ".luarc.json", ".git" },
        settings = {
            Lua = {
                runtime = { version = "LuaJIT" },
                -- vim (Neovim) e hl/ORBE_* (config Lua do Hyprland)
                diagnostics = { globals = { "vim", "hl", "ORBE_DISPLAY", "ORBE_LIB", "ORBE_MIRROR", "ORBE_SHELL" } },
                workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
                hint = { enable = true },
                telemetry = { enable = false },
            },
        },
    },
    bashls = { cmd = { "bash-language-server", "start" }, filetypes = { "sh", "bash" }, root_markers = { ".git" } },
    pyright = {
        cmd = { "pyright-langserver", "--stdio" },
        filetypes = { "python" },
        root_markers = { "pyproject.toml", "setup.py", "requirements.txt", ".git" },
        settings = { python = { analysis = { typeCheckingMode = "basic", autoSearchPaths = true } } },
    },
    ruff = { cmd = { "ruff", "server" }, filetypes = { "python" }, root_markers = { "pyproject.toml", "ruff.toml", ".git" } },
    -- Quickshell: com um .qmlls.ini vazio ao lado do shell.qml, o Quickshell o
    -- preenche e o qmlls passa a conhecer os tipos dele
    qmlls = { cmd = { "qmlls6" }, filetypes = { "qml", "qmljs" }, root_markers = { ".qmlls.ini", "shell.qml", ".git" } },
    jsonls = {
        cmd = { "vscode-json-language-server", "--stdio" },
        filetypes = { "json", "jsonc" },
        root_markers = { ".git" },
        init_options = { provideFormatter = true },
    },
    taplo = { cmd = { "taplo", "lsp", "stdio" }, filetypes = { "toml" }, root_markers = { ".git" } },
    yamlls = { cmd = { "yaml-language-server", "--stdio" }, filetypes = { "yaml" }, root_markers = { ".git" } },
}

-- Formatar ao salvar: ligado onde o formatador não briga com o estilo dos
-- arquivos do Orbe (Lua, shell e QML têm alinhamentos feitos à mão).
-- Nesses, formate na mão com Espaço c. Espaço F liga/desliga para todos.
local formatOnSave = { python = true, json = true, jsonc = true, toml = true, yaml = true }
local formatAll = nil

local function format(buf)
    vim.lsp.buf.format({
        bufnr = buf,
        timeout_ms = 1500,
        -- Python: o ruff formata, o pyright não
        filter = function(c) return c.name ~= "pyright" end,
    })
end

function M.setup()
    -- Autocompletar com as sugestões do LSP (ou palavras do arquivo, sem LSP)
    require("mini.completion").setup({
        delay = { completion = 80, info = 150, signature = 80 },
        window = {
            info = { border = "rounded", height = 18, width = 70 },
            signature = { border = "rounded", height = 18, width = 70 },
        },
        lsp_completion = { source_func = "omnifunc", auto_setup = false },
    })
    MiniIcons.tweak_lsp_kind()
    vim.opt.completeopt = { "menuone", "noselect", "fuzzy" }
    vim.opt.shortmess:append("c")

    -- Tab/Shift+Tab escolhem na lista; Enter confirma (ou quebra a linha com
    -- os pares automáticos do mini.pairs)
    local map = vim.keymap.set
    map("i", "<Tab>", function() return vim.fn.pumvisible() == 1 and "<C-n>" or "<Tab>" end, { expr = true })
    map("i", "<S-Tab>", function() return vim.fn.pumvisible() == 1 and "<C-p>" or "<S-Tab>" end, { expr = true })
    map("i", "<CR>", function()
        if vim.fn.pumvisible() == 1 then
            return vim.fn.complete_info({ "selected" }).selected ~= -1 and "<C-y>" or "<C-y><CR>"
        end
        return MiniPairs.cr()
    end, { expr = true, replace_keycodes = false })

    vim.lsp.config("*", { capabilities = MiniCompletion.get_lsp_capabilities() })
    for name, cfg in pairs(servers) do
        if vim.fn.executable(cfg.cmd[1]) == 1 then
            vim.lsp.config(name, cfg)
            vim.lsp.enable(name)
        end
    end

    -- Erros: bolinha no fim da linha, ícone na lateral, detalhes em balão
    local icons = { "\u{f057}", "\u{f071}", "\u{f05a}", "\u{f0eb}" }
    vim.diagnostic.config({
        severity_sort = true,
        update_in_insert = false,
        underline = true,
        virtual_text = { spacing = 2, prefix = "●", current_line = false },
        signs = { text = {
            [vim.diagnostic.severity.ERROR] = icons[1], [vim.diagnostic.severity.WARN] = icons[2],
            [vim.diagnostic.severity.INFO] = icons[3], [vim.diagnostic.severity.HINT] = icons[4],
        } },
        float = { border = "rounded", source = "if_many", header = "", prefix = function(d)
            return icons[d.severity] .. " ", "Diagnostic" .. ({ "Error", "Warn", "Info", "Hint" })[d.severity]
        end },
    })

    vim.api.nvim_create_autocmd("LspAttach", {
        callback = function(ev)
            local buf = ev.buf
            local client = vim.lsp.get_client_by_id(ev.data.client_id)
            vim.bo[buf].omnifunc = "v:lua.MiniCompletion.completefunc_lsp"
            local function bmap(lhs, rhs, desc) map("n", lhs, rhs, { buffer = buf, desc = desc }) end
            bmap("gd", vim.lsp.buf.definition, "Ir para a definição")
            bmap("gD", vim.lsp.buf.declaration, "Ir para a declaração")
            bmap("<leader>a", vim.lsp.buf.code_action, "Ações de código")
            bmap("<leader>R", vim.lsp.buf.rename, "Renomear em todo lugar")
            bmap("<leader>c", function() format(buf) end, "Formatar arquivo")
            bmap("<leader>i", function()
                vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = buf }), { bufnr = buf })
            end, "Dicas de tipo (liga/desliga)")
            if client and client:supports_method("textDocument/documentHighlight") then
                -- O LSP já destaca as ocorrências; o mini.cursorword sai da frente
                vim.b[buf].minicursorword_disable = true
                vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, { buffer = buf, callback = vim.lsp.buf.document_highlight })
                vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, { buffer = buf, callback = vim.lsp.buf.clear_references })
            end
        end,
    })

    vim.api.nvim_create_autocmd("BufWritePre", {
        callback = function(ev)
            local on = formatAll
            if on == nil then on = formatOnSave[vim.bo[ev.buf].filetype] end
            if on and #vim.lsp.get_clients({ bufnr = ev.buf, method = "textDocument/formatting" }) > 0 then
                format(ev.buf)
            end
        end,
    })

    map("n", "<leader>F", function()
        if formatAll == nil then formatAll = true else formatAll = not formatAll end
        vim.notify(formatAll and "Formatar ao salvar: ligado em todos os arquivos"
            or "Formatar ao salvar: desligado")
    end, { desc = "Formatar ao salvar (liga/desliga)" })
    map("n", "<leader>D", function() MiniExtra.pickers.diagnostic() end, { desc = "Lista de erros" })
    map("n", "<leader>l", vim.diagnostic.open_float, { desc = "Erro desta linha" })
    map("n", "<leader>o", function() MiniExtra.pickers.lsp({ scope = "document_symbol" }) end, { desc = "Funções e símbolos" })
end

return M
