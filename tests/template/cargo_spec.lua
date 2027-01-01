local cargo = require("overseer.template.cargo")
local overseer = require("overseer")

describe("cargo template provider", function()
  local orig_executable
  local orig_system
  local tmpdir
  local member_dir

  before_each(function()
    orig_executable = vim.fn.executable
    orig_system = overseer.builtin.system
    tmpdir = vim.fn.tempname()
    member_dir = vim.fs.joinpath(tmpdir, "member")
    vim.fn.mkdir(member_dir, "p")
    for _, dir in ipairs({ tmpdir, member_dir }) do
      local fd = assert(vim.uv.fs_open(vim.fs.joinpath(dir, "Cargo.toml"), "w", 420))
      vim.uv.fs_close(fd)
    end
    vim.fn.executable = function(bin)
      if bin == "cargo" then
        return 1
      end
      return orig_executable(bin)
    end
  end)

  after_each(function()
    vim.fn.executable = orig_executable
    overseer.builtin.system = orig_system
    vim.fn.delete(tmpdir, "rf")
  end)

  local function run_generator(dir, members)
    overseer.builtin.system = function(_, opts, cb)
      assert.equals(dir, opts.cwd)
      cb({ stdout = vim.json.encode({ workspace_root = tmpdir, workspace_members = members }) })
    end
    local templates
    cargo.generator({ dir = dir }, function(res)
      templates = res
    end)
    assert(vim.wait(1000, function()
      return templates ~= nil
    end))
    local by_name = {}
    for _, tmpl in ipairs(templates) do
      by_name[tmpl.name] = tmpl
    end
    return by_name
  end

  it("runs workspace build and test commands across all members", function()
    local templates = run_generator(member_dir, { "root", "member" })
    for _, command in ipairs({ "build", "test", "check", "doc", "bench", "clippy" }) do
      local name = "cargo " .. command
      local local_task = templates[name].builder()
      local workspace_task = templates[name .. " (workspace)"].builder()
      assert.same({ "cargo", command }, local_task.cmd)
      assert.equals(member_dir, local_task.cwd)
      assert.same({ "cargo", command, "--workspace" }, workspace_task.cmd)
      assert.equals(tmpdir, workspace_task.cwd)
    end
    assert.same(
      { "cargo", "doc", "--open", "--workspace" },
      templates["cargo doc --open (workspace)"].builder().cmd
    )
    -- These commands have different package-selection semantics.
    for _, command in ipairs({ "run", "clean", "update", "publish", "fmt" }) do
      assert.same(
        { "cargo", command },
        templates["cargo " .. command .. " (workspace)"].builder().cmd
      )
    end
  end)

  it("offers explicit workspace actions at the workspace root", function()
    local templates = run_generator(tmpdir, { "root", "member" })
    assert.same({ "cargo", "build" }, templates["cargo build"].builder().cmd)
    assert.is_table(templates["cargo build (workspace)"])
    assert.same(
      { "cargo", "build", "--workspace" },
      templates["cargo build (workspace)"].builder().cmd
    )
    assert.equals(tmpdir, templates["cargo build (workspace)"].builder().cwd)
    assert.is_nil(templates["cargo run (workspace)"])
  end)

  it("does not duplicate tasks for a standalone package", function()
    local templates = run_generator(tmpdir, { "root" })
    assert.same({ "cargo", "build" }, templates["cargo build"].builder().cmd)
    assert.is_nil(templates["cargo build (workspace)"])
  end)
end)
