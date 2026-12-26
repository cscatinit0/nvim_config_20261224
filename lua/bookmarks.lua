-- Bookmarks: mark lines, and find them again in one window.
-- Loaded by require("bookmarks") in init.lua. The keys are in lua/keymaps.lua.
--
-- ======================= HOW TO USE =========================
-- Space m    mark the current line; on a marked line, remove the mark
-- :Marks     open the list: scopes on top, the filter below them, then the bookmarks
--
-- In the list, edit as in any file:
--   dd               remove a bookmark
--   i, a, cc ...     change the note, the line number or the order
--   :w               save (:wq saves and closes, :q! drops the edits)
--   Enter            open the bookmark
--   /                go to the filter
--   Tab, Shift-Tab   next, previous scope (Alt-1 to Alt-4 pick one)
--   q or Esc         close; with unsaved edits they only warn
-- In the filter, type words in any order. A capital letter makes it match case:
--   Up, Down         pick a bookmark
--   Enter            open it
--   Esc              go to the list
--
-- A line is: path:line: note. A path without a drive or "/" starts at the searched folder.
-- Marks follow their line while you edit the file here, but not when another program changes it.
-- ============================================================

-- ==================== EDIT SETTINGS HERE ====================
local no_project = "No project"   -- folder in ~/MyProjects for files outside a project
local sign = "━━"              -- shown next to a marked line, at most 2 characters wide
local sign_color = "#af5fff"   -- purple
local width_part = 0.9         -- part of the screen the window covers
local height_part = 0.6
local max_note = 200           -- cut the text of a longer line
-- ============================================================

-- Bookmarks are in the folder of their project, such as ~/MyProjects/nvim_1a2b3c4d/Bookmarks.txt.
-- Their paths start at the project folder there, so they stay right when the project moves.
local projects = require("my_projects")
local main_folder = projects.main_folder
local windows = vim.fn.has("win32") == 1
local space = vim.api.nvim_create_namespace("bookmarks")
local signs = {}     -- for each buffer: its path, and the saved line of each sign
local selected = 1   -- number of the selected scope, kept until Neovim closes
local view           -- the open window: see open()

local function set_color()
  vim.api.nvim_set_hl(0, "BookmarkSign", { fg = sign_color, ctermfg = 135 })
end
set_color()
-- Loading a theme clears custom colors, so set them again
vim.api.nvim_create_autocmd("ColorScheme", { callback = set_color })

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

-- ==================== The saved bookmarks ====================

-- Windows ignores case in paths
local function same_path(a, b)
  if windows then return vim.fn.tolower(a) == vim.fn.tolower(b) end
  return a == b
end

