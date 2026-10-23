-- Colorscheme "orbe": as cores do tema atual do Orbe (lua/orbe/palette.lua,
-- gerado por hypr/scripts/orbe-theme). Trocar o tema ou o destaque no Orbe
-- repinta o Neovim aberto (ver o vigia em init.lua).
package.loaded["orbe.palette"] = nil
local ok, p = pcall(require, "orbe.palette")
if not ok then
    p = { bg = "#000000", s0 = "#0d0d0d", s1 = "#121212", s2 = "#1c1c1e", s3 = "#262626", s4 = "#2c2c2e",
          s5 = "#3a3a3c", fg = "#ffffff", fgSoft = "#c7c7c7", fgDim = "#8a8a8a", fgFaint = "#6b6b6b",
          accent2 = "#8a8a8a", red = "#ff453a", orange = "#ff9f0a", yellow = "#ffd60a", green = "#30d158",
          blue = "#0a84ff", magenta = "#bf5af2", cyan = "#64d2ff", acc = "#ffffff", onAcc = "#000000", light = false }
end

-- Fundo transparente: deixa aparecer o vidro do kitty (background_opacity)
local clear = "NONE"

-- Mistura duas cores #rrggbb (t = quanto de b), como o mix() do orbe-theme
local function mix(a, b, t)
    local out = "#"
    for i = 2, 6, 2 do
        local x, y = tonumber(a:sub(i, i + 1), 16), tonumber(b:sub(i, i + 1), 16)
        out = out .. string.format("%02x", math.floor(x + (y - x) * t + 0.5))
    end
    return out
end

vim.cmd("highlight clear")
vim.g.colors_name = "orbe"
vim.o.background = p.light and "light" or "dark"

local sel = mix(p.bg, p.acc, 0.28)
-- Janelas flutuantes (menus, buscador, balões) também de vidro, com a borda
-- num tom da cor de destaque
local fl = clear
local brd = mix(p.bg, p.acc, 0.5)
local hl = function(name, spec) vim.api.nvim_set_hl(0, name, spec) end

