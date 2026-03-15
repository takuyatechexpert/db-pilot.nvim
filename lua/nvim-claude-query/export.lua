local M = {}

-- CSV エスケープ（RFC 4180 準拠）
local function csv_escape(val)
  local s = tostring(val or "")
  if s:find('[,"\n\r]') then
    return '"' .. s:gsub('"', '""') .. '"'
  end
  return s
end

function M.to_csv(result)
  local lines = {}
  -- ヘッダー行
  local header_parts = {}
  for _, h in ipairs(result.headers) do
    table.insert(header_parts, csv_escape(h))
  end
  table.insert(lines, table.concat(header_parts, ","))
  -- データ行
  for _, row in ipairs(result.rows) do
    local row_parts = {}
    for _, val in ipairs(row) do
      table.insert(row_parts, csv_escape(val))
    end
    table.insert(lines, table.concat(row_parts, ","))
  end
  return table.concat(lines, "\n")
end

function M.to_json(result)
  local rows_json = {}
  for _, row in ipairs(result.rows) do
    local obj_parts = {}
    for i, h in ipairs(result.headers) do
      local key   = '"' .. tostring(h):gsub('"', '\\"') .. '"'
      local val   = row[i]
      local jval
      if val == nil or tostring(val) == "NULL" then
        jval = "null"
      elseif tonumber(val) ~= nil then
        jval = tostring(val)
      elseif tostring(val) == "t" or tostring(val) == "f" then
        -- PostgreSQL boolean
        jval = (tostring(val) == "t") and "true" or "false"
      else
        jval = '"' .. tostring(val):gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n') .. '"'
      end
      table.insert(obj_parts, "  " .. key .. ": " .. jval)
    end
    table.insert(rows_json, "{\n" .. table.concat(obj_parts, ",\n") .. "\n}")
  end
  return "[\n" .. table.concat(rows_json, ",\n") .. "\n]"
end

function M.write_file(filepath, content)
  local path = vim.fn.expand(filepath)
  local f, err = io.open(path, "w")
  if not f then
    return false, err
  end
  f:write(content)
  f:close()
  return true, nil
end

-- エクスポートピッカーを表示して書き出す
function M.prompt_export(layout_state)
  local result = layout_state.last_result
  if not result or not result.rows or #result.rows == 0 then
    vim.notify("[nvim-claude-query] エクスポートする結果がありません", vim.log.levels.WARN)
    return
  end

  local formats = { "CSV", "JSON" }
  vim.ui.select(formats, { prompt = "エクスポート形式を選択:" }, function(fmt)
    if not fmt then return end

    local ext     = fmt == "CSV" and ".csv" or ".json"
    local default = vim.fn.expand("~/Downloads/query_result" .. ext)

    vim.ui.input({ prompt = "保存先ファイルパス: ", default = default }, function(filepath)
      if not filepath or filepath == "" then return end

      local content
      if fmt == "CSV" then
        content = M.to_csv(result)
      else
        content = M.to_json(result)
      end

      local ok, err = M.write_file(filepath, content)
      if ok then
        vim.notify(
          string.format("[nvim-claude-query] %s に保存しました (%d rows)", vim.fn.expand(filepath), #result.rows),
          vim.log.levels.INFO
        )
      else
        vim.notify("[nvim-claude-query] 保存失敗: " .. tostring(err), vim.log.levels.ERROR)
      end
    end)
  end)
end

return M
