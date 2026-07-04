if vim.g.loaded_vimshopware then
  return
end
vim.g.loaded_vimshopware = 1

if vim.fn.has("nvim-0.10") == 0 then
  vim.notify("vim-shopware requires Neovim 0.10+", vim.log.levels.ERROR)
  return
end

local command = vim.api.nvim_create_user_command

command("Shopware", function(opts)
  require("shopware.console").run(opts.fargs)
end, {
  nargs = "*",
  complete = function(arglead, cmdline)
    return require("shopware.console").complete(arglead, cmdline)
  end,
  desc = "Run a bin/console command in a terminal split",
})

command("ShopwareRoot", function()
  local dir = require("shopware.root").find()
  vim.notify(dir and ("Shopware root: " .. dir) or "No Shopware project found", vim.log.levels.INFO)
end, { desc = "Show the detected Shopware project root" })

command("ShopwareParent", function()
  require("shopware.navigate").goto_parent()
end, { desc = "Jump to the parent template (sw_extends)" })

command("ShopwareGoto", function()
  require("shopware.navigate").goto_ref()
end, { desc = "Open the @Bundle template reference on the current line" })

command("ShopwareOverrides", function()
  require("shopware.navigate").overrides()
end, { desc = "List all bundles providing/overriding the current template" })

command("ShopwarePlugins", function()
  require("shopware.navigate").plugins()
end, { desc = "Pick a plugin from custom/ and open it" })

command("ShopwareExtend", function()
  require("shopware.extend").extend()
end, { desc = "Create/open an override of the current template (block-aware)" })

command("ShopwareService", function()
  require("shopware.service").goto_service()
end, { desc = "Jump between a service definition (XML) and its PHP class" })

command("ShopwareClass", function()
  require("shopware.service").goto_class()
end, { desc = "Open the fully qualified class name under the cursor" })

command("ShopwareSnippet", function()
  require("shopware.snippet").goto_key()
end, { desc = "Jump to the snippet key under the cursor (create it if missing)" })

command("ShopwareApi", function(opts)
  local fargs = opts.fargs
  local methods = { GET = true, POST = true, PATCH = true, PUT = true, DELETE = true }
  local method, path, body
  if methods[fargs[1]:upper()] then
    method = fargs[1]:upper()
    path = fargs[2]
    body = table.concat(fargs, " ", 3)
  else
    method = "GET"
    path = fargs[1]
    body = table.concat(fargs, " ", 2)
  end
  if not path then
    vim.notify("usage: :ShopwareApi [METHOD] /path [json body]", vim.log.levels.WARN)
    return
  end
  require("shopware.api").request(method, path, body)
end, {
  nargs = "+",
  complete = function(arglead)
    return vim.tbl_filter(function(m)
      return m:find(arglead:upper(), 1, true) == 1
    end, { "GET", "POST", "PATCH", "PUT", "DELETE" })
  end,
  desc = "Perform an Admin API request, e.g. :ShopwareApi GET /product?limit=5",
})

command("ShopwareRefresh", function()
  require("shopware").refresh()
end, { desc = "Clear vim-shopware caches (bundles, console commands, API tokens)" })
