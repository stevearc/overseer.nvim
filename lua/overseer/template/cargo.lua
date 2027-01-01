local constants = require("overseer.constants")
local json = require("overseer.json")
local overseer = require("overseer")
local TAG = constants.TAG

---@param opts overseer.SearchParams
---@return nil|string
local function get_cargo_file(opts)
  return vim.fs.find("Cargo.toml", { upward = true, type = "file", follow = true, path = opts.dir })[1]
end

---@param cwd string
---@param cb fun(error: nil|string, workspace_root: nil|string, multi_package: nil|boolean)
local function get_workspace_root(cwd, cb)
  overseer.builtin.system(
    { "cargo", "metadata", "--no-deps", "--format-version", "1" },
    {
      cwd = cwd,
      text = true,
    },
    vim.schedule_wrap(function(out)
      local ok, data = pcall(json.decode, out.stdout)
      if ok then
        if data.workspace_root then
          cb(nil, data.workspace_root, #(data.workspace_members or {}) > 1)
        else
          cb("No workspace_root found in output")
        end
      else
        cb(data)
      end
    end)
  )
end

---@param root table
---@param available_commands table[]
---@return table[]
local function commands_for_root(root, available_commands)
  if root.workspace_only then
    return vim.tbl_filter(function(command)
      return command.workspace
    end, available_commands)
  end
  return available_commands
end

local commands = {
  { args = { "build" }, workspace = true, tags = { TAG.BUILD } },
  { args = { "run" }, tags = { TAG.RUN } },
  { args = { "test" }, workspace = true, tags = { TAG.TEST } },
  { args = { "clean" }, tags = { TAG.CLEAN } },
  { args = { "check" }, workspace = true },
  { args = { "doc" }, workspace = true },
  { args = { "doc", "--open" }, workspace = true },
  { args = { "bench" }, workspace = true },
  { args = { "update" } },
  { args = { "publish" } },
  { args = { "clippy" }, workspace = true },
  { args = { "fmt" } },
}

return {
  cache_key = function(opts)
    return get_cargo_file(opts)
  end,
  generator = function(opts, cb)
    if vim.fn.executable("cargo") == 0 then
      return 'Command "cargo" not found'
    end
    local cargo_file = get_cargo_file(opts)
    if not cargo_file then
      return "No Cargo.toml file found"
    end
    local cargo_dir = vim.fs.dirname(cargo_file)
    local ret = {}

    get_workspace_root(cargo_dir, function(err, workspace_root, multi_package)
      if err then
        return cb(err)
      end

      local roots = { {
        postfix = "",
        cwd = cargo_dir,
      } }
      if workspace_root ~= cargo_dir then
        roots[1].relative_file_root = workspace_root
        table.insert(roots, { postfix = " (workspace)", cwd = workspace_root, workspace = true })
      elseif multi_package then
        -- The workspace root may also be a package, or have default-members.
        -- Offer explicit all-member actions without duplicating other tasks.
        table.insert(roots, {
          postfix = " (workspace)",
          cwd = workspace_root,
          workspace = true,
          workspace_only = true,
        })
      end
      for _, root in ipairs(roots) do
        for _, command in ipairs(commands_for_root(root, commands)) do
          table.insert(ret, {
            name = string.format("cargo %s%s", table.concat(command.args, " "), root.postfix),
            tags = command.tags,
            builder = function()
              local cmd = vim.list_extend({ "cargo" }, command.args)
              if root.workspace and command.workspace then
                table.insert(cmd, "--workspace")
              end
              return {
                cmd = cmd,
                cwd = root.cwd,
                default_component_params = {
                  errorformat = [[%Eerror: %\%%(aborting %\|could not compile%\)%\@!%m,]]
                    .. [[%Eerror[E%n]: %m,]]
                    .. [[%Inote: %m,]]
                    .. [[%Wwarning: %\%%(%.%# warning%\)%\@!%m,]]
                    .. [[%C %#--> %f:%l:%c,]]
                    .. [[%E  left:%m,%C right:%m %f:%l:%c,%Z,]]
                    .. [[%.%#panicked at \'%m\'\, %f:%l:%c]],
                  relative_file_root = root.relative_file_root,
                },
              }
            end,
          })
        end
      end
      cb(ret)
    end)
  end,
}
