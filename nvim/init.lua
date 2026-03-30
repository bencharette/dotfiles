vim.g.mapleader = " "
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.termguicolors = true
vim.opt.signcolumn = "yes"
vim.opt.clipboard = "unnamedplus"
vim.g.clipboard = {
  name = "win32yank",
  copy  = { ["+"] = "win32yank.exe -i --crlf", ["*"] = "win32yank.exe -i --crlf" },
  paste = { ["+"] = "win32yank.exe -o --lf",   ["*"] = "win32yank.exe -o --lf"   },
  cache_enabled = 0,
}

-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({
    "git", "clone", "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

-- Plugins
require("lazy").setup({
  -- Plugin manager helpers
  { "nvim-lua/plenary.nvim" },

  -- Mason (LSP installer)
  { "williamboman/mason.nvim", config = true },
  { "williamboman/mason-lspconfig.nvim" },

  -- Neo-tree file explorer
  {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-tree/nvim-web-devicons",
      "MunifTanjim/nui.nvim",
      "antosha417/nvim-lsp-file-operations",
    },
    config = function()
      require("neo-tree").setup({
        filesystem = {
          filtered_items = {
            visible = true,
            hide_dotfiles = false,
            hide_gitignored = false,
          },
          follow_current_file = { enabled = true },
        },
        window = { width = 30 },
      })
      vim.keymap.set("n", "<leader>e", ":Neotree toggle<CR>", { desc = "Toggle file explorer" })
    end,
  },

  -- Media file preview (images via chafa, works in WSL2)
  {
    "nvim-telescope/telescope-media-files.nvim",
    dependencies = { "nvim-telescope/telescope.nvim", "nvim-lua/plenary.nvim" },
    config = function()
      require("telescope").load_extension("media_files")
      vim.keymap.set("n", "<leader>fm", ":Telescope media_files<CR>", { desc = "Media files" })
    end,
  },

  -- Quality of life
  { "nvim-telescope/telescope.nvim", dependencies = { "nvim-lua/plenary.nvim" } },
  { "nvim-treesitter/nvim-treesitter", build = ":TSUpdate" },
  { "nvim-lualine/lualine.nvim" },
  { "lewis6991/gitsigns.nvim", config = true },
  { "numToStr/Comment.nvim", config = true },
  { "windwp/nvim-autopairs", config = true },
  { "hrsh7th/nvim-cmp" },
  { "hrsh7th/cmp-nvim-lsp" },
  { "L3MON4D3/LuaSnip" },
  { "saadparwaiz1/cmp_luasnip" },
})

local ok_cmp, cmp = pcall(require, "cmp")
if ok_cmp then
  local ok_snip, luasnip = pcall(require, "luasnip")
  if ok_snip then
    cmp.setup({
      snippet = { expand = function(args) luasnip.lsp_expand(args.body) end },
      mapping = cmp.mapping.preset.insert({
        ["<C-Space>"] = cmp.mapping.complete(),
        ["<CR>"] = cmp.mapping.confirm({ select = true }),
        ["<Tab>"] = cmp.mapping.select_next_item(),
        ["<S-Tab>"] = cmp.mapping.select_prev_item(),
      }),
      sources = {
        { name = "nvim_lsp" },
        { name = "luasnip" },
      },
    })
  end
end

-- Telescope keymaps
pcall(function()
  local builtin = require("telescope.builtin")
  vim.keymap.set("n", "<leader>ff", builtin.find_files, { desc = "Find files" })
  vim.keymap.set("n", "<leader>fg", builtin.live_grep, { desc = "Live grep" })
  vim.keymap.set("n", "<leader>fb", builtin.buffers, { desc = "Buffers" })
  vim.keymap.set("n", "<leader>fh", builtin.help_tags, { desc = "Help" })
end)

-- Lualine
pcall(function()
  require("lualine").setup({})
end)

-- Treesitter
pcall(function()
  require("nvim-treesitter.configs").setup({
    ensure_installed = { "lua", "vim", "vimdoc", "bash", "json" },
    highlight = { enable = true },
    indent = { enable = true },
  })
end)

-- Mason setup
require("mason").setup()
require("mason-lspconfig").setup({
  ensure_installed = { "lua_ls" },
})

-- Make sure mason-installed binaries are on PATH inside Neovim
do
  local mason_bin = vim.fn.stdpath("data") .. "/mason/bin"
  if not string.find(vim.env.PATH or "", mason_bin, 1, true) then
    vim.env.PATH = mason_bin .. ":" .. (vim.env.PATH or "")
  end
end

-- Always start lua_ls with a safe root (never /home/bench)
vim.api.nvim_create_autocmd("FileType", {
  pattern = "lua",
  callback = function(args)
    local buf = args.buf
    local filename = vim.api.nvim_buf_get_name(buf)

    -- Find a sensible project root by walking up from the file
    local function find_root(path)
      local dir = vim.fs.dirname(path)
      local root_markers = { ".git", ".luarc.json", ".luarc.jsonc", "stylua.toml" }

      local found = vim.fs.find(root_markers, { path = dir, upward = true })[1]
      if found then
        return vim.fs.dirname(found)
      end
      return dir
    end

    local root = find_root(filename)

    -- If we are editing Neovim config, force root to ~/.config/nvim
    local nvim_config = vim.fn.stdpath("config")
    if filename:sub(1, #nvim_config) == nvim_config then
      root = nvim_config
    end

    -- Ensure Mason bin is on PATH for this session
    local mason_bin = vim.fn.stdpath("data") .. "/mason/bin"
    if not (vim.env.PATH or ""):find(mason_bin, 1, true) then
      vim.env.PATH = mason_bin .. ":" .. (vim.env.PATH or "")
    end

    -- Start/attach
    vim.lsp.start({
      name = "lua_ls",
      cmd = { "lua-language-server" },
      root_dir = root,
      settings = {
        Lua = {
          runtime = { version = "LuaJIT" },
          diagnostics = { globals = { "vim" } },
          workspace = { library = vim.api.nvim_get_runtime_file("", true) },
          telemetry = { enable = false },
        },
      },
    }, { bufnr = buf })
  end,
})

-- Handy LSP keymaps (only active when LSP attaches)
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    local opts = { buffer = ev.buf }
    vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
    vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
    vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)
    vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)
    vim.keymap.set("n", "gr", vim.lsp.buf.references, opts)
    vim.keymap.set("n", "<leader>f", function() vim.lsp.buf.format({ async = true }) end, opts)
  end,
})

-- Open current file in Windows default app (WSL2)
vim.keymap.set("n", "<leader>o", function()
  local path = vim.fn.expand("%:p"):gsub("^/mnt/(%a)", "%1:"):gsub("/", "\\")
  vim.fn.system('explorer.exe "' .. path .. '"')
end, { desc = "Open in Windows" })
