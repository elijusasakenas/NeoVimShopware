local M = {}

local cache = {}

local function read_json(path)
  if vim.fn.filereadable(path) == 0 then
    return nil
  end
  local ok, data = pcall(vim.json.decode, table.concat(vim.fn.readfile(path), "\n"))
  if ok and type(data) == "table" then
    return data
  end
  return nil
end

local function is_shopware_root(dir)
  if vim.fn.filereadable(dir .. "/bin/console") == 0 then
    return false
  end
  if vim.fn.isdirectory(dir .. "/vendor/shopware") == 1 then
    return true
  end
  local composer = read_json(dir .. "/composer.json")
  if composer and type(composer.require) == "table" then
    for name in pairs(composer.require) do
      if name:find("^shopware/") then
        return true
      end
    end
  end
  return false
end

--- Find the Shopware project root for the current buffer (or cwd).
---@return string|nil absolute path of the project root
function M.find()
  local start = vim.api.nvim_buf_get_name(0)
  if start == "" then
    start = vim.uv.cwd()
  else
    start = vim.fs.dirname(start)
  end

  if cache[start] ~= nil then
    return cache[start] or nil
  end

  for dir in vim.fs.parents(start .. "/x") do
    if is_shopware_root(dir) then
      cache[start] = dir
      return dir
    end
  end

  cache[start] = false
  return nil
end

--- Like find(), but notifies when no root was found.
---@return string|nil
function M.require()
  local dir = M.find()
  if not dir then
    vim.notify(
      "vim-shopware: no Shopware project found (looked upwards for bin/console + shopware dependencies)",
      vim.log.levels.WARN
    )
  end
  return dir
end

function M.reset_cache()
  cache = {}
end

M.read_json = read_json

return M
