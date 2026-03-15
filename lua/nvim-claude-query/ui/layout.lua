local M = {}

local state = {
  tab = nil,
  original_tab = nil,
  schema_win = nil,
  editor_win = nil,
  results_win = nil,
  schema_buf = nil,
  editor_buf = nil,
  results_buf = nil,
  session_file = nil,
}

-- セッションファイルのパスを生成（PID ごとに一意）
local function make_session_file()
  local dir = vim.fn.stdpath("data") .. "/nvim-claude-query"
  vim.fn.mkdir(dir, "p")
  return dir .. "/session_" .. vim.fn.getpid() .. ".sql"
end

function M.open(config)
  state.original_tab = vim.api.nvim_get_current_tabpage()
  vim.cmd("tabnew")
  state.tab = vim.api.nvim_get_current_tabpage()

  -- 1st window = schema browser (left)
  state.schema_buf = vim.api.nvim_create_buf(false, true)
  state.schema_win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(state.schema_win, state.schema_buf)

  -- 2nd window = query editor (right top) - 実ファイルに紐付け（Claude Code が認識できるように）
  state.session_file = make_session_file()
  if vim.fn.filereadable(state.session_file) == 0 then
    local f = io.open(state.session_file, "w")
    if f then
      f:write("-- nvim-claude-query  [<Space><CR>] Run  [<leader>qh] History  [<leader>qg] AI Generate\n\nSELECT 1;\n")
      f:close()
    end
  end
  vim.cmd("rightbelow vsplit " .. vim.fn.fnameescape(state.session_file))
  state.editor_buf = vim.api.nvim_get_current_buf()
  state.editor_win = vim.api.nvim_get_current_win()

  -- 3rd window = results (right bottom)
  vim.cmd("rightbelow split")
  state.results_buf = vim.api.nvim_create_buf(false, true)
  state.results_win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(state.results_win, state.results_buf)

  -- Resize panels
  vim.api.nvim_win_set_width(state.schema_win, 30)
  local total_height = vim.o.lines - 4
  local results_height = math.floor(total_height * 0.35)
  vim.api.nvim_win_set_height(state.results_win, results_height)

  -- Set up each panel
  require("nvim-claude-query.ui.schema_browser").setup(state, config)
  require("nvim-claude-query.ui.query_editor").setup(state, config)
  require("nvim-claude-query.ui.results").setup(state, config)

  -- Focus editor
  vim.api.nvim_set_current_win(state.editor_win)

  -- 起動時接続選択フロー（auto_connect = false のとき、デフォルト）
  if config.auto_connect ~= true then
    vim.schedule(function()
      require("nvim-claude-query.ui.schema_browser").prompt_connection(config)
    end)
  end
end

function M.close()
  -- SSH トンネルを全て停止
  pcall(function() require("nvim-claude-query.ssh").stop_all() end)

  -- セッションファイルを削除
  if state.session_file then
    if state.editor_buf and vim.api.nvim_buf_is_valid(state.editor_buf) then
      vim.bo[state.editor_buf].modified = false
    end
    pcall(os.remove, state.session_file)
  end

  if state.tab and vim.api.nvim_tabpage_is_valid(state.tab) then
    vim.cmd("tabclose!")
  end
  state = {
    tab = nil, original_tab = nil,
    schema_win = nil, editor_win = nil, results_win = nil,
    schema_buf = nil, editor_buf = nil, results_buf = nil,
    session_file = nil,
  }
end

function M.next_panel()
  local current = vim.api.nvim_get_current_win()
  if current == state.schema_win then
    vim.api.nvim_set_current_win(state.editor_win)
  elseif current == state.editor_win then
    vim.api.nvim_set_current_win(state.results_win)
  else
    vim.api.nvim_set_current_win(state.schema_win)
  end
end

function M.get_state()
  return state
end

return M
