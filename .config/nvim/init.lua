-- ~/.config/nvim/init.lua  (Neovim 0.12+, plugins via built-in vim.pack)

-- =====================================================================
-- Leader (must be set before any <leader> mapping is defined)
-- =====================================================================
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- =====================================================================
-- Options
-- =====================================================================
local opt = vim.opt

opt.number = true         -- absolute number on the cursor line...
opt.relativenumber = true -- ...relative everywhere else (hybrid)
opt.signcolumn = "yes"    -- always reserve the gutter so text doesn't shift
opt.scrolloff = 8         -- keep 8 lines of context above/below the cursor
opt.splitright = true     -- :vsplit opens to the right
opt.splitbelow = true     -- :split opens below
opt.undofile = true       -- undo history survives closing the file
opt.ignorecase = true     -- case-insensitive search...
opt.smartcase = true      -- ...unless the pattern contains a capital
opt.updatetime = 250      -- faster CursorHold (gitsigns, diagnostics)

-- Indentation for text you type. These do NOT reformat existing code --
-- that's the formatter's job (see "Format on save" below), and each
-- formatter follows its own config (.editorconfig, .clang-format, ruff.toml).
opt.tabstop = 4      -- width a literal tab renders as
opt.shiftwidth = 4   -- one indent level (>>, <<, autoindent)
opt.softtabstop = 4  -- what Tab/Backspace do in insert mode
opt.expandtab = true -- insert spaces instead of tabs

-- menuone: show the menu even for a single match (otherwise nothing
--          visibly happens and it looks like completion is broken)
-- noselect/popup: per :h lsp-completion recommendations
-- fuzzy: fuzzy-match candidates instead of prefix-only
-- Accept with <C-y>, navigate with <C-n>/<C-p>, dismiss with <C-e>.
opt.completeopt = { "menu", "menuone", "noselect", "popup", "fuzzy" }

-- =====================================================================
-- Helpers
-- =====================================================================
-- One augroup for everything, cleared on re-source, so :source $MYVIMRC
-- doesn't stack duplicate autocmds.
local augroup = vim.api.nvim_create_augroup("user_config", { clear = true })

local function autocmd(event, opts)
    opts.group = augroup
    return vim.api.nvim_create_autocmd(event, opts)
end

-- Every mapping gets a desc; which-key reads it for its popup labels.
local function map(mode, lhs, rhs, desc, opts)
    opts = vim.tbl_extend("force", { desc = desc }, opts or {})
    vim.keymap.set(mode, lhs, rhs, opts)
end

-- =====================================================================
-- Plugins
-- =====================================================================
-- vim-tmux-navigator: mapped by hand under "windows" below so the keys get
-- descs; this has to be set before vim.pack.add loads the plugin.
vim.g.tmux_navigator_no_mappings = 1

-- nvim-tree replaces netrw; netrw has to be disabled before any plugin
-- loads or it hijacks directory buffers first.
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

vim.pack.add({
    "https://github.com/stevearc/conform.nvim",
    "https://github.com/nvim-tree/nvim-tree.lua",
    "https://github.com/christoomey/vim-tmux-navigator",
    "https://github.com/catppuccin/nvim",
    { src = "https://github.com/rose-pine/neovim", name = "rose-pine" },
    "https://github.com/ibhagwan/fzf-lua",
    "https://github.com/nvim-treesitter/nvim-treesitter",
    "https://github.com/MeanderingProgrammer/render-markdown.nvim",
    "https://github.com/neovim/nvim-lspconfig",
    "https://github.com/lewis6991/gitsigns.nvim",
    "https://github.com/folke/which-key.nvim",
    "https://github.com/nvim-mini/mini.icons",
    "https://github.com/nvim-mini/mini.pairs",
    "https://github.com/nvim-mini/mini.surround",
})

require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons() -- fzf-lua & others get icons too

-- Auto-close brackets/quotes; typing the closer when it's already next just steps over it.
require("mini.pairs").setup()
-- sa/sd/sr/sf/sh = add/delete/replace/find/highlight surrounding.
-- Note: this takes over built-in `s` (substitute char); `cl` does the same thing.
require("mini.surround").setup()

