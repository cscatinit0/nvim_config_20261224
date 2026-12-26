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
local width_part = 0.9    -- part of the screen the window covers
local height_part = 0.7
-- ============================================================

local keys = require("keymaps")
local keys_file = vim.fs.normalize(vim.fn.stdpath("config") .. "/lua/keymaps.lua")
local mode_names = {
  n = "normal", x = "visual", s = "select", i = "insert", o = "operator", c = "command", t = "terminal",
}
local mode_order = { "n", "x", "s", "i", "o", "c", "t" }   -- "x" before "s": see add()
local view   -- the open window: see open()

-- Keys that exist only in some windows. Each function sets them in the given buffers.
local nothing = function() end
local run = setmetatable({}, { __index = function() return nothing end })
local places = {
  { "language server", function(a) keys.lsp(a) end },
  { "error list",      function(a) keys.error_list(a) end },
  { "projects list",   function(a) keys.projects(a, nothing, nothing) end },
  { "modules list",    function(a) keys.tools(a, nothing, nothing) end },
  { "bookmarks",       function(a, b) keys.bookmarks(a, b, 4, run) end },
  { "buffers window",  function(a, b) keys.buffers(a, b, run) end },
  { "recent files",    function(a, b) keys.recent_files(a, b, run) end },
  { "project tree",    function(a, b, c) keys.tree_file(a, b, c, run) end },
  { "search window",   function(a, b) keys.search(a, b, 5, run) end },
  { "keymaps window",  function(a, b) keys.key_maps(a, b, run) end },
}

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

-- ==================== Collect the keys ====================

-- One way to write each key, such as <C-K>c, to compare keys
local function same_form(key)
  return vim.fn.keytrans(vim.api.nvim_replace_termcodes(key, true, true, true))
end

-- <C-K>c becomes "Ctrl-K c"
local function readable(key)
  local text = key:gsub("<([CMS]%-[^>]+)>", function(name)
    return " " .. name:gsub("C%-", "Ctrl-"):gsub("M%-", "Alt-"):gsub("S%-", "Shift-") .. " "
  end)
  text = text:gsub("<lt>", "<"):gsub("<Bslash>", "\\"):gsub("Bslash", "\\"):gsub("<Bar>", "|")
  text = text:gsub("<CR>", " Enter "):gsub("<(%a%w*)>", " %1 ")
  return vim.trim((text:gsub("%s+", " ")))
end

local built_in   -- the built-in keys, read from the help once

-- Neovim's help has a table of all built-in keys for each mode, in doc/index.txt
local function read_built_in()
  if built_in then return built_in end
  built_in = {
    { modes = { "t" }, key = "CTRL-\\ CTRL-N", tag = "CTRL-\\_CTRL-N", text = "go to Normal mode" },
    { modes = { "t" }, key = "CTRL-\\ CTRL-O", tag = "t_CTRL-\\_CTRL-O", text = "execute one normal mode command" },
  }
  local sections = {
    ["1."] = { "i" }, ["2."] = { "n" }, ["2.1"] = { "x", "o" }, ["2.6"] = { "o" }, ["3."] = { "x" }, ["4."] = { "c" },
  }
  local file = vim.env.VIMRUNTIME .. "/doc/index.txt"
  local readable_file = vim.fn.filereadable(file) == 1
  if not readable_file then warn("Built-in keys are missing, because this file was not found: " .. file) end

  local modes, last
  for _, line in ipairs(readable_file and vim.fn.readfile(file) or {}) do
    local section = line:match("^(%d%.%d?) %u")
    if section == "5." then break end   -- after the keys come the : commands
    if section then modes, last = sections[section] or sections[section:sub(1, 2)], nil end
    line = line:gsub("\194\160", " ")   -- special spaces
    local tag, key, text = line:match("^([^\t]*)\t+([^\t]+)\t(.*)$")
    local more = line:match("^\t\t\t+%s*(.*)$")
    if more then
      if last then last.text = vim.trim(last.text .. " " .. more) end
    elseif modes and tag and (tag:find("^[|*'].+[|*']$") or tag:find("^ +$")) then
      last = { modes = modes, key = vim.trim(key), tag = tag:match("^[|*](.+)[|*]$"), text = vim.trim(text) }
      table.insert(built_in, last)
    else
      last = nil
    end
  end

  for i = #built_in, 1, -1 do
    local item = built_in[i]
    -- Two keys with one text: only the second one has it
    if item.text == "" and built_in[i + 1] then item.text = built_in[i + 1].text end
    -- In these two modes, a number before the text points to a note
    if item.modes[1] == "n" or item.modes[1] == "x" then item.text = item.text:gsub("^[12][,12]*%s+", "") end
    item.raw = same_form((item.key:gsub("CTRL%-<(%w+)>", "<C-%1>"):gsub("CTRL%-(%S)", "<C-%1>"):gsub(" ", "")))
    item.key = readable((item.key:gsub("CTRL%-", "Ctrl-")))
  end
  built_in = vim.tbl_filter(function(item)
    return not (item.text:find("^not used") or item.text:find("^reserved") or item.text == '"')
  end, built_in)
  return built_in
