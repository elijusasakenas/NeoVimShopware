local root = require("shopware.root")
local nav = require("shopware.navigate")
local util = require("shopware.util")

local M = {}

-- Quoted strings that look like snippet keys but are actually paths/templates.
local NOT_A_KEY = { "twig", "html", "js", "css", "scss", "json", "php", "xml" }

local function looks_like_key(str)
  if str:find("/", 1, true) or str:find("@", 1, true) then
    return false
  end
  local ext = str:match("%.([%w]+)$")
  return not vim.tbl_contains(NOT_A_KEY, ext)
end

--- Snippet key under (or nearest to) the cursor, e.g. "myPlugin.badge.label".
local function key_at_cursor()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  local found
  local init = 1
  while true do
    local s, e, key = line:find("['\"]([%w%-_]+%.[%w%.%-_]+)['\"]", init)
    if not s then
      break
    end
    if looks_like_key(key) then
      if col >= s and col <= e then
        return key
      end
      found = found or key
    end
    init = e + 1
  end
  return found
end

--- All snippet JSON files of every known bundle (storefront + admin snippets).
local function snippet_files(project)
  local files = {}
  for _, bundle in ipairs(nav.bundle_map(project).list) do
    local resources = bundle.views:gsub("/views$", "")
    vim.list_extend(files, vim.fn.glob(resources .. "/snippet/**/*.json", true, true))
    vim.list_extend(files, vim.fn.glob(resources .. "/app/administration/snippet/*.json", true, true))
  end
  return files
end

local function traverse(data, segments)
  local node = data
  for _, segment in ipairs(segments) do
    if type(node) ~= "table" then
      return nil
    end
    node = node[segment]
  end
  return node
end

--- Approximate line of the key: match the segments top-down in file order.
local function key_line(lines, segments)
  local lnum = 1
  for _, segment in ipairs(segments) do
    local needle = '"' .. segment .. '"'
    local found
    for i = lnum, #lines do
      if lines[i]:find(needle, 1, true) then
        found = i
        break
      end
    end
    if not found then
      return nil
    end
    lnum = found
  end
  return lnum
end

local function jump(hit)
  if not hit then -- picker cancelled
    return
  end
  vim.cmd.edit(vim.fn.fnameescape(hit.file))
  if hit.lnum then
    vim.api.nvim_win_set_cursor(0, { hit.lnum, 0 })
  end
end

--- Insert the key (empty value) into every locale file of the chosen plugin.
local function create_key(project, key, segments)
  local plugins = {}
  for _, base in ipairs({ "/custom/plugins", "/custom/static-plugins" }) do
    for _, dir in ipairs(vim.fn.glob(project .. base .. "/*", true, true)) do
      if vim.fn.isdirectory(dir) == 1 then
        plugins[#plugins + 1] = { name = nav.plugin_name(dir), dir = dir }
      end
    end
  end
  if #plugins == 0 then
    vim.notify("vim-shopware: no plugins under custom/ to create the snippet in", vim.log.levels.WARN)
    return
  end

  vim.ui.select(plugins, {
    prompt = ("Snippet '%s' not found — create it in which plugin?"):format(key),
    format_item = function(item)
      return item.name
    end,
  }, function(choice)
    if not choice then
      return
    end
    local files = vim.fn.glob(choice.dir .. "/src/Resources/snippet/**/*.json", true, true)
    if #files == 0 then
      local file = choice.dir .. "/src/Resources/snippet/en_GB/storefront.en-GB.json"
      vim.fn.mkdir(vim.fn.fnamemodify(file, ":h"), "p")
      vim.fn.writefile({ "{}" }, file)
      files = { file }
    end

    local touched = {}
    for _, file in ipairs(files) do
      local data = root.read_json(file) or {}
      local node = data
      local conflict = false
      for i = 1, #segments - 1 do
        local segment = segments[i]
        if node[segment] == nil then
          node[segment] = {}
        elseif type(node[segment]) ~= "table" then
          conflict = true
          break
        end
        node = node[segment]
      end
      if conflict then
        vim.notify("vim-shopware: key conflicts with an existing value in " .. file, vim.log.levels.WARN)
      elseif node[segments[#segments]] == nil then
        node[segments[#segments]] = ""
        vim.fn.writefile(vim.split(util.pretty_json(data), "\n"), file)
        touched[#touched + 1] = file
      end
    end

    if #touched > 0 then
      vim.notify(("vim-shopware: added '%s' to %d snippet file(s)"):format(key, #touched), vim.log.levels.INFO)
      local lines = vim.fn.readfile(touched[1])
      jump({ file = touched[1], lnum = key_line(lines, segments) })
    end
  end)
end

--- Jump to the snippet key under the cursor; offer to create it when missing.
function M.goto_key()
  local project = root.require()
  if not project then
    return
  end
  local key = key_at_cursor()
  if not key then
    vim.notify("vim-shopware: no snippet key found on this line", vim.log.levels.WARN)
    return
  end

  local segments = vim.split(key, ".", { plain = true })
  local hits = {}
  for _, file in ipairs(snippet_files(project)) do
    local data = root.read_json(file)
    if data and traverse(data, segments) ~= nil then
      hits[#hits + 1] = { file = file, lnum = key_line(vim.fn.readfile(file), segments) }
    end
  end

  if #hits == 0 then
    create_key(project, key, segments)
  elseif #hits == 1 then
    jump(hits[1])
  else
    vim.ui.select(hits, {
      prompt = "Snippet " .. key,
      format_item = function(item)
        return vim.fn.fnamemodify(item.file, ":~:.")
      end,
    }, jump)
  end
end

return M
