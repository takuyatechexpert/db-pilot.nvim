local M = {}

local adapters = {}
local plugin_config = {}

function M.set_config(cfg)
  plugin_config = cfg
  adapters = {}  -- reset on config change
end

local function resolve_conn_config(connection_name)
  local conn_config = require("nvim-claude-query.connections").get(connection_name)
  if not conn_config then
    for _, conn in ipairs(plugin_config.connections or {}) do
      if conn.name == connection_name then
        conn_config = conn
        break
      end
    end
  end
  return conn_config
end

local function build_adapter(conn_config)
  local adapter, ok, err
  if conn_config.adapter == "postgres" then
    ok, adapter = pcall(require, "nvim-claude-query.db.postgres")
    if ok then adapter = adapter.new(conn_config) end
  elseif conn_config.adapter == "mysql" then
    ok, adapter = pcall(require, "nvim-claude-query.db.mysql")
    if ok then adapter = adapter.new(conn_config) end
  elseif conn_config.adapter == "sqlite" then
    ok, adapter = pcall(require, "nvim-claude-query.db.sqlite")
    if ok then adapter = adapter.new(conn_config) end
  else
    return nil, "Unknown adapter: " .. tostring(conn_config.adapter)
  end
  if not ok then
    return nil, "Failed to load adapter: " .. tostring(adapter)
  end
  return adapter, nil
end

-- アダプターを取得する（SSH 接続は非同期でトンネルを起動）
local function get_adapter(connection_name, callback)
  local conn_config = resolve_conn_config(connection_name)

  -- SSH接続でトンネルが死んでいたらキャッシュを無効化
  if adapters[connection_name] and conn_config and conn_config.ssh then
    if not require("nvim-claude-query.ssh").is_active(connection_name) then
      adapters[connection_name] = nil
    end
  end

  if adapters[connection_name] then
    callback(adapters[connection_name], nil)
    return
  end
  if not conn_config then
    callback(nil, "Connection not found: " .. connection_name .. "\n~/.config/nvim-claude-query/connections に追加してください")
    return
  end

  local function finalize()
    local adapter, err = build_adapter(conn_config)
    if not adapter then
      callback(nil, err)
      return
    end
    adapters[connection_name] = adapter
    callback(adapter, nil)
  end

  -- SSH 接続の場合はトンネルを起動してから接続
  if conn_config.ssh then
    require("nvim-claude-query.ssh").start(conn_config, function(err)
      if err then
        callback(nil, "SSH トンネルエラー: " .. err)
        return
      end
      finalize()
    end)
  else
    finalize()
  end
end

function M.execute(connection_name, query, callback)
  get_adapter(connection_name, function(adapter, err)
    if not adapter then
      vim.schedule(function() callback(nil, err) end)
      return
    end
    adapter:execute(query, callback)
  end)
end

function M.get_tables(connection_name, callback)
  get_adapter(connection_name, function(adapter, err)
    if not adapter then
      vim.notify("[nvim-claude-query] " .. (err or "no adapter"), vim.log.levels.WARN)
      vim.schedule(function() callback({}) end)
      return
    end
    adapter:get_tables(callback)
  end)
end

function M.get_columns(connection_name, table_name, callback)
  get_adapter(connection_name, function(adapter, err)
    if not adapter then
      vim.schedule(function() callback({}) end)
      return
    end
    adapter:get_columns(table_name, callback)
  end)
end

return M
