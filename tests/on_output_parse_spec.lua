local Task = require("overseer.task")
local constants = require("overseer.constants")

describe("on_output_parse", function()
  it("does not dispatch on_result when parser returns an empty table", function()
    local on_result_called = 0
    local parser = {
      parse = function() end,
      get_result = function()
        return {}
      end,
      reset = function() end,
    }
    local task = Task.new({
      cmd = { "true" },
      components = {
        { "on_output_parse", parser = parser },
      },
    })
    task:subscribe("on_result", function()
      on_result_called = on_result_called + 1
    end)

    task.status = constants.STATUS.RUNNING
    task:finalize(constants.STATUS.SUCCESS)

    assert.equals(0, on_result_called)
    assert.is_nil(task.result)
  end)

  it("does not error or dispatch on_result when parser returns nil", function()
    local on_result_called = 0
    local parser = {
      parse = function() end,
      get_result = function()
        return nil
      end,
      reset = function() end,
    }
    local task = Task.new({
      cmd = { "true" },
      components = {
        { "on_output_parse", parser = parser },
      },
    })
    task:subscribe("on_result", function()
      on_result_called = on_result_called + 1
    end)

    task.status = constants.STATUS.RUNNING
    task:finalize(constants.STATUS.SUCCESS)

    assert.equals(0, on_result_called)
    assert.is_nil(task.result)
  end)

  it("dispatches on_result when parser returns a non-empty table", function()
    local received
    local parser = {
      _found = false,
      parse = function(self, line)
        if line:match("Error") then
          self._found = true
        end
      end,
      get_result = function(self)
        if self._found then
          return { error_found = true }
        end
        return {}
      end,
      reset = function(self)
        self._found = false
      end,
    }
    local task = Task.new({
      cmd = { "true" },
      components = {
        { "on_output_parse", parser = parser },
      },
    })
    task:subscribe("on_result", function(_, result)
      received = result
    end)

    task.status = constants.STATUS.RUNNING
    task:dispatch("on_output_lines", { "Error: something broke" })
    task:finalize(constants.STATUS.FAILURE)

    assert.are.same({ error_found = true }, received)
    assert.are.same({ error_found = true }, task.result)
  end)

  it("still dispatches on_result when parser returns diagnostics = {}", function()
    local received
    local parser = {
      parse = function() end,
      get_result = function()
        return { diagnostics = {} }
      end,
      reset = function() end,
    }
    local task = Task.new({
      cmd = { "true" },
      components = {
        { "on_output_parse", parser = parser },
      },
    })
    task:subscribe("on_result", function(_, result)
      received = result
    end)

    task.status = constants.STATUS.RUNNING
    task:finalize(constants.STATUS.SUCCESS)

    assert.are.same({ diagnostics = {} }, received)
  end)

  it("ignores empty or nil results when background parser updates result_version", function()
    local received = {}
    local next_result = {}
    local parser = {
      result_version = 0,
      parse = function(self)
        self.result_version = self.result_version + 1
      end,
      get_result = function()
        return next_result
      end,
      reset = function() end,
    }
    local task = Task.new({
      cmd = { "true" },
      components = {
        { "on_output_parse", parser = parser },
      },
    })
    task:subscribe("on_result", function(_, result)
      table.insert(received, result)
    end)

    task.status = constants.STATUS.RUNNING
    task:dispatch("on_output_lines", { "line 1" })
    next_result = nil
    task:dispatch("on_output_lines", { "line 2" })
    next_result = { ok = true }
    task:dispatch("on_output_lines", { "line 3" })

    assert.are.same({ { ok = true } }, received)
  end)
end)
