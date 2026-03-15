local M = {}

local function has_claudecode()
  local ok = pcall(require, "claudecode")
  if ok then return true end
  return vim.fn.exists(":ClaudeCode") == 2
end

local function get_schema_context()
  local ok, schema = pcall(require, "nvim-claude-query.ui.schema_browser")
  if ok then
    local text = schema.get_schema_text()
    if text and text ~= "" then return text end
  end
  return nil
end

-- Claude Code の terminal window を探してフォーカス
-- "claude" にマッチするターミナルのみ（フォールバックなし）
local function focus_claude_input()
  vim.defer_fn(function()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype == "terminal" then
        if vim.api.nvim_buf_get_name(buf):lower():match("claude") then
          vim.api.nvim_set_current_win(win)
          vim.cmd("startinsert")
          return
        end
      end
    end
  end, 400)
end

-- スキーマ + session.sql をコンテキストに追加して Claude Code を開く
function M.toggle(layout_state, config)
  if not has_claudecode() then
    vim.notify("[nvim-claude-query] claudecode.nvim が見つかりません。", vim.log.levels.WARN)
    return
  end

  -- 1. ClaudeCode を開く（まず確実に開く）
  local ok, err = pcall(vim.cmd, "ClaudeCode")
  if not ok then
    vim.notify("[nvim-claude-query] ClaudeCode の起動に失敗: " .. tostring(err), vim.log.levels.ERROR)
    return
  end

  -- 2. スキーマ情報をコンテキストに追加
  local tmp_files = {}
  local schema_text = get_schema_context()
  if schema_text then
    local schema_file = vim.fn.tempname() .. "_nvim_claude_query_schema.sql"
    local f = io.open(schema_file, "w")
    if f then
      f:write("-- Database Schema\n" .. schema_text)
      f:close()
      table.insert(tmp_files, schema_file)
      pcall(vim.cmd, "ClaudeCodeAdd " .. vim.fn.fnameescape(schema_file))
    end
  end

  -- 3. session.sql をコンテキストに追加
  local ls = require("nvim-claude-query.ui.layout").get_state()
  if ls.session_file and vim.fn.filereadable(ls.session_file) == 1 then
    if layout_state and layout_state.editor_buf and vim.api.nvim_buf_is_valid(layout_state.editor_buf) then
      pcall(vim.api.nvim_buf_call, layout_state.editor_buf, function()
        vim.cmd("silent! noautocmd write")
      end)
    end
    pcall(vim.cmd, "ClaudeCodeAdd " .. vim.fn.fnameescape(ls.session_file))
  end

  -- 4. Claude Code 入力欄にフォーカス
  focus_claude_input()

  -- 5. 一時ファイルを後で削除
  vim.defer_fn(function()
    for _, f in ipairs(tmp_files) do pcall(os.remove, f) end
  end, 30000)
end

return M
