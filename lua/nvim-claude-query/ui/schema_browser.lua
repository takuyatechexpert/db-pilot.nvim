local M = {}

local current_state = {}
local current_config = {}

local schema_data = {
  tables = {},
  current_connection = nil,
}

function M.setup(layout_state, config)
  current_state = layout_state
  current_config = config

  local buf = layout_state.schema_buf
  local win = layout_state.schema_win

  vim.bo[buf].modifiable = false
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].filetype = "nvim-claude-query-schema"
  vim.bo[buf].swapfile = false

  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = true
  vim.wo[win].signcolumn = "no"
  vim.wo[win].winfixwidth = true

  local opts = { noremap = true, silent = true, buffer = buf }
  vim.keymap.set("n", "<CR>", M.toggle_table, opts)
  vim.keymap.set("n", "yy", M.yank_table_name, opts)
  vim.keymap.set("n", "<C-c>", M.switch_connection, opts)
  vim.keymap.set("n", "q", function() require("nvim-claude-query.ui.layout").close() end, opts)
  vim.keymap.set("n", "<Tab>", function() require("nvim-claude-query.ui.layout").next_panel() end, opts)
  vim.keymap.set("n", "?", function() require("nvim-claude-query.ui.help").show() end, opts)

  M.render()

  -- auto_connect = true のときのみ自動接続（デフォルトは false = 起動時選択フロー）
  if config.auto_connect == true and config.default_connection then
    M.load_schema(config.default_connection)
  end
end

function M.render()
  local buf = current_state.schema_buf
  if not buf or not vim.api.nvim_buf_is_valid(buf) then return end

  local lines = {}
  table.insert(lines, " Schema Browser")
  table.insert(lines, " " .. string.rep("─", 26))
  local conn_name  = schema_data.current_connection or "No connection"
  local conn_info  = require("nvim-claude-query.connections").get(conn_name)
  local ro_badge   = (conn_info and conn_info.readonly) and " [RO]" or ""
  local label      = conn_info and conn_info.label
  local lbl_badge  = label and (" [" .. label:upper() .. "]") or ""
  table.insert(lines, lbl_badge .. " " .. conn_name .. ro_badge)
  table.insert(lines, "")
  table.insert(lines, " Tables")

  if #schema_data.tables == 0 then
    table.insert(lines, "  (no tables)")
  else
    for _, tbl in ipairs(schema_data.tables) do
      if tbl.expanded then
        table.insert(lines, "  ▼ " .. tbl.name)
        for _, col in ipairs(tbl.columns or {}) do
          table.insert(lines, "    " .. col.name .. ": " .. col.type)
        end
      else
        table.insert(lines, "  ▶ " .. tbl.name)
      end
    end
  end

  table.insert(lines, "")
  table.insert(lines, " " .. string.rep("─", 26))
  table.insert(lines, " <CR> expand  yy yank  <Tab> next")

  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false

  -- Apply highlights
  local hl = require("nvim-claude-query.highlight")
  local ns = hl.get_ns()
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local conn_name2 = schema_data.current_connection
  local conn_info2 = conn_name2 and require("nvim-claude-query.connections").get(conn_name2)
  local conn_hl    = hl.label_hl(conn_info2 and conn_info2.label)

  for i, line in ipairs(lines) do
    local ln = i - 1
    if line:match("^ Schema Browser") then
      hl.apply(buf, ns, conn_hl, ln, 0, -1)
    elseif line:match("^ Tables") then
      hl.apply(buf, ns, "NvimClaudeQueryHeader", ln, 0, -1)
    elseif line:match("%] ") and i == 3 then
      hl.apply(buf, ns, conn_hl, ln, 0, -1)
    elseif line:match("  [▶▼]") then
      hl.apply(buf, ns, "NvimClaudeQueryTable", ln, 0, -1)
    elseif line:match("^    ") and not line:match("^ Tables") then
      hl.apply(buf, ns, "NvimClaudeQueryColumn", ln, 0, -1)
    end
  end
end

function M.load_schema(connection_name)
  schema_data.current_connection = connection_name
  local db = require("nvim-claude-query.db")
  db.get_tables(connection_name, function(tables)
    schema_data.tables = tables
    M.render()
  end)
end

function M.toggle_table()
  local cursor = vim.api.nvim_win_get_cursor(current_state.schema_win)
  local line = vim.api.nvim_buf_get_lines(current_state.schema_buf, cursor[1] - 1, cursor[1], false)[1] or ""
  local tbl_name = line:match("[▶▼] (.+)")

  for _, tbl in ipairs(schema_data.tables) do
    if tbl_name == tbl.name then
      if tbl.expanded then
        tbl.expanded = false
        M.render()
      else
        if tbl.columns then
          tbl.expanded = true
          M.render()
        else
          local db = require("nvim-claude-query.db")
          db.get_columns(schema_data.current_connection, tbl.name, function(columns)
            tbl.columns = columns
            tbl.expanded = true
            M.render()
          end)
        end
      end
      break
    end
  end
