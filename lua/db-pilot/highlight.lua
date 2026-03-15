local M = {}

-- ハイライトグループの定義
local highlights = {
  DbPilotHeader       = { bold = true, fg = "#fabd2f" },  -- 黄色 (gruvbox gold)
  DbPilotSeparator    = { fg = "#504945" },               -- 暗いグレー
  DbPilotTable        = { fg = "#83a598", bold = true },  -- 青緑 (gruvbox blue)
  DbPilotColumn       = { fg = "#b8bb26" },               -- 緑
  DbPilotArrow        = { fg = "#fe8019" },               -- オレンジ
  DbPilotConn         = { fg = "#d3869b", bold = true },  -- ピンク（ラベルなし）
  DbPilotError        = { fg = "#fb4934", bold = true },  -- 赤
  DbPilotInfo         = { fg = "#928374" },               -- グレー
  DbPilotResultHdr    = { bold = true, underline = true },
  -- 環境ラベル（fg=文字色, bg=背景色）
  DbPilotLabelLocal   = { fg = "#b8bb26", bg = "#2d3b12", bold = true },  -- 緑   (local)
  DbPilotLabelDev     = { fg = "#83a598", bg = "#1a2e28", bold = true },  -- 青緑 (dev)
  DbPilotLabelStg     = { fg = "#fe8019", bg = "#2e1e00", bold = true },  -- オレンジ (stg)
  DbPilotLabelPrd     = { fg = "#fb4934", bg = "#2e0f0f", bold = true },  -- 赤   (prd)
}

-- ラベル名 → ハイライトグループ名
local LABEL_HL = {
  ["local"] = "DbPilotLabelLocal",
  dev       = "DbPilotLabelDev",
  stg       = "DbPilotLabelStg",
  prd       = "DbPilotLabelPrd",
}

function M.label_hl(label)
  return LABEL_HL[label] or "DbPilotConn"
end

function M.setup()
  for name, opts in pairs(highlights) do
    vim.api.nvim_set_hl(0, name, opts)
  end
end

-- バッファにハイライトを適用するヘルパー
function M.apply(buf, ns_id, hl_group, line, col_start, col_end)
  if not vim.api.nvim_buf_is_valid(buf) then return end
  vim.api.nvim_buf_add_highlight(buf, ns_id, hl_group, line, col_start, col_end)
end

-- namespace id を取得（プラグイン全体で共有）
local ns_id = nil
function M.get_ns()
  if not ns_id then
    ns_id = vim.api.nvim_create_namespace("db-pilot")
  end
  return ns_id
end

return M
