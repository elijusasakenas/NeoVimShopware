# vim-shopware

Work with [Shopware 6](https://www.shopware.com) projects from Neovim.

- **Template navigation** — resolve `@Storefront/...` references, follow
  `{% sw_extends %}` chains to parent templates, and list every bundle that
  overrides the template you're editing.
- **Block-aware extension** — put the cursor in a `{% block %}` of a core
  template, run `:ShopwareExtend`, and get the override file in your plugin
  with `sw_extends` and the block stub already in place.
- **Service navigation** — jump from `services.xml` definitions to the PHP
  class and back, and open any FQCN under the cursor via composer PSR-4.
- **Snippet navigation** — jump from `"myPlugin.key"|trans` to the snippet
  JSON definition; missing keys can be created in all locale files at once.
- **`bin/console` runner** — run any console command in a terminal split,
  with completion of command names.
- **Admin API client** — query a running shop's Admin API from Neovim;
  OAuth (client credentials) is handled automatically and responses open as
  pretty-printed JSON scratch buffers.

The Shopware project root is detected automatically by walking upwards from
the current file (`bin/console` + a `shopware/*` composer dependency), so the
plugin stays dormant outside Shopware projects.

## Requirements

- Neovim **0.10+**
- `curl` (Admin API)
- `php` in `$PATH` (console runner — local setups: symfony CLI, ddev, valet, …)

## Installation

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "elijusasakenas/NeoVimShopware",
  opts = {},
}
```

Setup is optional — everything works with defaults. Available options:

```lua
require("shopware").setup({
  console = {
    cmd = { "php", "bin/console" },   -- executed from the project root
    split = "botright 15split",      -- how the terminal split opens
  },
  api = {
    url = nil,                        -- e.g. "http://localhost:8000"
    client_id = nil,
    client_secret = nil,
  },
  keymaps = false,                    -- true: `gf` in twig buffers resolves @Bundle paths
})
```

## Commands

| Command | Description |
|---|---|
| `:Shopware {args}` | Run `bin/console {args}` in a terminal split (completes command names) |
| `:ShopwareParent` | Jump to the parent template via `sw_extends` |
| `:ShopwareGoto` | Open the `@Bundle/...` reference on the current line |
| `:ShopwareOverrides` | List all bundles providing/overriding the current template |
| `:ShopwareExtend` | Create an override of the current template in your plugin — block-aware: run it inside a `{% block %}` and the stub extends exactly that block with `{{ parent() }}` |
| `:ShopwareService` | Jump between a service definition (`services.xml`) and its PHP class, both directions |
| `:ShopwareClass` | Open the fully qualified class name under the cursor (PSR-4) |
| `:ShopwareSnippet` | Jump to the snippet key under the cursor; offers to create it in all locale files if missing |
| `:ShopwarePlugins` | Pick a plugin from `custom/` and open its main class |
| `:ShopwareApi [METHOD] {path} [body]` | Admin API request, response in a JSON buffer |
| `:ShopwareRoot` | Show the detected project root |
| `:ShopwareRefresh` | Clear caches (bundle map, command list, tokens) |

Examples:

```vim
:Shopware cache:clear
:Shopware plugin:refresh
:Shopware theme:compile

:ShopwareApi /_info/version
:ShopwareApi GET /product?limit=5
:ShopwareApi POST /search/product {"limit": 3, "term": "shirt"}
```

## Admin API credentials

Create an **Integration** in the Shopware admin (Settings → System →
Integrations). Credentials are resolved in this order (later wins):

1. `setup({ api = { ... } })`
2. Environment: `SHOPWARE_API_URL`, `SHOPWARE_API_CLIENT_ID`, `SHOPWARE_API_CLIENT_SECRET`
3. `.vimshopware.json` in the project root:

```json
{
  "url": "http://localhost:8000",
  "client_id": "SWIA...",
  "client_secret": "..."
}
```

> ⚠️ Add `.vimshopware.json` to your (global) gitignore — never commit secrets.

## PHP LSP root

A plugin under `custom/plugins/<Name>` has its own `composer.json`, so PHP
language servers pick *that* directory as the project root and never see
`<shop>/vendor` — every Shopware and Symfony class then reports as
"Class not found". `shopware.root.lsp_root()` returns the shop root instead
(falling back to the usual markers outside Shopware projects):

```lua
{
  "neovim/nvim-lspconfig",
  opts = {
    servers = {
      phpactor = {   -- or intelephense
        root_dir = function(bufnr, on_dir)
          on_dir(require("shopware.root").lsp_root(bufnr))
        end,
      },
    },
  },
}
```

## Health check

```vim
:checkhealth shopware
```

Verifies Neovim version, `curl`/`php`, root detection, console availability
and API credentials.

## License

MIT
