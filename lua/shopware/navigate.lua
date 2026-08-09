local root = require("shopware.root")

local M = {}

-- project root -> { list = bundle[], by_name = { [name] = bundle } }
-- bundle: { name = "Storefront", views = "/abs/path/Resources/views", dir = "/abs/plugin/dir" }
local bundle_cache = {}

local function plugin_class(dir)
  local composer = root.read_json(dir .. "/composer.json")
  local class = composer and composer.extra and composer.extra["shopware-plugin-class"]
  if type(class) == "string" then
    return class
  end
  return nil
end

local function plugin_name(dir)
  local class = plugin_class(dir)
  if class then
    return class:match("([^\\]+)$")
  end
  return vim.fn.fnamemodify(dir, ":t")
end

local function collect_bundles(project)
  local bundles = {}
  local seen = {}

  -- `always` registers a bundle whose views directory does not exist yet, so
  -- that your own plugins resolve as @Bundle references from the moment
  -- :ShopwareExtend creates the first template in them.
  local function add(name, views, dir, always)
    if name and not seen[views] and (always or vim.fn.isdirectory(views) == 1) then
      seen[views] = true
      bundles[#bundles + 1] = { name = name, views = views, dir = dir }
    end
  end

  -- Core bundles shipped with the platform.
  for _, bundle in ipairs({ "storefront", "administration", "core", "elasticsearch" }) do
    local dir = project .. "/vendor/shopware/" .. bundle
    add(bundle:gsub("^%l", string.upper), dir .. "/Resources/views", dir)
  end

  -- Project plugins.
  for _, base in ipairs({ "/custom/plugins", "/custom/static-plugins" }) do
    for _, dir in ipairs(vim.fn.glob(project .. base .. "/*", true, true)) do
      if vim.fn.isdirectory(dir) == 1 then
        add(plugin_name(dir), dir .. "/src/Resources/views", dir, true)
      end
    end
  end

  -- Apps (no src/ level).
  for _, dir in ipairs(vim.fn.glob(project .. "/custom/apps/*", true, true)) do
    if vim.fn.isdirectory(dir) == 1 then
      add(vim.fn.fnamemodify(dir, ":t"), dir .. "/Resources/views", dir, true)
    end
  end

  -- Plugins installed through composer.
  for _, views in ipairs(vim.fn.glob(project .. "/vendor/*/*/src/Resources/views", true, true)) do
    local dir = vim.fn.fnamemodify(views, ":h:h:h")
    if not dir:find("/vendor/shopware/", 1, true) then
      add(plugin_name(dir), views, dir)
    end
  end

  return bundles
end

local function bundles(project)
  if not bundle_cache[project] then
    local list = collect_bundles(project)
    local by_name = {}
    for _, bundle in ipairs(list) do
      by_name[bundle.name] = by_name[bundle.name] or bundle
    end
    bundle_cache[project] = { list = list, by_name = by_name }
  end
  return bundle_cache[project]
end

--- Cached bundle map for a project root (list + by_name lookup).
function M.bundle_map(project)
  return bundles(project)
end

--- Technical name of a plugin directory (from composer's shopware-plugin-class).
M.plugin_name = plugin_name

--- Find the bundle containing a file and its path relative to the views dir.
---@param file string absolute path
---@return table|nil bundle, string|nil relative template path
function M.bundle_of(file)
  local project = root.find()
  if not project then
    return nil
  end
  for _, bundle in ipairs(bundles(project).list) do
    if vim.startswith(file, bundle.views .. "/") then
      return bundle, file:sub(#bundle.views + 2)
    end
  end
  return nil
end

--- Resolve a "@Bundle/path/to/template.html.twig" reference to a file path.
---@param ref string
---@return string|nil
function M.resolve(ref)
  local project = root.find()
  if not project then
    return nil
  end
  local name, rest = ref:match("^@([^/]+)/(.+)$")
  if not name then
    return nil
  end
  local bundle = bundles(project).by_name[name]
  if not bundle then
    return nil
  end
  local path = bundle.views .. "/" .. rest
  if vim.fn.filereadable(path) == 1 then
    return path
  end
  return nil
end

--- Follow the {% sw_extends %} of the current buffer to the parent template.
function M.goto_parent()
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local ref = line:match("sw_extends%s+['\"]([^'\"]+)['\"]")
      or line:match("{%%%-?%s*extends%s+['\"]([^'\"]+)['\"]")
    if ref then
      local path = M.resolve(ref)
      if path then
        vim.cmd.edit(vim.fn.fnameescape(path))
      else
        vim.notify("vim-shopware: could not resolve " .. ref, vim.log.levels.WARN)
      end
      return
    end
  end
  vim.notify("vim-shopware: no sw_extends/extends tag found in this buffer", vim.log.levels.WARN)
end

--- Open the @Bundle template reference on the current line (nearest to cursor).
---@param opts? { silent?: boolean }
---@return boolean true when a reference was found and opened
function M.goto_ref(opts)
  opts = opts or {}
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1

  local found
  local init = 1
  while true do
    local s, e, ref = line:find("['\"](@[^'\"]+)['\"]", init)
    if not s then
      break
    end
    found = found or ref
    if col >= s and col <= e then
      found = ref
      break
    end
    init = e + 1
  end

  if not found then
    if not opts.silent then
      vim.notify("vim-shopware: no @Bundle reference on this line", vim.log.levels.WARN)
    end
    return false
  end

  local path = M.resolve(found)
  if not path then
    if not opts.silent then
      vim.notify("vim-shopware: could not resolve " .. found, vim.log.levels.WARN)
    end
    return false
  end
  vim.cmd.edit(vim.fn.fnameescape(path))
  return true
end

--- List every bundle that provides/overrides the current template.
function M.overrides()
  local project = root.require()
  if not project then
    return
  end
  local file = vim.api.nvim_buf_get_name(0)
  local rel = file:match("/Resources/views/(.+)$")
  if not rel then
    vim.notify("vim-shopware: current file is not inside a Resources/views directory", vim.log.levels.WARN)
    return
  end

  local hits = {}
  for _, bundle in ipairs(bundles(project).list) do
    local candidate = bundle.views .. "/" .. rel
    if vim.fn.filereadable(candidate) == 1 then
      hits[#hits + 1] = { bundle = bundle, path = candidate, current = candidate == file }
    end
  end

  if #hits <= 1 then
    vim.notify("vim-shopware: no other bundle provides " .. rel, vim.log.levels.INFO)
    return
  end

  vim.ui.select(hits, {
    prompt = "Template " .. rel,
    format_item = function(item)
      return item.bundle.name .. (item.current and "  (current)" or "")
    end,
  }, function(choice)
    if choice and not choice.current then
      vim.cmd.edit(vim.fn.fnameescape(choice.path))
    end
  end)
end

--- Pick a project plugin and jump to its main class (or directory).
function M.plugins()
  local project = root.require()
  if not project then
    return
  end

  local items = {}
  for _, base in ipairs({ "/custom/plugins", "/custom/static-plugins", "/custom/apps" }) do
    for _, dir in ipairs(vim.fn.glob(project .. base .. "/*", true, true)) do
      if vim.fn.isdirectory(dir) == 1 then
        items[#items + 1] = { name = plugin_name(dir), dir = dir }
      end
    end
  end

  if #items == 0 then
    vim.notify("vim-shopware: no plugins found under custom/", vim.log.levels.INFO)
    return
  end

  vim.ui.select(items, {
    prompt = "Shopware plugins",
    format_item = function(item)
      return item.name .. "  —  " .. vim.fn.fnamemodify(item.dir, ":~:.")
    end,
  }, function(choice)
    if not choice then
      return
    end
    local class = plugin_class(choice.dir)
    if class then
      local main = choice.dir .. "/src/" .. class:match("([^\\]+)$") .. ".php"
      if vim.fn.filereadable(main) == 1 then
        vim.cmd.edit(vim.fn.fnameescape(main))
        return
      end
    end
    vim.cmd.edit(vim.fn.fnameescape(choice.dir))
  end)
end

function M.reset_cache()
  bundle_cache = {}
end

return M
