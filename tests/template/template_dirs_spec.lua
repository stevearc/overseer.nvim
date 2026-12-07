local overseer = require("overseer")
local template = require("overseer.template")

---@param dir string
---@param relpath string
---@param lines string[]
local function write_file(dir, relpath, lines)
  local fullpath = vim.fs.joinpath(dir, relpath)
  vim.fn.mkdir(vim.fs.dirname(fullpath), "p")
  vim.fn.writefile(lines, fullpath)
end

describe("custom template_dirs", function()
  local tmpdir
  local orig_rtp

  before_each(function()
    tmpdir = vim.fn.tempname()
    vim.fn.mkdir(tmpdir, "p")
    orig_rtp = vim.o.runtimepath
  end)

  after_each(function()
    vim.o.runtimepath = orig_rtp
    overseer.setup({
      template_dirs = {},
      disable_template_modules = {},
    })
    for mod in pairs(package.loaded) do
      if
        vim.startswith(mod, "custom_foo")
        or vim.startswith(mod, "my-templates")
        or vim.startswith(mod, "dot_dir")
      then
        package.loaded[mod] = nil
      end
    end
    if tmpdir then
      vim.fn.delete(tmpdir, "rf")
    end
  end)

  it("loads templates from custom template_dirs including nested files", function()
    write_file(tmpdir, "lua/custom_foo/bar/simple.lua", {
      "return {",
      '  name = "custom_simple",',
      '  builder = function() return { cmd = { "echo", "simple" } } end,',
      "}",
    })
    write_file(tmpdir, "lua/custom_foo/bar/sub/nested.lua", {
      "return {",
      '  name = "custom_nested",',
      '  builder = function() return { cmd = { "echo", "nested" } } end,',
      "}",
    })
    vim.opt.rtp:append(tmpdir)
    overseer.setup({
      template_dirs = { "custom_foo/bar" },
    })

    local names = {}
    template.list({ dir = tmpdir }, function(tmpls)
      for _, tmpl in ipairs(tmpls) do
        names[tmpl.name] = tmpl.module
      end
    end)

    assert.equals("custom_foo.bar.simple", names["custom_simple"])
    assert.equals("custom_foo.bar.sub.nested", names["custom_nested"])
  end)

  it("handles trailing slashes and Lua pattern magic characters in template_dirs", function()
    write_file(tmpdir, "lua/my-templates/dir/hello.lua", {
      "return {",
      '  name = "custom_hyphenated",',
      '  builder = function() return { cmd = { "echo", "hello" } } end,',
      "}",
    })
    vim.opt.rtp:append(tmpdir)
    overseer.setup({
      template_dirs = { "my-templates/dir/" },
    })

    local found
    template.list({ dir = tmpdir }, function(tmpls)
      for _, tmpl in ipairs(tmpls) do
        if tmpl.name == "custom_hyphenated" then
          found = tmpl
        end
      end
    end)

    assert.is_not_nil(found)
    assert.equals("my-templates.dir.hello", found.module)
  end)

  it("supports dot-separated module paths and disable_template_modules", function()
    write_file(tmpdir, "lua/dot_dir/sub/enabled.lua", {
      "return {",
      '  name = "dot_enabled",',
      '  builder = function() return { cmd = { "echo", "enabled" } } end,',
      "}",
    })
    write_file(tmpdir, "lua/dot_dir/sub/disabled.lua", {
      "return {",
      '  name = "dot_disabled",',
      '  builder = function() return { cmd = { "echo", "disabled" } } end,',
      "}",
    })
    vim.opt.rtp:append(tmpdir)
    overseer.setup({
      template_dirs = { "dot_dir.sub" },
      disable_template_modules = { "dot_dir.sub.disabled" },
    })

    local names = {}
    template.list({ dir = tmpdir }, function(tmpls)
      for _, tmpl in ipairs(tmpls) do
        names[tmpl.name] = true
      end
    end)

    assert.is_true(names["dot_enabled"])
    assert.is_nil(names["dot_disabled"])
  end)
end)
