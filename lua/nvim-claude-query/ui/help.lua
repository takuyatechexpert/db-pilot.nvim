local M = {}

local HELP_LINES = {
  " nvim-claude-query  キーバインド一覧",
  " " .. ("─"):rep(44),
  "",
  " [共通]",
  "   <Tab>          パネルフォーカスを順番に移動",
  "   ?              このヘルプを表示",
  "   q              プラグインを閉じる (Schema / Results)",
  "   <C-q>          プラグインを閉じる (Query Editor)",
  "",
  " [Schema Browser]",
  "   <CR>           テーブルを展開 / 折りたたみ",
  "   yy             テーブル名をヤンク",
  "   <C-c>          接続切り替え",
  "",
  " [Query Editor]",
  "   <Space><CR>    クエリ実行",
  "   <leader>qr     クエリ実行",
  "   <leader>qh     クエリ履歴ピッカー",
  "   <leader>qx     結果をエクスポート (CSV / JSON)",
  "   <leader>qc     Claude Code を開く (スキーマ・クエリ自動追加)",
  "   <C-s>          クエリをファイルに保存",
  "",
  " [Results]",
  "   <leader>qx     結果をエクスポート (CSV / JSON)",
  "",
  " " .. ("─"):rep(44),
  "   [q / <Esc>] 閉じる",
}

function M.show()
  local width  = 50
  local height = #HELP_LINES
  local row    = math.floor((vim.o.lines   - height) / 2)
  local col    = math.floor((vim.o.columns - width)  / 2)

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, HELP_LINES)
  vim.bo[buf].modifiable = false
  vim.bo[buf].buftype    = "nofile"

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width    = width,
    height   = height,
    row      = row,
    col      = col,
    style    = "minimal",
    border   = "rounded",
  })
  vim.wo[win].cursorline = true

  -- ハイライト
  local hl = require("nvim-claude-query.highlight")
  local ns = hl.get_ns()
  hl.apply(buf, ns, "NvimClaudeQueryHeader", 0, 0, -1)
  hl.apply(buf, ns, "NvimClaudeQuerySeparator", 1, 0, -1)
  for i, line in ipairs(HELP_LINES) do
    local ln = i - 1
    if line:match("^ %[") then
      hl.apply(buf, ns, "NvimClaudeQueryTable", ln, 0, -1)
    elseif line:match("^   %S") then
      -- キー部分（先頭〜スペース）を Arrow 色に
      local key_end = line:find("%s%s")
      if key_end then
        hl.apply(buf, ns, "NvimClaudeQueryArrow",  ln, 3, 3 + key_end - 2)
        hl.apply(buf, ns, "NvimClaudeQueryInfo",   ln, 3 + key_end - 1, -1)
      end
    end
  end

  -- 閉じるキー
  local close = function()
    if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
  end
  local opts = { noremap = true, silent = true, buffer = buf }
  vim.keymap.set("n", "q",     close, opts)
  vim.keymap.set("n", "<Esc>", close, opts)
  vim.keymap.set("n", "?",     close, opts)
end

return M
