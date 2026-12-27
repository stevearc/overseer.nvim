local form_utils = require("overseer.form.utils")

describe("form completion", function()
  local function complete(line)
    local bufnr = vim.api.nvim_create_buf(false, true)
    local cleanup = form_utils.open_form_win(bufnr)
    vim.b[bufnr].overseer_choices = { "Release", "Debug" }
    vim.api.nvim_set_current_line(line)
    local keys = vim.api.nvim_replace_termcodes("A<C-x><C-o><C-y><Esc>", true, false, true)
    vim.api.nvim_feedkeys(keys, "nx", false)
    local value = vim.api.nvim_get_current_line()
    cleanup()
    return value
  end

  it("replaces an existing enum choice instead of appending to it", function()
    assert.equals("Release", complete("Debug"))
  end)

  it("preserves previous choices when completing a list", function()
    assert.equals("Debug, Release", complete("Debug, "))
  end)
end)
