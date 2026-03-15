local M = {}

M.config = {
  connections = {},
  default_connection = nil,
  default_limit = 100,   -- SELECT 文に LIMIT がない場合に自動付与（0 で無効化）
  auto_connect = false,  -- false = 起動時に毎回接続選択フロー、true = default_connection に自動接続
  result_limit = 1000,
  claude = {
    enabled = true,
    split_side = "right",
    split_width_percentage = 0.40,
  },
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
  require("nvim-claude-query.db").set_config(M.config)
  require("nvim-claude-query.highlight").setup()
end

function M.open()
  require("nvim-claude-query.ui.layout").open(M.config)
end

function M.close()
  require("nvim-claude-query.ui.layout").close()
end

return M
