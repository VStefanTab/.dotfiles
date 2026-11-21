local function close_neo_tree()
    vim.cmd("Neotree toggle")
end

return {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    dependencies = {
        "nvim-lua/plenary.nvim",
        "nvim-tree/nvim-web-devicons",
        "MunifTanjim/nui.nvim",
    },
    config = function()
        require("neo-tree").setup({
            window = {
                width = 30,
                auto_expand_width = false,
            },
            filesystem = {
                use_libuv_file_watcher = true, -- refresh when files change on disk
                follow_current_file = { enabled = true }, -- highlight the file you're editing
            },
        })

        -- Auto-quit when Neo-tree is the last window
        vim.api.nvim_create_autocmd("BufEnter", {
            pattern = "*",
            callback = function()
                if vim.fn.winnr("$") == 1 and vim.bo.filetype == "neo-tree" then
                    vim.cmd("quit")
                end
            end,
        })

        -- Keymap to open Neo-tree
        vim.keymap.set("n", "<C-t>", function()
            if vim.bo.filetype == "neo-tree" then
                vim.cmd("wincmd p")
            else
                vim.cmd("Neotree filesystem reveal left")
            end
        end, { desc = "Toggle Neo-tree / return to editor" })

        -- Keymap to close Neo-tree
        vim.keymap.set("n", "<Esc>t", close_neo_tree, { desc = "Toggle Neo-tree" })
    end,
}

