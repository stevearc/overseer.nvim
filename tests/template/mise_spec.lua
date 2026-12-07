local mise = require("overseer.template.mise")
local overseer = require("overseer")

describe("mise template provider", function()
  local orig_executable
  local orig_system
  local tmpdir

  before_each(function()
    orig_executable = vim.fn.executable
    orig_system = overseer.builtin.system
    tmpdir = vim.fn.tempname()
    vim.fn.mkdir(tmpdir, "p")
    local fd = assert(vim.uv.fs_open(vim.fs.joinpath(tmpdir, "mise.toml"), "w", 420))
    vim.uv.fs_close(fd)
    vim.fn.executable = function(bin)
      if bin == "mise" then
        return 1
      end
      return orig_executable(bin)
    end
  end)

  after_each(function()
    vim.fn.executable = orig_executable
    overseer.builtin.system = orig_system
    if tmpdir then
      vim.fn.delete(tmpdir, "rf")
    end
  end)

  local function run_generator(json_tasks)
    overseer.builtin.system = function(_, _, cb)
      cb({ stdout = vim.json.encode(json_tasks) })
    end
    local templates
    mise.generator({ dir = tmpdir }, function(res)
      templates = res
    end)
    vim.wait(1000, function()
      return templates ~= nil
    end)
    local by_name = {}
    for _, tmpl in ipairs(templates) do
      by_name[tmpl.name] = tmpl
    end
    return by_name
  end

  it("uses task dir from mise tasks --json when present", function()
    local custom_dir = vim.fs.joinpath(tmpdir, "custom-project")
    local templates = run_generator({
      { name = "abs-dir", description = "Absolute dir", dir = custom_dir },
      { name = "rel-dir", description = "Relative dir", dir = "packages/app" },
      { name = "empty-dir", description = "", dir = "" },
      { name = "nil-dir", description = "No dir", dir = vim.NIL },
    })

    assert.equals(custom_dir, templates["mise abs-dir"].builder().cwd)
    assert.equals(vim.fs.joinpath(tmpdir, "packages/app"), templates["mise rel-dir"].builder().cwd)
    assert.equals(tmpdir, templates["mise empty-dir"].builder().cwd)
    assert.equals(tmpdir, templates["mise nil-dir"].builder().cwd)
  end)
end)
