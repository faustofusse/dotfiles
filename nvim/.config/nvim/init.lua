-- plenary/telescope still call vim.F.if_nil (deprecated in 0.14); alias it to vim.nonnil
if vim.nonnil then vim.F.if_nil = vim.nonnil end

require("vim._core.ui2").enable()

local servers = { "gopls", "zls", "dartls", "ts_ls", "vue_ls", "svelte", "sqls", "tailwindcss", "kotlin_lsp", "denols", "pyright", "clangd" }
local highlighted = { "go", "gomod", "html", "json", "javascript", "typescript", "tsx", "dockerfile", "markdown", "sql", "lua", "yaml", "bash", "make", "kotlin", "nu", "yuck", "svelte", "dart", "zig", "c", "vue", "php", "prisma" }

vim.o.backup = false
vim.o.conceallevel = 0
vim.o.fileencoding = "utf-8"
vim.o.hlsearch = false
vim.o.ignorecase = true
vim.o.showmode = false
vim.o.smartcase = true
vim.o.smartindent = true
vim.o.swapfile = false
vim.o.termguicolors = true
vim.o.undofile = true
vim.o.updatetime = 300
vim.o.writebackup = false
vim.o.expandtab = true
vim.o.shiftwidth = 4
vim.o.tabstop = 4
vim.o.softtabstop = 4
vim.o.cursorline = true
vim.o.number = true
vim.o.relativenumber = true
vim.o.numberwidth = 3
vim.o.wrap = false
vim.o.scrolloff = 8
vim.o.sidescrolloff = 8
vim.o.hidden = true
vim.o.signcolumn = "yes"
vim.o.laststatus = 0
vim.o.mouse = "a"
vim.o.mousemodel = "extend"
vim.o.winborder = "rounded"
vim.o.autoread = true

-- vim.o.foldenable = false
vim.o.foldmethod = "expr"
vim.o.foldtext = ""
vim.o.foldnestmax = 2
vim.o.foldlevel = 100

vim.o.timeoutlen = 2000
vim.g.mapleader = " "
vim.g.maplocalleader = " "

local opts = { noremap = true, silent = true }

vim.keymap.set("v", "<leader>y", "\"+y", opts)
vim.keymap.set("v", "<leader>Y", "\"*y", opts)

vim.filetype.add({ extension = { templ = "templ" } })

vim.api.nvim_create_autocmd("TextYankPost", {
    desc = "Highlight when yanking (copying) text",
    group = vim.api.nvim_create_augroup("kickstart-highlight-yank", { clear = true }),
    callback = function()
        vim.hl.on_yank()
    end,
})

vim.api.nvim_create_autocmd("TextYankPost", {
    desc = "Strip trailing whitespace when yanking from terminal buffers",
    group = vim.api.nvim_create_augroup("terminal-strip-yank", { clear = true }),
    callback = function()
        if vim.bo.buftype ~= "terminal" then
            return
        end

        local event = vim.v.event
        local reg = event.regname ~= "" and event.regname or '"'
        local regtype = event.regtype or "v"

        local lines = vim.fn.getreg(reg, 1, true)
        if type(lines) ~= "table" or #lines == 0 then
            return
        end

        local stripped = vim.tbl_map(function(line)
            return line:gsub("%s+$", "")
        end, lines)

        vim.fn.setreg(reg, stripped, regtype)

        -- Sync to system clipboard if yanked to the unnamed register and
        -- clipboard is set to unnamed / unnamedplus
        if reg == '"' then
            local cb = vim.o.clipboard
            if cb:match("unnamedplus") then
                vim.fn.setreg("+", stripped, regtype)
            end
            if cb:match("unnamed") then
                vim.fn.setreg("*", stripped, regtype)
            end
        end
    end,
})

