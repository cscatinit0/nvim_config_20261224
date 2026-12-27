-- :Keymaps lists all keys in one window, with a filter: ours, those of plugins, and Neovim's own.
-- Loaded by require("key_maps") in init.lua. The keys themselves are in lua/keymaps.lua.
--
-- ======================= HOW TO USE =========================
-- :Keymaps   open the list. From a selection, the keys for selected text come first.
--
-- In the list:
--   /          go to the filter
--   Enter      show where the key is defined, or its help page
--   q or Esc   close
-- In the filter, type words in any order. A capital letter makes it match case:
--   Up, Down, PageUp, PageDown   pick a key
--   Enter      as in the list
--   Esc        go to the list
--
-- A line is: key, mode, where it comes from, what it does. The filter searches all of them, so
-- "mine" shows only our keys, and "insert ctrl" the Ctrl keys of insert mode. <C-k> works too.
--
-- Order: keys that only the current file or window has ("here"), our keys, our keys in other
-- windows, keys of plugins and Neovim's default maps, built-in keys. In each of these groups,
-- the keys for the current mode come first.
-- Keys that another key replaces are not listed.
-- ============================================================

-- ==================== EDIT SETTINGS HERE ====================
local WIDTH_PART = 0.9    -- part of the screen the window covers
local HEIGHT_PART = 0.7
-- ============================================================

local Keymaps = require("keymaps")
local ListWindow = require("list_window")
local Utils = require("utils")
local KEYS_FILE = vim.fs.normalize(vim.fn.stdpath("config") .. "/lua/keymaps.lua")
local MODE_NAMES = {
  n = "normal", x = "visual", s = "select", i = "insert", o = "operator", c = "command", t = "terminal",
}
local MODE_ORDER = { "n", "x", "s", "i", "o", "c", "t" }   -- "x" before "s": see add()
local g_window      -- the open window, or nil
local g_rows = {}   -- all keys
local g_shown = {}  -- the keys in the list

-- Keys that exist only in some windows. Each function sets them in the given buffers.
local function doNothing()
end
local NO_ACTIONS = setmetatable({}, { __index = function() return doNothing end })
local PLACES = {
  { "language server", function(a) Keymaps.lsp(a) end },
  { "error list",      function(a) Keymaps.errorList(a) end },
  { "projects list",   function(a) Keymaps.projects(a, doNothing, doNothing) end },
  { "modules list",    function(a) Keymaps.tools(a, doNothing, doNothing) end },
  { "bookmarks",       function(a, b) Keymaps.bookmarks(a, b, 4, NO_ACTIONS) end },
  { "buffers window",  function(a, b) Keymaps.buffers(a, b, NO_ACTIONS) end },
  { "recent files",    function(a, b) Keymaps.recentFiles(a, b, NO_ACTIONS) end },
  { "project tree",    function(a, b, c) Keymaps.treeFile(a, b, c, NO_ACTIONS) end },
  { "search window",   function(a, b) Keymaps.search(a, b, 5, NO_ACTIONS) end },
  { "keymaps window",  function(a, b) Keymaps.keyMaps(a, b, NO_ACTIONS) end },
}

-- ==================== Collect the keys ====================

-- One way to write each key, such as <C-K>c, to compare keys
---@param key string
---@return string
local function sameForm(key)
  local result = vim.fn.keytrans(vim.api.nvim_replace_termcodes(key, true, true, true))

  return result
end

-- <C-K>c becomes "Ctrl-K c"
---@param key string
---@return string
local function readable(key)
  local result
  local text = key:gsub("<([CMS]%-[^>]+)>", function(name)
    local result = " " .. name:gsub("C%-", "Ctrl-"):gsub("M%-", "Alt-"):gsub("S%-", "Shift-") .. " "

    return result
  end)
  text = text:gsub("<lt>", "<"):gsub("<Bslash>", "\\"):gsub("Bslash", "\\"):gsub("<Bar>", "|")
  text = text:gsub("<CR>", " Enter "):gsub("<(%a%w*)>", " %1 ")
  result = vim.trim((text:gsub("%s+", " ")))

  return result
end

local g_builtIn   -- the built-in keys, read from the help once

-- The rows of the tables in doc/index.txt
---@param lines string[]
---@return table[]
local function parseIndex(lines)
  local result = {}
  local sections = {
    ["1."] = { "i" }, ["2."] = { "n" }, ["2.1"] = { "x", "o" }, ["2.6"] = { "o" }, ["3."] = { "x" }, ["4."] = { "c" },
  }
  local modes, last
  for _, line in ipairs(lines) do
    local section = line:match("^(%d%.%d?) %u")
    if section == "5." then
      break   -- after the keys come the : commands
    end
    if section then
      modes, last = sections[section] or sections[section:sub(1, 2)], nil
    end
    line = line:gsub("\194\160", " ")   -- special spaces
    local tag, key, text = line:match("^([^\t]*)\t+([^\t]+)\t(.*)$")
    local more = line:match("^\t\t\t+%s*(.*)$")
    if more then
      if last then
        last.text = vim.trim(last.text .. " " .. more)
      end
    elseif modes and tag and (tag:find("^[|*'].+[|*']$") or tag:find("^ +$")) then
      last = { modes = modes, key = vim.trim(key), tag = tag:match("^[|*](.+)[|*]$"), text = vim.trim(text) }
      table.insert(result, last)
    else
      last = nil
    end
  end

  return result
