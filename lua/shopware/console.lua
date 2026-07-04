local config = require("shopware.config")
local root = require("shopware.root")

local M = {}

-- project root -> list of console command names, filled lazily for completion
local command_cache = {}

local function console_cmd(extra)
  local cmd = vim.deepcopy(config.options.console.cmd)
  vim.list_extend(cmd, extra or {})
  return cmd
end

--- Run bin/console with the given arguments in a terminal split.
---@param args string[]
function M.run(args)
  local dir = root.require()
  if not dir then
    return
  end
  if #args == 0 then
    args = { "list" }
  end

  vim.cmd(config.options.console.split)
  vim.cmd("enew")
  local cmd = console_cmd(args)
  if vim.fn.has("nvim-0.11") == 1 then
    vim.fn.jobstart(cmd, { cwd = dir, term = true })
  else
    vim.fn.termopen(cmd, { cwd = dir })
  end
  vim.bo.bufhidden = "wipe"
end

--- Names of all available console commands (cached per project).
---@return string[]
function M.command_names()
  local dir = root.find()
  if not dir then
    return {}
  end
  if command_cache[dir] then
    return command_cache[dir]
  end

  local res = vim
    .system(console_cmd({ "list", "--format=json", "--no-ansi" }), { cwd = dir, text = true })
    :wait(15000)
  if not res or res.code ~= 0 or not res.stdout then
    return {}
  end
  local ok, data = pcall(vim.json.decode, res.stdout)
  if not ok or type(data) ~= "table" or type(data.commands) ~= "table" then
    return {}
  end

  local names = {}
  for _, command in ipairs(data.commands) do
    if type(command.name) == "string" and not command.hidden then
      names[#names + 1] = command.name
    end
  end
  table.sort(names)
  command_cache[dir] = names
  return names
end

--- Completion for :Shopware — completes the console command name.
function M.complete(arglead, cmdline)
  -- Only complete the first argument (the command name itself).
  local before_cursor = cmdline:gsub("%S*$", "")
  local parts = vim.split(vim.trim(before_cursor), "%s+", { trimempty = true })
  if #parts > 1 then
    return {}
  end
  return vim.tbl_filter(function(name)
    return name:find(arglead, 1, true) == 1
  end, M.command_names())
end

function M.reset_cache()
  command_cache = {}
end

return M