end

-- Where a map that is not ours comes from: a name, and the file and line when they are known
local function origin(item)
  local file, line
  if item.callback then
    local info = debug.getinfo(item.callback, "S")
    file, line = info.source:match("^@(.*)$"), info.linedefined
  elseif item.sid > 0 then
    local script = vim.fn.getscriptinfo({ sid = item.sid })[1]
    file, line = script and script.name, item.lnum
  end
  local no_source = item.callback and not file   -- Neovim's own Lua code doesn't tell its file
  file = file and vim.fs.normalize(file)
  local name = file and file:match("/pack/[^/]+/%a+/([^/]+)/")
  local is_neovim = file and (file:find("^vim/") or vim.startswith(file, vim.fs.normalize(vim.env.VIMRUNTIME)))
  if no_source or is_neovim or (item.desc or ""):find("^:help .*%-default") then name = "Neovim" end
  if file and vim.fn.filereadable(file) == 0 then file = nil end
  return name or "other", file, line
end

-- All keys, in the order of the list. Call it in the window the keys are for.
local function collect(mode)
  local rows, by_id = {}, {}
  local used = {}   -- the text of the key that works, for each mode and key

  -- Add a key, or only one more mode to a key that is listed already
  local function add(row, key_mode)
    local id = table.concat({ row.group, row.place, row.raw, row.text }, "\n")
    if not by_id[id] then
      by_id[id] = row
      table.insert(rows, row)
      row.modes, row.number = {}, #rows
    end
    local modes = by_id[id].modes
    -- Nearly all keys for visual mode are also for select mode, so don't repeat that
    if key_mode == "s" and vim.tbl_contains(modes, "x") then return end
    if not vim.tbl_contains(modes, key_mode) then table.insert(modes, key_mode) end
  end

  -- Add the maps of one mode. "buf" is their buffer, or 0 for all buffers.
  -- "place" is the number of a closed window in "places", when the maps belong to one.
  local function add_maps(maps, key_mode, buf, place)
    for _, item in ipairs(maps) do
      local raw = vim.fn.keytrans(item.lhsraw)
      local slot = key_mode .. raw
      local line = item.desc and (keys.own[buf] or {})[item.desc]
      local text = item.desc or ""
      if item.rhs and (text == "" or text:find("^:help")) then text = vim.trim(item.rhs .. "  " .. text) end
      if text == "" then text = "(no description)" end

      local skip = used[slot]
      if place then skip = used[slot] == text end   -- the keys of this place work here already
      -- <Plug> and <SNR> are names for plugins, not keys to press
      if not (skip or raw:find("^<Plug>") or raw:find("^<SNR>")) then
        local row = { key = readable(raw), raw = raw, text = text, file = keys_file, line = line }
        row.tag = item.desc and item.desc:match("^:help (%S+)") or raw
        if place then
          row.group, row.place = 4, places[place][1]
          row.order = place * 10000 + line
        else
          local name = "mine"
          if not line then name, row.file, row.line = origin(item) end
          if buf ~= 0 then
            row.group, row.place = line and 1 or 2, name .. ", here"
          else
            row.group, row.place = line and 3 or 5, name
          end
          used[slot] = text
        end
        add(row, key_mode)
      end
    end
  end

  -- What works here comes first: it replaces the keys that are added later
  local current = vim.api.nvim_get_current_buf()
  for _, key_mode in ipairs(mode_order) do
    add_maps(vim.api.nvim_buf_get_keymap(current, key_mode), key_mode, current)
    add_maps(vim.api.nvim_get_keymap(key_mode), key_mode, 0)
  end

  -- Set the keys of closed windows in empty buffers, only to read them
  for i, place in ipairs(places) do
    local bufs = {}
    for number = 1, 3 do bufs[number] = vim.api.nvim_create_buf(false, true) end
    place[2](unpack(bufs))
    for _, buf in ipairs(bufs) do
      for _, key_mode in ipairs(mode_order) do
        add_maps(vim.api.nvim_buf_get_keymap(buf, key_mode), key_mode, buf, i)
      end
      vim.api.nvim_buf_delete(buf, { force = true })
      keys.own[buf] = nil
    end
  end

  for _, item in ipairs(read_built_in()) do
    for _, key_mode in ipairs(item.modes) do
      if not used[key_mode .. item.raw] then
        add({ group = 6, key = item.key, raw = item.raw, text = item.text, tag = item.tag, place = "built-in" }, key_mode)
      end
    end
  end

  for _, row in ipairs(rows) do
    row.other_mode = vim.tbl_contains(row.modes, mode) and 0 or 1
    -- Our keys keep the order of lua/keymaps.lua
    row.order = row.order or (row.group == 1 or row.group == 3) and row.line or row.number
  end
  table.sort(rows, function(a, b)
    for _, field in ipairs({ "group", "other_mode", "order", "raw" }) do
      if a[field] ~= b[field] then return a[field] < b[field] end
    end
    return a.number < b.number
  end)
  return rows