-- ---- colorscheme ----
-- Rosé Pine Moon under KDE Plasma (matches ~/.config/plasma-rice), Catppuccin
-- Mocha everywhere else (Wayfire/Hyprland). Override with NVIM_THEME=rose-pine
-- or NVIM_THEME=catppuccin; `:colorscheme` switches inside a running nvim.
require("catppuccin").setup({
    flavour = "mocha",
    transparent_background = true,
})
require("rose-pine").setup({
    variant = "moon",
    styles = { transparency = true },
})
local theme = vim.env.NVIM_THEME
    or ((vim.env.XDG_CURRENT_DESKTOP or ""):find("KDE") and "rose-pine" or "catppuccin")
vim.cmd.colorscheme(theme)

-- ---- treesitter ----
-- nvim-treesitter's main branch (needed on 0.12+) has no :TSInstall;
-- parsers are installed through this Lua API instead. :wait() only blocks
-- on the first run; afterwards it's a near-instant no-op.
require("nvim-treesitter").install({
    -- editor / docs
    "lua", "vim", "vimdoc", "query", "bash", "markdown", "markdown_inline",
    -- languages
    "python", "java", "c", "cpp", "go", "gomod",
    "javascript", "typescript", "tsx", "html", "css",
    "json", "yaml", "sql",
}):wait(300000)

-- Highlighting is a core Neovim feature this plugin only supplies parsers
-- for, so it has to be started per buffer. pcall skips filetypes without
-- an installed parser.
autocmd("FileType", {
    callback = function() pcall(vim.treesitter.start) end,
})

require("render-markdown").setup({})

-- ---- file tree ----
-- Icons come from mini.icons' nvim-web-devicons mock above.
require("nvim-tree").setup({
    view = { width = 25 },
    -- Keep whatever width you dragged/resized to instead of snapping back on every file open.
    actions = { open_file = { resize_window = false } },
    renderer = { group_empty = true },        -- show a/b/c as one row when a and b only hold one dir
    update_focused_file = { enable = true },  -- tree follows the current buffer
    filters = { dotfiles = false, git_ignored = false },
})