end

-- Neovim's help has a table of all built-in keys for each mode, in doc/index.txt
---@return table[]
local function readBuiltIn()
  local result
  local file = vim.env.VIMRUNTIME .. "/doc/index.txt"
  if vim.fn.filereadable(file) == 0 then
    Utils.warn("Built-in keys are missing, because this file was not found: " .. file)
  end
  local items = {
    { modes = { "t" }, key = "CTRL-\\ CTRL-N", tag = "CTRL-\\_CTRL-N",   text = "go to Normal mode" },
    { modes = { "t" }, key = "CTRL-\\ CTRL-O", tag = "t_CTRL-\\_CTRL-O", text = "execute one normal mode command" },
  }
  vim.list_extend(items, parseIndex(Utils.readLines(file)))
  for i = #items, 1, -1 do
    local item = items[i]
    -- Two keys with one text: only the second one has it
    if item.text == "" and items[i + 1] then
      item.text = items[i + 1].text
    end
    -- In these two modes, a number before the text points to a note
    if item.modes[1] == "n" or item.modes[1] == "x" then
      item.text = item.text:gsub("^[12][,12]*%s+", "")
    end
    item.raw = sameForm((item.key:gsub("CTRL%-<(%w+)>", "<C-%1>"):gsub("CTRL%-(%S)", "<C-%1>"):gsub(" ", "")))
    item.key = readable((item.key:gsub("CTRL%-", "Ctrl-")))
  end
  result = vim.tbl_filter(function(item)
    return not (item.text:find("^not used") or item.text:find("^reserved") or item.text == '"')
  end, items)

  return result
end

-- The built-in keys, read when :Keymaps opens the first time
---@return table[]
local function builtInKeys()
  local result
  g_builtIn = g_builtIn or readBuiltIn()
  result = g_builtIn

  return result
end

-- Where a map that is not ours comes from: a name, and the file and line when they are known
---@param item table
---@return { name: string, file: string?, line: integer? }
local function origin(item)
  local result
  local file, line
  if item.callback then
    local info = debug.getinfo(item.callback, "S")
    file, line = info.source:match("^@(.*)$"), info.linedefined
  elseif item.sid > 0 then
    local script = vim.fn.getscriptinfo({ sid = item.sid })[1]
    file, line = script and script.name, item.lnum
  end
  local noSource = item.callback and not file   -- Neovim's own Lua code doesn't tell its file
  file = file and vim.fs.normalize(file)
  local name = file and file:match("/pack/[^/]+/%a+/([^/]+)/")
  local isNeovim = file and (file:find("^vim/") or vim.startswith(file, vim.fs.normalize(vim.env.VIMRUNTIME)))
  if noSource or isNeovim or (item.desc or ""):find("^:help .*%-default") then
    name = "Neovim"
  end
  if file and vim.fn.filereadable(file) == 0 then
    file = nil
  end
  result = { name = name or "other", file = file, line = line }

  return result
end

