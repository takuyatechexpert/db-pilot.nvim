if vim.g.loaded_db_pilot then return end
vim.g.loaded_db_pilot = true

vim.api.nvim_create_user_command("DbPilot", function()
  require("db-pilot").open()
end, { desc = "Open db-pilot" })