-- =====================================================================
-- LSP
-- =====================================================================
-- nvim-lspconfig ships server definitions under lsp/*.lua; vim.lsp.enable
-- picks them up. vim.lsp.config merges extra settings on top of those.
-- A server whose binary isn't on $PATH silently never attaches --
-- :checkhealth vim.lsp shows what's actually running.

-- Teach lua_ls about the Neovim runtime: removes "undefined global vim"
-- and gives real completion/hover docs for the vim.* API. Only for Lua
-- projects without their own .luarc.json -- a LÖVE game (or any other
-- runtime) configures its own libraries there, and the vim.* API would
-- just be wrong completions. Pattern from nvim-lspconfig's lua_ls docs.
vim.lsp.config("lua_ls", {
    on_init = function(client)
        if client.workspace_folders then
            local path = client.workspace_folders[1].name
            if path ~= vim.fn.stdpath("config")
                and (vim.uv.fs_stat(path .. "/.luarc.json") or vim.uv.fs_stat(path .. "/.luarc.jsonc"))
            then
                return
            end
        end
        client.config.settings.Lua = vim.tbl_deep_extend("force", client.config.settings.Lua, {
            runtime = { version = "LuaJIT" },
            workspace = { library = { vim.env.VIMRUNTIME }, checkThirdParty = false },
        })
    end,
    settings = { Lua = {} },
})

vim.lsp.enable({
    "lua_ls",  -- lua-language-server (pacman)
    "bashls",  -- bash-language-server (pacman)
    "pyright", -- pyright (pacman) -- types/completion; does not format
    "ruff",    -- ruff (pacman) -- Python lint + format
    "gopls",   -- gopls (pacman) -- formats with tabs (gofmt), by design
    "clangd",  -- clang (pacman) -- style from .clang-format (default 2 spaces)
    "ts_ls",   -- typescript-language-server (pacman)
    "html",    -- vscode-langservers-extracted (AUR)
    "cssls",   -- vscode-langservers-extracted (AUR)
    "jsonls",  -- vscode-langservers-extracted (AUR)
    "yamlls",  -- yaml-language-server (pacman)
    "jdtls",   -- jdtls (AUR) + a JVM (jdk-openjdk). nvim-jdtls adds debug/refactor later.
})

-- Built-in LSP keymaps (0.11+, :h lsp-defaults) already carry descriptions,
-- so which-key labels them without redefinition: K hover, grn rename,
-- gra code action, grr references, gri implementation, gO document symbols,
-- <C-]> definition, <C-s> (insert) signature help, gq format via formatexpr.
autocmd("LspAttach", {
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if not client then return end
        local buf = args.buf

        -- ruff and pyright both offer hover; let pyright's (type info) win.
        -- This is the setup ruff's own docs recommend.
        if client.name == "ruff" then
            client.server_capabilities.hoverProvider = false
        end

        if client:supports_method("textDocument/completion") then
            vim.lsp.completion.enable(true, client.id, buf, { autotrigger = true })

            -- autotrigger alone only fires on the server's trigger characters
            -- (mostly punctuation), not letters. Requesting completion on every
            -- typed character fixes that. LspAttach fires once per client, so
            -- the buffer variable guards against registering this twice when
            -- two completion-capable servers share a buffer (pyright + ruff).
            if not vim.b[buf].completion_on_keystroke then
                vim.b[buf].completion_on_keystroke = true
                autocmd("InsertCharPre", {
                    buffer = buf,
                    callback = function() vim.lsp.completion.get() end,
                })
            end
        end
    end,
})

-- ---- diagnostics ----
-- 0.11+ disables inline virtual text by default; turn it back on.
-- ]d / [d jump between diagnostics, <C-w>d opens the float (built-ins).
vim.diagnostic.config({
    virtual_text = true, -- alt: virtual_lines = { current_line = true }
    severity_sort = true,
    float = { border = "rounded" },
})

-- ---- sessions (for tmux-resurrect) ----
-- resurrect reopens nvim with `nvim -S` when the pane's dir has a Session.vim.
-- Opt-in per project: run :mksession once there, and from then on the
-- session is refreshed on every quit. Dirs without one are left untouched,
-- so this never drops Session.vim files into random repos.
autocmd("VimLeavePre", {
    callback = function()
        if vim.fn.filereadable("Session.vim") == 1 then
            vim.cmd("mksession!")
        end
    end,
})

-- ---- format on save (conform) ----
-- conform runs real CLI formatters so the editor and the command line
-- agree. Filetypes without one listed fall back to LSP formatting, which
-- keeps the old behaviour for ruff/gopls/clangd/etc. Toggle with <leader>uf.
--
-- stylua only runs where a stylua.toml/.stylua.toml exists (require_cwd);
-- without one it would reformat with its own defaults (tabs). Lua files
-- elsewhere, like this config, fall back to lua_ls's formatter as before.
vim.g.autoformat = true

require("conform").setup({
    formatters_by_ft = {
        lua = { "stylua" },
    },
    formatters = {
        stylua = { require_cwd = true },
    },
    default_format_opts = { lsp_format = "fallback" },
    format_on_save = function()
        if not vim.g.autoformat then return end
        return { timeout_ms = 2000 }
    end,
})

-- =====================================================================
-- git (gitsigns)
-- =====================================================================
local gs = require("gitsigns")
gs.setup({
    on_attach = function(bufnr)
        local function bmap(mode, lhs, rhs, desc)
            map(mode, lhs, rhs, desc, { buffer = bufnr })
        end
        -- nav_hunk replaces the deprecated next_hunk/prev_hunk
        bmap("n", "]h", function() gs.nav_hunk("next") end, "Next git hunk")
        bmap("n", "[h", function() gs.nav_hunk("prev") end, "Prev git hunk")
        bmap("n", "<leader>hs", gs.stage_hunk, "Stage hunk")
        bmap("n", "<leader>hr", gs.reset_hunk, "Reset hunk")
        -- visual versions act on just the selected lines
        bmap("x", "<leader>hs", function() gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") }) end,
            "Stage selected lines")
        bmap("x", "<leader>hr", function() gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") }) end,
            "Reset selected lines")
        bmap("n", "<leader>hp", gs.preview_hunk, "Preview hunk")
        bmap("n", "<leader>hb", gs.blame_line, "Blame line")
    end,
})

-- =====================================================================
-- which-key
-- =====================================================================
-- Groups label the prefix keys; individual entries come from each
-- mapping's desc automatically.
local wk = require("which-key")
wk.setup({})
wk.add({
    { "<leader>f", group = "find" },
    { "<leader>h", group = "git hunk" },
    { "<leader>b", group = "buffer" },
    { "<leader>u", group = "toggle" },
})

-- =====================================================================
-- Keymaps
-- =====================================================================
-- ---- find (fzf-lua) ----
local function fzf(fn, opts)
    return function() require("fzf-lua")[fn](opts or {}) end
end

map("n", "<leader>ff", fzf("files"), "Files (cwd)")
map("n", "<leader>fd", function()
    require("fzf-lua").files({ cwd = vim.fn.expand("%:h") })
end, "Files (this file's dir)")
map("n", "<leader>fg", fzf("live_grep"), "Grep project")
map("n", "<leader>fw", fzf("grep_cword"), "Grep word under cursor")
map("n", "<leader>fb", fzf("buffers"), "Buffers")
map("n", "<leader>fh", fzf("helptags"), "Help tags")
map("n", "<leader>fr", fzf("resume"), "Resume last picker")
map("n", "<leader>fs", fzf("lsp_document_symbols"), "Symbols (file)")
map("n", "<leader>fS", fzf("lsp_live_workspace_symbols"), "Symbols (workspace)")
map("n", "<leader>fx", fzf("diagnostics_workspace"), "Diagnostics (workspace)")
-- One picker for every key: your mappings plus all of Vim's built-ins,
-- which come from its command index (:h index) since they aren't mappings.
-- <cr> opens help for a built-in, or shows where a mapping was defined.
map("n", "<leader>fk", function()
    local ansi = require("fzf-lua.utils").ansi_codes
    local rows, seen = {}, {}

    -- index.txt sections -> mode column
    local section_mode = {
        ["1."] = "i", ["2."] = "n", ["2.1"] = "o", ["2.2"] = "n", ["2.3"] = "n",
        ["2.4"] = "n", ["2.5"] = "n", ["2.6"] = "o", ["3."] = "v", ["4."] = "c",
        ["5."] = "t", ["6."] = ":",
    }
    local mode = "i"
    for line in io.lines(vim.env.VIMRUNTIME .. "/doc/index.txt") do
        local sec = line:match("^(%d%.%d?) ")
        if sec and section_mode[sec] then mode = section_mode[sec] end
        local tag, key, desc = line:match("^|([^|]+)|\t+(.-)\t+(.*)$")
        if tag then
            desc = desc:gsub("^[12]?%s+", "")
            table.insert(rows, { id = "help:" .. tag, mode = mode, key = key, desc = desc })
        end
    end

    local leader = vim.fn.keytrans(vim.g.mapleader or "\\")
    local function add_map(m, label)
        local lhs = vim.fn.keytrans(m.lhsraw or m.lhs)
        if lhs:match("^<Plug>") or lhs:match("^<SNR>") then return end
        local id = ("map:%s:%s"):format(label, lhs)
        if seen[id] then return end
        seen[id] = true
        if lhs:sub(1, #leader) == leader then lhs = "<leader>" .. lhs:sub(#leader + 1) end
        table.insert(rows, {
            id = id, mode = label, key = ansi.green(lhs), width = #lhs,
            desc = m.desc or (m.rhs ~= "" and m.rhs) or "(lua function)",
        })
    end
    for _, q in ipairs({ { "n", "n" }, { "x", "v" }, { "o", "o" }, { "i", "i" }, { "c", "c" }, { "t", "t" } }) do
        for _, m in ipairs(vim.api.nvim_buf_get_keymap(0, q[1])) do add_map(m, q[2]) end
        for _, m in ipairs(vim.api.nvim_get_keymap(q[1])) do add_map(m, q[2]) end
    end

    local entries = {}
    for _, r in ipairs(rows) do
        local pad = math.max(1, 18 - (r.width or vim.fn.strdisplaywidth(r.key)))
        table.insert(entries, ("%s│ %s │ %s%s│ %s"):format(
            r.id, ansi.blue(r.mode), r.key, (" "):rep(pad), r.desc))
    end

    require("fzf-lua").fzf_exec(entries, {
        prompt = "Keys> ",
        winopts = { preview = { hidden = true } },
        fzf_opts = {
            ["--delimiter"] = "│", ["--with-nth"] = "2..", ["--nth"] = "3..",
            ["--no-multi"] = true, ["--tiebreak"] = "begin",
        },
        actions = {
            ["default"] = function(sel)
                local id = sel[1]:match("^[^│]+")
                local kind, m, lhs = id:match("^(%a+):(.-):(.*)$")
                if kind == "map" then
                    local cmd = ({ v = "x", n = "n", o = "o", i = "i", c = "c", t = "t" })[m]
                    vim.cmd(("verbose %smap %s"):format(cmd, lhs))
                else
                    vim.cmd.help(id:sub(6))
                end
            end,
        },
    })
end, "Keys (mappings + built-ins)")

-- ---- file tree ----
map("n", "<leader>e", "<cmd>NvimTreeFindFileToggle<cr>", "File tree (reveal current file)")

-- ---- LSP ----
map("n", "gd", vim.lsp.buf.definition, "Go to definition")
map("n", "gR", fzf("lsp_references"), "References (picker)")
map("i", "<C-Space>", function() vim.lsp.completion.get() end, "Trigger completion")

-- ---- toggles ----
map("n", "<leader>uf", function()
    vim.g.autoformat = not vim.g.autoformat
    vim.notify("Format on save: " .. (vim.g.autoformat and "on" or "off"))
end, "Toggle format on save")
map("n", "<leader>uh", function()
    local on = vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })
    vim.lsp.inlay_hint.enable(not on, { bufnr = 0 })
end, "Toggle inlay hints")

-- ---- editing ----
-- "x" = visual mode only; "v" would also cover select mode, where
-- typed characters are supposed to replace the selection.
map("n", "<Esc>", "<cmd>nohlsearch<cr>", "Clear search highlight")
map({ "n", "x" }, "<leader>y", '"+y', "Yank to system clipboard") -- needs wl-clipboard on Wayland
map("x", "<", "<gv", "Indent left (keep selection)")
map("x", ">", ">gv", "Indent right (keep selection)")
map("x", "J", ":m '>+1<cr>gv=gv", "Move selection down")
map("x", "K", ":m '<-2<cr>gv=gv", "Move selection up")

-- ---- buffers ----
-- Note: these replace built-in H/L (jump to top/bottom of screen).
map("n", "<S-h>", "<cmd>bprevious<cr>", "Prev buffer")
map("n", "<S-l>", "<cmd>bnext<cr>", "Next buffer")
map("n", "<leader>bd", "<cmd>bdelete<cr>", "Delete buffer")

-- ---- windows ----
-- vim-tmux-navigator: past the edge split, these carry on into the
-- neighbouring tmux pane (the tmux side is in ~/.tmux.conf). Outside tmux
-- they behave like plain <C-w>h/j/k/l.
map("n", "<C-h>", "<cmd>TmuxNavigateLeft<cr>", "Window/pane left")
map("n", "<C-j>", "<cmd>TmuxNavigateDown<cr>", "Window/pane down")
map("n", "<C-k>", "<cmd>TmuxNavigateUp<cr>", "Window/pane up")
map("n", "<C-l>", "<cmd>TmuxNavigateRight<cr>", "Window/pane right")