local groups = {
    -- Interface
    Normal = { fg = p.fg, bg = clear },
    NormalNC = { fg = p.fg, bg = clear },
    NormalFloat = { fg = p.fg, bg = fl },
    FloatBorder = { fg = brd, bg = fl },
    FloatTitle = { fg = p.acc, bg = fl, bold = true },
    Cursor = { fg = p.onAcc, bg = p.acc },
    CursorLine = { bg = clear },
    CursorColumn = { bg = p.s0 },
    ColorColumn = { bg = p.s0 },
    LineNr = { fg = p.s5 },
    CursorLineNr = { fg = p.acc, bold = true },
    SignColumn = { bg = clear },
    FoldColumn = { fg = p.fgFaint, bg = clear },
    Folded = { fg = p.fgDim, bg = p.s1 },
    WinSeparator = { fg = p.s3 },
    EndOfBuffer = { fg = p.s0 },
    NonText = { fg = p.s4 },
    Whitespace = { fg = p.s4 },
    Visual = { bg = sel },
    Search = { fg = p.fg, bg = mix(p.bg, p.yellow, 0.35) },
    CurSearch = { fg = p.onAcc, bg = p.acc, bold = true },
    IncSearch = { link = "CurSearch" },
    Substitute = { fg = p.bg, bg = p.red },
    MatchParen = { fg = p.acc, bg = p.s3, bold = true },
    Pmenu = { fg = p.fgSoft, bg = fl },
    PmenuSel = { fg = p.onAcc, bg = p.acc, bold = true },
    PmenuSbar = { bg = clear },
    PmenuKind = { fg = p.acc, bg = fl },
    PmenuKindSel = { fg = p.onAcc, bg = p.acc },
    PmenuExtra = { fg = p.fgFaint, bg = fl },
    PmenuExtraSel = { fg = p.onAcc, bg = p.acc },
    PmenuMatch = { fg = p.acc, bg = fl, bold = true },
    PmenuMatchSel = { fg = p.onAcc, bg = p.acc, bold = true },
    PmenuThumb = { bg = p.s5 },
    PmenuBorder = { fg = brd, bg = fl },
    StatusLine = { fg = p.fgSoft, bg = clear },
    StatusLineNC = { fg = p.fgFaint, bg = clear },
    TabLine = { fg = p.fgDim, bg = p.s0 },
    TabLineSel = { fg = p.fg, bg = p.s3, bold = true },
    TabLineFill = { bg = clear },
    WinBar = { fg = p.fgDim, bg = clear },
    Title = { fg = p.acc, bold = true },
    Directory = { fg = p.blue },
    Question = { fg = p.green },
    MoreMsg = { fg = p.green },
    ModeMsg = { fg = p.fgSoft },
    ErrorMsg = { fg = p.red },
    WarningMsg = { fg = p.yellow },
    SpecialKey = { fg = p.fgFaint },
    QuickFixLine = { bg = p.s2 },
    SpellBad = { undercurl = true, sp = p.red },
    SpellCap = { undercurl = true, sp = p.yellow },
    SpellRare = { undercurl = true, sp = p.magenta },
    SpellLocal = { undercurl = true, sp = p.cyan },

    -- Código
    Comment = { fg = p.fgFaint, italic = true },
    Constant = { fg = p.orange },
    String = { fg = p.green },
    Character = { fg = p.green },
    Number = { fg = p.orange },
    Boolean = { fg = p.orange },
    Float = { fg = p.orange },
    Identifier = { fg = p.fg },
    Function = { fg = p.blue },
    Statement = { fg = p.magenta },
    Keyword = { fg = p.magenta },
    Conditional = { fg = p.magenta },
    Repeat = { fg = p.magenta },
    Exception = { fg = p.red },
    Operator = { fg = p.fgSoft },
    PreProc = { fg = p.cyan },
    Include = { fg = p.magenta },
    Type = { fg = p.yellow },
    StorageClass = { fg = p.magenta },
    Structure = { fg = p.yellow },
    Special = { fg = p.cyan },
    Delimiter = { fg = p.fgDim },
    Tag = { fg = p.blue },
    Underlined = { underline = true },
    Todo = { fg = p.onAcc, bg = p.acc, bold = true },
    Error = { fg = p.red },

    ["@variable"] = { fg = p.fg },
    ["@variable.builtin"] = { fg = p.red },
    ["@variable.parameter"] = { fg = p.fgSoft },
    ["@variable.member"] = { fg = p.cyan },
    ["@property"] = { fg = p.cyan },
    ["@constant.builtin"] = { fg = p.orange },
    ["@function.builtin"] = { fg = p.cyan },
    ["@function.method"] = { link = "Function" },
    ["@constructor"] = { fg = p.yellow },
    ["@keyword.return"] = { fg = p.magenta, italic = true },
    ["@keyword.function"] = { fg = p.magenta },
    ["@module"] = { fg = p.yellow },
    ["@punctuation.bracket"] = { fg = p.fgDim },
    ["@punctuation.delimiter"] = { fg = p.fgDim },
    ["@tag"] = { fg = p.blue },
    ["@tag.attribute"] = { fg = p.cyan },
    ["@tag.delimiter"] = { fg = p.fgDim },
    ["@markup.heading"] = { fg = p.acc, bold = true },
    ["@markup.strong"] = { bold = true },
    ["@markup.italic"] = { italic = true },
    ["@markup.link"] = { fg = p.blue, underline = true },
    ["@markup.link.url"] = { fg = p.blue, underline = true },
    ["@markup.raw"] = { fg = p.green },
    ["@markup.list"] = { fg = p.acc },
    ["@markup.quote"] = { fg = p.fgDim, italic = true },

    -- LSP
    LspReferenceText = { bg = p.s2 },
    LspReferenceRead = { bg = p.s2 },
    LspReferenceWrite = { bg = p.s2, underline = true, sp = p.acc },
    LspInlayHint = { fg = p.fgFaint, italic = true },
    LspSignatureActiveParameter = { fg = p.acc, bold = true, underline = true },
    LspCodeLens = { fg = p.fgFaint },
    ["@lsp.type.parameter"] = { link = "@variable.parameter" },
    ["@lsp.type.property"] = { link = "@property" },
    ["@lsp.type.namespace"] = { link = "@module" },
    ["@lsp.mod.deprecated"] = { strikethrough = true },
    ["@comment.todo"] = { link = "MiniHipatternsTodo" },
    ["@string.escape"] = { fg = p.cyan },
    ["@string.regexp"] = { fg = p.cyan },
    ["@keyword.import"] = { fg = p.magenta, italic = true },
    ["@type.builtin"] = { fg = p.yellow, italic = true },
    ["@attribute"] = { fg = p.cyan },
    ["@label"] = { fg = p.blue },

    -- Diagnósticos e diffs
    DiagnosticError = { fg = p.red },
    DiagnosticWarn = { fg = p.yellow },
    DiagnosticInfo = { fg = p.blue },
    DiagnosticHint = { fg = p.cyan },
    DiagnosticOk = { fg = p.green },
    DiagnosticSignError = { fg = p.red }, DiagnosticSignWarn = { fg = p.yellow },
    DiagnosticSignInfo = { fg = p.blue }, DiagnosticSignHint = { fg = p.cyan },
    DiagnosticFloatingError = { fg = p.red, bg = fl }, DiagnosticFloatingWarn = { fg = p.yellow, bg = fl },
    DiagnosticFloatingInfo = { fg = p.blue, bg = fl }, DiagnosticFloatingHint = { fg = p.cyan, bg = fl },
    DiagnosticUnderlineError = { undercurl = true, sp = p.red },
    DiagnosticUnderlineWarn = { undercurl = true, sp = p.yellow },
    DiagnosticUnderlineInfo = { undercurl = true, sp = p.blue },
    DiagnosticUnderlineHint = { undercurl = true, sp = p.cyan },
    DiagnosticVirtualTextError = { fg = p.red, bg = mix(p.bg, p.red, 0.1) },
    DiagnosticVirtualTextWarn = { fg = p.yellow, bg = mix(p.bg, p.yellow, 0.1) },
    DiagnosticVirtualTextInfo = { fg = p.blue, bg = mix(p.bg, p.blue, 0.1) },
    DiagnosticVirtualTextHint = { fg = p.cyan, bg = mix(p.bg, p.cyan, 0.1) },
    DiffAdd = { bg = mix(p.bg, p.green, 0.18) },
    DiffChange = { bg = mix(p.bg, p.blue, 0.14) },
    DiffDelete = { fg = p.red, bg = mix(p.bg, p.red, 0.14) },
    DiffText = { bg = mix(p.bg, p.blue, 0.3) },
    Added = { fg = p.green },
    Changed = { fg = p.blue },
    Removed = { fg = p.red },

    -- Barra de status do Orbe (lua/orbe/statusline.lua)
    OrbeMode = { fg = p.onAcc, bg = p.acc, bold = true },
    OrbeModeEdge = { fg = p.acc, bg = clear },
    OrbeInsert = { fg = p.bg, bg = p.green, bold = true },
    OrbeInsertEdge = { fg = p.green, bg = clear },
    OrbeVisual = { fg = p.bg, bg = p.magenta, bold = true },
    OrbeVisualEdge = { fg = p.magenta, bg = clear },
    OrbeReplace = { fg = p.bg, bg = p.red, bold = true },
    OrbeReplaceEdge = { fg = p.red, bg = clear },
    OrbeCommand = { fg = p.bg, bg = p.yellow, bold = true },
    OrbeCommandEdge = { fg = p.yellow, bg = clear },
    OrbePill = { fg = p.fg, bg = p.s2 },
    OrbePillDim = { fg = p.fgDim, bg = p.s2 },
    OrbePillEdge = { fg = p.s2, bg = clear },
    OrbeModified = { fg = p.acc, bg = p.s2, bold = true },
    OrbeDim = { fg = p.fgDim, bg = clear },
    OrbeLsp = { fg = p.acc, bg = clear },

    -- Tela inicial (lua/orbe/start.lua)
    OrbeLogo = { fg = p.acc, bold = true },
    OrbeGlow = { fg = mix(p.bg, p.acc, 0.45) },
    OrbeKey = { fg = p.acc, bold = true },
    OrbeHint = { fg = p.fgDim },

    -- Abas (lua/orbe/tabline.lua) e tela inicial
    OrbeTab = { fg = p.fgDim, bg = p.s1 },
    OrbeTabEdge = { fg = p.s1, bg = clear },
    OrbeTabSel = { fg = p.onAcc, bg = p.acc, bold = true },
    OrbeTabSelEdge = { fg = p.acc, bg = clear },
    OrbeFile = { fg = p.fg },
    OrbeGit = { fg = p.fgSoft, bg = p.s2 },

    -- mini.nvim
    MiniIconsAzure = { fg = p.blue }, MiniIconsBlue = { fg = p.blue }, MiniIconsCyan = { fg = p.cyan },
    MiniIconsGreen = { fg = p.green }, MiniIconsGrey = { fg = p.fgDim }, MiniIconsOrange = { fg = p.orange },
    MiniIconsPurple = { fg = p.magenta }, MiniIconsRed = { fg = p.red }, MiniIconsYellow = { fg = p.yellow },
    MiniIndentscopeSymbol = { fg = mix(p.bg, p.acc, 0.45) },
    MiniCursorword = { underline = true, sp = p.fgFaint },
    MiniCursorwordCurrent = { underline = false },
    MiniHipatternsTodo = { fg = p.bg, bg = p.blue, bold = true },
    MiniHipatternsFixme = { fg = p.bg, bg = p.red, bold = true },
    MiniHipatternsNote = { fg = p.bg, bg = p.green, bold = true },
    MiniDiffSignAdd = { fg = p.green }, MiniDiffSignChange = { fg = p.blue }, MiniDiffSignDelete = { fg = p.red },
    MiniDiffOverAdd = { link = "DiffAdd" }, MiniDiffOverDelete = { link = "DiffDelete" },
    MiniDiffOverChange = { link = "DiffText" }, MiniDiffOverContext = { link = "DiffChange" },
    MiniNotifyNormal = { fg = p.fg, bg = fl }, MiniNotifyBorder = { fg = brd, bg = fl },
    MiniNotifyTitle = { fg = p.acc, bg = fl, bold = true },
    MiniPickNormal = { fg = p.fgSoft, bg = fl }, MiniPickBorder = { fg = brd, bg = fl },
    MiniPickBorderBusy = { fg = p.yellow, bg = fl }, MiniPickBorderText = { fg = p.acc, bg = fl, bold = true },
    MiniPickPrompt = { fg = p.fg, bg = fl, bold = true }, MiniPickPromptPrefix = { fg = p.acc, bg = fl },
    MiniPickPromptCaret = { fg = p.acc, bg = fl },
    MiniPickMatchCurrent = { bg = p.s3, bold = true }, MiniPickMatchRanges = { fg = p.acc, bold = true },
    MiniPickMatchMarked = { bg = sel }, MiniPickHeader = { fg = p.fgDim, bg = fl },
    MiniPickPreviewLine = { bg = p.s3 }, MiniPickPreviewRegion = { bg = sel },
    MiniFilesNormal = { fg = p.fgSoft, bg = fl }, MiniFilesBorder = { fg = brd, bg = fl },
    MiniFilesBorderModified = { fg = p.yellow, bg = fl },
    MiniFilesTitle = { fg = p.fgDim, bg = fl }, MiniFilesTitleFocused = { fg = p.acc, bg = fl, bold = true },
    MiniFilesDirectory = { fg = p.blue }, MiniFilesFile = { fg = p.fg }, MiniFilesCursorLine = { bg = p.s3 },
    MiniClueBorder = { fg = brd, bg = fl }, MiniClueTitle = { fg = p.acc, bg = fl, bold = true },
    MiniClueDescSingle = { fg = p.fgSoft, bg = fl }, MiniClueDescGroup = { fg = p.magenta, bg = fl },
    MiniClueNextKey = { fg = p.acc, bg = fl, bold = true }, MiniClueNextKeyWithPostkeys = { fg = p.red, bg = fl, bold = true },
    MiniClueSeparator = { fg = p.fgFaint, bg = fl },
    MiniCompletionActiveParameter = { fg = p.acc, bold = true, underline = true },
    MiniAnimateCursor = { reverse = true, nocombine = true },
}

for name, spec in pairs(groups) do hl(name, spec) end

-- Terminal embutido (:terminal) com as mesmas 16 cores do kitty
local ansi = { p.s3, p.red, p.green, p.yellow, p.blue, p.magenta, p.cyan, p.fgSoft }
for i, c in ipairs(ansi) do
    vim.g["terminal_color_" .. (i - 1)] = c
    vim.g["terminal_color_" .. (i + 7)] = (i == 1) and p.s5 or (i == 8) and p.fg or mix(c, "#ffffff", 0.12)
end
