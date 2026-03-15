local M = {}

-- アクティブなトンネル: name -> job_id
local active_tunnels = {}

-- SSH トンネルを開始し、準備できたら callback(nil) を呼ぶ
-- エラー時は callback(err_message) を呼ぶ
function M.start(conn, callback)
  -- 既存トンネルが生きていれば再利用
  if M.is_active(conn.name) then
    callback(nil)
    return
  end

  local tunnel_spec = string.format("%d:%s:%d", conn.local_port, conn.remote_db_host, conn.remote_db_port)
  local cmd
  local log_target

  if conn.ssm then
    -- AWS SSM Session Manager 経由
    local proxy_cmd = string.format(
      "sh -c \"aws ssm start-session --profile %s --target %%h --document-name AWS-StartSSHSession --parameters 'portNumber=%%p'\"",
      conn.aws_profile
    )
    cmd = {
      "ssh",
      "-i", conn.ssh_key,
      "-L", tunnel_spec,
      "-N",
      "-o", "StrictHostKeyChecking=no",
      "-o", "ExitOnForwardFailure=yes",
      "-o", "ServerAliveInterval=15",
      "-o", "ProxyCommand=" .. proxy_cmd,
      conn.ssh_user .. "@" .. conn.instance_id,
    }
    log_target = string.format("%s (SSM: %s)", conn.name, conn.instance_id)
  else
    -- 通常 SSH トンネル
    cmd = {
      "ssh",
      "-L", tunnel_spec,
      "-N",
      "-o", "StrictHostKeyChecking=no",
      "-o", "ExitOnForwardFailure=yes",
      "-o", "ServerAliveInterval=15",
      conn.ssh_user .. "@" .. conn.ssh_host,
    }
    log_target = conn.ssh_host
  end

  vim.notify(string.format("[nvim-claude-query] SSH トンネル起動中: %s → localhost:%d", log_target, conn.local_port), vim.log.levels.INFO)

  local job_id = vim.fn.jobstart(cmd, {
    on_exit = function(_, code)
      active_tunnels[conn.name] = nil
      if code ~= 0 then
        vim.notify(string.format("[nvim-claude-query] SSH トンネル切断: %s (code: %d)", conn.name, code), vim.log.levels.WARN)
      end
    end,
  })

  if job_id <= 0 then
    callback("SSH コマンドの起動に失敗しました")
    return
  end

  active_tunnels[conn.name] = job_id

  -- ポートが開くまで最大5秒待機（500ms × 10回）
  local attempts = 0
  local function check_port()
    attempts = attempts + 1
    local ok = vim.fn.system(string.format("nc -z 127.0.0.1 %d 2>/dev/null; echo $?", conn.local_port))
    if vim.trim(ok) == "0" then
      vim.notify(string.format("[nvim-claude-query] SSH トンネル接続完了: localhost:%d", conn.local_port), vim.log.levels.INFO)
      callback(nil)
    elseif attempts < 10 then
      vim.defer_fn(check_port, 500)
    else
      M.stop(conn.name)
      callback(string.format("SSH トンネルの接続タイムアウト (localhost:%d)", conn.local_port))
    end
  end

  vim.defer_fn(check_port, 500)
end

-- トンネルを停止する
function M.stop(name)
  local job_id = active_tunnels[name]
  if job_id then
    vim.fn.jobstop(job_id)
    active_tunnels[name] = nil
    vim.notify("[nvim-claude-query] SSH トンネル停止: " .. name, vim.log.levels.INFO)
  end
end

-- 全トンネルを停止する（プラグイン終了時）
function M.stop_all()
  for name, _ in pairs(active_tunnels) do
    M.stop(name)
  end
end

-- トンネルがアクティブか確認
function M.is_active(name)
  return active_tunnels[name] ~= nil
end

return M
