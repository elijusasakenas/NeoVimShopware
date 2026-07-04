local M = {}

function M.check()
  local health = vim.health

  health.start("vim-shopware")

  if vim.fn.has("nvim-0.10") == 1 then
    health.ok("Neovim >= 0.10")
  else
    health.error("Neovim 0.10 or newer is required (vim.system)")
  end

  for _, exe in ipairs({ "curl", "php" }) do
    if vim.fn.executable(exe) == 1 then
      health.ok(exe .. " found: " .. vim.fn.exepath(exe))
    else
      health.warn(exe .. " not found in $PATH")
    end
  end

  local project = require("shopware.root").find()
  if project then
    health.ok("Shopware project root: " .. project)
    local names = require("shopware.console").command_names()
    if #names > 0 then
      health.ok(("bin/console reachable (%d commands)"):format(#names))
    else
      health.warn("could not list bin/console commands (is PHP set up for this project?)")
    end
  else
    health.info("no Shopware project detected from the current directory (this is fine outside a project)")
  end

  local api = vim.deepcopy(require("shopware.config").options.api)
  api.url = os.getenv("SHOPWARE_API_URL") or api.url
  api.client_id = os.getenv("SHOPWARE_API_CLIENT_ID") or api.client_id
  api.client_secret = os.getenv("SHOPWARE_API_CLIENT_SECRET") or api.client_secret
  if project then
    local file = require("shopware.root").read_json(project .. "/.vimshopware.json")
    if file then
      api.url = file.url or api.url
      api.client_id = file.client_id or api.client_id
      api.client_secret = file.client_secret or api.client_secret
    end
  end
  if api.url and api.client_id and api.client_secret then
    health.ok("Admin API credentials configured for " .. api.url)
  else
    health.info("Admin API credentials not configured (:ShopwareApi will not work until they are)")
  end
end

return M
