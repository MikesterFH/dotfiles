-- C-hjkl across Neovim splits and TUIOS panes (TUIOS trial, issue #64). The
-- keys are mapped in config/keymaps.lua, after LazyVim's window mappings,
-- under the same TMUX / TUIOS_PANE_ID check as cond below.
return {
  "Tim4c/tuios-nvim-navigator",
  lazy = false,
  -- cond, not enabled: the plugin stays installed and in lazy-lock.json everywhere
  cond = vim.env.TUIOS_PANE_ID ~= nil and vim.env.TMUX == nil,
  opts = { keymaps = { left = "", down = "", up = "", right = "" } },
}
