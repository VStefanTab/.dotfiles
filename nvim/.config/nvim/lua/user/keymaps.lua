--TODO: Create separate files for each functionality and require them here.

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

-- TODO: Apply macro to every line

-- Select the whole file
vim.keymap.set("n", "<C-a>", "<cmd>keepjumps normal! ggVG<CR>", { desc = "Select all" })

-- Terminal Open
vim.keymap.set("n", "TT", "<cmd>terminal<CR>", { desc = "Open terminal" })

-- cd in current file direction
-- Directory the navigator starts in: the current file's folder
local function start_dir()
    local name = vim.api.nvim_buf_get_name(0)

    -- Oil buffers have an oil:// name, so ask Oil for the real directory
    if vim.startswith(name, "oil://") then
        local ok, oil = pcall(require, "oil")
        local dir = ok and oil.get_current_dir()
        if dir then
            return vim.fs.normalize(dir)
        end
    end

    if name ~= "" and vim.bo.buftype == "" then
        return vim.fs.normalize(vim.fs.dirname(name))
    end

    return vim.fs.normalize(vim.fn.getcwd())
end

-- Entries of `path`: directories first, then files, each sorted case-insensitively
local function list_entries(path)
    local entries = {}
    for name, type in vim.fs.dir(path) do
        local is_dir = type == "directory"
        if type == "link" then
            local stat = vim.uv.fs_stat(vim.fs.joinpath(path, name))
            is_dir = stat ~= nil and stat.type == "directory"
        end
        table.insert(entries, { name = name, is_dir = is_dir })
    end
    table.sort(entries, function(a, b)
        if a.is_dir ~= b.is_dir then
            return a.is_dir
        end
        return a.name:lower() < b.name:lower()
    end)
    return entries
end

local ns = vim.api.nvim_create_namespace("lcd_navigator")

