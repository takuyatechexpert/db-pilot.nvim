local M = {}

local connections_file = vim.fn.expand("~/.config/nvim-claude-query/connections.yml")

-- 簡易 YAML パーサー（フラットなリスト形式のみ対応）
local function parse_yaml(filepath)
  local items = {}
  local current = nil

  for line in io.lines(filepath) do
    -- コメント・空行をスキップ
    if line:match("^%s*#") or line:match("^%s*$") then
      goto continue
    end

    -- リスト項目の開始: "- key: value"
    local list_key, list_val = line:match("^%- (%S+):%s*(.*)")
    if list_key then
      current = {}
      table.insert(items, current)
      list_val = vim.trim(list_val)
      list_val = list_val:match('^"(.*)"$') or list_val:match("^'(.*)'$") or list_val
      if list_val ~= "" then
        current[list_key] = list_val
      end
      goto continue
    end

    -- プロパティ: "  key: value"
    local key, val = line:match("^%s+(%S+):%s*(.*)")
    if key and current then
      val = vim.trim(val)
      -- 前後のクォートを除去（"value" または 'value'）
      val = val:match('^"(.*)"$') or val:match("^'(.*)'$") or val
      if val ~= "" then
        current[key] = val
      end
    end

    ::continue::
  end

  return items
end

local function to_number(val, default)
  return tonumber(val) or default
end

function M.load()
  if vim.fn.filereadable(connections_file) == 0 then
    return {}
  end

  local items = parse_yaml(connections_file)
  local connections = {}

  for _, item in ipairs(items) do
    local conn_type = item.type or "direct"
    local conn = {
      name    = item.name,
      adapter = "postgres",
    }

    if conn_type == "ssm" then
      conn.ssh            = true
      conn.ssm            = true
      conn.instance_id    = item.instance_id
      conn.ssh_user       = item.ssh_user
      conn.ssh_key        = vim.fn.expand(item.ssh_key or "")
      conn.aws_profile    = item.aws_profile
      conn.remote_db_host = item.remote_db_host
      conn.remote_db_port = to_number(item.remote_db_port, 5432)
      conn.database       = item.database
      conn.user           = item.user
      conn.local_port     = to_number(item.local_port, 15432)
      conn.host           = "127.0.0.1"
      conn.port           = conn.local_port
      conn.password       = item.password
    elseif conn_type == "ssh" then
      conn.ssh            = true
      conn.ssm            = false
      conn.ssh_host       = item.ssh_host
      conn.ssh_user       = item.ssh_user
      conn.remote_db_host = item.remote_db_host
      conn.remote_db_port = to_number(item.remote_db_port, 5432)
      conn.database       = item.database
      conn.user           = item.user
      conn.local_port     = to_number(item.local_port, 15432)
      conn.host           = "127.0.0.1"
      conn.port           = conn.local_port
      conn.password       = item.password
    else
      conn.ssh      = false
      conn.host     = item.host
      conn.port     = to_number(item.port, 5432)
      conn.database = item.database
      conn.user     = item.user
      conn.password = item.password
    end

    -- readonly: true の場合は SELECT 系のみ許可
    conn.readonly = (item.readonly == "true")
    -- 環境ラベル: local / dev / stg / prd
    conn.label = item.label

    table.insert(connections, conn)
  end

  return connections
end

-- 名前で1件取得
function M.get(name)
  for _, conn in ipairs(M.load()) do
    if conn.name == name then return conn end
  end
  return nil
end

-- connections ファイルのパスを返す
function M.file_path()
  return connections_file
end

return M
