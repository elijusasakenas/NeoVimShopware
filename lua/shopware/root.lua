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

--- Find the Shopware project root for a buffer (defaults to the current one,
--- falling back to the cwd for unnamed buffers).
---@param bufnr? integer
---@return string|nil absolute path of the project root
function M.find(bufnr)
  local start = vim.api.nvim_buf_get_name(bufnr or 0)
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

--- Project root to hand an LSP server for a buffer.
--- A Shopware plugin under custom/plugins/<Name> has its own composer.json, so
--- servers that pick the nearest composer.json root themselves at the plugin
--- directory and then cannot see <shop>/vendor — every Shopware and Symfony
--- class resolves as "not found". Prefer the shop root, and fall back to the
--- usual markers so this stays usable in non-Shopware projects.
---@param bufnr? integer defaults to the current buffer
---@return string
function M.lsp_root(bufnr)
  local path = vim.api.nvim_buf_get_name(bufnr or 0)
  if path == "" then
    return assert(vim.uv.cwd())
  end
  return M.find(bufnr)
    or vim.fs.root(path, { "composer.json", ".git" })
    or vim.fs.dirname(path)
end

function M.reset_cache()
  cache = {}
end

M.read_json = read_json

return M
