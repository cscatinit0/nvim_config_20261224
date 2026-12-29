-- All custom keys. Loaded by require("keymaps") in init.lua.
-- Keys at the top work everywhere. Keys inside a function work in one buffer only:
-- the function runs when a language server starts, or when that window opens.
-- The text after each key is what :Keymaps shows (lua/key_maps.lua).

-- Space is the "leader" key that starts custom shortcuts
vim.g.mapleader = " "

-- "state_own" has the line in this file for each key: state_own[buffer, or 0 for everywhere][text]
local Keymaps = { state_own = {} }

---@param modes string|string[]
---@param key string
---@param action string|function
---@param text string
---@param opts? table
local function map(modes, key, action, text, opts)
  opts = vim.tbl_extend("force", opts or {}, { desc = text })
  local buf = opts.buffer or 0
  Keymaps.state_own[buf] = Keymaps.state_own[buf] or {}
  Keymaps.state_own[buf][text] = Keymaps.state_own[buf][text] or debug.getinfo(2, "l").currentline
  vim.keymap.set(modes, key, action, opts)
end

-- ==================== Everywhere ====================
map("n", "-", "<cmd>Explorer<cr>", "Show the current file in the project tree")
map({ "n", "x", "i" }, "<F1>", "<Esc><cmd>Help<cr>", "List of the commands of this config")
map("n", "<leader>s", "<cmd>Search<cr>", "Search window")
map("n", "<leader>m", function() require("bookmarks").toggle() end, "Mark the line, or remove its mark")
map("n", "<leader>e", vim.diagnostic.open_float, "Full error message")

-- Ctrl-\ Ctrl-e: list of errors, warnings, info and notes in all files (lua/error_list.lua)
map("n", "<C-\\><C-e>", function() require("error_list")() end, "List of errors and warnings")
-- Enter in this list shows the error in the code window, and the cursor stays in the list.
-- Other lists, such as references, keep the normal Enter.
---@param buf integer
function Keymaps.errorList(buf)
  map("n", "<CR>", function()
    local result = vim.w.quickfix_title == "Diagnostics" and "<CR><C-w>p" or "<CR>"

    return result
  end, "Show the error, and stay in the list", { buffer = buf, expr = true })
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "qf",
  callback = function(ev) Keymaps.errorList(ev.buf) end,
})

