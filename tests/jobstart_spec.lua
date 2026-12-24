describe("jobstart strategy", function()
  it("waits until the command-line window is closed to create the terminal", function()
    -- A child instance, so that real typed input can keep the command-line window open
    local nvim = vim.fn.jobstart(
      { vim.v.progpath, "--embed", "--headless", "-u", "tests/minimal_init.lua" },
      { rpc = true }
    )
    local function lua(code)
      return vim.rpcrequest(nvim, "nvim_exec_lua", code, {})
    end

    vim.rpcrequest(nvim, "nvim_input", "q:")
    assert.are.equal(":", lua("return vim.fn.getcmdwintype()"))
    lua([[
      require("overseer").setup({ dap = false })
      _G.task = require("overseer").new_task({
        cmd = { "sh", "-c", "printf first; sleep 1" },
        components = { "on_exit_set_status" },
      })
      _G.task:start()
    ]])
    assert.are.equal("", lua("return vim.v.errmsg"))

    vim.rpcrequest(nvim, "nvim_input", "<C-c><C-c>")
    assert.is_true(vim.wait(2000, function()
      return lua([[
        return vim.tbl_contains(vim.api.nvim_buf_get_lines(_G.task:get_bufnr(), 0, -1, true), "first")
      ]])
    end, 50))
    assert.are.equal("", lua("return vim.v.errmsg"))
    vim.fn.jobstop(nvim)
  end)
end)
