local form = require("overseer.form")

describe("form", function()
  it("sets right_gravity = false on inline field label extmarks", function()
    local submitted
    local schema = {
      first = { type = "string", order = 1 },
      second = { type = "string", optional = true, order = 2 },
    }
    form.open("Test Form", schema, {}, function(params)
      submitted = params
    end)

    local bufnr = vim.api.nvim_get_current_buf()
    assert.equals("OverseerForm", vim.bo[bufnr].filetype)

    local title_ns = vim.api.nvim_create_namespace("overseer_title")
    local marks = vim.api.nvim_buf_get_extmarks(bufnr, title_ns, 0, -1, {
      details = true,
      type = "virt_text",
    })
    assert.equals(2, #marks)
    for _, mark in ipairs(marks) do
      local _, col, details = mark[2], mark[3], mark[4]
      assert.equals(0, col)
      assert.equals("inline", details.virt_text_pos)
      assert.is_false(details.right_gravity)
    end

    -- Inserting text at column 0 keeps the inline label extmark anchored at col 0
    vim.api.nvim_buf_set_text(bufnr, 1, 0, 1, 0, { "hello" })
    local after_insert = vim.api.nvim_buf_get_extmarks(bufnr, title_ns, { 1, 0 }, { 1, -1 }, {
      details = true,
      type = "virt_text",
    })
    assert.equals(1, #after_insert)
    assert.equals(0, after_insert[1][3])

    -- Trigger TextChanged + submit via :write
    vim.api.nvim_exec_autocmds("TextChanged", { buffer = bufnr })
    vim.cmd("write")
    assert.are.same({ first = "hello" }, submitted)
  end)
end)
