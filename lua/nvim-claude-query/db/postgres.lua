local M = {}

function M.new(config)
  local self = setmetatable({}, { __index = M })
  self.config = config
  return self
end

function M:build_cmd(query)
  local cmd = { "psql" }

  if self.config.url then
    table.insert(cmd, self.config.url)
  else
    if self.config.host then
      vim.list_extend(cmd, { "-h", self.config.host })
    end
    if self.config.port then
      vim.list_extend(cmd, { "-p", tostring(self.config.port) })
    end
    if self.config.user then
      vim.list_extend(cmd, { "-U", self.config.user })
    end
    if self.config.database then
      vim.list_extend(cmd, { "-d", self.config.database })
    end
  end

  vim.list_extend(cmd, { "--csv", "--no-psqlrc", "-c", query })
  return cmd
end

function M:resolve_password()
  local pw = self.config.password

  -- "prompt" → 起動時にユーザー入力
  if pw == "prompt" then
    if not self._prompted_password then
      self._prompted_password = vim.fn.inputsecret("[nvim-claude-query] Password for " .. (self.config.name or "db") .. ": ")
    end
    return self._prompted_password
  end

  -- env フィールド → 環境変数から取得
  if self.config.env then
    local from_env = os.getenv(self.config.env)
    if from_env and from_env ~= "" then return from_env end
  end

  -- password フィールドが文字列なら直接使用（非推奨）
  if type(pw) == "string" and pw ~= "" then return pw end

  -- nil / 未設定 → .pgpass に委ねる（PGPASSWORD をセットしない）
  return nil
end

function M:build_env()
  local pw = self:resolve_password()
  if pw then
    return { PGPASSWORD = pw }
  end
  return nil
end

local function parse_csv_line(line)
  local fields = {}
  local in_quotes = false
  local current = ""
  for i = 1, #line do
    local c = line:sub(i, i)
    if c == '"' then
      in_quotes = not in_quotes
    elseif c == "," and not in_quotes then
      table.insert(fields, current)
      current = ""
    else
      current = current .. c
    end
  end
  table.insert(fields, current)
  return fields
end

function M:parse_output(output)
  local lines = vim.split(output, "\n", { plain = true })
  if #lines == 0 or (lines[1] or "") == "" then
    return { headers = {}, rows = {} }
  end

  local headers = parse_csv_line(lines[1])
  local rows = {}
  for i = 2, #lines do
    local line = lines[i]
    if line and line ~= "" then
      table.insert(rows, parse_csv_line(line))
    end
  end
  return { headers = headers, rows = rows }
end

function M:execute(query, callback)
  local cmd = self:build_cmd(query)
  local env = self:build_env()
  local stdout_chunks = {}
  local stderr_chunks = {}

  vim.fn.jobstart(cmd, {
    env = env,
    stdout_buffered = true,
    stderr_buffered = true,
    on_stdout = function(_, data)
      if data then
        for _, chunk in ipairs(data) do
          table.insert(stdout_chunks, chunk)
        end
      end
    end,
    on_stderr = function(_, data)
      if data then
        for _, chunk in ipairs(data) do
          if chunk ~= "" then
            table.insert(stderr_chunks, chunk)
          end
        end
      end
    end,
    on_exit = function(_, code)
      if code ~= 0 then
        local err = table.concat(stderr_chunks, "\n"):match("^%s*(.-)%s*$")
        vim.schedule(function() callback(nil, err ~= "" and err or "psql exited with code " .. code) end)
      else
        local output = table.concat(stdout_chunks, "\n")
        local result = self:parse_output(output)
        vim.schedule(function() callback(result, nil) end)
      end
    end,
  })
end

function M:get_tables(callback)
  local query = "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name;"
  self:execute(query, function(result, err)
    if err or not result then
      vim.notify("[nvim-claude-query] get_tables error: " .. tostring(err), vim.log.levels.ERROR)
      callback({})
      return
    end
    local tables = {}
    for _, row in ipairs(result.rows) do
      if row[1] and row[1] ~= "table_name" then
        table.insert(tables, { name = row[1], expanded = false, columns = nil })
      end
    end
    callback(tables)
  end)
end

function M:get_columns(table_name, callback)
  local safe_name = table_name:gsub("'", "''")
  local query = string.format(
    "SELECT column_name, data_type FROM information_schema.columns WHERE table_schema = 'public' AND table_name = '%s' ORDER BY ordinal_position;",
    safe_name
  )
  self:execute(query, function(result, err)
    if err or not result then
      callback({})
      return
    end
    local columns = {}
    for _, row in ipairs(result.rows) do
      if row[1] and row[1] ~= "column_name" then
        table.insert(columns, { name = row[1], type = row[2] or "unknown" })
      end
    end
    callback(columns)
  end)
end

return M
