-- Leader key
vim.g.mapleader = " "

-- source init.lua without restarting nvim
-- :luafile % (NOTE: Maybe add a shortcut)

-- diagnostic
-- <Esc>f

-- LSP keybinds
-- gd - go to definition
-- gD - go to Declaration
-- grr - go to referece
-- K - hover documentation (Awesome)
-- gri - go to implementation
-- gra - code actions

-- gc - Comment lines
-- gcc - Comment only current line

-- Change word everywhere locally
-- :%s/search_word/replace_word/g
-- :%s/search_word/replace_word/gc -> this is for confirmation

-- Select the whole file
vim.keymap.set("n", "<C-a>", "<cmd>keepjumps normal! ggVG<CR>", {desc = "Select all"})

-- Terminal Open
vim.keymap.set("n", "TT", "<cmd>terminal<CR>", { desc = "Open terminal" })

-- cd in current file direction
vim.keymap.set("n", "<Leader>cd", function()
    vim.cmd("lcd %:p:h")
    print(vim.fn.getcwd())
end, { desc = "lcd to current file's directory" })

-- Terminal Open In Horizontal Split
vim.keymap.set("n", "T|", "<cmd>split | terminal<CR>", { desc = "Open terminal in Horizontal Split" })

-- Terminal Open In Vertical Split
vim.keymap.set("n", "T_", "<cmd>vsplit | terminal<CR>", { desc = "Open terminal in Vertical Split" })

-- Terminal Mode Exit
vim.keymap.set("t", "<Esc>", "<C-\\><C-n>", { noremap = true, silent = true })

-- Moving half screen down/up
vim.keymap.set("n", "<C-d>", "<C-d>zz", { noremap = true, silent = true })
vim.keymap.set("n", "<C-u>", "<C-u>zz", { noremap = true, silent = true })

-- Move selected code up and down
vim.keymap.set("n", "<A-j>", ":m .+1<CR>==", { desc = "Moving line down" })
vim.keymap.set("n", "<A-k>", ":m .-2<CR>==", { desc = "Moving line up" })
vim.keymap.set(
    "v",
    "<A-j>",
    ":m '>+1<CR>gv=gv",
    { desc = "Move selection down" }
)
vim.keymap.set("v", "<A-k>", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })

-- Opening Diagnostic Window
vim.keymap.set(
    "n",
    "<Esc>f",
    ":lua vim.diagnostic.setqflist()<CR>",
    { noremap = true, silent = true }
)

-- SplitScreen keys
vim.keymap.set(
    "n",
    "<Leader>_",
    ":split<CR>",
    { noremap = true, silent = true }
)
vim.keymap.set(
    "n",
    "<Leader>|",
    ":vsplit<CR>",
    { noremap = true, silent = true }
)

-- Navigate between splits
vim.keymap.set(
    "n",
    "<Leader>h",
    ":wincmd h<CR>",
    { noremap = true, silent = true }
)
vim.keymap.set(
    "n",
    "<Leader>l",
    ":wincmd l<CR>",
    { noremap = true, silent = true }
)
vim.keymap.set(
    "n",
    "<Leader>j",
    ":wincmd j<CR>",
    { noremap = true, silent = true }
)
vim.keymap.set(
    "n",
    "<Leader>k",
    ":wincmd k<CR>",
    { noremap = true, silent = true }
)

-- Resizing split screens equally
vim.o.equalalways = true
vim.keymap.set("n", "<Leader>=", "<C-w>=", { noremap = true, silent = true }) -- Equalize

-- Resize the current split window
-- TODO: Meke left and right work only for vertical and down up only for
-- vertical. Also make the amount work.
local function resize_window(direction, count)
    local amount = count * 6
    local horizontal = direction == "left" or direction == "right"
    local cur = vim.fn.winnr()

    -- winnr("l") etc. returns the current window if there is no neighbor
    local has_after = vim.fn.winnr(horizontal and "l" or "j") ~= cur
    local has_before = vim.fn.winnr(horizontal and "h" or "k") ~= cur

    -- No neighbor on this axis: nothing to resize against
    if not has_after and not has_before then
        return
    end

    local sign = (direction == "right" or direction == "down") and 1 or -1

    -- Last window on this axis: its movable border is the leading one,
    -- so the direction has to be flipped to move that border
    if not has_after then
        sign = -sign
    end

    local prefix = horizontal and "vertical resize " or "resize "
    vim.cmd(prefix .. (sign > 0 and "+" or "-") .. amount)
