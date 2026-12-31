local overseer = require("overseer")

local function start(name)
  local task = overseer.new_task({ name = name, cmd = { "echo", name } })
  task:start()
  vim.wait(5000, function()
    return task:is_complete()
  end)
  return task
end

---@param tabpage integer
---@return nil|integer
local function shown_task_id(tabpage)
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(tabpage)) do
    local id = vim.b[vim.api.nvim_win_get_buf(winid)].overseer_task
    if id then
      return id
    end
  end
end

describe("task list on the bottom", function()
  before_each(function()
    overseer.setup({ task_list = { direction = "bottom" } })
  end)
  after_each(function()
    vim.cmd.tabonly({ mods = { silent = true } })
    overseer.close()
    for _, task in ipairs(require("overseer.task_list").list_tasks()) do
      task:dispose(true)
    end
  end)

  it("keeps the output window of each tab independent", function()
    local one, two = start("one"), start("two")
    local sidebar = require("overseer.task_list.sidebar")

    local tab_a = vim.api.nvim_get_current_tabpage()
    overseer.open()
    sidebar.get_or_create():focus_task_id(one.id)
    vim.api.nvim_exec_autocmds("CursorMoved", { buffer = vim.api.nvim_get_current_buf() })
    assert.equals(one.id, shown_task_id(tab_a))

    vim.cmd.tabnew()
    overseer.open()
    sidebar.get_or_create():focus_task_id(two.id)
    vim.api.nvim_exec_autocmds("CursorMoved", { buffer = vim.api.nvim_get_current_buf() })
    assert.equals(one.id, shown_task_id(tab_a))

    overseer.close()
    assert.equals(one.id, shown_task_id(tab_a))
  end)
end)
