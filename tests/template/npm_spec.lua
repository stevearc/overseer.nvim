require("overseer.json")
local npm = require("overseer.template.npm")

local function write_file(path, content)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local fd = assert(vim.uv.fs_open(path, "w", 420))
  vim.uv.fs_write(fd, content or "")
  vim.uv.fs_close(fd)
end

local function by_name(templates)
  local map = {}
  for _, tmpl in ipairs(templates) do
    map[tmpl.name] = tmpl
  end
  return map
end

describe("npm template provider", function()
  local orig_executable
  local orig_cwd
  local tmpdir

  before_each(function()
    orig_executable = vim.fn.executable
    orig_cwd = vim.fn.getcwd()
    tmpdir = vim.fn.tempname()
    vim.fn.mkdir(tmpdir, "p")
    vim.cmd.cd(vim.fn.fnameescape(tmpdir))
    vim.fn.executable = function(bin)
      if bin == "npm" or bin == "pnpm" or bin == "yarn" or bin == "bun" then
        return 1
      end
      return orig_executable(bin)
    end
  end)

  after_each(function()
    vim.fn.executable = orig_executable
    vim.cmd.cd(vim.fn.fnameescape(orig_cwd))
    if tmpdir then
      vim.fn.delete(tmpdir, "rf")
    end
  end)

  it("detects subdirectory scripts in a pnpm workspace using root lockfile", function()
    write_file(
      vim.fs.joinpath(tmpdir, "package.json"),
      vim.json.encode({ name = "root", scripts = { lint = "eslint ." } })
    )
    write_file(vim.fs.joinpath(tmpdir, "pnpm-lock.yaml"), "lockfileVersion: '9.0'\n")
    local web_dir = vim.fs.joinpath(tmpdir, "packages", "web")
    write_file(
      vim.fs.joinpath(web_dir, "package.json"),
      vim.json.encode({ name = "@repo/web", scripts = { dev = "vite" } })
    )
    local src_dir = vim.fs.joinpath(web_dir, "src")
    vim.fn.mkdir(src_dir, "p")

    local templates = by_name(npm.generator({ dir = src_dir }))
    local dev = templates["pnpm dev (@repo/web)"]
    assert.is_not_nil(dev)
    assert.same({ "pnpm", "run", "dev" }, dev.builder().cmd)
    assert.equals(web_dir, dev.builder().cwd)
  end)

  it("detects subdirectory scripts in a bun workspace using root lockfile", function()
    write_file(
      vim.fs.joinpath(tmpdir, "package.json"),
      vim.json.encode({ name = "root", workspaces = { "sites/*" } })
    )
    write_file(vim.fs.joinpath(tmpdir, "bun.lock"), "")
    local docs_dir = vim.fs.joinpath(tmpdir, "sites", "docs")
    write_file(
      vim.fs.joinpath(docs_dir, "package.json"),
      vim.json.encode({ name = "docs", scripts = { build = "astro build" } })
    )

    local templates = by_name(npm.generator({ dir = docs_dir }))
    local build = templates["bun build (docs)"]
    assert.is_not_nil(build)
    assert.same({ "bun", "run", "build" }, build.builder().cmd)
    assert.equals(docs_dir, build.builder().cwd)
  end)

  it("prefers a subdirectory lockfile over an ancestor lockfile", function()
    write_file(
      vim.fs.joinpath(tmpdir, "package.json"),
      vim.json.encode({ name = "root", scripts = { lint = "eslint ." } })
    )
    write_file(vim.fs.joinpath(tmpdir, "pnpm-lock.yaml"), "")
    local app_dir = vim.fs.joinpath(tmpdir, "packages", "app")
    write_file(
      vim.fs.joinpath(app_dir, "package.json"),
      vim.json.encode({ name = "app", scripts = { test = "jest" } })
    )
    write_file(vim.fs.joinpath(app_dir, "yarn.lock"), "")

    local templates = by_name(npm.generator({ dir = app_dir }))
    local test_tmpl = templates["yarn test (app)"]
    assert.is_not_nil(test_tmpl)
    assert.same({ "yarn", "run", "test" }, test_tmpl.builder().cmd)
    assert.equals(app_dir, test_tmpl.builder().cwd)
  end)

  it("skips submodule marker package.json files without scripts or workspaces", function()
    write_file(
      vim.fs.joinpath(tmpdir, "package.json"),
      vim.json.encode({ name = "root", scripts = { start = "react-native start" } })
    )
    write_file(vim.fs.joinpath(tmpdir, "pnpm-lock.yaml"), "")
    local marker_dir = vim.fs.joinpath(tmpdir, "src", "utils")
    write_file(vim.fs.joinpath(marker_dir, "package.json"), vim.json.encode({ name = "utils" }))

    local templates = by_name(npm.generator({ dir = marker_dir }))
    local start = templates["pnpm start (root)"]
    assert.is_not_nil(start)
    assert.same({ "pnpm", "run", "start" }, start.builder().cmd)
    assert.equals(tmpdir, start.builder().cwd)
  end)

  it("falls back to npm when no lockfile exists in package or ancestor directories", function()
    local pkg_dir = vim.fs.joinpath(tmpdir, "app")
    write_file(
      vim.fs.joinpath(pkg_dir, "package.json"),
      vim.json.encode({ name = "app", scripts = { build = "tsc" } })
    )

    local templates = by_name(npm.generator({ dir = pkg_dir }))
    local build = templates["npm build (app)"]
    assert.is_not_nil(build)
    assert.same({ "npm", "run", "build" }, build.builder().cmd)
    assert.equals(pkg_dir, build.builder().cwd)
  end)
end)