vim.api.nvim_create_autocmd("TermOpen", {
    pattern = "*",
    callback = function(args)
        local buf = args.buf
        local last_count = vim.api.nvim_buf_line_count(buf)

        vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
            buffer = buf,
            callback = function()
                local current_count = vim.api.nvim_buf_line_count(buf)

                -- Output didn’t add lines; just update the tracker
                if current_count <= last_count then
                    last_count = current_count
                    return
                end

                local cur_win = vim.api.nvim_get_current_win()
                local mode = vim.api.nvim_get_mode().mode

                for _, win in ipairs(vim.fn.win_findbuf(buf)) do
                    -- Terminal mode already follows output natively; don’t interfere
                    local skip = win == cur_win and mode == "t"
                    if not skip and vim.fn.line("w$", win) >= last_count then
                        -- Window was at the bottom before this output; keep it there
                        pcall(vim.api.nvim_win_set_cursor, win, { current_count, 0 })
                    end
                end

                last_count = current_count
            end,
        })
    end,
})

--

vim.pack.add({ "https://github.com/catppuccin/nvim" }, { confirm = false })

require("catppuccin").setup {
    flavour = "mocha",
    transparent_background = true,
    float = { transparent = true },
}

vim.cmd.colorscheme("catppuccin")

--

vim.pack.add({ "https://github.com/NMAC427/guess-indent.nvim" }, { confirm = false })

require("guess-indent").setup()

--

vim.pack.add({ "https://github.com/windwp/nvim-autopairs" }, { confirm = false })

require("nvim-autopairs").setup()

--

vim.pack.add({ "https://github.com/nvim-lua/plenary.nvim" }, { confirm = false })
vim.pack.add({ "https://github.com/nvim-telescope/telescope.nvim" }, { confirm = false })
-- vim.pack.add({ "https://github.com/nvim-telescope/telescope-fzy-native.nvim" }, { confirm = false })
vim.pack.add({ "https://github.com/nvim-telescope/telescope-ui-select.nvim" }, { confirm = false })
vim.pack.add({ "https://github.com/danielvolchek/tailiscope.nvim" }, { confirm = false })

local telescope = require("telescope")
local actions = require("telescope.actions")
local sorters = require("telescope.sorters")
local builtin = require("telescope.builtin")
local themes = require("telescope.themes")

telescope.setup({
    defaults = {
        file_sorter = sorters.get_fzy_sorter,
        file_ignore_patterns = {
            "dist",
            "node_modules",
            "%_templ.go",
            "%.g.dart",
        },
        color_devicons = true,
        mappings = {
            i = {
                ["<C-j>"] = actions.move_selection_next,
                ["<C-k>"] = actions.move_selection_previous,
                ["<C-q>"] = actions.send_to_qflist
            }
        }
    },
    pickers = {
        find_files = { theme = "ivy" },
    },
    extensions = {
        fzy_native = {
            override_generic_sorter = false,
            override_file_sorter = true,
        },
        ["ui-select"] = {
            themes.get_dropdown({})
        }
    },
})

-- telescope.load_extension("fzy_native")
telescope.load_extension("ui-select")
telescope.load_extension("tailiscope")

local pickers = require("telescope.pickers")
local finders = require("telescope.finders")
local make_entry = require("telescope.make_entry")
local conf = require("telescope.config").values

local live_multigrep = function(opts)
  opts = opts or {}
  opts.cwd = opts.cwd or vim.uv.cwd()

  local finder = finders.new_async_job {
    command_generator = function(prompt)
      if not prompt or prompt == "" then
        return nil
      end

      local pieces = vim.split(prompt, "  ")
      local args = { "rg" }
      if pieces[1] then
        table.insert(args, "-e")
        table.insert(args, pieces[1])
      end

      if pieces[2] then
        table.insert(args, "-g")
        table.insert(args, pieces[2])
      end

      return vim.iter({ args, { "--color=never", "--no-heading", "--with-filename", "--line-number", "--column", "--smart-case" } }):flatten():totable()
    end,
    entry_maker = make_entry.gen_from_vimgrep(opts),
    cwd = opts.cwd,
  }

  pickers.new(opts, {
    debounce = 100,
    prompt_title = "Multi Grep",
    finder = finder,
    previewer = conf.grep_previewer(opts),
    sorter = require("telescope.sorters").empty(),
  }):find()
end

local dropdown = themes.get_dropdown({})
local extensions = require('telescope').extensions

