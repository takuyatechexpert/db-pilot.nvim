local M = {}

local history_dir = vim.fn.stdpath("data") .. "/nvim-claude-query"
local history_file = history_dir .. "/history.ndjson"

local function ensure_dir()
  if vim.fn.isdirectory(history_dir) == 0 then
    vim.fn.mkdir(history_dir, "p")
  end
end

-- クエリを履歴に保存
function M.save(query, connection, rows, elapsed_ms)
  ensure_dir()
  local entry = vim.json.encode({
    id = tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999)),
    query = query,
    connection = connection or "unknown",
    executed_at = os.date("!%Y-%m-%dT%H:%M:%SZ"),
    rows = rows or 0,
    elapsed_ms = elapsed_ms or 0,
  })
  local f = io.open(history_file, "a")
  if f then
    f:write(entry .. "\n")
    f:close()
  end
end

-- 履歴を新しい順で読み込む（最大 limit 件）
function M.load(limit)
  limit = limit or 200
  if vim.fn.filereadable(history_file) == 0 then return {} end

  local entries = {}
  for line in io.lines(history_file) do
    if line ~= "" then
      local ok, entry = pcall(vim.json.decode, line)
      if ok then table.insert(entries, entry) end
    end
  end

  -- 新しい順に並び替えて limit 件返す
  local result = {}
  for i = #entries, math.max(1, #entries - limit + 1), -1 do
    table.insert(result, entries[i])
  end
  return result
end

-- fzf-lua で履歴を表示し、選択したクエリをエディタに挿入
function M.show_picker(layout_state)
  local ok_fzf, fzf = pcall(require, "fzf-lua")
  if not ok_fzf then
    vim.notify("[nvim-claude-query] fzf-lua が必要です", vim.log.levels.WARN)
    return
  end

  local entries = M.load(200)
  if #entries == 0 then
    vim.notify("[nvim-claude-query] 履歴がありません", vim.log.levels.INFO)
    return
  end

  -- 表示用のラベルを作成
  local items = {}
  local item_map = {}
  for _, entry in ipairs(entries) do
    local first_line = entry.query:match("([^\n]+)") or entry.query
    local label = string.format(
      "[%s] %s  (%d rows, %dms)",
      entry.executed_at:sub(1, 16):gsub("T", " "),
      first_line:sub(1, 60),
      entry.rows,
      entry.elapsed_ms
    )
    table.insert(items, label)
    item_map[label] = entry.query
  end

  fzf.fzf_exec(items, {
    prompt = "Query History> ",
    previewer = false,
    actions = {
      ["default"] = function(selected)
        if not selected or not selected[1] then return end
        local query = item_map[selected[1]]
        if query then
          vim.schedule(function()
            vim.api.nvim_buf_set_lines(layout_state.editor_buf, 0, -1, false, vim.split(query, "\n"))
            vim.api.nvim_set_current_win(layout_state.editor_win)
          end)
        end
      end,
    },
  })
end

return M