end

-- Write each key as one line, in columns
local function write_lines(rows)
  local function pad(text, width)
    return text .. (" "):rep(width - vim.fn.strdisplaywidth(text)) .. "  "
  end
  for _, row in ipairs(rows) do
    local names = vim.tbl_map(function(mode) return mode_names[mode] end, row.modes)
    local text = row.text:gsub("%c", " ")
    row.show = pad(row.key, 20) .. pad(table.concat(names, " "), 22) .. pad(row.place, 15) .. text
    row.search = row.show .. " " .. row.raw   -- so <C-k> is found too
    row.search_lower = vim.fn.tolower(row.search)
  end
end

-- ==================== The window ====================

-- Show the keys that have all words of the filter. Does nothing when the filter is the same.
local function show()
  local filter = vim.api.nvim_buf_get_lines(view.bufs.input, 0, 1, false)[1]
  if filter == view.filter then return end
  view.filter = filter
  local ignore_case = filter == vim.fn.tolower(filter)
  local words = vim.split(filter, "%s+", { trimempty = true })
  local lines = {}
  view.shown = {}
  for _, row in ipairs(view.rows) do
    local text = ignore_case and row.search_lower or row.search
    if vim.iter(words):all(function(word) return text:find(word, 1, true) end) then
      table.insert(view.shown, row)
      table.insert(lines, row.show)
    end
  end

  local list, win = view.bufs.list, view.wins.list
  vim.bo[list].modifiable = true
  vim.api.nvim_buf_set_lines(list, 0, -1, false, lines)
  vim.bo[list].modifiable = false
  vim.fn.clearmatches(win)
  for _, word in ipairs(words) do
    local pattern = (ignore_case and [[\V\c]] or [[\V\C]]) .. vim.fn.escape(word, [[\]])
    vim.fn.matchadd("Search", pattern, 10, -1, { window = win })
  end
  vim.api.nvim_win_set_cursor(win, { 1, 0 })
  vim.api.nvim_win_set_config(win, { title = " Keymaps: " .. #lines .. " " })
end

local function close()
  if not view then return end
  local old = view
  view = nil
  local win = vim.api.nvim_get_current_win()
  if (win == old.wins.input or win == old.wins.list) and vim.api.nvim_win_is_valid(old.win) then
    vim.api.nvim_set_current_win(old.win)
  end
  for _, part in pairs(old.wins) do
    if vim.api.nvim_win_is_valid(part) then vim.api.nvim_win_close(part, true) end
  end
end

-- After :q in one part, or after going to another window
local function after_leave()
  if not view then return end
  local wins, win = view.wins, vim.api.nvim_get_current_win()
  local both_open = vim.api.nvim_win_is_valid(wins.input) and vim.api.nvim_win_is_valid(wins.list)
  if not both_open or (win ~= wins.input and win ~= wins.list) then close() end
end

-- Show the line that defines the key, or its help page
local function open_key()
  show()   -- after fast typing, the list can still be behind the filter
  local row = view.shown[vim.api.nvim_win_get_cursor(view.wins.list)[1]]
  if not row then return end
  vim.cmd.stopinsert()
  close()
  if row.file then
    local buf = vim.fn.bufadd(row.file)
    vim.bo[buf].buflisted = true
    vim.cmd("normal! m'")   -- Ctrl-o goes back to this place
    vim.api.nvim_win_set_buf(0, buf)
    vim.fn.cursor(row.line or 1, 1)
    vim.cmd("normal! ^zvzz")
  elseif not (row.tag and pcall(vim.cmd.help, { args = { row.tag } })) then
    warn("No help page for " .. row.key)
  end
end

-- Pick another key from the filter
local function move(step)
  local line = vim.api.nvim_win_get_cursor(view.wins.list)[1] + step
  line = math.max(1, math.min(line, vim.api.nvim_buf_line_count(view.bufs.list)))
  vim.api.nvim_win_set_cursor(view.wins.list, { line, 0 })
end

-- Open the window of one part
local function open_part(name, row, height, border, title)
  local width = math.max(1, math.floor(vim.o.columns * width_part) - 2)
  local win = vim.api.nvim_open_win(view.bufs[name], name == "list", {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = math.floor((vim.o.columns - width) / 2) - 1,
    border = border,
    title = title,
    style = "minimal",
  })
  vim.wo[win][0].wrap = false
  vim.wo[win][0].winfixbuf = true   -- never show another file in here
  -- Keep lua/word_highlight.lua from coloring words in here
  vim.wo[win][0].eventignorewin = "CursorMoved,InsertLeave,WinEnter"
  vim.wo[win][0].winhighlight = "NormalFloat:Normal,FloatBorder:Normal,FloatTitle:Normal"
  view.wins[name] = win
end

-- Create the text of the two parts, with their keys
local function create_parts()
  for _, name in ipairs({ "input", "list" }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, callback = function() vim.schedule(after_leave) end })
    view.bufs[name] = buf
  end
  local input, list = view.bufs.input, view.bufs.list
  -- Also after a mouse click: no insert mode in the list
  vim.api.nvim_create_autocmd("BufEnter", { buffer = list, callback = function() vim.cmd.stopinsert() end })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = input,
    callback = function()
      -- Keep the filter on one line, also after pasting several lines
      if vim.api.nvim_buf_line_count(input) > 1 then vim.api.nvim_buf_set_lines(input, 1, -1, false, {}) end
      show()
    end,
  })

  keys.key_maps(input, list, {
    open = open_key,
    move = move,
    move_page = function(step) move(step * vim.api.nvim_win_get_height(view.wins.list)) end,
    close = close,
    go_to_list = function()
      show()
      vim.api.nvim_set_current_win(view.wins.list)
    end,
    go_to_filter = function()
      vim.api.nvim_set_current_win(view.wins.input)
      vim.cmd("startinsert!")   -- "!" types at the end of the filter
    end,
  })
end

local function open(command)
  if view then return vim.api.nvim_set_current_win(view.wins.list) end
  -- A selection puts its range before the command
  local rows = collect(command.range > 0 and "x" or "n")
  write_lines(rows)
  view = {
    win = require("code_window")(),   -- where Enter opens the file
    rows = rows,                            -- all keys
    shown = {},                             -- the keys in the list
    bufs = {},                              -- the two parts: input, list
    wins = {},
  }
  create_parts()

  -- 4 lines go to the filter and the borders
  local height = math.max(1, math.floor(vim.o.lines * height_part) - 4)
  local row = math.max(0, math.floor((vim.o.lines - height - 4) / 2) - 1)
  open_part("input", row, 1, { "┌", "─", "┐", "│", "", "", "", "│" }, " /: filter | Enter: definition or help | q: close ")
  open_part("list", row + 2, height, { "├", "─", "┤", "│", "┘", "─", "└", "│" }, " Keymaps ")
  vim.wo[view.wins.list][0].cursorline = true
  show()
end

vim.api.nvim_create_user_command("Keymaps", open, { range = true })
