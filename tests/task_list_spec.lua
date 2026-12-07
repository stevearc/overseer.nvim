local constants = require("overseer.constants")
local task_list = require("overseer.task_list")
local STATUS = constants.STATUS

local next_id = 1000
local function make_task(opts)
  next_id = next_id + 1
  local status = opts.status or STATUS.SUCCESS
  return {
    id = opts.id or next_id,
    name = opts.name or "test",
    status = status,
    time_start = opts.time_start,
    time_end = opts.time_end,
    ephemeral = opts.ephemeral or false,
    is_disposed = function()
      return false
    end,
    is_running = function(self)
      return self.status == STATUS.RUNNING
    end,
  }
end

describe("task_list", function()
  local created = {}

  local function add_task(opts)
    local t = make_task(opts)
    table.insert(created, t)
    task_list.touch(t)
    return t
  end

  after_each(function()
    for _, t in ipairs(created) do
      task_list.remove(t)
    end
    created = {}
  end)

  describe("list_tasks with unique = true", function()
    it("keeps the newest non-running task by default", function()
      add_task({ name = "build", status = STATUS.FAILURE, time_start = 100, time_end = 110 })
      local newer =
        add_task({ name = "build", status = STATUS.SUCCESS, time_start = 200, time_end = 210 })

      local tasks = task_list.list_tasks({ unique = true })
      assert.are.equal(1, #tasks)
      assert.are.equal(newer.id, tasks[1].id)
      assert.are.equal(STATUS.SUCCESS, tasks[1].status)
    end)

    it("keeps the most recently finished task with sort_finished_recently", function()
      add_task({ name = "build", status = STATUS.FAILURE, time_start = 100, time_end = 110 })
      local latest =
        add_task({ name = "build", status = STATUS.SUCCESS, time_start = 150, time_end = 300 })

      local tasks = task_list.list_tasks({
        unique = true,
        sort = task_list.sort_finished_recently,
      })
      assert.are.equal(1, #tasks)
      assert.are.equal(latest.id, tasks[1].id)
    end)

    it("prefers a running task over a non-running duplicate regardless of sort order", function()
      local running = add_task({ name = "build", status = STATUS.RUNNING, time_start = 100 })
      add_task({ name = "build", status = STATUS.SUCCESS, time_start = 200, time_end = 210 })

      local tasks = task_list.list_tasks({ unique = true })
      assert.are.equal(1, #tasks)
      assert.are.equal(running.id, tasks[1].id)
      assert.are.equal(STATUS.RUNNING, tasks[1].status)
    end)

    it("keeps all running tasks with the same name while deduplicating finished ones", function()
      local running1 = add_task({ name = "build", status = STATUS.RUNNING, time_start = 100 })
      local running2 = add_task({ name = "build", status = STATUS.RUNNING, time_start = 200 })
      add_task({ name = "build", status = STATUS.FAILURE, time_start = 50, time_end = 60 })

      local tasks = task_list.list_tasks({ unique = true })
      assert.are.equal(2, #tasks)
      local ids = { [tasks[1].id] = true, [tasks[2].id] = true }
      assert.is_true(ids[running1.id])
      assert.is_true(ids[running2.id])
    end)
  end)
end)