local function navigate_lcd(start)
    local path, entries = start, {}
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].modifiable = false
    local win

    local function close()
        if win and vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
        win = nil
    end

    -- Show `path`; optionally put the cursor on the entry called `select_name`
    local function show(p, select_name)
        local ok, res = pcall(list_entries, p)
        if not ok then
            vim.notify("Cannot read " .. p, vim.log.levels.WARN)
            return
        end
        path, entries = p, res

        local lines = {}
        for _, e in ipairs(entries) do
            lines[#lines + 1] = " " .. e.name .. (e.is_dir and "/" or "")
        end
        if #lines == 0 then
            lines[1] = " (empty)"
        end

        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        vim.bo[buf].modifiable = false

        vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
        for i, e in ipairs(entries) do
            vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, {
                end_col = #lines[i],
                hl_group = e.is_dir and "Directory" or "Comment",
            })
        end

        local max_h = math.max(3, math.floor(vim.o.lines * 0.3))
        local height = math.min(#lines, max_h)
        local status = vim.o.laststatus > 0 and 1 or 0
        local cfg = {
            relative = "editor",
            style = "minimal",
            border = "rounded",
            width = math.max(vim.o.columns - 2, 10),
            height = height,
            row = math.max(vim.o.lines - vim.o.cmdheight - status - height - 2, 0),
            col = 0,
            title = { { " lcd " .. vim.fn.fnamemodify(p, ":~") .. " ", "Title" } },
            title_pos = "left",
            footer = { { "| j/k move | l enter | e edit | h up | CR ok | q/Esc cancel |", "Comment" } },
            footer_pos = "left",
        }

        if win and vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_set_config(win, cfg)
        else
            win = vim.api.nvim_open_win(buf, true, cfg)
            vim.wo[win].cursorline = true
            vim.wo[win].wrap = false
            vim.wo[win].scrolloff = 2
            vim.wo[win].winhighlight = "NormalFloat:Normal,CursorLine:PmenuSel"
        end

        local row = 1
        if select_name then
            for i, e in ipairs(entries) do
                if e.name == select_name then
                    row = i
                    break
                end
            end
        end
        vim.api.nvim_win_set_cursor(win, { row, 0 })
        vim.cmd("redraw")
    end

    local function current_entry()
        local row = vim.api.nvim_win_get_cursor(win)[1]
        return entries[row]
    end

    local function enter()
        local e = current_entry()
        if e and e.is_dir then
            show(vim.fs.joinpath(path, e.name))
        end
    end

    local function up()
        local parent = vim.fs.dirname(path)
        if parent and parent ~= path then
            show(parent, vim.fs.basename(path))
        end
    end

    local function accept()
        local target = path
        close()
        vim.cmd("lcd " .. vim.fn.fnameescape(target))
        print("lcd -> " .. vim.fn.getcwd())
    end

    local function edit_entry()
        local e = current_entry()
        if not e then
            return
        end
        local target = vim.fs.joinpath(path, e.name)
        close()
        vim.cmd("edit " .. vim.fn.fnameescape(target))
    end

    local function map(keys, fn)
        for _, k in ipairs(type(keys) == "table" and keys or { keys }) do
            vim.keymap.set("n", k, fn, { buffer = buf, nowait = true, silent = true })
        end
    end

    map({ "l", "<Right>", "<Tab>" }, enter)
    map({ "h", "<Left>", "<BS>" }, up)
    map({ "<CR>" }, accept)
    map({ "q", "<Esc>" }, close)
    map({ "<C-n>" }, "j")
    map({ "<C-p>" }, "k")
    map({ "e" }, edit_entry)

    -- Close if focus is lost for any reason
    vim.api.nvim_create_autocmd("WinLeave", {
        buffer = buf,
        once = true,
        callback = function()
            vim.schedule(close)
        end,
    })

    show(path)
end

vim.keymap.set("n", "<Leader>cd", function()
    navigate_lcd(start_dir())
end, { desc = "lcd with interactive directory navigation" })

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
vim.keymap.set("n", "<Leader>tn", "<cmd>tabnew<CR>", { desc = "New tab" })
vim.keymap.set("n", "<Leader>tc", "<cmd>tabclose<CR>", { desc = "Close current tab" })
vim.keymap.set("n", "<Leader>to", "<cmd>tabonly<CR>", { desc = " Close other tabs" })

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

-- Disable completion suggestions
vim.keymap.set({ "n", "i" }, "<A-c>", function()
    vim.g.completion_enabled = not vim.g.completion_enabled
    if not vim.g.completion_enabled then
        require("cmp").close()
    end
    print("Completion: " .. (vim.g.completion_enabled and "on" or "off"))
end, { desc = "Toggle completion" })

-- Get a list of the commands
vim.keymap.set("n", "<Leader>?", function()
    -- mode key (as used by the API) -> subtitle
    local modes = {
        { "n", "Normal" },
        { "i", "Insert" },
        { "x", "Visual" },
        { "t", "Terminal" },
    }

    -- Load every lazy plugin first so their mappings exist
    -- (comment this out if it's too slow or has side effects)
    pcall(function()
        local Config = require("lazy.core.config")
        require("lazy").load({ plugins = vim.tbl_keys(Config.plugins) })
    end)

    local leader = vim.g.mapleader or "\\"
    local function pretty(lhs)
        lhs = lhs:gsub("^<Space>", " ")
        lhs = lhs:gsub("^" .. vim.pesc(leader), "<Leader>")
        return lhs
    end

    -- canonical form of a key sequence, so "<leader>fa" == " fa"
    local function canon(lhs)
        return vim.fn.keytrans(vim.keycode(lhs)):lower()
    end

    local function norm(p)
        if p:sub(1, 1) == "~" then
            p = vim.fn.expand(p)
        end
        return vim.fs.normalize(p):lower()
    end
    local runtime = norm(vim.env.VIMRUNTIME)
    local lazy_root = norm(vim.fn.stdpath("data") .. "/lazy") .. "/"
    local config_root = norm(vim.fn.stdpath("config") .. "/lua/plugins") .. "/"
    local current_buf = vim.api.nvim_get_current_buf()

    -- 1. Where was each mapping defined? (from :verbose <mode>map)
    local sources = {}
    for _, mode in ipairs(modes) do
        local out = vim.fn.execute("verbose " .. mode[1] .. "map")
        local key
        for line in vim.gsplit(out, "\n", { plain = true }) do
            local src = line:match("^%s+Last set from (.+)$")
            if src then
                if key and not sources[key] then
                    sources[key] = src:match("^(.-) line %d+$") or src
                end
            else
                local lhs = line:match("^%a?%s+(%S+)")
                if lhs then
                    local flags = line:match("^%a?%s+%S+%s+([%*&@]+)%s")
                    key = mode[1]
                        .. ":"
                        .. canon(lhs)
                        .. ((flags and flags:find("@")) and "@b" or "")
                else
                    key = nil
                end
            end
        end
    end

    local function source_path(m)
        if m.bufnr_ == nil or m.bufnr_ == current_buf then
            local p = sources[m.mode_ .. ":" .. canon(m.lhs) .. (m.bufnr_ and "@b" or "")]
            if p then
                return norm(p)
            end
        end
        if m.callback then
            local src = debug.getinfo(m.callback, "S").source
            if src:sub(1, 1) == "@" then
                return norm(src:sub(2))
            end
        end
        return ""
    end

    -- 2. Which plugin owns each `keys = {}` entry from your specs?
    local key_owner = {}
    local module_plugins = {} -- "plugins.oil" -> { "oil.nvim" }
    local ok, Config = pcall(require, "lazy.core.config")
    if ok then
        for name, plugin in pairs(Config.plugins) do
            local mod = plugin._ and plugin._.module
            if mod then
                module_plugins[mod] = module_plugins[mod] or {}
                table.insert(module_plugins[mod], name)
            end
            local handlers = plugin._ and plugin._.handlers
            for _, k in pairs(handlers and handlers.keys or {}) do
                local lhs = k.lhs or k[1]
                if lhs then
                    local kmodes = k.mode or "n"
                    if type(kmodes) == "string" then
                        kmodes = { kmodes }
                    end
                    for _, km in ipairs(kmodes) do
                        key_owner[km .. ":" .. canon(lhs)] = name
                        -- "v" in a spec means visual (and select) mode
                        if km == "v" then
                            key_owner["x:" .. canon(lhs)] = name
                        end
                    end
                end
            end
        end
    end

    local function config_plugin_name(path)
        if not vim.startswith(path, config_root) then
            return nil
        end
        local rel = path:sub(#config_root + 1):gsub("%.lua$", "")
        local found = module_plugins["plugins." .. rel:gsub("/", ".")]
        if found and #found == 1 then
            return found[1]
        end
        return rel
    end

    -- 3. Collect mappings: global + every loaded buffer, for each mode
    local all = {}
    for _, mode in ipairs(modes) do
        for _, m in ipairs(vim.api.nvim_get_keymap(mode[1])) do
            m.mode_ = mode[1]
            table.insert(all, m)
        end
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if vim.api.nvim_buf_is_loaded(buf) then
                for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, mode[1])) do
                    m.mode_ = mode[1]
                    m.bufnr_ = buf
                    table.insert(all, m)
                end
            end
        end
    end

    -- 4. Sort them into sections, each split by mode
    local function new_bucket()
        local b = {}
        for _, mode in ipairs(modes) do
            b[mode[1]] = {}
        end
        return b
    end

    local user, default, plugins = new_bucket(), new_bucket(), {}
    local seen = {}
    local function add_plugin(name, entry)
        plugins[name] = plugins[name] or new_bucket()
        table.insert(plugins[name][entry.mode], entry)
    end

    for _, m in ipairs(all) do
        if not m.lhs:find("^<Plug>") then
            local path = source_path(m)

            -- the same buffer-local mapping exists in every Oil/LSP buffer
            local id = table.concat({
                m.mode_,
                canon(m.lhs),
                path,
                m.bufnr_ and "b" or "g",
                m.desc or m.rhs or "",
            }, "|")

            if not seen[id] then
                seen[id] = true
                local entry = {
                    mode = m.mode_,
                    lhs = pretty(m.lhs),
                    text = m.desc or m.rhs or "",
                    buffer = m.bufnr_ ~= nil,
                }
                local owner = key_owner[m.mode_ .. ":" .. canon(m.lhs)]
                    or config_plugin_name(path)
                local lazy_name = path:sub(#lazy_root + 1):match("^([^/]+)")

                if vim.startswith(path, runtime) or vim.startswith(path, "vim/") then
                    table.insert(default[m.mode_], entry)
                elseif owner then
                    add_plugin(owner, entry)
                elseif vim.startswith(path, lazy_root) and lazy_name ~= "lazy.nvim" then
                    add_plugin(lazy_name, entry)
                else
                    table.insert(user[m.mode_], entry)
                end
            end
        end
    end

    -- 4b. Plugin defaults that are not real Vim mappings: read the plugins' configs
    local function add_static(plugin, pmodes, lhs, text)
        if type(pmodes) == "string" then
            pmodes = { pmodes }
        end
        lhs = (lhs:gsub("^<[Ss][Pp][Aa][Cc][Ee]>", "<Space>"))
        local shown = pretty(lhs)
        for _, md in ipairs(pmodes or { "n" }) do
            if md == "v" then
                md = "x"
            end
            if user[md] then -- only the modes we list (n, i, x, t)
                plugins[plugin] = plugins[plugin] or new_bucket()
                local list = plugins[plugin][md]
                local dup = false
                for _, e in ipairs(list) do
                    if e.lhs == shown then
                        dup = true
                        break
                    end
                end
                if not dup then
                    table.insert(list, { mode = md, lhs = shown, text = text, buffer = true })
                end
            end
        end
    end

    -- readable text for an action: string, { "action", desc = "..." }, function
    local function action_text(v)
        if type(v) == "string" then
            return v
        end
        if type(v) == "table" then
            return v.desc or (type(v[1]) == "string" and v[1]) or "<action>"
        end
        return "<function>"
    end

    -- Oil: resolved keymaps (defaults + yours)
    pcall(function()
        for lhs, spec in pairs(require("oil.config").keymaps) do
            if spec then
                add_static(
                    "oil.nvim",
                    type(spec) == "table" and spec.mode or "n",
                    lhs,
                    action_text(spec)
                )
            end
        end
    end)

    -- neo-tree: window mappings (defaults + yours)
    pcall(function()
        local cfg = require("neo-tree").config
        local sets = {
            cfg.window and cfg.window.mappings,
            cfg.filesystem and cfg.filesystem.window and cfg.filesystem.window.mappings,
        }
        for _, set in ipairs(sets) do
            for lhs, spec in pairs(set or {}) do
                if spec and spec ~= "none" then
                    add_static("neo-tree.nvim", "n", lhs, action_text(spec))
                end
            end
        end
    end)

    -- Telescope: picker prompt mappings (defaults + yours)
    pcall(function()
        local actions = require("telescope.actions")
        local function action_name(v)
            if type(v) == "string" then
                return v
            end
            for name, a in pairs(actions) do
                if a == v then
                    return name
                end
            end
            return "<action>"
        end
        local sets = {
            require("telescope.mappings").default_mappings,
            require("telescope.config").values.mappings,
        }
        for _, set in ipairs(sets) do
            for md, keys in pairs(set or {}) do
                for lhs, v in pairs(keys) do
                    if v then
                        add_static("telescope.nvim", md, lhs, action_name(v) .. "  (picker)")
                    end
                end
            end
        end
    end)

    -- nvim-cmp: keys from the active config
    pcall(function()
        local known = {
            ["<C-n>"] = "select next item",
            ["<C-p>"] = "select previous item",
            ["<Down>"] = "select next item",
            ["<Up>"] = "select previous item",
            ["<C-y>"] = "confirm",
            ["<C-e>"] = "abort",
            ["<C-Space>"] = "open completion menu",
            ["<C-b>"] = "scroll docs up",
            ["<C-f>"] = "scroll docs down",
            ["<CR>"] = "confirm",
            ["<Tab>"] = "next item / snippet jump",
            ["<S-Tab>"] = "previous item / snippet jump",
        }
        for lhs in pairs(require("cmp").get_config().mapping or {}) do
            add_static("nvim-cmp", { "i" }, lhs, known[lhs] or "cmp mapping")
        end
    end)

    -- 5. Build the buffer text
    local lines = {}
    local function add_title(title, char)
        table.insert(lines, title)
        table.insert(lines, string.rep(char, #title))
    end

    -- prints a bucket: one "<name> - <mode>" subtitle per mode with mappings
    local function add_bucket(name, bucket)
        local any = false
        for _, mode in ipairs(modes) do
            local entries = bucket[mode[1]]
            if #entries > 0 then
                any = true
                table.sort(entries, function(a, b)
                    return a.lhs < b.lhs
                end)
                add_title(name .. " - " .. mode[2], "-")
                for _, e in ipairs(entries) do
                    table.insert(
                        lines,
                        string.format(
                            "  %-24s %s%s",
                            e.lhs,
                            e.text,
                            e.buffer and "  [buffer]" or ""
                        )
                    )
                end
                table.insert(lines, "")
            end
        end
        if not any then
            table.insert(lines, "  (none)")
            table.insert(lines, "")
        end
    end

    add_title("User Added", "=")
    table.insert(lines, "")
    add_bucket("User Added", user)

    add_title("Default", "=")
    table.insert(lines, "")
    add_bucket("Default", default)

    add_title("Plugin Shortcuts", "=")
    table.insert(lines, "")
    local names = vim.tbl_keys(plugins)
    table.sort(names)
    for _, name in ipairs(names) do
        add_bucket(name, plugins[name])
    end

    vim.cmd("new")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.bo.buftype = "nofile"
    vim.bo.bufhidden = "wipe"
    vim.bo.modifiable = false
end, { desc = "List mappings (normal, insert, visual, terminal)" })

