local TaskView = require("overseer.task_view")
local config = require("overseer.config")
local layout = require("overseer.layout")
local task_list = require("overseer.task_list")
local util = require("overseer.util")
local M = {}

---@param direction "left"|"right"|"bottom"
---@param existing_win integer
local function create_overseer_window(direction, existing_win)
  local bufnr = task_list.get_or_create_bufnr()

  local my_winid = vim.api.nvim_get_current_win()
  if existing_win then
    util.go_win_no_au(existing_win)
  else
    local split_direction = direction == "left" and "topleft" or "botright"
    vim.cmd.split({
      mods = { vertical = direction ~= "bottom", noautocmd = true, split = split_direction },
    })
  end
  local winid = vim.api.nvim_get_current_win()

  -- create the output window if we're opening on the bottom
  local task_view
  if direction == "bottom" then
    vim.cmd.split({ mods = { vertical = true, noautocmd = true, split = "belowright" } })
    -- The task list buffer can be open in several tabs. Follow the cursor of the task list window
    -- in this tab, and close with it.
    task_view = TaskView.new(0, {
      select = function(self, tasks, task_under_cursor)
        if vim.api.nvim_win_is_valid(winid) and vim.api.nvim_win_get_buf(winid) == bufnr then
          local sb = require("overseer.task_list.sidebar").get()
          if sb then
            task_under_cursor = sb:get_task_from_line(vim.api.nvim_win_get_cursor(winid)[1])
          end
        end
        return task_under_cursor or tasks[1]
      end,
    })
    vim.api.nvim_create_autocmd("WinClosed", {
      desc = "Close the task output window with its task list",
      pattern = tostring(winid),
      nested = true,
      once = true,
      callback = function()
        task_view:dispose()
      end,
    })
    util.go_win_no_au(winid)
  end

  util.go_buf_no_au(bufnr)
  local default_opts = {
    listchars = "tab:> ",
    winfixwidth = true,
    winfixheight = true,
    number = false,
    signcolumn = "no",
    foldcolumn = "0",
    relativenumber = false,
    wrap = false,
    spell = false,
  }
  for k, v in pairs(default_opts) do
    vim.api.nvim_set_option_value(k, v, { scope = "local", win = 0 })
  end
  local width = layout.calculate_width(nil, config.task_list)
  local height = direction == "bottom" and layout.calculate_height(nil, config.task_list) or nil
  if vim.fn.has("nvim-0.13") == 1 then
    -- nvim_win_resize rejects negative values, while nvim_win_set_width clamps them
    vim.api.nvim_win_resize(0, math.max(0, width), height and math.max(0, height) or -1, {})
  else
    ---@diagnostic disable-next-line: deprecated
    vim.api.nvim_win_set_width(0, width)
    if height then
      ---@diagnostic disable-next-line: deprecated
      vim.api.nvim_win_set_height(0, height)
    end
  end
  -- Set the filetype only after we enter the buffer so that FileType autocmds
  -- behave properly
  vim.bo[bufnr].filetype = "OverseerList"

  util.go_win_no_au(my_winid)

  -- After all the windows are set up, scroll to the end of the task output
  if task_view then
    util.scroll_to_end(task_view.winid)
  end
  return winid
end

M.get_win_id = function()
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local bufnr = vim.api.nvim_win_get_buf(winid)
    if vim.bo[bufnr].filetype == "OverseerList" then
      return winid
    end
  end
end

M.is_open = function()
  return M.get_win_id() ~= nil
end

---@class overseer.WindowOpts
---@field enter? boolean Focus the task list window after opening (default true)
---@field direction? "left"|"right"|"bottom"
---@field winid? integer Use this existing window instead of opening a new window
---@field focus_task_id? integer After opening, focus this task

---@param opts? overseer.WindowOpts
M.open = function(opts)
  opts = vim.tbl_deep_extend("keep", opts or {}, {
    enter = true,
    direction = config.task_list.direction,
  }) or {}
  local winid = M.get_win_id()
  if winid == nil then
    winid = create_overseer_window(opts.direction, opts.winid)
    vim.api.nvim_create_autocmd("WinClosed", {
      desc = "Watch for Overseer task list window close",
      pattern = tostring(winid),
      nested = true,
      once = true,
      callback = function()
        vim.api.nvim_exec_autocmds("User", { pattern = "OverseerListClose", modeline = false })
      end,
    })
  end
  if opts.enter then
    vim.api.nvim_set_current_win(winid)
  end
  if opts.focus_task_id then
    local sidebar = require("overseer.task_list.sidebar")
    local sb = sidebar.get_or_create()
    sb:focus_task_id(opts.focus_task_id)
  end
end

---@param opts? overseer.WindowOpts
M.toggle = function(opts)
  if M.is_open() then
    M.close()
  else
    M.open(opts)
  end
end

---@param winid integer
---@return boolean
local function is_overseer_window(winid)
  local bufnr = vim.api.nvim_win_get_buf(winid)
  if vim.bo[bufnr].filetype == "OverseerList" then
    return true
  elseif vim.b[bufnr].overseer_task then
    return true
  end
  return false
end

M.close = function()
  local winid = M.get_win_id()
  if winid then
    if winid == vim.api.nvim_get_current_win() then
      vim.cmd.wincmd({ args = { "p" } })
    end
    -- The sidebar is the last open window. Open a new window.
    local winids = vim.api.nvim_tabpage_list_wins(0)
    local overseer_wins = vim.tbl_filter(is_overseer_window, winids)
    if #winids == #overseer_wins then
      vim.cmd.new()
    end
    vim.api.nvim_win_close(winid, false)
  end
end

return M
