local root = require("shopware.root")

local M = {}

-- project root -> sorted list of { prefix = "Vendor\\Plugin\\", path = "/abs/src" }
local psr4_cache = {}

local function add_composer_map(maps, dir)
  local data = root.read_json(dir .. "/composer.json")
  local psr4 = data and data.autoload and data.autoload["psr-4"]
  if type(psr4) ~= "table" then
    return
  end
  for prefix, path in pairs(psr4) do
    if type(path) == "table" then
      path = path[1]
    end
    if type(path) == "string" then
      maps[#maps + 1] = { prefix = prefix, path = (dir .. "/" .. path):gsub("/+$", "") }
    end
  end
end

--- composer's generated vendor map covers every installed package.
local function add_vendor_autoload(maps, project)
  local file = project .. "/vendor/composer/autoload_psr4.php"
  if vim.fn.filereadable(file) == 0 then
    return
  end
  for _, line in ipairs(vim.fn.readfile(file)) do
    local prefix, dirs = line:match("^%s*'(.-)'%s*=>%s*array%s*%((.+)%)")
    if prefix then
      prefix = prefix:gsub("\\\\", "\\")
      local rel = dirs:match("%$vendorDir%s*%.%s*'([^']*)'")
      local base = rel and (project .. "/vendor" .. rel)
      if not base then
        rel = dirs:match("%$baseDir%s*%.%s*'([^']*)'")
        base = rel and (project .. rel)
      end
      if base then
        maps[#maps + 1] = { prefix = prefix, path = base:gsub("/+$", "") }
      end
    end
  end
end

local function psr4(project)
  if psr4_cache[project] then
    return psr4_cache[project]
  end
  local maps = {}
  add_composer_map(maps, project)
  for _, base in ipairs({ "/custom/plugins", "/custom/static-plugins" }) do
    for _, dir in ipairs(vim.fn.glob(project .. base .. "/*", true, true)) do
      add_composer_map(maps, dir)
    end
  end
  add_vendor_autoload(maps, project)
  table.sort(maps, function(a, b)
    return #a.prefix > #b.prefix
  end)
  psr4_cache[project] = maps
  return maps
end

--- Resolve a fully qualified class name to its file via PSR-4.
---@param project string
---@param fqcn string
---@return string|nil
function M.class_to_file(project, fqcn)
  fqcn = fqcn:gsub("^\\", "")
  for _, map in ipairs(psr4(project)) do
    if fqcn:sub(1, #map.prefix) == map.prefix then
      local path = map.path .. "/" .. fqcn:sub(#map.prefix + 1):gsub("\\", "/") .. ".php"
      if vim.fn.filereadable(path) == 1 then
        return path
      end
    end
  end
  return nil
end

--- FQCN referenced at/above the cursor in a services.xml buffer:
--- class="..." or an id="..." containing a namespace, searching upwards to
--- the enclosing <service>/<argument> tag.
local function xml_class_at_cursor()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  for lnum = row, math.max(1, row - 50), -1 do
    local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
    local class = line:match('class="([^"]+)"')
    if class then
      return class
    end
    local id = line:match('id="([^"]+)"')
    if id and id:find("\\", 1, true) then
      return id
    end
    if lnum < row and line:find("<service") then
      return nil
    end
  end
  return nil
end

--- FQCN declared by the current PHP buffer.
local function php_fqcn()
  local namespace, class
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, 200, false)) do
    namespace = namespace or line:match("^%s*namespace%s+([^;%s]+)")
    class = class
      or line:match("^%s*[%w%s]-class%s+([%w_]+)")
      or line:match("^%s*interface%s+([%w_]+)")
      or line:match("^%s*trait%s+([%w_]+)")
      or line:match("^%s*enum%s+([%w_]+)")
    if namespace and class then
      return namespace .. "\\" .. class
    end
  end
  return nil
end

--- Config XML files worth searching for service definitions.
local function config_files(project)
  local files = {}
  for _, pattern in ipairs({
    "/custom/plugins/*/src/Resources/config/*.xml",
    "/custom/static-plugins/*/src/Resources/config/*.xml",
    "/config/*.xml",
  }) do
    vim.list_extend(files, vim.fn.glob(project .. pattern, true, true))
  end
  return files
end

--- Jump between a service definition (XML) and its PHP class.
function M.goto_service()
  local project = root.require()
  if not project then
    return
  end

  local ft = vim.bo.filetype
  if ft == "xml" then
    local class = xml_class_at_cursor()
    if not class then
      vim.notify("vim-shopware: no service class found at cursor", vim.log.levels.WARN)
      return
    end
    local path = M.class_to_file(project, class)
    if path then
      vim.cmd.edit(vim.fn.fnameescape(path))
    else
      vim.notify("vim-shopware: could not resolve class " .. class, vim.log.levels.WARN)
    end
    return
  end

  if ft ~= "php" then
    vim.notify("vim-shopware: :ShopwareService works in PHP and XML buffers", vim.log.levels.WARN)
    return
  end

  local fqcn = php_fqcn()
  if not fqcn then
    vim.notify("vim-shopware: could not determine the class of this buffer", vim.log.levels.WARN)
    return
  end

  local hits = {}
  for _, file in ipairs(config_files(project)) do
    for lnum, line in ipairs(vim.fn.readfile(file)) do
      if line:find(fqcn, 1, true) then
        hits[#hits + 1] = { file = file, lnum = lnum }
      end
    end
  end

  if #hits == 0 then
    vim.notify("vim-shopware: " .. fqcn .. " is not referenced in any services.xml", vim.log.levels.INFO)
  elseif #hits == 1 then
    vim.cmd.edit(vim.fn.fnameescape(hits[1].file))
    vim.api.nvim_win_set_cursor(0, { hits[1].lnum, 0 })
  else
    vim.ui.select(hits, {
      prompt = "Definitions of " .. fqcn,
      format_item = function(item)
        return vim.fn.fnamemodify(item.file, ":~:.") .. ":" .. item.lnum
      end,
    }, function(choice)
      if choice then
        vim.cmd.edit(vim.fn.fnameescape(choice.file))
        vim.api.nvim_win_set_cursor(0, { choice.lnum, 0 })
      end
    end)
  end
end

--- Open the fully qualified class name under the cursor.
function M.goto_class()
  local project = root.require()
  if not project then
    return
  end
  local cword = vim.fn.expand("<cWORD>")
  local fqcn = cword:match("([%w_]+\\[%w_\\]+)")
  if not fqcn then
    vim.notify("vim-shopware: no namespaced class name under cursor", vim.log.levels.WARN)
    return
  end
  local path = M.class_to_file(project, fqcn)
  if path then
    vim.cmd.edit(vim.fn.fnameescape(path))
  else
    vim.notify("vim-shopware: could not resolve class " .. fqcn, vim.log.levels.WARN)
  end
end

function M.reset_cache()
  psr4_cache = {}
end

return M