vim.keymap.set("n", "<C-p>",      function() builtin.find_files(themes.get_ivy({})) end, opts)
vim.keymap.set("n", "<leader>ff", function() builtin.find_files(themes.get_ivy({ hidden = true })) end, opts)
vim.keymap.set("n", "<leader>fd", function() builtin.find_files(themes.get_ivy({ cwd = '~/.dotfiles', hidden = true })) end, opts)
vim.keymap.set("n", "<leader>fg", function() live_multigrep(dropdown) end, opts)
vim.keymap.set("n", "<leader>fb", function() builtin.buffers(dropdown) end, opts)
vim.keymap.set("n", "<leader>fh", function() builtin.help_tags(dropdown) end, opts)
vim.keymap.set("n", "<leader>fs", function() builtin.lsp_dynamic_workspace_symbols(dropdown) end, opts)
vim.keymap.set("n", "<leader>fr", function() builtin.lsp_references(dropdown) end, opts)
vim.keymap.set("n", "<leader>ft", function() extensions.tailiscope.all(dropdown) end, opts)

--

vim.pack.add({ "https://github.com/nvim-tree/nvim-web-devicons" }, { confirm = false })
vim.pack.add({ "https://github.com/stevearc/oil.nvim" }, { confirm = false })

require("oil").setup {
    keymaps = { ["<C-p>"] = false },
    view_options = { show_hidden = true },
    win_options = { signcolumn = "yes" },
    skip_confirm_for_simple_edits = true,
    watch_for_changes = true,
}

vim.keymap.set("n", "-", "<CMD>Oil<CR>", { desc = "Open parent directory" })

--

vim.pack.add({ "https://github.com/j-hui/fidget.nvim" }, { confirm = false })

require("fidget").setup {
    notification = {
        override_vim_notify = 1,
        window = { winblend = 0 },
    }
}

--

vim.pack.add({ { src = "https://github.com/saghen/blink.cmp", version = "v1.6.0" } }, { confirm = false })

require("blink.cmp").setup {
    sources = { default = { 'lsp', 'path', 'snippets' } },
    signature = { enabled = true },
    completion = {
        menu = {
            -- auto_show = function(ctx) return ctx.mode ~= 'cmdline' and vim.bo.buftype ~= "prompt" end,
            auto_show = false,
            draw = { treesitter = { "lsp" } },
        },
        ghost_text = { enabled = true },
        documentation = { auto_show = true, auto_show_delay_ms = 500 },
    },
}

--

vim.pack.add({ "https://github.com/neovim/nvim-lspconfig" }, { confirm = false })

-- vim.diagnostic.config {
--     signs = {
--         text = {
--             [vim.diagnostic.severity.ERROR] = "", --  
--             [vim.diagnostic.severity.WARN] = "", --  
--             [vim.diagnostic.severity.HINT] = "",
--             [vim.diagnostic.severity.INFO] = "", --  
--         }
--     }
-- }

vim.keymap.set("n", "<leader>d", vim.diagnostic.open_float, opts)
vim.keymap.set("n", "]d", function() vim.diagnostic.jump({ count =  1, float = true }) end, opts)
vim.keymap.set("n", "[d", function() vim.diagnostic.jump({ count = -1, float = true }) end, opts)
vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist, opts)

vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("UserLspConfig", {}),
    callback = function(ev)
        local opts = { buffer = ev.buf }
        vim.keymap.set("n", "<C-k>", vim.lsp.buf.signature_help, opts)
        vim.keymap.set("i", "<C-k>", vim.lsp.buf.signature_help, opts)
        vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
        vim.keymap.set("n", "gD", vim.lsp.buf.declaration, opts)
        vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
        vim.keymap.set("n", "gi", vim.lsp.buf.implementation, opts)
        vim.keymap.set("n", "gr", vim.lsp.buf.references, opts)
        vim.keymap.set("n", "gR", vim.lsp.buf.rename, opts)
        vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)
    end,
})

local filetypes = vim.lsp.config["ts_ls"].filetypes
table.insert(filetypes, "vue")
vim.lsp.config("ts_ls", {
    filetypes = filetypes,
    init_options = {
        plugins = {
            {
                name = "@vue/typescript-plugin",
                location = vim.env.HOME .. "/.nix-profile/lib/node_modules/@vue/language-server",
                languages = { "vue" },
                configNamespace = "typescript",
            }
        },
    },
    -- on_attach = function(client)
    --     if vim.bo.filetype == 'vue' then
    --         existing_capabilities.semanticTokensProvider.full = false
    --     else
    --         existing_capabilities.semanticTokensProvider.full = true
    --     end
    -- end
})