-- All keys, in the order of the list. Call it in the window the keys are for.
---@param mode string
---@return table[]
local function collect(mode)
  local result, byId = {}, {}
  local used = {}   -- the text of the key that works, for each mode and key

  -- Add a key, or only one more mode to a key that is listed already
  ---@param row table
  ---@param keyMode string
  local function add(row, keyMode)
    local id = table.concat({ row.group, row.place, row.raw, row.text }, "\n")
    if not byId[id] then
      byId[id] = row
      table.insert(result, row)
      row.modes, row.number = {}, #result
    end
    local modes = byId[id].modes
    -- Nearly all keys for visual mode are also for select mode, so don't repeat that
    if keyMode == "s" and vim.tbl_contains(modes, "x") then
      return
    end
    if not vim.tbl_contains(modes, keyMode) then
      table.insert(modes, keyMode)
    end
  end

  -- Add the maps of one mode. "buf" is their buffer, or 0 for all buffers.
  -- "place" is the number of a closed window in "places", when the maps belong to one.
  ---@param maps table[]
  ---@param keyMode string
  ---@param buf integer
  ---@param place integer?
  local function addMaps(maps, keyMode, buf, place)
    for _, item in ipairs(maps) do
      local raw = vim.fn.keytrans(item.lhsraw)
      local slot = keyMode .. raw
      local line = item.desc and (Keymaps.state_own[buf] or {})[item.desc]
      local text = item.desc or ""
      if item.rhs and (text == "" or text:find("^:help")) then
        text = vim.trim(item.rhs .. "  " .. text)
      end
      if text == "" then
        text = "(no description)"
      end

      local skip = used[slot]
      if place then
        skip = used[slot] == text   -- the keys of this place work here already
      end
      -- <Plug> and <SNR> are names for plugins, not keys to press
      if not (skip or raw:find("^<Plug>") or raw:find("^<SNR>")) then
        local row = { key = readable(raw), raw = raw, text = text, file = KEYS_FILE, line = line }
        row.tag = item.desc and item.desc:match("^:help (%S+)") or raw
        if place then
          row.group, row.place = 4, PLACES[place][1]
          row.order = place * 10000 + line
        else
          local name = "mine"
          if not line then
            local from = origin(item)
            name, row.file, row.line = from.name, from.file, from.line
          end
          if buf ~= 0 then
            row.group, row.place = line and 1 or 2, name .. ", here"
          else
            row.group, row.place = line and 3 or 5, name
          end
          used[slot] = text
        end
        add(row, keyMode)
      end
    end
  end

  -- What works here comes first: it replaces the keys that are added later
  local current = vim.api.nvim_get_current_buf()
  for _, keyMode in ipairs(MODE_ORDER) do
    addMaps(vim.api.nvim_buf_get_keymap(current, keyMode), keyMode, current)
    addMaps(vim.api.nvim_get_keymap(keyMode), keyMode, 0)
  end

  -- Set the keys of closed windows in empty buffers, only to read them
  for i, place in ipairs(PLACES) do
    local bufs = {}
    for number = 1, 3 do
      bufs[number] = vim.api.nvim_create_buf(false, true)
    end
    place[2](unpack(bufs))
    for _, buf in ipairs(bufs) do
      for _, keyMode in ipairs(MODE_ORDER) do
        addMaps(vim.api.nvim_buf_get_keymap(buf, keyMode), keyMode, buf, i)
      end
      vim.api.nvim_buf_delete(buf, { force = true })
      Keymaps.state_own[buf] = nil
    end
  end

  for _, item in ipairs(builtInKeys()) do
    for _, keyMode in ipairs(item.modes) do
      if not used[keyMode .. item.raw] then
        add({ group = 6, key = item.key, raw = item.raw, text = item.text, tag = item.tag, place = "built-in" }, keyMode)
      end
    end
  end

  for _, row in ipairs(result) do
    row.otherMode = vim.tbl_contains(row.modes, mode) and 0 or 1
    -- Our keys keep the order of lua/keymaps.lua
    row.order = row.order or (row.group == 1 or row.group == 3) and row.line or row.number
  end
  table.sort(result, function(a, b)
    local isBefore = a.number < b.number
    for _, field in ipairs({ "group", "otherMode", "order", "raw" }) do
      if a[field] ~= b[field] then
        isBefore = a[field] < b[field]
        break
      end
    end

    return isBefore
  end)

  return result
end

-- Write each key as one line, in columns
---@param rows table[]
local function writeLines(rows)
  ---@param text string
  ---@param width integer
  ---@return string
  local function pad(text, width)
    local result = text .. (" "):rep(width - vim.fn.strdisplaywidth(text)) .. "  "

    return result
  end
  for _, row in ipairs(rows) do
    local names = vim.tbl_map(function(mode) return MODE_NAMES[mode] end, row.modes)
    local text = row.text:gsub("%c", " ")
    row.show = pad(row.key, 20) .. pad(table.concat(names, " "), 22) .. pad(row.place, 15) .. text
    row.search = row.show .. " " .. row.raw   -- so <C-k> is found too
    row.searchLower = vim.fn.tolower(row.search)
  end
end

-- ==================== The window ====================

-- The keys that have all words of the filter, one line for each
---@param filter Filter
---@return string[]
local function buildLines(filter)
  local result = {}
  g_shown = {}
  for _, row in ipairs(g_rows) do
    if Utils.hasWords(filter.ignoreCase and row.searchLower or row.search, filter.words) then
      table.insert(g_shown, row)
      table.insert(result, row.show)
    end
  end

  return result
end

-- Show the line that defines the key, or its help page
local function openKey()
  g_window:update()
  local row = g_shown[g_window:line()]
  if not row then
    return
  end
  vim.cmd.stopinsert()
  g_window:close()
  if row.file then
    Utils.showBuffer(0, Utils.addBuffer(row.file))
    Utils.goToLine(0, row.line or 1)
  elseif not (row.tag and pcall(vim.cmd.help, { args = { row.tag } })) then
    Utils.warn("No help page for " .. row.key)
  end
end

---@param command table
local function open(command)
  if g_window then
    g_window:focus()
    return
  end
  -- A selection puts its range before the command
  g_rows = collect(command.range > 0 and "x" or "n")
  writeLines(g_rows)
  g_window = ListWindow.new({
    title = "Keymaps",
    hint = " /: filter | Enter: definition or help | q: close ",
    widthPart = WIDTH_PART,
    heightPart = HEIGHT_PART,
    isAtBottom = false,
    setKeys = Keymaps.keyMaps,
    actions = { open = openKey },
    buildLines = buildLines,
    onClose = function() g_window, g_rows, g_shown = nil, {}, {} end,
  })
  g_window:open()
end

vim.api.nvim_create_user_command("Keymaps", open, { range = true })
