local Task = require("overseer.task")

describe("task", function()
  it("falls back to the strategy name when there is no name or cmd", function()
    local task = Task.new({ strategy = { "orchestrator", tasks = {} } })
    assert.equals("orchestrator", task.name)
  end)
end)
