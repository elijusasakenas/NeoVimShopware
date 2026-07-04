local M = {}

M.defaults = {
  console = {
    -- Command used to run the Symfony console, executed from the project root.
    cmd = { "php", "bin/console" },
    -- Window command used to open the terminal split.
    split = "botright 15split",
  },
  api = {
    -- Base URL of the shop, e.g. "http://localhost:8000" (no trailing slash).
    -- Can also come from $SHOPWARE_API_URL or a project-local .vimshopware.json.
    url = nil,
    client_id = nil,
    client_secret = nil,
  },
  -- When true, twig buffers inside a Shopware project get a `gf` mapping that
  -- resolves @Bundle template paths (falls back to the builtin gf).
  keymaps = false,
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
end

return M
