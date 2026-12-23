local Task = require("overseer.task")

describe("jobstart terminal size", function()
  local task
  local sizes

  local function start_task(wrap_opts)
    task = Task.new({
      cmd = { "sh", "-c", "while IFS= read -r line; do stty size; done" },
      strategy = { "jobstart", wrap_opts = wrap_opts },
      components = { "on_exit_set_status" },
    })
    sizes = {}
    task:subscribe("on_output_lines", function(_, lines)
      for _, line in ipairs(lines) do
        local height, width = line:match("^(%d+) (%d+)%s*$")
        if height then
          table.insert(sizes, { tonumber(height), tonumber(width) })
        end
      end
    end)
    assert.is_true(task:start())
  end

  local function read_size()
    local count = #sizes
    vim.cmd.redraw()
    vim.schedule(function()
      vim.api.nvim_chan_send(task.strategy.job_id, "\n")
    end)
    assert.is_true(vim.wait(2000, function()
      return #sizes > count
    end))
    return sizes[#sizes]
  end

  after_each(function()
    vim.cmd.only()
    if task then
      task:dispose(true)
      task = nil
    end
  end)

  it("resizes the process when its output is shown and resized", function()
    if vim.fn.executable("stty") == 0 or vim.fn.has("win32") == 1 then
      return pending("requires a POSIX PTY and stty")
    end

    start_task()
    assert.same({ vim.o.lines - 4, vim.o.columns - 4 }, read_size())

    vim.cmd.vsplit()
    vim.api.nvim_win_set_width(0, 30)
    vim.api.nvim_win_set_buf(0, task:get_bufnr())
    vim.wo.number = true
    local win = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
    assert.same({ win.height, win.width - win.textoff }, read_size())

    vim.api.nvim_win_set_width(0, 40)
    -- A headless test has no UI redraw to deliver this event.
    vim.api.nvim_exec_autocmds("WinResized", {})
    win = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
    assert.same({ win.height, win.width - win.textoff }, read_size())
  end)

  it("keeps explicit dimensions for a wrapped PTY", function()
    if vim.fn.executable("stty") == 0 or vim.fn.has("win32") == 1 then
      return pending("requires a POSIX PTY and stty")
    end

    start_task({ width = 56, height = 10 })
    vim.cmd.vsplit()
    vim.api.nvim_win_set_buf(0, task:get_bufnr())
    assert.same({ 10, 56 }, read_size())
  end)
end)
