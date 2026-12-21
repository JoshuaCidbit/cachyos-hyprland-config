-- Applies the lucid colorscheme under lazy.nvim.
-- Not using lazy.nvim? Put colors/lucid.lua on your runtimepath and call
-- vim.cmd.colorscheme("lucid") yourself.
--
-- vim.g.lucid_transparent = false  -- opaque background, default true

-- VimEnter so plugins shipping highlight groups have loaded first
vim.api.nvim_create_autocmd("VimEnter", {
    once = true,
    group = vim.api.nvim_create_augroup("lucid_colorscheme", { clear = true }),
    callback = function() pcall(vim.cmd.colorscheme, "lucid") end,
})

-- optional = true so this only applies if LazyVim is already installed
return {
    { "LazyVim/LazyVim", optional = true, opts = { colorscheme = "lucid" } },
}
