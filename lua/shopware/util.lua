local M = {}

local islist = vim.islist or vim.tbl_islist

--- Pretty-print a decoded JSON value (vim.json.encode has no indentation).
--- Object keys are emitted alphabetically sorted.
---@param value any
---@param indent? string
---@return string
function M.pretty_json(value, indent)
  indent = indent or ""
  if value == vim.NIL then
    return "null"
  end
  if type(value) ~= "table" then
    return vim.json.encode(value)
  end
  if vim.tbl_isempty(value) then
    return islist(value) and "[]" or "{}"
  end

  local child_indent = indent .. "  "
  local parts = {}
  if islist(value) then
    for _, item in ipairs(value) do
      parts[#parts + 1] = child_indent .. M.pretty_json(item, child_indent)
    end
    return "[\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "]"
  end

  local keys = vim.tbl_keys(value)
  table.sort(keys, function(a, b)
    return tostring(a) < tostring(b)
  end)
  for _, key in ipairs(keys) do
    parts[#parts + 1] = child_indent
      .. vim.json.encode(tostring(key))
      .. ": "
      .. M.pretty_json(value[key], child_indent)
  end
  return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
end

return M