-- The part of path below dir, or nil when it is somewhere else
local function relative(dir, path)
  local start = dir:gsub("/$", "") .. "/"
  if same_path(path:sub(1, #start), start) then return path:sub(#start + 1) end
end

-- Turn "path:line: note" into a bookmark, or nil. Relative paths start at base.
local function parse(text, base)
  local path, line, note = text:match("^%s*(.-):(%d+):%s?(.*)$")
  if not path or path == "" then return end
  path = vim.fs.normalize(path, { expand_env = false })
  if not (path:find("^/") or path:find("^%a:/")) then
    if not base then return end
    path = vim.fs.normalize(base .. "/" .. path, { expand_env = false })
  end
  return { path = path, line = math.max(1, tonumber(line)), note = note }
end

local function format(mark, base)
  if mark.raw then return mark.raw end
  local path = base and relative(base, mark.path) or mark.path
  if windows then path = path:gsub("/", "\\") end
  return path .. ":" .. mark.line .. ": " .. mark.note
end

local stores = {}   -- the bookmarks file for each folder with code, for one action
local roots = {}    -- the project folder for each bookmarks file

-- The bookmarks file of the project that path belongs to
local function store_of(path)
  local dir = vim.fs.dirname(path)
  if stores[dir] then return stores[dir] end
  local file
  if vim.fn.isdirectory(dir) == 0 then
    -- The folder is gone. If its project moved, keep the bookmark with that project.
    local longest = 0
    for store, root in pairs(roots) do
      if #root > longest and relative(root, path) then file, longest = store, #root end
    end
  end
  if not file then
    local root = projects.find_root(dir)
    file = (root and projects.folder_of(root) or main_folder .. "/" .. no_project) .. "/Bookmarks.txt"
    roots[file] = root
  end
  stores[dir] = file
  return file
end

-- The bookmarks files of all projects in the list
local function all_stores()
  local files = { main_folder .. "/" .. no_project .. "/Bookmarks.txt" }
  for _, project in ipairs(projects.list()) do
    local file = project.folder .. "/Bookmarks.txt"
    roots[file] = project.root
    table.insert(files, file)
  end
  return vim.tbl_filter(function(file) return vim.fn.filereadable(file) == 1 end, files)
end

-- Lines that are not bookmarks are kept as "raw", so saving never drops them
local function read_list(files)
  local list = {}
  for _, file in ipairs(files) do
    for _, text in ipairs(vim.fn.filereadable(file) == 1 and vim.fn.readfile(file) or {}) do
      table.insert(list, parse(text, roots[file]) or { raw = text, file = file })
    end
  end
  return list
end

local function lines_of(list)
  return vim.tbl_map(function(mark) return format(mark) end, list)
end

-- Write each bookmark to the file of its project. "files" are the files that list came from.
local function write_list(list, files)
  local parts = {}
  for _, file in ipairs(files) do parts[file] = {} end   -- also when nothing is left for it
  for _, mark in ipairs(list) do
    local file = mark.file or store_of(mark.path)
    parts[file] = parts[file] or {}
    table.insert(parts[file], format(mark, roots[file]))
  end
  for file, lines in pairs(parts) do
    local exists = vim.fn.filereadable(file) == 1
    if not vim.deep_equal(lines, exists and vim.fn.readfile(file) or {}) then
      vim.fn.mkdir(vim.fs.dirname(file), "p")
      vim.fn.writefile(lines, file)
    end
  end
end

-- ==================== Signs, which follow their line ====================

-- Full path of a normal file buffer, or nil
local function file_of(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype == "" and name ~= "" and vim.fn.isdirectory(name) == 0 then
    return (vim.fs.normalize(name, { expand_env = false }))
  end
end

local function place_signs(buf, list)
  vim.api.nvim_buf_clear_namespace(buf, space, 0, -1)
  signs[buf] = nil
  local path = file_of(buf)
  if not path then return end
  local count, lines = vim.api.nvim_buf_line_count(buf), {}
  for _, mark in ipairs(list) do
    if mark.path and mark.line <= count and same_path(mark.path, path) then
      -- "invalidate" hides the sign when its line is deleted
      local id = vim.api.nvim_buf_set_extmark(buf, space, mark.line - 1, 0,
        { sign_text = sign, sign_hl_group = "BookmarkSign", invalidate = true })
      lines[id] = mark.line
    end
  end
  if next(lines) then signs[buf] = { path = path, lines = lines } end
end

local function place_all_signs(list)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then place_signs(buf, list) end
  end
end

-- Read the bookmarks in files, with the lines where the signs are now
local function read_moved_list(files)
  local list, changed = read_list(files), {}
  for buf, saved in pairs(signs) do
    local moved = {}
    if not vim.api.nvim_buf_is_valid(buf) then
      signs[buf] = nil
    elseif vim.api.nvim_buf_is_loaded(buf) and file_of(buf) == saved.path
        and vim.tbl_contains(files, store_of(saved.path)) then
      for _, item in ipairs(vim.api.nvim_buf_get_extmarks(buf, space, 0, -1, { details = true })) do
        local old, new = saved.lines[item[1]], item[2] + 1
        -- A deleted line has no new place, so its bookmark keeps the old number
        if old and old ~= new and not item[4].invalid then moved[old] = new end
      end
    end
    if next(moved) then
      table.insert(changed, buf)
      for _, mark in ipairs(list) do
        if mark.path and moved[mark.line] and same_path(mark.path, saved.path) then
          mark.line = moved[mark.line]
        end
      end
    end
  end
  if #changed > 0 then
    write_list(list, files)
    for _, buf in ipairs(changed) do place_signs(buf, list) end
  end
  return list
end

-- Mark the current line, or remove its mark
local function toggle()
  local path = file_of(0)
  if not path then return warn("Only lines of a file can be marked") end
  local line = vim.api.nvim_win_get_cursor(0)[1]
  stores = {}
  local files = { store_of(path) }
  local old = read_moved_list(files)
  local list = vim.tbl_filter(function(mark)
    return not (mark.path and mark.line == line and same_path(mark.path, path))
  end, old)
  local is_new = #list == #old
  if is_new then
    local note = vim.trim((vim.api.nvim_get_current_line():gsub("%c", " ")))
    table.insert(list, 1, { path = path, line = line, note = vim.fn.strcharpart(note, 0, max_note) })
  end
  write_list(list, files)
  place_signs(vim.api.nvim_get_current_buf(), list)
  print(is_new and "Bookmark added" or "Bookmark removed")
end

-- ==================== The window ====================

-- Files that are open, not terminals or folder views
local function opened_files()
  local files = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local file = vim.bo[buf].buflisted and file_of(buf)
    if file then table.insert(files, file) end
  end
  return files
end

-- "files" returns the files to show, "folder" returns a folder. To add a scope, add a line.
local scopes = {
  { name = "current file",      files = function() return { view.file } end },
  { name = "opened files",      files = opened_files },
  { name = "current directory", folder = function() return view.dir end },
  { name = "project",           folder = function() return view.root end },
}

-- Draw the scopes in one row, with a box around the selected one
local function draw_scopes()
  local top, middle, bottom = "", "", ""
  for i, scope in ipairs(scopes) do
    local label = " " .. i .. " - " .. scope.name .. " "
    local line, blank = ("─"):rep(#label), (" "):rep(#label + 2)
    local on = i == selected
    top = top .. (on and "┌" .. line .. "┐" or blank)
    middle = middle .. (on and "│" .. label .. "│" or " " .. label .. " ")
    bottom = bottom .. (on and "└" .. line .. "┘" or blank)
  end
  vim.api.nvim_buf_set_lines(view.bufs.scopes, 0, -1, false, { top, middle, bottom })
  vim.bo[view.bufs.scopes].modified = false   -- so :ReloadNeovim sees no unsaved changes
end

-- The filter counts as edited when the list is, so :q there can't lose edits of the list
local function copy_modified()
  vim.bo[view.bufs.input].modified = vim.bo[view.bufs.list].modified
end

-- Take the edits of the list into view.all. Returns false when a line can't be read.
local function take_edits()
  local lines = vim.api.nvim_buf_get_lines(view.bufs.list, 0, -1, false)
  if vim.deep_equal(lines, view.lines) then return true end
  local edited = {}
  for i, text in ipairs(lines) do
    if vim.trim(text) ~= "" then
      local mark = parse(text, view.base)
      if not mark then
        warn("Line " .. i .. " of the list must be: path:line: note")
        return false
      end
      table.insert(edited, mark)
    end
  end

  -- The edited lines go where the shown ones were. Bookmarks that are not shown stay.
  local was_shown = {}
  for _, mark in ipairs(view.shown) do was_shown[mark] = true end
  local all, used = {}, 0
  if #view.shown == 0 then vim.list_extend(all, edited) end
  for _, mark in ipairs(view.all) do
    if was_shown[mark] then
      used = used + 1
      table.insert(all, edited[used])
      -- New lines go after the last shown one
      if used == #view.shown then vim.list_extend(all, edited, used + 1) end
    else
      table.insert(all, mark)
    end
  end
  view.all, view.shown, view.lines = all, edited, lines
  return true
end

-- Show the bookmarks of the selected scope that have all words of the filter
local function show()
  local scope = scopes[selected]
  local folder = scope.folder and scope.folder()
  local files = scope.files and scope.files() or {}
  -- Paths are shown from here. One file needs only its name.
  view.base = folder or #files == 1 and vim.fs.dirname(files[1]) or view.root or view.dir

  local function in_scope(path)
    if folder then return relative(folder, path) end
    return vim.iter(files):any(function(file) return same_path(file, path) end)
  end

  local filter = vim.api.nvim_buf_get_lines(view.bufs.input, 0, 1, false)[1]
  local ignore_case = filter == vim.fn.tolower(filter)
  local words = vim.split(filter, "%s+", { trimempty = true })
  local shown, lines = {}, {}
  for _, mark in ipairs(view.all) do
    if mark.path and in_scope(mark.path) then
      local line = format(mark, view.base)
      local text = ignore_case and vim.fn.tolower(line) or line
      if vim.iter(words):all(function(word) return text:find(word, 1, true) end) then
        table.insert(shown, mark)
        table.insert(lines, line)
      end
    end
  end

  -- Forget the undo steps, because they belong to the lines that were shown before
  local list, win = view.bufs.list, view.wins.list
  local modified, undolevels = vim.bo[list].modified, vim.bo[list].undolevels
  vim.bo[list].undolevels = -1
  vim.api.nvim_buf_set_lines(list, 0, -1, false, lines)
  vim.bo[list].undolevels = undolevels
  vim.bo[list].modified = modified
  view.shown, view.lines = shown, vim.api.nvim_buf_get_lines(list, 0, -1, false)
  copy_modified()

  vim.fn.clearmatches(win)
  for _, word in ipairs(words) do
    local pattern = (ignore_case and [[\V\c]] or [[\V\C]]) .. vim.fn.escape(word, [[\]])
    vim.fn.matchadd("Search", pattern, 10, -1, { window = win })
  end
  vim.api.nvim_win_set_cursor(win, { 1, 0 })

  local place = folder or scope.folder and "no " .. scope.name
    or #files == 1 and files[1] or #files .. " files"
  if windows then place = place:gsub("/", "\\") end
  vim.api.nvim_win_set_config(win, { title = " Bookmarks: " .. #shown .. " in " .. place .. " " })
end

local function select_scope(number)
  if not scopes[number] or not take_edits() then return end
  selected = number
  draw_scopes()
  show()
end

-- Another Neovim, for example in another project, may have changed the file since the list
-- was opened. Take in the lines it added and removed. Returns true when there were any.
local function take_file_changes()
  local list = read_list(all_stores())
  local lines = lines_of(list)
  if vim.deep_equal(lines, view.file_lines) then return false end
  local before, now, all = {}, {}, {}
  for _, line in ipairs(view.file_lines) do before[line] = true end
  for i, line in ipairs(lines) do
    now[line] = true
    if not before[line] then table.insert(all, list[i]) end
  end
  for _, mark in ipairs(view.all) do
    local line = format(mark)
    if now[line] or not before[line] then table.insert(all, mark) end
  end
  view.all = all
  return true
end

local function save()
  if not take_edits() then return end
  local changed = take_file_changes()
  write_list(view.all, all_stores())
  view.file_lines = lines_of(view.all)
  vim.bo[view.bufs.list].modified = false
  copy_modified()
  if changed then show() end
  place_all_signs(view.all)
end

-- Close all parts without saving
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

-- With unsaved edits, only warn and return false
local function close_saved()
  if vim.bo[view.bufs.list].modified then
    warn("Unsaved changes. :wq saves and closes, :q! closes without saving")
    return false
  end
  close()
  return true
end

-- After :q in one part, or after going to another window
local function after_leave()
  if not view then return end
  local wins = view.wins
  if not (vim.api.nvim_win_is_valid(wins.input) and vim.api.nvim_win_is_valid(wins.list)) then return close() end
  local win = vim.api.nvim_get_current_win()
  if win ~= wins.input and win ~= wins.list and not close_saved() then
    vim.api.nvim_set_current_win(wins.list)
  end
end

local function open_bookmark()
  local row = vim.api.nvim_win_get_cursor(view.wins.list)[1]
  local mark = parse(vim.api.nvim_buf_get_lines(view.bufs.list, row - 1, row, false)[1], view.base)
  if not mark then return end
  if vim.fn.filereadable(mark.path) == 0 then return warn("File not found: " .. mark.path) end
  if not close_saved() then return end
  local buf = vim.fn.bufadd(mark.path)
  vim.bo[buf].buflisted = true
  vim.cmd("normal! m'")   -- Ctrl-o goes back to this place
  vim.api.nvim_win_set_buf(0, buf)
  vim.fn.cursor(mark.line, 1)
  vim.cmd("normal! ^zvzz")
end

-- Pick another bookmark from the filter
local function move(step)
  local line = vim.api.nvim_win_get_cursor(view.wins.list)[1] + step
  line = math.max(1, math.min(line, vim.api.nvim_buf_line_count(view.bufs.list)))
  vim.api.nvim_win_set_cursor(view.wins.list, { line, 0 })
end

-- Folder of the current file, or the folder that this window shows
local function current_dir()
  local file = file_of(0)
  local dir = file and vim.fs.dirname(file)
  local name = vim.api.nvim_buf_get_name(0)
  if name ~= "" and vim.fn.isdirectory(name) == 1 then dir = name end
  if not dir or vim.fn.isdirectory(dir) == 0 then dir = vim.fn.getcwd() end
  return (vim.fs.normalize(dir, { expand_env = false }))
end

-- Open the window of one part
local function open_part(name, row, height, border, title)
  local width = math.floor(vim.o.columns * width_part) - 2
  local win = vim.api.nvim_open_win(view.bufs[name], name == "list", {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = math.floor((vim.o.columns - width) / 2) - 1,
    border = border,
    title = title,
    style = "minimal",
    focusable = name ~= "scopes",
  })
  vim.wo[win][0].wrap = false
  vim.wo[win][0].winfixbuf = true   -- never show another file in here
  -- Keep lua/word_highlight.lua from coloring words in here
  vim.wo[win][0].eventignorewin = "CursorMoved,InsertLeave,WinEnter"
  vim.wo[win][0].winhighlight = "NormalFloat:Normal,FloatBorder:Normal,FloatTitle:Normal"
  view.wins[name] = win
end

-- Create the text of the three parts, with their keys
local function create_parts()
  for _, name in ipairs({ "scopes", "input", "list" }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    view.bufs[name] = buf
  end
  local input, list = view.bufs.input, view.bufs.list
  for _, buf in ipairs({ input, list }) do
    vim.bo[buf].buftype = "acwrite"   -- :w runs save(), and :q warns about unsaved edits
    vim.api.nvim_buf_set_name(buf, "bookmarks://" .. (buf == list and "list" or "filter"))
    vim.api.nvim_create_autocmd("BufWriteCmd", { buffer = buf, callback = save })
    vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, callback = function() vim.schedule(after_leave) end })
  end
  -- Also after a mouse click: no insert mode in the list
  vim.api.nvim_create_autocmd("BufEnter", { buffer = list, callback = function() vim.cmd.stopinsert() end })
  vim.api.nvim_create_autocmd("BufEnter", { buffer = input, callback = copy_modified })

  local last_filter = ""
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = input,
    callback = function()
      -- Keep the filter on one line, also after pasting several lines
      if vim.api.nvim_buf_line_count(input) > 1 then vim.api.nvim_buf_set_lines(input, 1, -1, false, {}) end
      copy_modified()
      local filter = vim.api.nvim_buf_get_lines(input, 0, 1, false)[1]
      if filter == last_filter or not take_edits() then return end
      last_filter = filter
      show()
    end,
  })

  require("keymaps").bookmarks(input, list, #scopes, {
    select_scope = select_scope,
    next_scope = function(step) select_scope((selected - 1 + step) % #scopes + 1) end,
    open_bookmark = open_bookmark,
    move = move,
    close = close_saved,
    go_to_list = function() vim.api.nvim_set_current_win(view.wins.list) end,
    go_to_filter = function()
      vim.api.nvim_set_current_win(view.wins.input)
      vim.cmd("startinsert!")   -- "!" types at the end of the filter
    end,
  })
end

local function open()
  if view then return vim.api.nvim_set_current_win(view.wins.list) end
  stores = {}
  local files = all_stores()
  local all, dir = read_moved_list(files), current_dir()
  write_list(all, files)   -- moves bookmarks when a folder has become a project of its own
  view = {
    win = require("code_window")(),   -- where the bookmarks open
    file = file_of(0),
    dir = dir,
    root = projects.find_root(dir),
    all = all,                  -- every bookmark, also those that are not shown
    file_lines = lines_of(all),  -- to find changes by another Neovim
    shown = {},                 -- the bookmarks in the list
    lines = {},                 -- their text, to notice edits
    bufs = {},                  -- the three parts: scopes, input, list
    wins = {},
  }
  create_parts()

  -- 7 lines go to the scopes, the filter and the borders
  local height = math.max(1, math.floor(vim.o.lines * height_part) - 7)
  local row = math.max(0, math.floor((vim.o.lines - height - 7) / 2) - 1)
  open_part("scopes", row, 3, { "┌", "─", "┐", "│", "", "", "", "│" },
    " Tab: scope | /: filter | Enter: open | dd: remove | :w: save | q: close ")
  open_part("input", row + 4, 1, { "├", "─", "┤", "│", "", "", "", "│" }, " Filter ")
  open_part("list", row + 6, height, { "├", "─", "┤", "│", "┘", "─", "└", "│" }, " Bookmarks ")
  vim.wo[view.wins.list][0].cursorline = true
  draw_scopes()
  show()
end

vim.api.nvim_create_autocmd("BufRead", {
  callback = function(ev)
    local path = file_of(ev.buf)
    if not path then return end
    stores = {}
    place_signs(ev.buf, read_list({ store_of(path) }))
  end,
})
-- Save the new line numbers together with the file
vim.api.nvim_create_autocmd("BufWritePost", {
  callback = function(ev)
    if not signs[ev.buf] then return end
    stores = {}
    read_moved_list({ store_of(signs[ev.buf].path) })
  end,
})
vim.api.nvim_create_user_command("Marks", open, {})

-- lua/keymaps.lua uses toggle for Space m, lua/tree_file.lua uses the others for its marks
return { toggle = toggle, sign = sign, no_project = no_project }
