local M = {}

function M.setup(layout_state, config)
  local buf = layout_state.results_buf
  local win = layout_state.results_win

  vim.bo[buf].modifiable = false
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].filetype = "nvim-claude-query-results"
  vim.bo[buf].swapfile = false

  vim.wo[win].number = false
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = true
  vim.wo[win].signcolumn = "no"

  local opts = { noremap = true, silent = true, buffer = buf }
  vim.keymap.set("n", "q", function() require("nvim-claude-query.ui.layout").close() end, opts)
  vim.keymap.set("n", "<Tab>", function() require("nvim-claude-query.ui.layout").next_panel() end, opts)
  vim.keymap.set("n", "<leader>qx", function() require("nvim-claude-query.export").prompt_export(layout_state) end, opts)
  vim.keymap.set("n", "?", function() require("nvim-claude-query.ui.help").show() end, opts)

  M._set_lines(buf, { " Results will appear here. Press <CR> in editor to run query." })
end

function M._set_lines(buf, lines)
  if not buf or not vim.api.nvim_buf_is_valid(buf) then return end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

function M.show_loading(layout_state)
  M._set_lines(layout_state.results_buf, { " Running query..." })
end

function M.show_error(layout_state, err)
  local lines = { " ERROR:" }
  for _, line in ipairs(vim.split(tostring(err), "\n")) do
    table.insert(lines, "   " .. line)
  end
  table.insert(lines, "")
  table.insert(lines, " <leader>qf to fix with Claude")
  M._set_lines(layout_state.results_buf, lines)
  local hl = require("nvim-claude-query.highlight")
  local ns = hl.get_ns()
  local buf = layout_state.results_buf
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  hl.apply(buf, ns, "NvimClaudeQueryError", 0, 0, -1)
  for i = 1, #lines - 2 do
    hl.apply(buf, ns, "NvimClaudeQueryError", i, 0, -1)
  end
  hl.apply(buf, ns, "NvimClaudeQueryInfo", #lines - 1, 0, -1)
  vim.api.nvim_set_current_win(layout_state.results_win)
end

function M.show_readonly_error(layout_state, conn_name)
  local lines = {
    " [readonly] この接続は読み取り専用です。",
    "",
    " INSERT / UPDATE / DELETE 等の書き込みクエリは実行できません。",
    " 接続を変更するには <C-c> を使用してください。",
    "",
    string.format(" 接続: %s", conn_name or ""),
  }
  M._set_lines(layout_state.results_buf, lines)
  local hl = require("nvim-claude-query.highlight")
  local ns = hl.get_ns()
  local buf = layout_state.results_buf
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  hl.apply(buf, ns, "NvimClaudeQueryError", 0, 0, -1)
  hl.apply(buf, ns, "NvimClaudeQueryError", 2, 0, -1)
  hl.apply(buf, ns, "NvimClaudeQueryInfo",  3, 0, -1)
  hl.apply(buf, ns, "NvimClaudeQueryInfo",  5, 0, -1)
  vim.api.nvim_set_current_win(layout_state.results_win)
end

function M.show_results(layout_state, result, elapsed_ms)
  if not result or not result.rows then
    M._set_lines(layout_state.results_buf, { " (no result)" })
    return
  end

  if #result.rows == 0 then
    M._set_lines(layout_state.results_buf, {
      string.format(" (0 rows) [%dms]", elapsed_ms or 0)
    })
    return
  end

  local headers = result.headers
  local rows = result.rows

  -- Calculate column widths (use display width for multibyte/CJK support)
  local function display_width(s)
    return vim.fn.strdisplaywidth(tostring(s))
  end

  local col_widths = {}
  for i, h in ipairs(headers) do
    col_widths[i] = display_width(h)
  end
  for _, row in ipairs(rows) do
    for i, val in ipairs(row) do
      local len = display_width(val or "NULL")
      if not col_widths[i] or len > col_widths[i] then
        col_widths[i] = len
      end
    end
  end

  local function pad(s, w)
    s = tostring(s or "NULL")
    return s .. string.rep(" ", math.max(0, w - display_width(s)))
  end

  local lines = {}

  -- Header
  local header_parts = {}
  for i, h in ipairs(headers) do
    table.insert(header_parts, pad(h, col_widths[i]))
  end
  table.insert(lines, " " .. table.concat(header_parts, " │ "))

  -- Separator (─ is a single display-width char, repeat by col_widths)
  local sep_parts = {}
  for i = 1, #headers do
    table.insert(sep_parts, ("─"):rep(col_widths[i]))
  end
  table.insert(lines, " " .. table.concat(sep_parts, "─┼─"))

  -- Rows (limit to 500)
  local display_limit = math.min(#rows, 500)
  for ri = 1, display_limit do
    local row = rows[ri]
    local row_parts = {}
    for i, val in ipairs(row) do
      table.insert(row_parts, pad(val, col_widths[i]))
    end
    table.insert(lines, " " .. table.concat(row_parts, " │ "))
  end

  -- Footer
  table.insert(lines, "")
  local footer
  if #rows > display_limit then
    footer = string.format(" (showing %d of %d rows) [%dms]", display_limit, #rows, elapsed_ms or 0)
  else
    footer = string.format(" (%d rows) [%dms]", #rows, elapsed_ms or 0)
  end
  if layout_state.auto_limit_applied then
    footer = footer .. string.format(" [LIMIT %d auto]", layout_state.auto_limit_value or 100)
  end
  table.insert(lines, footer)

  M._set_lines(layout_state.results_buf, lines)

  -- Apply header highlight
  local hl = require("nvim-claude-query.highlight")
  local ns = hl.get_ns()
  local buf = layout_state.results_buf
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  -- line 0 = header (1-indexed in display, 0-indexed in API)
  hl.apply(buf, ns, "NvimClaudeQueryResultHdr", 0, 0, -1)
  -- line 1 = separator
  hl.apply(buf, ns, "NvimClaudeQuerySeparator", 1, 0, -1)
  -- footer lines
  local footer_line = #lines - 1
  hl.apply(buf, ns, "NvimClaudeQueryInfo", footer_line, 0, -1)
end

return M
