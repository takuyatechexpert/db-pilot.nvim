local M = {}

function M.setup(layout_state, config)
  local buf = layout_state.editor_buf
  local win = layout_state.editor_win

  vim.bo[buf].filetype = "sql"
  vim.bo[buf].swapfile = false
  vim.bo[buf].autoread = true

  -- Claude Code がセッションファイルを編集したとき自動リロード
  local aug = vim.api.nvim_create_augroup("NvimClaudeQueryAutoRead_" .. buf, { clear = true })
  vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold" }, {
    buffer = buf,
    group  = aug,
    callback = function()
      vim.cmd("silent! checktime " .. buf)
    end,
  })

  vim.wo[win].number = true
  vim.wo[win].relativenumber = false
  vim.wo[win].cursorline = true

  local opts = { noremap = true, silent = true, buffer = buf }
  vim.keymap.set("n", "<Space><CR>", function() M.run_query(layout_state, config) end, opts)
  vim.keymap.set("n", "<leader>qr", function() M.run_query(layout_state, config) end, opts)
  vim.keymap.set("n", "<leader>qh", function() require("nvim-claude-query.history").show_picker(layout_state) end, opts)
  vim.keymap.set("n", "<C-q>", function() require("nvim-claude-query.ui.layout").close() end, opts)
  vim.keymap.set("n", "<Tab>", function() require("nvim-claude-query.ui.layout").next_panel() end, opts)
  vim.keymap.set("n", "<leader>qc", function() require("nvim-claude-query.claude").toggle(layout_state, config) end, opts)
  vim.keymap.set("n", "<leader>qx", function() require("nvim-claude-query.export").prompt_export(layout_state) end, opts)
  vim.keymap.set("n", "?", function() require("nvim-claude-query.ui.help").show() end, opts)
end

-- バッファ全体からコメントを除いたクエリを返す（Claude 連携用）
function M.get_query(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local query_lines = {}
  for _, line in ipairs(lines) do
    if not line:match("^%s*%-%-") then
      table.insert(query_lines, line)
    end
  end
  local query = table.concat(query_lines, "\n"):match("^%s*(.-)%s*$")
  return query or ""
end

-- カーソル位置のクエリを「;」を区切りとして抽出する（実行用）
function M.get_query_at_cursor(buf, cursor_row)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local total = #lines
  if total == 0 then return "" end

  -- cursor_row は 1-indexed
  local row = cursor_row - 1  -- 0-indexed に変換

  -- 後方検索: 直前の「;」を含む行を探す → その次の行がクエリの開始
  local start_row = 0
  for i = row - 1, 0, -1 do
    if lines[i + 1]:match(";") then
      start_row = i + 1
      break
    end
  end

  -- 前方検索: 直後の「;」を含む行を探す → それがクエリの終端
  local end_row = total - 1
  for i = row, total - 1 do
    if lines[i + 1]:match(";") then
      end_row = i
      break
    end
  end

  -- 範囲内のコメント行を除いて結合
  local query_lines = {}
  for i = start_row, end_row do
    local line = lines[i + 1]
    if not line:match("^%s*%-%-") then
      table.insert(query_lines, line)
    end
  end

  return table.concat(query_lines, "\n"):match("^%s*(.-)%s*$") or ""
end

-- 書き込みクエリかどうかを判定する
local WRITE_KEYWORDS = {
  INSERT=true, UPDATE=true, DELETE=true, TRUNCATE=true,
  DROP=true, CREATE=true, ALTER=true, REPLACE=true, MERGE=true,
}
local function is_write_query(query)
  local first_word = (query:match("^%s*(%S+)") or ""):upper()
  return WRITE_KEYWORDS[first_word] == true
end

-- SELECT 文に LIMIT がなければ自動付与する。戻り値: query, auto_limited(bool)
local function apply_default_limit(query, limit)
  if not limit or limit == 0 then return query, false end

  -- SELECT 文かチェック
  local trimmed = query:match("^%s*(.-)%s*$") or ""
  if not trimmed:upper():match("^SELECT%s") and trimmed:upper() ~= "SELECT" then
    return query, false
  end

  -- LIMIT / FETCH FIRST / TOP が既にある場合はそのまま
  local upper = trimmed:upper()
  if upper:find("%sLIMIT%s+%d") or upper:find("%sFETCH%s+FIRST%s") or upper:find("^SELECT%s+TOP%s") then
    return query, false
  end

  -- 末尾の ; を除いて LIMIT を付与
  local base = trimmed:match("^(.-)%s*;%s*$") or trimmed
  return base .. "\nLIMIT " .. limit .. ";", true
end

function M.run_query(layout_state, config)
  local cursor = vim.api.nvim_win_get_cursor(layout_state.editor_win)
  local query = M.get_query_at_cursor(layout_state.editor_buf, cursor[1])
  if query == "" then
    vim.notify("[nvim-claude-query] No query to run", vim.log.levels.WARN)
    return
  end

  local default_limit = config.default_limit
  if default_limit == nil then default_limit = 100 end
  local auto_limited
  query, auto_limited = apply_default_limit(query, default_limit)
  layout_state.auto_limit_applied = auto_limited
  layout_state.auto_limit_value   = default_limit

  local db = require("nvim-claude-query.db")
  local conn = config.default_connection
  if not conn then
    require("nvim-claude-query.ui.results").show_error(layout_state, "No connection configured.\nCall setup() with connections config.")
    return
  end

  -- readonly 接続への書き込みクエリをブロック
  local conn_config = require("nvim-claude-query.connections").get(conn)
  if conn_config and conn_config.readonly and is_write_query(query) then
    require("nvim-claude-query.ui.results").show_readonly_error(layout_state, conn)
    return
  end

  require("nvim-claude-query.ui.results").show_loading(layout_state)

  local start_time = vim.uv and vim.uv.now() or vim.loop.now()

  db.execute(conn, query, function(result, err)
    local elapsed = (vim.uv and vim.uv.now() or vim.loop.now()) - start_time
    if err then
      layout_state.last_error = err
      layout_state.last_query = query
      require("nvim-claude-query.ui.results").show_error(layout_state, err)
    else
      layout_state.last_error  = nil
      layout_state.last_query  = query
      layout_state.last_result = result
      require("nvim-claude-query.ui.results").show_results(layout_state, result, elapsed)
      -- 実行成功時に履歴保存
      require("nvim-claude-query.history").save(query, conn, result and #result.rows or 0, elapsed)
    end
  end)
end

return M
