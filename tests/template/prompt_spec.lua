local template = require("overseer.template")

describe("template should prompt", function()
  it("returns false if disallow_prompt=true and all params have default", function()
    local show_prompt, err = template._should_prompt(true, {
      foo = {
        default = "hi",
      },
    }, {})
    assert.is_false(show_prompt)
    assert.is_nil(err)
  end)

  it("returns false if disallow_prompt=true and all params were passed a value", function()
    local show_prompt, err = template._should_prompt(true, {
      foo = {},
    }, { foo = "hi" })
    assert.is_false(show_prompt)
    assert.is_nil(err)
  end)

  it(
    "returns error if disallow_prompt=true and any non-optional, non-default param is missing a value",
    function()
      local show_prompt, err = template._should_prompt(true, {
        foo = {},
      }, {})
      assert.is_nil(show_prompt)
      assert.not_nil(err)
    end
  )

  it("returns true if any non-optional param is missing a value", function()
    local show_prompt, err = template._should_prompt(nil, {
      foo = {},
    }, {})
    assert.is_true(show_prompt)
    assert.is_nil(err)
  end)

  it("returns false if any param is non-optional with missing value, but has a default", function()
    local show_prompt, err = template._should_prompt(nil, {
      foo = {
        default = "hi",
      },
    }, {})
    assert.is_false(show_prompt)
    assert.is_nil(err)
  end)

  it("returns false if all params are optional", function()
    local show_prompt, err = template._should_prompt(nil, {
      foo = {
        optional = true,
      },
    }, {})
    assert.is_false(show_prompt)
    assert.is_nil(err)
  end)

  it("returns false if all params have a supplied value", function()
    local show_prompt, err = template._should_prompt(nil, {
      foo = {},
    }, { foo = "hi" })
    assert.is_false(show_prompt)
    assert.is_nil(err)
  end)
end)

describe("template form context", function()
  local src_buf
  local src_win

  before_each(function()
    src_buf = vim.api.nvim_create_buf(true, true)
    vim.api.nvim_buf_set_lines(src_buf, 0, -1, false, { "line 1", "line 2" })
    vim.bo[src_buf].filetype = "lua"
    src_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(src_win, src_buf)
  end)

  after_each(function()
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if win ~= src_win and vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
    end
    if src_buf and vim.api.nvim_buf_is_valid(src_buf) then
      vim.api.nvim_buf_delete(src_buf, { force = true })
    end
  end)

  it("runs builder in source buffer context after form submit", function()
    local captured_buf
    local captured_ft
    local built_defn
    local callback_calls = 0

    local tmpl = {
      name = "test_form_submit_context",
      params = {
        msg = { type = "string" },
      },
      builder = function(params)
        captured_buf = vim.api.nvim_get_current_buf()
        captured_ft = vim.bo.filetype
        return { cmd = { "echo", params.msg } }
      end,
    }

    template.build_task_args(tmpl, { params = {}, search = {} }, function(err, task_defn)
      callback_calls = callback_calls + 1
      assert.is_nil(err)
      built_defn = task_defn
    end)

    local form_buf = vim.api.nvim_get_current_buf()
    assert.equals("OverseerForm", vim.bo[form_buf].filetype)

    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    vim.api.nvim_buf_set_text(form_buf, 1, 0, 1, 0, { "hello" })
    vim.cmd("doautocmd TextChanged")
    vim.cmd("write")

    assert.equals(1, callback_calls)
    assert.equals(src_buf, captured_buf)
    assert.equals("lua", captured_ft)
    assert.equals(src_buf, vim.api.nvim_get_current_buf())
    assert.same({ "echo", "hello" }, built_defn.cmd)
  end)

  it("restores source buffer context when form is cancelled", function()
    local builder_called = false
    local callback_calls = 0
    local callback_defn = "sentinel"

    local tmpl = {
      name = "test_form_cancel_context",
      params = {
        msg = { type = "string" },
      },
      builder = function()
        builder_called = true
        return { cmd = { "echo" } }
      end,
    }

    template.build_task_args(tmpl, { params = {}, search = {} }, function(err, task_defn)
      callback_calls = callback_calls + 1
      assert.is_nil(err)
      callback_defn = task_defn
    end)

    local form_buf = vim.api.nvim_get_current_buf()
    assert.equals("OverseerForm", vim.bo[form_buf].filetype)

    vim.api.nvim_feedkeys("q", "tx", false)

    assert.is_false(builder_called)
    assert.equals(1, callback_calls)
    assert.is_nil(callback_defn)
    assert.equals(src_buf, vim.api.nvim_get_current_buf())
  end)
end)
