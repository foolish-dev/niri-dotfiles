-- =============================================================================
-- AI -- opencode, Copilot, Avante, CodeCompanion
-- =============================================================================
return {
  -- ── opencode.nvim: built-in Teleia-companion popup ─────────────────────
  {
    "nickjvandyke/opencode.nvim",
    version = "*",
    init = function()
      ---@type opencode.Opts
      vim.g.opencode_opts = {}
      vim.o.autoread = true
    end,
    keys = {
      { "<leader>oa", function() require("opencode").ask("@this: ", { submit = true }) end, mode = { "n", "x" }, desc = "Ask opencode" },
      { "<leader>os", function() require("opencode").select() end,                          mode = { "n", "x" }, desc = "Select opencode action" },
      { "<leader>ot", function() require("opencode").toggle() end,                          mode = { "n", "t" }, desc = "Toggle opencode" },
      { "<leader>ou", function() require("opencode").command("session.half.page.up") end,   desc = "Opencode scroll up" },
      { "<leader>od", function() require("opencode").command("session.half.page.down") end, desc = "Opencode scroll down" },
      { "go",  function() return require("opencode").operator("@this ") end,        mode = { "n", "x" }, expr = true, desc = "Add range to opencode" },
      { "goo", function() return require("opencode").operator("@this ") .. "_" end, expr = true,                       desc = "Add line to opencode" },
    },
  },

  -- ── GitHub Copilot: inline ghost-text completions ──────────────────────
  {
    "zbirenbaum/copilot.lua",
    cmd   = "Copilot",
    event = "InsertEnter",
    opts = {
      suggestion = {
        enabled       = true,
        auto_trigger  = true,
        keymap = {
          accept      = "<M-l>",
          accept_word = "<M-w>",
          accept_line = "<M-j>",
          next        = "<M-]>",
          prev        = "<M-[>",
          dismiss     = "<C-]>",
        },
      },
      panel = { enabled = false },
      filetypes = {
        markdown = true, gitcommit = true, ["."] = false,
      },
    },
  },

  -- NOTE: copilot-cmp used to be declared here and never worked. It requires
  -- copilot.lua's `suggestion` AND `panel` to be disabled, and it was never
  -- added to nvim-cmp's `sources` list (lsp.lua) either, so it produced
  -- nothing. Ghost text above is the deliberate choice; to switch to
  -- completion-menu Copilot instead, set suggestion.enabled = false, re-add
  -- the plugin, and add { name = "copilot", group_index = 2 } to cmp sources.

  -- ── Avante: Cursor-style inline AI assist ──────────────────────────────
  {
    "avante-corp/avante.nvim",
    event = "VeryLazy",
    version = false,
    opts = {
      provider = "claude",
      providers = {
        claude = {
          -- From the keyring when avante first needs it, not from an env var:
          -- nothing exported ANTHROPIC_API_KEY, and a key in the session
          -- environment would reach every process. Store it once with
          --   secret-tool store --label='Anthropic API key (avante)' service anthropic
          api_key_name = "cmd:secret-tool lookup service anthropic",
          endpoint = "https://api.anthropic.com",
          model    = "claude-sonnet-4-6",
          timeout  = 30000,
          extra_request_body = {
            temperature = 0,
            max_tokens  = 8192,
          },
        },
      },
      behaviour = {
        auto_suggestions               = false,
        auto_set_highlight_group       = true,
        auto_set_keymaps               = true,
        auto_apply_diff_after_generation = false,
        support_paste_from_clipboard   = true,
      },
      -- snacks.input, the same vim.ui.input everything else gets (ui.lua).
      -- avante used to pull in stevearc/dressing.nvim for this, which is
      -- archived and, the moment avante loaded, re-patched vim.ui.input and
      -- vim.ui.select away from snacks for the rest of the session.
      input = { provider = "snacks" },
    },
    build = "make",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
      "hrsh7th/nvim-cmp",
      "nvim-tree/nvim-web-devicons",
      "zbirenbaum/copilot.lua",
      {
        "HakonHarnes/img-clip.nvim",
        event = "VeryLazy",
        opts  = {
          default = { embed_image_as_base64 = false, prompt_for_file_name = false,
                      drag_and_drop = { insert_mode = true }, use_absolute_path = true },
        },
      },
      { "MeanderingProgrammer/render-markdown.nvim", opts = { file_types = { "markdown", "Avante" } }, ft = { "markdown", "Avante" } },
    },
  },

  -- ── CodeCompanion: chat UI + inline actions, BYO model ────────────────
  {
    "olimorris/codecompanion.nvim",
    cmd = { "CodeCompanion", "CodeCompanionChat", "CodeCompanionActions" },
    keys = {
      { "<leader>aa", "<cmd>CodeCompanionActions<cr>",         mode = { "n", "v" }, desc = "CodeCompanion actions" },
      { "<leader>ac", "<cmd>CodeCompanionChat Toggle<cr>",      mode = { "n", "v" }, desc = "CodeCompanion chat" },
      { "<leader>ai", "<cmd>CodeCompanion<cr>",                  mode = { "n", "v" }, desc = "CodeCompanion inline" },
    },
    dependencies = { "nvim-lua/plenary.nvim", "nvim-treesitter/nvim-treesitter" },
    opts = {
      adapters = {
        -- Fetch the key from the keyring, not $ANTHROPIC_API_KEY (which this
        -- setup never exports — see the avante note above). CodeCompanion's
        -- anthropic adapter defaults to the env var, so without this its chat
        -- and inline actions can't authenticate on a fresh install. `cmd:`
        -- runs the command for the value, mirroring avante's `api_key_name`.
        http = {
          anthropic = function()
            return require("codecompanion.adapters").extend("anthropic", {
              env = { api_key = "cmd:secret-tool lookup service anthropic" },
            })
          end,
        },
      },
      strategies = {
        chat   = { adapter = "anthropic" },
        inline = { adapter = "anthropic" },
      },
    },
  },
}
