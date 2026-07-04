local config = require("shopware.config")
local root = require("shopware.root")
local util = require("shopware.util")

local M = {}

-- "url|client_id" -> { access_token = ..., expires_at = unix time }
local tokens = {}

--- Resolve credentials: setup() < environment < project-local .vimshopware.json
---@return table|nil
local function credentials()
  local creds = vim.deepcopy(config.options.api)
  creds.url = os.getenv("SHOPWARE_API_URL") or creds.url
  creds.client_id = os.getenv("SHOPWARE_API_CLIENT_ID") or creds.client_id
  creds.client_secret = os.getenv("SHOPWARE_API_CLIENT_SECRET") or creds.client_secret

  local project = root.find()
  if project then
    local file = root.read_json(project .. "/.vimshopware.json")
    if file then
      creds.url = file.url or creds.url
      creds.client_id = file.client_id or creds.client_id
      creds.client_secret = file.client_secret or creds.client_secret
    end
  end

  if not (creds.url and creds.client_id and creds.client_secret) then
    vim.notify(
      "vim-shopware: Admin API credentials missing.\n"
        .. "Provide url/client_id/client_secret via setup(), $SHOPWARE_API_* env vars,\n"
        .. "or a .vimshopware.json in the project root (create an Integration in the admin).",
      vim.log.levels.WARN
    )
    return nil
  end
  creds.url = creds.url:gsub("/+$", "")
  return creds
end

local function curl(args, cb)
  local cmd = { "curl", "-sS", "--max-time", "30" }
  vim.list_extend(cmd, args)
  vim.system(cmd, { text = true }, function(out)
    vim.schedule(function()
      cb(out)
    end)
  end)
end

local function fetch_token(creds, cb)
  local body = vim.json.encode({
    grant_type = "client_credentials",
    client_id = creds.client_id,
    client_secret = creds.client_secret,
  })
  curl({
    "-X", "POST",
    creds.url .. "/api/oauth/token",
    "-H", "Content-Type: application/json",
    "-d", body,
  }, function(out)
    if out.code ~= 0 then
      vim.notify("vim-shopware: token request failed: " .. (out.stderr or ""), vim.log.levels.ERROR)
      return cb(nil)
    end
    local ok, data = pcall(vim.json.decode, out.stdout or "")
    if not ok or type(data) ~= "table" or not data.access_token then
      vim.notify("vim-shopware: could not authenticate:\n" .. (out.stdout or ""), vim.log.levels.ERROR)
      return cb(nil)
    end
    local entry = {
      access_token = data.access_token,
      expires_at = os.time() + (tonumber(data.expires_in) or 600) - 30,
    }
    tokens[creds.url .. "|" .. creds.client_id] = entry
    cb(entry.access_token)
  end)
end

local function with_token(creds, cb)
  local cached = tokens[creds.url .. "|" .. creds.client_id]
  if cached and cached.expires_at > os.time() then
    return cb(cached.access_token)
  end
  fetch_token(creds, cb)
end

local function show_response(title, out)
  if out.code ~= 0 then
    vim.notify("vim-shopware: request failed: " .. (out.stderr or ""), vim.log.levels.ERROR)
    return
  end

  local text = out.stdout or ""
  local ok, decoded = pcall(vim.json.decode, text)
  if ok then
    text = util.pretty_json(decoded)
  end

  vim.cmd("botright vsplit")
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(text, "\n"))
  vim.api.nvim_win_set_buf(0, buf)
  vim.bo[buf].filetype = "json"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].modifiable = false
  pcall(vim.api.nvim_buf_set_name, buf, "shopware://" .. title .. " (" .. os.date("%H:%M:%S") .. ")")
end

--- Perform an Admin API request and show the JSON response in a scratch buffer.
---@param method string GET/POST/PATCH/DELETE
---@param path string e.g. "/product?limit=5" or "/search/product"
---@param body? string raw JSON request body
function M.request(method, path, body)
  local creds = credentials()
  if not creds then
    return
  end
  if not vim.startswith(path, "/") then
    path = "/" .. path
  end
  if not vim.startswith(path, "/api/") then
    path = "/api" .. path
  end

  with_token(creds, function(token)
    if not token then
      return
    end
    local args = {
      "-X", method,
      creds.url .. path,
      "-H", "Authorization: Bearer " .. token,
      "-H", "Accept: application/json",
      "-H", "Content-Type: application/json",
    }
    if body and body ~= "" then
      vim.list_extend(args, { "-d", body })
    end
    curl(args, function(out)
      show_response(method .. " " .. path, out)
    end)
  end)
end

function M.reset_cache()
  tokens = {}
end

return M