end

local directions = {
    Left = "left",
    Right = "right",
    Up = "up",
    Down = "down",
}

local arrow_keys = {
    [vim.keycode("<Left>")] = "left",
    [vim.keycode("<Right>")] = "right",
    [vim.keycode("<Up>")] = "up",
    [vim.keycode("<Down>")] = "down",
}

-- <Leader>{digits}<Arrow>, e.g. <Leader>12<Right>
local function resize_with_typed_count(first_digit)
    local digits = first_digit
    while true do
        vim.api.nvim_echo({ { "Resize count: " .. digits } }, false, {})
        vim.cmd("redraw")

        local ok, ch = pcall(vim.fn.getcharstr)
        if not ok then
            return
        end

        if ch:match("^%d$") then
            digits = digits .. ch
        else
            local direction = arrow_keys[ch]
            if direction then
                resize_window(direction, tonumber(digits))
            end
            -- any other key (e.g. <Esc>) cancels
            vim.cmd("echo ''")
            return
        end
    end
end

for n = 1, 9 do
    vim.keymap.set("n", "<Leader>" .. n, function()
        resize_with_typed_count(tostring(n))
    end, { desc = "Resize with count after leader" })
end

-- Count before the leader still works: 12<Leader><Right>
for key, direction in pairs(directions) do
    vim.keymap.set("n", "<Leader><" .. key .. ">", function()
        resize_window(direction, vim.v.count1)
    end, { desc = "Resize window " .. direction })
end

-- Maximizing focused screen
local is_maximized = false

function ToggleFullscreen()
    if is_maximized then
        vim.cmd("wincmd =") -- Restore original layout
        is_maximized = false
    else
        vim.cmd("wincmd |") -- Maximize width
        vim.cmd("wincmd _") -- Maximize height
        is_maximized = true
    end
end

vim.keymap.set(
    "n",
    "<Leader>z",
    ToggleFullscreen,
    { noremap = true, silent = true }
) -- Maximize fullscreen

-- Close all other windows except the current one
vim.keymap.set(
    "n",
    "<Leader>a",
    ":wincmd o<CR>",
    { noremap = true, silent = true }
)

-- Keybinds for edit config
vim.keymap.set("n", "<leader>ev", function()
    vim.cmd("edit $MYVIMRC")
end, { desc = "Edit nvim config" }
)

-- Tabs
-- gt - Goes to the next tab
-- gT - Goes to the previous tab
-- {n}gt - Goes to the {n} tab
vim.keymap.set("n", "<Leader>tn", "<cmd>tabnew<CR>", {desc = "New tab"})
vim.keymap.set("n", "<Leader>tc", "<cmd>tabclose<CR>", {desc = "Close current tab"})
vim.keymap.set("n", "<Leader>to", "<cmd>tabonly<CR>", {desc = " Close other tabs"})

-- Center search
vim.keymap.set("n", "n", "nzzzv", { desc = "Next match (centered)" })
vim.keymap.set("n", "N", "Nzzzv", { desc = "Previous match (centered)" })

-- Also center on * and # (search word under cursor)
vim.keymap.set("n", "*", "*zzzv", { desc = "Search word forward (centered)" })
vim.keymap.set("n", "#", "#zzzv", { desc = "Search word backward (centered)" })

-- Center after confirming a / or ? search
vim.api.nvim_create_autocmd("CmdlineLeave", {
    pattern = { "/", "?" },
    callback = function()
        -- Skip if the search was cancelled with <Esc>
        if vim.v.event.abort then
            return
        end
        -- Wait until the cursor has actually jumped to the match
        vim.schedule(function()
            vim.cmd("normal! zzzv")
        end)
    end,
})

