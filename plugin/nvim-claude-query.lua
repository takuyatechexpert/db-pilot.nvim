if vim.g.loaded_nvim_claude_query then return end
vim.g.loaded_nvim_claude_query = true

vim.api.nvim_create_user_command("ClaudeQuery", function()
  require("nvim-claude-query").open()
end, { desc = "Open nvim-claude-query" })
