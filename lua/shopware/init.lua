local M = {}

--- Optional setup — the plugin works with defaults without calling this.
---@param opts? table see shopware.config defaults
function M.setup(opts)
  require("shopware.config").setup(opts)

  if require("shopware.config").options.keymaps then
    vim.api.nvim_create_autocmd("FileType", {
      pattern = { "twig", "html.twig" },
      group = vim.api.nvim_create_augroup("VimShopwareKeymaps", { clear = true }),
      callback = function(args)
        if not require("shopware.root").find() then
          return
        end
        vim.keymap.set("n", "gf", function()
          if not require("shopware.navigate").goto_ref({ silent = true }) then
            vim.cmd("normal! gf")
          end
        end, { buffer = args.buf, desc = "Shopware: goto template reference" })
      end,
    })
  end
end

--- Clear all per-project caches (bundles, console commands, API tokens, roots).
function M.refresh()
  require("shopware.root").reset_cache()
  require("shopware.console").reset_cache()
  require("shopware.navigate").reset_cache()
  require("shopware.service").reset_cache()
  require("shopware.api").reset_cache()
  vim.notify("vim-shopware: caches cleared", vim.log.levels.INFO)
end

return M
