-- Ayu, matching Zed and the terminal. Neovim asks the terminal whether it is
-- light or dark and sets 'background' to match, and the ayu colorscheme then
-- picks Ayu Light or Ayu Dark from that, so it follows the system appearance.
return {
  {
    "Shatur/neovim-ayu",
    name = "ayu",
    lazy = false,
    priority = 1000,
    opts = { mirage = false },
    config = function(_, opts)
      require("ayu").setup(opts)
    end,
  },
  {
    "LazyVim/LazyVim",
    opts = { colorscheme = "ayu" },
  },
  -- The status line takes its colours from the colorscheme too.
  {
    "nvim-lualine/lualine.nvim",
    opts = { options = { theme = "auto" } },
  },
}