end

function M.yank_table_name()
  local cursor = vim.api.nvim_win_get_cursor(current_state.schema_win)
  local line = vim.api.nvim_buf_get_lines(current_state.schema_buf, cursor[1] - 1, cursor[1], false)[1] or ""
  local name = line:match("[▶▼] (%S+)")
  if name then
    vim.fn.setreg('"', name)
    vim.fn.setreg("+", name)
    vim.notify("[nvim-claude-query] Yanked: " .. name)
  end
end

function M.switch_connection()
  local conns = require("nvim-claude-query.connections").load()
  if #conns == 0 then
    vim.notify("[nvim-claude-query] ~/.config/nvim-claude-query/connections.yml に接続が設定されていません", vim.log.levels.WARN)
    return
  end

  -- 表示ラベルを作成（アクティブな接続に ● を付ける）
  local items = {}
  for _, conn in ipairs(conns) do
    local marker  = conn.name == schema_data.current_connection and "● " or "  "
    local kind    = conn.ssm and "[SSM]" or (conn.ssh and "[SSH]" or "[direct]")
    if conn.readonly then kind = kind .. " [RO]" end
    local lbl     = conn.label and ("[" .. conn.label:upper() .. "] ") or ""
    table.insert(items, string.format("%s%s%s  %s  %s:%s", marker, lbl, conn.name, kind, conn.host or "", conn.database or ""))
  end

  -- fzf-lua があれば使う、なければ vim.ui.select にフォールバック
  local ok_fzf, fzf = pcall(require, "fzf-lua")
  local function on_select(selected_label)
    if not selected_label then return end
    -- 先頭 2文字(● or 空白)を除き、任意の [LABEL] バッジを読み飛ばして name を取得
    local name = selected_label:match("^..[%[%u+%]%s]*(.-)  ")
                 or selected_label:match("^..(.-)  ")
    if name then
      -- アダプターキャッシュをリセットして再接続
      require("nvim-claude-query.db").set_config(current_config)
      -- スキーマをリロード
      schema_data.tables = {}
      M.load_schema(name)
      vim.notify("[nvim-claude-query] 接続切り替え: " .. name, vim.log.levels.INFO)
    end
  end

  if ok_fzf then
    fzf.fzf_exec(items, {
      prompt   = "接続を選択> ",
      previewer = false,
      actions  = { ["default"] = function(sel) on_select(sel and sel[1]) end },
    })
  else
    vim.ui.select(items, { prompt = "接続を選択:" }, on_select)
  end
end

-- 起動時に接続先を選択するフロー（auto_connect = false のときに layout.lua から呼ばれる）
function M.prompt_connection(config)
  local conns = require("nvim-claude-query.connections").load()
  if #conns == 0 then return end  -- 接続なしはそのまま起動

  local items = {}
  for _, conn in ipairs(conns) do
    local kind = conn.ssm and "[SSM]" or (conn.ssh and "[SSH]" or "[direct]")
    if conn.readonly then kind = kind .. " [RO]" end
    local lbl   = conn.label and ("[" .. conn.label:upper() .. "] ") or ""
    local entry = string.format("%s%s  %s  %s:%s", lbl, conn.name, kind, conn.host or "", conn.database or "")
    table.insert(items, entry)
  end

  local function on_select(selected_label)
    if not selected_label then return end  -- キャンセル時はそのまま（エラーなし）
    -- 任意の [LABEL] バッジを読み飛ばして name を取得
    local name = selected_label:match("^%[%u+%]%s(.-)  ")
                 or selected_label:match("^(.-)  ")
    if name then
      config.default_connection = name
      require("nvim-claude-query.db").set_config(config)
      schema_data.tables = {}
      M.load_schema(name)
    end
  end

  local ok_fzf, fzf = pcall(require, "fzf-lua")
  if ok_fzf then
    fzf.fzf_exec(items, {
      prompt    = "接続を選択> ",
      previewer = false,
      actions   = { ["default"] = function(sel) on_select(sel and sel[1]) end },
    })
  else
    vim.ui.select(items, { prompt = "接続を選択:" }, on_select)
  end
end

function M.get_schema_text()
  local lines = {}
  for _, tbl in ipairs(schema_data.tables) do
    local col_parts = {}
    if tbl.columns then
      for _, col in ipairs(tbl.columns) do
        table.insert(col_parts, col.name .. " " .. col.type)
      end
      table.insert(lines, tbl.name .. " (" .. table.concat(col_parts, ", ") .. ")")
    else
      table.insert(lines, tbl.name)
    end
  end
  return table.concat(lines, "\n")
end

return M