-- Ctrl-[ Ctrl-s: show the current file in the project tree (lua/explorer.lua). WezTerm sends û for Ctrl-[
map("n", "û<C-s>", "<cmd>Explorer<cr>", "Show the current file in the project tree (Ctrl-[ Ctrl-S in WezTerm)")

-- Neovim maps K to hover info when a language server starts, but only if K has no map.
-- This one keeps Vim's own K. Hover info is on Ctrl-k Ctrl-i.
map("n", "K", "K", "Look up the word under the cursor (keywordprg)")

-- Space t opens a terminal; Esc Esc leaves typing mode in it
map("n", "<leader>t", "<cmd>botright 12split | terminal<cr>", "Terminal")
map("t", "<Esc><Esc>", [[<C-\><C-n>]], "Leave typing mode in the terminal")

-- Ctrl-k c: comment; Ctrl-k u: uncomment (Ctrl may stay held for the second key)
local Comment = require("comment")
for _, key in ipairs({ "c", "<C-c>" }) do
  map({ "n", "x" }, "<C-k>" .. key, function() Comment(true) end, "Comment the lines")
end
for _, key in ipairs({ "u", "<C-u>" }) do
  map({ "n", "x" }, "<C-k>" .. key, function() Comment(false) end, "Uncomment the lines")
end

-- Ctrl-k Ctrl-d: format the file, or only the selection
map({ "n", "x" }, "<C-k><C-d>", function()
  -- Neovim formats the whole file for a Ctrl-v block, so select its lines instead
  if vim.fn.mode() == "\22" then
    vim.cmd("normal! V")
  end
  vim.lsp.buf.format({ timeout_ms = 5000 })   -- the first time in a .razor file takes longer than the normal 1 second
end, "Format the file or the selection")

-- WezTerm sends þ for Ctrl-Space and ý for Ctrl-.
for _, key in ipairs({ "<C-Space>", "þ" }) do
  map("i", key, function() vim.lsp.completion.get() end, "Open the suggestion list (þ is Ctrl-Space in WezTerm)")
end
for _, key in ipairs({ "<C-.>", "ý" }) do
  map({ "n", "x", "i" }, key, function() vim.lsp.buf.code_action() end, "Code actions (ý is Ctrl-. in WezTerm)")
end

-- Suggestion list open: Enter accepts the selected item, or only closes the list.
-- Esc closes it and keeps what you typed. List closed: both keys work as usual.
map("i", "<CR>", function() return vim.fn.pumvisible() == 1 and "<C-y>" or "<CR>" end,
  "Accept the selected suggestion, or start a new line", { expr = true })
map("i", "<Esc>", function() return vim.fn.pumvisible() == 1 and "<C-e>" or "<Esc>" end,
  "Close the suggestion list, or leave insert mode", { expr = true })

-- ==================== After a language server starts (init.lua) ====================
---@param buf integer
function Keymaps.lsp(buf)
  local opts = { buffer = buf }
  map("n", "gd", vim.lsp.buf.definition, "Go to definition", opts)
  map("n", "<F12>", vim.lsp.buf.definition, "Go to definition", opts)
  map("n", "<C-k><C-i>", vim.lsp.buf.hover, "Hover info", opts)
end

-- ==================== In the projects list (lua/my_projects.lua) ====================
---@param buf integer
---@param close function
---@param open function
function Keymaps.projects(buf, close, open)
  local opts = { buffer = buf, nowait = true }
  map("n", "q", close, "Close the list", opts)
  map("n", "<Esc>", close, "Close the list", opts)
  map("n", "<CR>", open, "Open the project", opts)
end

-- ==================== In the commands list (lua/help.lua) ====================
---@param buf integer
---@param close function
---@param open function
function Keymaps.help(buf, close, open)
  local opts = { buffer = buf, nowait = true }
  map("n", "q", close, "Close the list", opts)
  map("n", "<Esc>", close, "Close the list", opts)
  map("n", "<CR>", open, "Open the file of the module", opts)
end

-- ==================== In the bookmarks window (lua/bookmarks.lua) ====================
-- "run" holds the functions of the bookmarks window
---@param input integer
---@param list integer
---@param scopeCount integer
---@param run table<string, any>
function Keymaps.bookmarks(input, list, scopeCount, run)
  local both = { "n", "i" }
  for buf, modes in pairs({ [input] = both, [list] = "n" }) do   -- the list keeps its typing keys
    local opts = { buffer = buf, nowait = true }
    for i = 1, math.min(scopeCount, 9) do
      map(modes, "<M-" .. i .. ">", function() run.selectScope(i) end, "Search in scope " .. i, opts)
    end
    map(modes, "<Tab>", function() run.nextScope(1) end, "Next scope", opts)
    map(modes, "<S-Tab>", function() run.nextScope(-1) end, "Previous scope", opts)
    map("n", "<CR>", run.openBookmark, "Open the bookmark", opts)
  end

  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<Esc>", run.goToList, "Go to the list", opts)
  -- Leave insert mode first, so the cursor lands exactly on the line
  map("i", "<CR>", [[<C-\><C-n><CR>]], "Open the selected line", { buffer = input, remap = true })

  opts = { buffer = list, nowait = true }
  map("n", "/", run.goToFilter, "Go to the filter", opts)
  map("n", "q", run.close, "Close the window", opts)
  map("n", "<Esc>", run.close, "Close the window", opts)
end

-- ==================== In the buffers window (lua/buffers.lua) ====================
-- "run" holds the functions of that window
---@param input integer
---@param list integer
---@param run table<string, any>
function Keymaps.buffers(input, list, run)
  local both = { "n", "i" }
  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<CR>", run.open, "Show the buffer", opts)
  map(both, "<Esc>", run.goToList, "Go to the list", opts)

  opts = { buffer = list, nowait = true }
  map("n", "<CR>", run.open, "Show the buffer", opts)
  map("n", "s", run.openRight, "Open the buffer in a split on the right", opts)
  map("n", "dd", run.closeBuffers, "Close the buffer", opts)
  map("x", "d", run.closeBuffers, "Close the selected buffers", opts)
  map("n", "/", run.goToFilter, "Go to the filter", opts)
  map("n", "q", run.close, "Close the window", opts)
  map("n", "<Esc>", run.close, "Close the window", opts)
end

-- ==================== In the recent files window (lua/recent_files.lua) ====================
-- "run" holds the functions of that window
---@param input integer
---@param list integer
---@param run table<string, any>
function Keymaps.recentFiles(input, list, run)
  local both = { "n", "i" }
  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<CR>", run.open, "Open the file", opts)
  map(both, "<Esc>", run.goToList, "Go to the list", opts)

  opts = { buffer = list, nowait = true }
  map("n", "<CR>", run.open, "Open the file", opts)
  map("n", "s", run.openRight, "Open the file in a split on the right", opts)
  map("n", "dd", run.remove, "Remove the file from the list", opts)
  map("x", "d", run.remove, "Remove the selected files from the list", opts)
  map("n", "/", run.goToFilter, "Go to the filter", opts)
  map("n", "q", run.close, "Close the window", opts)
  map("n", "<Esc>", run.close, "Close the window", opts)
end

-- ==================== In the project tree (lua/explorer.lua) ====================
-- "run" holds the functions of that window
---@param input integer
---@param marks integer
---@param list integer
---@param run table<string, any>
function Keymaps.explorer(input, marks, list, run)
  local both = { "n", "i" }
  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<CR>", function() run.select() end, "Open the file, or open and close the folder", opts)
  map(both, "<Esc>", run.goToList, "Go to the list", opts)

  opts = { buffer = list, nowait = true }
  map("n", "<CR>", function() run.select() end, "Open the file, or open and close the folder", opts)
  map("n", "<C-p>", function() run.select() end, "Open the file, or open and close the folder", opts)
  map("n", "<C-s>", function() run.select("right") end, "Open the file in a split on the right", opts)
  map("n", "<C-h>", function() run.select("below") end, "Open the file in a split below", opts)
  map("n", "<C-t>", function() run.select("tab") end, "Open the file in a new tab", opts)
  map("n", "-", run.parent, "Go to the folder above, also above the top of the tree", opts)
  map("n", "_", run.showDirectory, "Show the current directory of Neovim", opts)
  map("n", "`", function() run.changeDirectory("cd") end, "Make this folder the current directory", opts)
  map("n", "g~", function() run.changeDirectory("tcd") end, "Make this folder the current directory of the tab", opts)
  map("n", "gx", run.openInSystem, "Open the file with its program in the system", opts)
  map("n", "gs", run.toggleSort, "Sort by name, or the newest files first", opts)
  map("n", "<C-l>", run.refresh, "Read the files again", opts)
  map("n", "<C-c>", run.close, "Close the window", opts)
  map("n", "g?", run.showKeys, "List the keys of the tree", opts)
  -- Edit the tree as text. :w saves the changes (lua/tree_lines.lua has these functions).
  local edit = run.edit
  map("n", "dd", function() edit.takeLines("delete") end, "Delete or cut the file or folder", opts)
  map("n", "yy", function() edit.takeLines("yank") end, "Copy the file or folder", opts)
  map("x", "d", function() edit.takeSelection("delete") end, "Delete or cut the selected files", opts)
  map("x", "x", function() edit.takeSelection("delete") end, "Delete or cut the selected files", opts)
  map("x", "y", function() edit.takeSelection("yank") end, "Copy the selected files, or part of a name", opts)
  map("n", "p", function() edit.paste(false) end, "Paste below, or into the open or new folder", opts)
  map("n", "P", function() edit.paste(true) end, "Paste above", opts)
  map("n", "o", function() edit.newLine(false) end, "New file below, or in the open or new folder", opts)
  map("n", "O", function() edit.newLine(true) end, "New file above", opts)
  map("n", "cc", function() edit.changeName() end, "Change the name", opts)
  map("n", "S", function() edit.changeName() end, "Change the name", opts)
  map("i", "<CR>", function() edit.newLine(false, true) end, "New file on the next line", opts)
  for _, key in ipairs({ "<BS>", "<C-w>", "<C-u>" }) do
    map("i", key, function() return edit.erase(key) end, "Erase, but only in the name",
      { buffer = list, nowait = true, expr = true, replace_keycodes = true })
  end
  map("n", "g.", run.toggleHidden, "Show or hide hidden files", opts)
  map("n", "<Tab>", run.goToMarks, "Go to the marked files", opts)

  opts = { buffer = marks, nowait = true }
  map("n", "<CR>", run.selectMark, "Open the marked file, or show the folder in the tree", opts)
  map("n", "<Tab>", run.goToList, "Go to the tree", opts)
  map("n", "dd", run.toggleMark, "Remove the mark", opts)

  for buf, modes in pairs({ [input] = both, [marks] = "n", [list] = "n" }) do
    opts = { buffer = buf, nowait = true }
    map(modes, "<M-1>", run.goToMarks, "Go to the marked files", opts)
    map(modes, "<M-2>", run.goToList, "Go to the tree", opts)
  end
  for _, buf in ipairs({ marks, list }) do
    opts = { buffer = buf, nowait = true }
    map("n", "<leader>m", run.toggleMark, "Mark the file or folder, or remove its mark", opts)
    map("n", "/", run.goToFilter, "Go to the filter", opts)
    map("n", "<lt>", function() run.changeWidth(-vim.v.count1) end, "Make the window narrower", opts)
    map("n", ">", function() run.changeWidth(vim.v.count1) end, "Make the window wider", opts)
    map("n", "q", run.close, "Close the window", opts)
    map("n", "<Esc>", run.close, "Close the window", opts)
  end
end

-- ==================== In the :Keymaps window (lua/key_maps.lua) ====================
-- "run" holds the functions of that window
---@param input integer
---@param list integer
---@param run table<string, any>
function Keymaps.keyMaps(input, list, run)
  local both = { "n", "i" }
  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<PageDown>", function() run.movePage(1) end, "Next page of the list", opts)
  map(both, "<PageUp>", function() run.movePage(-1) end, "Previous page of the list", opts)
  map(both, "<CR>", run.open, "Show where the key is defined, or its help", opts)
  map(both, "<Esc>", run.goToList, "Go to the list", opts)

  opts = { buffer = list, nowait = true }
  map("n", "<CR>", run.open, "Show where the key is defined, or its help", opts)
  map("n", "/", run.goToFilter, "Go to the filter", opts)
  map("n", "q", run.close, "Close the window", opts)
  map("n", "<Esc>", run.close, "Close the window", opts)
end

-- ==================== In the search window (lua/module_search.lua) ====================
-- "run" holds the functions of the search window
---@param input integer
---@param results integer
---@param scopeCount integer
---@param run table<string, any>
function Keymaps.search(input, results, scopeCount, run)
  local both = { "n", "i" }
  for _, buf in ipairs({ input, results }) do
    local opts = { buffer = buf, nowait = true }
    for i = 1, math.min(scopeCount, 9) do
      map(both, "<M-" .. i .. ">", function() run.selectScope(i) end, "Search in scope " .. i, opts)
    end
    map(both, "<Tab>", function() run.nextScope(1) end, "Next scope", opts)
    map(both, "<S-Tab>", function() run.nextScope(-1) end, "Previous scope", opts)
    map(both, "<M-c>", run.changeCase, "Match case on or off", opts)
    map(both, "<M-r>", run.changeRegex, "Regex on or off", opts)
    map("n", "<CR>", run.openResult, "Open the result", opts)
  end

  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<PageDown>", function() run.movePage(1) end, "Next page of the list", opts)
  map(both, "<PageUp>", function() run.movePage(-1) end, "Previous page of the list", opts)
  map(both, "<Esc>", run.goToResults, "Go to the results", opts)
  -- Leave insert mode first, so the cursor lands exactly on the match
  map("i", "<CR>", [[<C-\><C-n><CR>]], "Open the selected line", { buffer = input, remap = true })

  opts = { buffer = results, nowait = true }
  -- These don't close the search: only :q! does
  map("n", "<Esc>", "<Nop>", "Does nothing here (:q! closes)", opts)
  map("n", "q", "<Nop>", "Does nothing here (:q! closes)", opts)
  map("n", "i", run.goToInput, "Go to the search text", opts)
  map("n", "a", run.goToInput, "Go to the search text", opts)
end

return Keymaps