-- :help lspconfig-all
vim.lsp.enable(servers)

--

vim.pack.add({ { src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" } }, { confirm = false })
vim.pack.add({ { src = "https://github.com/nvim-treesitter/nvim-treesitter-context" } }, { confirm = false })

require("nvim-treesitter").install(highlighted):wait(300000)

vim.api.nvim_create_autocmd("FileType", {
    pattern = highlighted,
    callback = function()
        vim.treesitter.start()
        vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
        vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end,
})

--

vim.pack.add({ "https://github.com/tpope/vim-fugitive" }, { confirm = false })

vim.keymap.set("n", "<leader>g", "<cmd>Git<cr>", opts)

vim.pack.add({ "https://github.com/lewis6991/gitsigns.nvim" }, { confirm = false })

require("gitsigns").setup {
    signs = {
        add          = { text = "│" },
        change       = { text = "│" },
        delete       = { text = "_" },
        topdelete    = { text = "‾" },
        changedelete = { text = "~" },
        untracked    = { text = "┆" },
    },
    on_attach = function(buffer)
        local gitsigns = require("gitsigns")
        local opts = { noremap = true, silent = true, buffer = buffer }
        vim.keymap.set("n", "]c", gitsigns.next_hunk, opts)
        vim.keymap.set("n", "[c", gitsigns.prev_hunk, opts)
    end
}

--

vim.pack.add({ "https://github.com/nvim-lua/plenary.nvim" }, { confirm = false })
vim.pack.add({ { src = "https://github.com/ThePrimeagen/harpoon", version = "harpoon2" } }, { confirm = false })

local harpoon = require("harpoon")

local function keep_terminal_buffer(bufnr)
    if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
        vim.api.nvim_set_option_value("bufhidden", "hide", { buf = bufnr })
        vim.api.nvim_set_option_value("buflisted", true, { buf = bufnr })
    end
end

harpoon:setup({
    term = {
        encode = false,
        select_with_nil = true,

        display = function(list_item)
            if not list_item then
                return "(new terminal)"
            end

            local bufnr = list_item.context and list_item.context.bufnr
            if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
                return "(dead terminal)"
            end

            local name = vim.api.nvim_buf_get_name(bufnr)
            local cmd = name:match(":%d+:(.+)$") or "terminal"
            -- embed bufnr so the menu can reconstruct items after reordering
            return string.format("%s  [buf:%d]", cmd, bufnr)
        end,

        equals = function(a, b)
            if not a or not b then
                return false
            end
            if not a.context or not b.context then
                return false
            end
            return a.context.bufnr == b.context.bufnr
        end,

        create_list_item = function(config, name)
            if not name then
                -- adding from current buffer
                local bufnr = vim.api.nvim_get_current_buf()
                if vim.bo[bufnr].buftype ~= "terminal" then
                    vim.notify("Not a terminal buffer", vim.log.levels.WARN)
                    return nil
                end

                keep_terminal_buffer(bufnr)

                return {
                    value = vim.api.nvim_buf_get_name(bufnr),
                    context = { bufnr = bufnr },
                }
            end

            -- reconstructing from a menu line (e.g. "bash  [buf:123]")
            local bufnr = tonumber(name:match("%[buf:(%d+)%]$"))
            if bufnr and vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].buftype == "terminal" then
                keep_terminal_buffer(bufnr)
                return {
                    value = vim.api.nvim_buf_get_name(bufnr),
                    context = { bufnr = bufnr },
                }
            end

            return nil
        end,

        select = function(list_item, list, options)
            options = options or {}

            local bufnr = list_item and list_item.context and list_item.context.bufnr

            if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
                keep_terminal_buffer(bufnr)

                if options.vsplit then
                    vim.cmd("vsplit")
                elseif options.split then
                    vim.cmd("split")
                elseif options.tabedit then
                    vim.cmd("tabedit")
                end

                vim.api.nvim_set_current_buf(bufnr)
                return
            end

            if options.vsplit then
                vim.cmd("vsplit")
            elseif options.split then
                vim.cmd("split")
            elseif options.tabedit then
                vim.cmd("tabedit")
            end

            vim.cmd("terminal")
            local new_bufnr = vim.api.nvim_get_current_buf()
            keep_terminal_buffer(new_bufnr)

            if list_item then
                list_item.value = vim.api.nvim_buf_get_name(new_bufnr)
                list_item.context.bufnr = new_bufnr
            end
        end,
    }
})

-- File marks
vim.keymap.set("n", "<leader>a", function() harpoon:list():add() end, opts)
vim.keymap.set("n", "<leader>h", function() harpoon.ui:toggle_quick_menu(harpoon:list()) end, opts)
vim.keymap.set("n", "<leader>u", function() harpoon:list():select(1) end, opts)
vim.keymap.set("n", "<leader>i", function() harpoon:list():select(2) end, opts)
vim.keymap.set("n", "<leader>o", function() harpoon:list():select(3) end, opts)
vim.keymap.set("n", "<leader>p", function() harpoon:list():select(4) end, opts)

-- Terminal marks
local function select_or_create_term(idx)
    local term_list = harpoon:list("term")
    local item = term_list:get(idx)
    local bufnr = item and item.context and item.context.bufnr

    if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
        term_list:select(idx)
        return
    end

    vim.cmd("terminal")
    local new_bufnr = vim.api.nvim_get_current_buf()
    keep_terminal_buffer(new_bufnr)

    term_list:replace_at(idx, {
        value = vim.api.nvim_buf_get_name(new_bufnr),
        context = { bufnr = new_bufnr },
    })
end

-- vim.keymap.set("n", "<leader>A", function() harpoon:list("term"):add() end, opts)
vim.keymap.set("n", "<leader>H", function() harpoon.ui:toggle_quick_menu(harpoon:list("term")) end, opts)
vim.keymap.set("n", "<leader>j", function() select_or_create_term(1) end, opts)
vim.keymap.set("n", "<leader>k", function() select_or_create_term(2) end, opts)
vim.keymap.set("n", "<leader>l", function() select_or_create_term(3) end, opts)
vim.keymap.set("n", "<leader>;", function() select_or_create_term(4) end, opts)
vim.keymap.set("n", "<leader>[", function() harpoon:list("term"):prev() end, opts)
vim.keymap.set("n", "<leader>]", function() harpoon:list("term"):next() end, opts)

local extensions = require("harpoon.extensions")

harpoon:extend(extensions.builtins.highlight_current_file())

-- Splits in both file and terminal menus
harpoon:extend({
    UI_CREATE = function(cx)
        vim.keymap.set("n", "<C-v>", function()
            harpoon.ui:select_menu_item({ vsplit = true })
        end, { buffer = cx.bufnr })

        vim.keymap.set("n", "<C-x>", function()
            harpoon.ui:select_menu_item({ split = true })
        end, { buffer = cx.bufnr })

        vim.keymap.set("n", "<C-t>", function()
            harpoon.ui:select_menu_item({ tabedit = true })
        end, { buffer = cx.bufnr })
    end,
})

--

vim.pack.add({ "https://github.com/stevearc/quicker.nvim" }, { confirm = false })

require("quicker").setup()

--

-- dbear: a local checkout (the plugin is a subfolder of the repo, so vim.pack can't install it)
local dbear = vim.fs.normalize("~/sw/dbear")
if vim.uv.fs_stat(dbear .. "/plugins/nvim") then
    vim.opt.rtp:prepend(dbear .. "/plugins/nvim")
    require("dbear").setup { bin = dbear .. "/target/debug/dbear-cli" }
    vim.keymap.set("n", "<leader>D", "<CMD>DbearOpen<CR>", { desc = "Browse databases" })
    vim.keymap.set("n", "<leader>fq", "<CMD>DbearFind<CR>", { desc = "Find a database table" })
    vim.keymap.set("n", "<leader>fc", "<CMD>DbearGrep<CR>", { desc = "Find a database column" })
end

--

vim.pack.add({ "https://github.com/ThePrimeagen/99" }, { confirm = false })
local _99 = require("99")

-- For logging that is to a file if you wish to trace through requests
-- for reporting bugs, i would not rely on this, but instead the provided
-- logging mechanisms within 99.  This is for more debugging purposes
local cwd = vim.uv.cwd()
local basename = vim.fs.basename(cwd)
_99.setup({
    logger = {
        level = _99.DEBUG,
        path = "/tmp/" .. basename .. ".99.debug",
        print_on_error = true,
    },

    --- WARNING: if you change cwd then this is likely broken
    --- ill likely fix this in a later change
    ---
    --- md_files is a list of files to look for and auto add based on the location
    --- of the originating request.  That means if you are at /foo/bar/baz.lua
    --- the system will automagically look for:
    --- /foo/bar/AGENT.md
    --- /foo/AGENT.md
    --- assuming that /foo is project root (based on cwd)
    md_files = {
        "AGENT.md",
        "AGENTS.md",
    },
})

-- Create your own short cuts for the different types of actions
vim.keymap.set("n", "<leader>9f", function()
    _99.fill_in_function()
end)
-- take extra note that i have visual selection only in v mode
-- technically whatever your last visual selection is, will be used
-- so i have this set to visual mode so i dont screw up and use an
-- old visual selection
--
-- likely ill add a mode check and assert on required visual mode
-- so just prepare for it now
vim.keymap.set("v", "<leader>9v", function()
    _99.visual()
end)

--- if you have a request you dont want to make any changes, just cancel it
vim.keymap.set("v", "<leader>9s", function()
    _99.stop_all_requests()
end)

--

vim.pack.add({ "https://github.com/nickjvandyke/opencode.nvim" }, { confirm = false })

---@type opencode.Opts
vim.g.opencode_opts = {
    -- Your configuration, if any — see `lua/opencode/config.lua`, or "goto definition" on the type or field.
}

-- Required for `opts.events.reload`.
vim.o.autoread = true

-- -- Recommended/example keymaps.
-- vim.keymap.set({ "n", "x" }, "<leader>oa", function() require("opencode").ask("@this: ", { submit = true }) end, { desc = "Ask opencode…" })
-- vim.keymap.set({ "n", "x" }, "<leader>ox", function() require("opencode").select() end,                          { desc = "Execute opencode action…" })
-- vim.keymap.set({ "n", "t" }, "<leader>ot", function() require("opencode").toggle() end,                          { desc = "Toggle opencode" })
--
-- vim.keymap.set({ "n", "x" }, "go",  function() return require("opencode").operator("@this ") end,        { desc = "Add range to opencode", expr = true })
-- vim.keymap.set("n",          "goo", function() return require("opencode").operator("@this ") .. "_" end, { desc = "Add line to opencode", expr = true })
--
-- vim.keymap.set("n", "<S-C-u>", function() require("opencode").command("session.half.page.up") end,   { desc = "Scroll opencode up" })
-- vim.keymap.set("n", "<S-C-d>", function() require("opencode").command("session.half.page.down") end, { desc = "Scroll opencode down" })

-- You may want these if you stick with the opinionated "<C-a>" and "<C-x>" above — otherwise consider "<leader>o…".
-- vim.keymap.set("n", "+", "<C-a>", { desc = "Increment under cursor", noremap = true })
-- vim.keymap.set("n", "-", "<C-x>", { desc = "Decrement under cursor", noremap = true })

--

vim.pack.add({ "https://github.com/ej-shafran/compile-mode.nvim" }, { confirm = false })

vim.g.compile_mode = { default_command = "" }

vim.keymap.set("n", "<leader>R", require("compile-mode").compile, opts)
vim.keymap.set("n", "<leader>r", require("compile-mode").recompile, opts)

vim.keymap.set("t", "<C-[>", [[<C-\><C-n>]], { desc = "Exit terminal mode" })

vim.api.nvim_create_autocmd("TermOpen", {
    callback = function()
        local map_opts = { buffer = true, silent = true }
        vim.keymap.set({ "n", "t" }, "<ScrollWheelLeft>", "<Ignore>", map_opts)
        vim.keymap.set({ "n", "t" }, "<ScrollWheelRight>", "<Ignore>", map_opts)
    end,
})
