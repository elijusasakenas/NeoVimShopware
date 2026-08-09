local root = require("shopware.root")
local nav = require("shopware.navigate")

local M = {}

--- Name of the twig block enclosing the cursor (nearest unclosed {% block %}).
---@return string|nil
local function enclosing_block()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(0, 0, row, false)
  local depth = 0
  for i = #lines, 1, -1 do
    local line = lines[i]
    local block = line:match("{%%%-?%s*block%s+([%w_]+)")
    local endblock = line:find("{%%%-?%s*endblock")
    if i == #lines and block then -- cursor line declaring a block counts
      return block
    end
    if block and endblock then -- self-contained one-liner, net zero
    elseif endblock then
      depth = depth + 1
    elseif block then
      if depth == 0 then
        return block
      end
      depth = depth - 1
    end
  end
  return nil
end

--- Writable extension targets: every plugin/app under custom/, even ones
--- that have no views directory yet (it will be created).
local function targets(project, exclude_dir)
  local list = {}
  for _, base in ipairs({ "/custom/plugins", "/custom/static-plugins" }) do
    for _, dir in ipairs(vim.fn.glob(project .. base .. "/*", true, true)) do
      if vim.fn.isdirectory(dir) == 1 and dir ~= exclude_dir then
        list[#list + 1] = { name = nav.plugin_name(dir), views = dir .. "/src/Resources/views", dir = dir }
      end
    end
  end
  for _, dir in ipairs(vim.fn.glob(project .. "/custom/apps/*", true, true)) do
    if vim.fn.isdirectory(dir) == 1 and dir ~= exclude_dir then
      list[#list + 1] = { name = vim.fn.fnamemodify(dir, ":t"), views = dir .. "/Resources/views", dir = dir }
    end
  end
  return list
end

local function block_stub(block)
  return { "{% block " .. block .. " %}", "    {{ parent() }}", "{% endblock %}" }
end

local function extend_into(target, bundle, rel, block)
  local target_file = target.views .. "/" .. rel

  if vim.fn.filereadable(target_file) == 1 then
    vim.cmd.edit(vim.fn.fnameescape(target_file))
    if not block then
      return
    end
    -- Jump to the block if the override already contains it, otherwise append it.
    for lnum, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      if line:match("{%%%-?%s*block%s+" .. block .. "%f[%W]") then
        vim.api.nvim_win_set_cursor(0, { lnum, 0 })
        return
      end
    end
    local last = vim.api.nvim_buf_line_count(0)
    vim.api.nvim_buf_set_lines(0, last, last, false, vim.list_extend({ "" }, block_stub(block)))
    vim.api.nvim_win_set_cursor(0, { last + 3, 0 })
    return
  end

  vim.fn.mkdir(vim.fn.fnamemodify(target_file, ":h"), "p")
  -- A brand-new views/ directory changes the bundle map (see navigate.add).
  nav.reset_cache()
  vim.cmd.edit(vim.fn.fnameescape(target_file))
  local lines = { ("{%% sw_extends '@%s/%s' %%}"):format(bundle.name, rel) }
  if block then
    lines[#lines + 1] = ""
    vim.list_extend(lines, block_stub(block))
  end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  if block then
    vim.api.nvim_win_set_cursor(0, { 4, 0 })
  end
end

--- Create/open an override of the current template in one of your plugins.
--- With the cursor inside a {% block %}, the override gets a stub for exactly
--- that block ({{ parent() }} included).
function M.extend()
  local project = root.require()
  if not project then
    return
  end

  local file = vim.api.nvim_buf_get_name(0)
  local bundle, rel = nav.bundle_of(file)
  if not bundle then
    vim.notify("vim-shopware: current file is not a template of a known bundle", vim.log.levels.WARN)
    return
  end

  local block = enclosing_block()
  local candidates = targets(project, bundle.dir)
  if #candidates == 0 then
    vim.notify("vim-shopware: no plugins found under custom/ to extend into", vim.log.levels.WARN)
    return
  end

  if #candidates == 1 then
    extend_into(candidates[1], bundle, rel, block)
    return
  end

  vim.ui.select(candidates, {
    prompt = ("Extend %s%s in which plugin?"):format(rel, block and (" (block " .. block .. ")") or ""),
    format_item = function(item)
      return item.name
    end,
  }, function(choice)
    if choice then
      extend_into(choice, bundle, rel, block)
    end
  end)
end

return M
