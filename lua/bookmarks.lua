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
local NO_PROJECT = "No project"   -- folder in ~/MyProjects for files outside a project
local SIGN = "━━"              -- shown next to a marked line, at most 2 characters wide
local SIGN_COLOR = "#af5fff"   -- purple
local WIDTH_PART = 0.9         -- part of the screen the window covers
local HEIGHT_PART = 0.6
local MAX_NOTE = 200           -- cut the text of a longer line
-- ============================================================

-- Bookmarks are in the folder of their project, such as ~/MyProjects/nvim_1a2b3c4d/Bookmarks.txt.
-- Their paths start at the project folder there, so they stay right when the project moves.
local Projects = require("my_projects")
local Result = require("result")
local Utils = require("utils")
local MAIN_FOLDER = Projects.mainFolder
local NAMESPACE = vim.api.nvim_create_namespace("bookmarks")
local g_signs = {}     -- for each buffer: its path, and the saved line of each sign
local g_selected = 1   -- number of the selected scope, kept until Neovim closes
local g_view           -- the open window: see open()

local function setColor()
  vim.api.nvim_set_hl(0, "BookmarkSign", { fg = SIGN_COLOR, ctermfg = 135 })
end
Utils.keepColors(setColor)

-- ==================== The saved bookmarks ====================

-- Turn "path:line: note" into a bookmark. Relative paths start at base.
---@param text string
---@param base? string
---@return Result # value: { path: string, line: integer, note: string }
local function parse(text, base)
  local result
  local path, line, note = text:match("^%s*(.-):(%d+):%s?(.*)$")
  path = path and path ~= "" and Utils.normalize(path)
  local isFull = path and (path:find("^/") or path:find("^%a:/"))
  if path and (isFull or base) then
    if not isFull then
      path = Utils.normalize(base .. "/" .. path)
    end
    result = Result.success({ path = path, line = math.max(1, tonumber(line)), note = note }, "Read a bookmark.")
  else
    result = Result.failure(Result.ErrorCode.InvalidInput, "A bookmark must be: path:line: note")
  end

  return result
end

---@param mark table
---@param base? string
---@return string
local function format(mark, base)
  local result
  if mark.raw then
    result = mark.raw
  else
    local path = mark.path
    if base and Utils.isInside(path, base) then
      path = path:sub(#base:gsub("/$", "") + 2)
    end
    result = Utils.toSystemPath(path) .. ":" .. mark.line .. ": " .. mark.note
  end

  return result
end

local g_stores = {}   -- the bookmarks file for each folder with code, for one action
local g_roots = {}    -- the project folder for each bookmarks file

-- The folder is gone. If its project moved, the bookmark stays with that project.
---@param path string
---@return Result # value: string, the bookmarks file
local function findOldStore(path)
  local result = Result.failure(Result.ErrorCode.NotFound, "No known project had this file")
  local longest = 0
  for store, root in pairs(g_roots) do
    if #root > longest and Utils.isInside(path, root) then
      result, longest = Result.success(store, "Found the project that had this file."), #root
    end
  end

  return result
end

-- The bookmarks file of the project that path belongs to
---@param path string
---@return string
local function storeOf(path)
  local result
  local dir = vim.fs.dirname(path)
  result = g_stores[dir]
  if not result and vim.fn.isdirectory(dir) == 0 then
    result = findOldStore(path).value
  end
  if not result then
    local root = Projects.findRoot(dir)
    local folder = root.isSuccess and Projects.folderOf(root.value) or MAIN_FOLDER .. "/" .. NO_PROJECT
    result = folder .. "/Bookmarks.txt"
    g_roots[result] = root.value
  end
  g_stores[dir] = result

  return result
end

-- The bookmarks files of all projects in the list
---@return string[]
local function allStores()
  local result
  local files = { MAIN_FOLDER .. "/" .. NO_PROJECT .. "/Bookmarks.txt" }
  for _, project in ipairs(Projects.list()) do
    local file = project.folder .. "/Bookmarks.txt"
    g_roots[file] = project.root
    table.insert(files, file)
  end
  result = vim.tbl_filter(function(file) return vim.fn.filereadable(file) == 1 end, files)

  return result
end

-- Lines that are not bookmarks are kept as "raw", so saving never drops them
---@param files string[]
---@return table[]
local function readList(files)
  local result = {}
  for _, file in ipairs(files) do
    for _, text in ipairs(Utils.readLines(file)) do
      local mark = parse(text, g_roots[file])
      table.insert(result, mark.isSuccess and mark.value or { raw = text, file = file })
    end
  end

  return result
end

---@param list table[]
---@return string[]
local function linesOf(list)
  local result = vim.tbl_map(function(mark) return format(mark) end, list)

  return result
end

-- Write each bookmark to the file of its project. "files" are the files that list came from.
---@param list table[]
---@param files string[]
local function writeList(list, files)
  local parts = {}
  for _, file in ipairs(files) do
    parts[file] = {}   -- also when nothing is left for it
  end
  for _, mark in ipairs(list) do
    local file = mark.file or storeOf(mark.path)
    parts[file] = parts[file] or {}
    table.insert(parts[file], format(mark, g_roots[file]))
  end
  for file, lines in pairs(parts) do
    if not vim.deep_equal(lines, Utils.readLines(file)) then
      vim.fn.mkdir(vim.fs.dirname(file), "p")
      vim.fn.writefile(lines, file)
    end
  end
end

-- ==================== Signs, which follow their line ====================

---@param buf integer
---@param list table[]
local function placeSigns(buf, list)
  vim.api.nvim_buf_clear_namespace(buf, NAMESPACE, 0, -1)
  g_signs[buf] = nil
  local file = Utils.fileOf(buf)
  if not file.isSuccess then
    return
  end
  local count, lines = vim.api.nvim_buf_line_count(buf), {}
  for _, mark in ipairs(list) do
    if mark.path and mark.line <= count and Utils.isSamePath(mark.path, file.value) then
      -- "invalidate" hides the sign when its line is deleted
      local id = vim.api.nvim_buf_set_extmark(buf, NAMESPACE, mark.line - 1, 0,
        { sign_text = SIGN, sign_hl_group = "BookmarkSign", invalidate = true })
      lines[id] = mark.line
    end
  end
  if next(lines) then
    g_signs[buf] = { path = file.value, lines = lines }
  end
end

---@param list table[]
local function placeAllSigns(list)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      placeSigns(buf, list)
    end
  end
end

-- Where the signs of a buffer are now: old line -> new line, only for signs that moved
---@param buf integer
---@param saved table
---@return table<integer, integer>
local function movedLines(buf, saved)
  local result = {}
  for _, item in ipairs(vim.api.nvim_buf_get_extmarks(buf, NAMESPACE, 0, -1, { details = true })) do
    local old, new = saved.lines[item[1]], item[2] + 1
    -- A deleted line has no new place, so its bookmark keeps the old number
    if old and old ~= new and not item[4].invalid then
      result[old] = new
    end
  end

  return result
end

-- Read the bookmarks in files, with the lines where the signs are now
---@param files string[]
---@return table[]
local function readMovedList(files)
  local result, changed = readList(files), {}
  for buf, saved in pairs(g_signs) do
    local moved = {}
    if not vim.api.nvim_buf_is_valid(buf) then
      g_signs[buf] = nil
    elseif vim.api.nvim_buf_is_loaded(buf) and Utils.fileOf(buf).value == saved.path
        and vim.tbl_contains(files, storeOf(saved.path)) then
      moved = movedLines(buf, saved)
    end
    if next(moved) then
      table.insert(changed, buf)
      for _, mark in ipairs(result) do
        if mark.path and moved[mark.line] and Utils.isSamePath(mark.path, saved.path) then
          mark.line = moved[mark.line]
        end
      end
    end
  end
  if #changed > 0 then
    writeList(result, files)
    for _, buf in ipairs(changed) do
      placeSigns(buf, result)
    end
  end

  return result
end

-- Mark the current line, or remove its mark
local function toggle()
  local file = Utils.fileOf(0)
  if not file.isSuccess then
    Utils.warn("Only lines of a file can be marked")
    return
  end
  local path, line = file.value, vim.api.nvim_win_get_cursor(0)[1]
  g_stores = {}
  local files = { storeOf(path) }
  local old = readMovedList(files)
  local list = vim.tbl_filter(function(mark)
    return not (mark.path and mark.line == line and Utils.isSamePath(mark.path, path))
  end, old)
  local isNew = #list == #old
  if isNew then
    local note = vim.trim((vim.api.nvim_get_current_line():gsub("%c", " ")))
    table.insert(list, 1, { path = path, line = line, note = vim.fn.strcharpart(note, 0, MAX_NOTE) })
  end
  writeList(list, files)
  placeSigns(vim.api.nvim_get_current_buf(), list)
  print(isNew and "Bookmark added" or "Bookmark removed")
end

-- ==================== The window ====================

-- Files that are open, not terminals or folder views
---@return string[]
local function openedFiles()
  local result = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local file = vim.bo[buf].buflisted and Utils.fileOf(buf)
    if file and file.isSuccess then
      table.insert(result, file.value)
    end
  end

  return result
end

-- "files" returns the files to show, "folder" returns a folder. To add a scope, add a line.
local SCOPES = {
  { name = "current file",      files = function() return { g_view.file } end },
  { name = "opened files",      files = openedFiles },
  { name = "current directory", folder = function() return g_view.dir end },
  { name = "project",           folder = function() return g_view.root end },
}

local function drawScopes()
  local buf = g_view.bufs.scopes
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, Utils.scopeLines(SCOPES, g_selected))
  vim.bo[buf].modified = false   -- so :ReloadNeovim sees no unsaved changes
end

-- The filter counts as edited when the list is, so :q there can't lose edits of the list
local function copyModified()
  -- After :wq, the list is gone a moment before the filter
  if g_view and vim.api.nvim_buf_is_valid(g_view.bufs.list) then
    vim.bo[g_view.bufs.input].modified = vim.bo[g_view.bufs.list].modified
  end
end

-- Read the lines of the list
---@param lines string[]
---@return Result # value: table[], the bookmarks
local function parseLines(lines)
  local result
  local marks = {}
  result = Result.success(marks, "Read the lines of the list.")
  for i, text in ipairs(lines) do
    if vim.trim(text) ~= "" then
      local mark = parse(text, g_view.base)
      if not mark.isSuccess then
        result = Result.failure(mark.code, "Line " .. i .. " of the list must be: path:line: note")
        break
      end
      table.insert(marks, mark.value)
    end
  end

  return result
end

-- Put the edited bookmarks where the shown ones were. Bookmarks that are not shown stay.
---@param edited table[]
---@return table[]
local function mergeEdited(edited)
  local result = {}
  local wasShown = {}
  for _, mark in ipairs(g_view.shown) do
    wasShown[mark] = true
  end
  local used = 0
  if #g_view.shown == 0 then
    vim.list_extend(result, edited)
  end
  for _, mark in ipairs(g_view.all) do
    if wasShown[mark] then
      used = used + 1
      table.insert(result, edited[used])
      -- New lines go after the last shown one
      if used == #g_view.shown then
        vim.list_extend(result, edited, used + 1)
      end
    else
      table.insert(result, mark)
    end
  end

  return result
end

-- Take the edits of the list into g_view.all. Warns and fails when a line can't be read.
---@return Result # value: table[], the bookmarks in the list
local function takeEdits()
  local result
  local lines = vim.api.nvim_buf_get_lines(g_view.bufs.list, 0, -1, false)
  if vim.deep_equal(lines, g_view.lines) then
    result = Result.success(g_view.shown, "The list has no edits.")
  else
    result = parseLines(lines)
    if result.isSuccess then
      g_view.all = mergeEdited(result.value)
      g_view.shown, g_view.lines = result.value, lines
    else
      Utils.warn(result.message)
    end
  end

  return result
end

-- Write the lines of the list, and forget the undo steps, because they belong to the lines before
---@param shown table[]
---@param lines string[]
local function writeShown(shown, lines)
  local list = g_view.bufs.list
  local modified, undolevels = vim.bo[list].modified, vim.bo[list].undolevels
  vim.bo[list].undolevels = -1
  vim.api.nvim_buf_set_lines(list, 0, -1, false, lines)
  vim.bo[list].undolevels = undolevels
  vim.bo[list].modified = modified
  g_view.shown, g_view.lines = shown, vim.api.nvim_buf_get_lines(list, 0, -1, false)
  copyModified()
end

-- Show the bookmarks of the selected scope that have all words of the filter
local function show()
  local scope = SCOPES[g_selected]
  local folder = scope.folder and scope.folder()
  local files = scope.files and scope.files() or {}
  -- Paths are shown from here. One file needs only its name.
  g_view.base = folder or #files == 1 and vim.fs.dirname(files[1]) or g_view.root or g_view.dir
  local isFile = {}
  for _, file in ipairs(files) do
    isFile[Utils.keyOf(file)] = true
  end

  local filter = Utils.parseFilter(Utils.firstLine(g_view.bufs.input))
  local shown, lines = {}, {}
  for _, mark in ipairs(g_view.all) do
    if mark.path and (folder and Utils.isInside(mark.path, folder) or isFile[Utils.keyOf(mark.path)]) then
      local line = format(mark, g_view.base)
      if Utils.hasWords(filter.ignoreCase and vim.fn.tolower(line) or line, filter.words) then
        table.insert(shown, mark)
        table.insert(lines, line)
      end
    end
  end
  writeShown(shown, lines)

  local win = g_view.wins.list
  vim.fn.clearmatches(win)
  Utils.highlightWords(win, filter)
  vim.api.nvim_win_set_cursor(win, { 1, 0 })
  local place = folder or scope.folder and "no " .. scope.name
      or #files == 1 and files[1] or #files .. " files"
  vim.api.nvim_win_set_config(win, { title = " Bookmarks: " .. #shown .. " in " .. Utils.toSystemPath(place) .. " " })
end

---@param number integer
local function selectScope(number)
  if SCOPES[number] and takeEdits().isSuccess then
    g_selected = number
    drawScopes()
    show()
  end
end

-- Another Neovim, for example in another project, may have changed the file since the list
-- was opened. Take in the lines it added and removed. Returns true when there were any.
---@return boolean
local function takeFileChanges()
  local result

  local list = readList(allStores())
  local lines = linesOf(list)
  if vim.deep_equal(lines, g_view.fileLines) then
    result = false
  else
    local before, now, all = {}, {}, {}
    for _, line in ipairs(g_view.fileLines) do
      before[line] = true
    end
    for i, line in ipairs(lines) do
      now[line] = true
      if not before[line] then
        table.insert(all, list[i])
      end
    end
    for _, mark in ipairs(g_view.all) do
      local line = format(mark)
      if now[line] or not before[line] then
        table.insert(all, mark)
      end
    end
    g_view.all = all
    result = true
  end

  return result
end

local function save()
  if not takeEdits().isSuccess then
    return
  end
  local changed = takeFileChanges()
  writeList(g_view.all, allStores())
  g_view.fileLines = linesOf(g_view.all)
  vim.bo[g_view.bufs.list].modified = false
  copyModified()
  if changed then
    show()
  end
  placeAllSigns(g_view.all)
end

-- Close all parts without saving
local function close()
  if not g_view then
    return
  end
  local old = g_view
  g_view = nil
  Utils.closeWindows(old.wins, old.win)
end

-- With unsaved edits, only warn and fail
---@return Result # value: nil
local function closeSaved()
  local result
  if vim.bo[g_view.bufs.list].modified then
    result = Result.failure(Result.ErrorCode.UnsavedChanges,
      "Unsaved changes. :wq saves and closes, :q! closes without saving")
    Utils.warn(result.message)
  else
    close()
    result = Result.success(nil, "Closed the bookmarks.")
  end

  return result
end

-- After :q in one part, or after going to another window
local function afterLeave()
  if not g_view then
    return
  end
  local wins, win = g_view.wins, vim.api.nvim_get_current_win()
  if not (vim.api.nvim_win_is_valid(wins.input) and vim.api.nvim_win_is_valid(wins.list)) then
    close()
  elseif win ~= wins.input and win ~= wins.list and not closeSaved().isSuccess then
    vim.api.nvim_set_current_win(wins.list)
  end
end

local function openBookmark()
  local row = vim.api.nvim_win_get_cursor(g_view.wins.list)[1]
  local mark = parse(vim.api.nvim_buf_get_lines(g_view.bufs.list, row - 1, row, false)[1], g_view.base)
  if not mark.isSuccess then
    return
  end
  if vim.fn.filereadable(mark.value.path) == 0 then
    Utils.warn("File not found: " .. mark.value.path)
    return
  end
  if closeSaved().isSuccess then
    Utils.showBuffer(0, Utils.addBuffer(mark.value.path))
    Utils.goToLine(0, mark.value.line)
  end
end

-- Create the text of the three parts, with their keys
local function createParts()
  for _, name in ipairs({ "scopes", "input", "list" }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    g_view.bufs[name] = buf
  end
  local input, list = g_view.bufs.input, g_view.bufs.list
  for _, buf in ipairs({ input, list }) do
    vim.bo[buf].buftype = "acwrite"   -- :w runs save(), and :q warns about unsaved edits
    vim.api.nvim_buf_set_name(buf, "bookmarks://" .. (buf == list and "list" or "filter"))
    vim.api.nvim_create_autocmd("BufWriteCmd", { buffer = buf, callback = save })
    vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, callback = function() vim.schedule(afterLeave) end })
  end
  Utils.stopInsertIn(list)
  vim.api.nvim_create_autocmd("BufEnter", { buffer = input, callback = copyModified })

  local lastFilter = ""
  Utils.onFilterChange(input, function()
    if not g_view or not vim.api.nvim_buf_is_valid(list) then
      return   -- closing
    end
    copyModified()
    local filter = Utils.firstLine(input)
    if filter ~= lastFilter and takeEdits().isSuccess then
      lastFilter = filter
      show()
    end
  end)

  require("keymaps").bookmarks(input, list, #SCOPES, {
    selectScope = selectScope,
    nextScope = function(step) selectScope((g_selected - 1 + step) % #SCOPES + 1) end,
    openBookmark = openBookmark,
    move = function(step) Utils.moveCursor(g_view.wins.list, step) end,
    close = closeSaved,
    goToList = function() vim.api.nvim_set_current_win(g_view.wins.list) end,
    goToFilter = function() Utils.typeIn(g_view.wins.input) end,
  })
end

-- Open the windows of the three parts
local function openParts()
  -- 7 lines go to the scopes, the filter and the borders
  local height = math.max(1, math.floor(vim.o.lines * HEIGHT_PART) - 7)
  local row = math.max(0, math.floor((vim.o.lines - height - 7) / 2) - 1)
  local place = Utils.centerColumns(WIDTH_PART)
  local bufs, wins = g_view.bufs, g_view.wins
  wins.scopes = Utils.openFloat(bufs.scopes, false, vim.tbl_extend("error", place, {
    row = row,
    height = 3,
    border = Utils.BORDER_TOP,
    title = " Tab: scope | /: filter | Enter: open | dd: remove | :w: save | q: close ",
    focusable = false,
  }))
  wins.input = Utils.openFloat(bufs.input, false, vim.tbl_extend("error", place,
    { row = row + 4, height = 1, border = Utils.BORDER_MIDDLE, title = " Filter " }))
  wins.list = Utils.openFloat(bufs.list, true, vim.tbl_extend("error", place,
    { row = row + 6, height = height, border = Utils.BORDER_BOTTOM, title = " Bookmarks " }))
  vim.wo[wins.list][0].cursorline = true
end

local function open()
  if g_view then
    vim.api.nvim_set_current_win(g_view.wins.list)
    return
  end
  g_stores = {}
  local files = allStores()
  local all, dir = readMovedList(files), Utils.currentDir()
  writeList(all, files)   -- moves bookmarks when a folder has become a project of its own
  g_view = {
    win = require("code_window")(),     -- where the bookmarks open
    file = Utils.fileOf(0).value,       -- nil when this window shows no file
    dir = dir,
    root = Projects.findRoot(dir).value,   -- nil outside a project
    all = all,                          -- every bookmark, also those that are not shown
    fileLines = linesOf(all),           -- to find changes by another Neovim
    shown = {},                         -- the bookmarks in the list
    lines = {},                         -- their text, to notice edits
    bufs = {},                          -- the three parts: scopes, input, list
    wins = {},
  }
  createParts()
  openParts()
  drawScopes()
  show()
end

vim.api.nvim_create_autocmd("BufRead", {
  callback = function(ev)
    local file = Utils.fileOf(ev.buf)
    if file.isSuccess then
      g_stores = {}
      placeSigns(ev.buf, readList({ storeOf(file.value) }))
    end
  end,
})
-- Save the new line numbers together with the file
vim.api.nvim_create_autocmd("BufWritePost", {
  callback = function(ev)
    if not g_signs[ev.buf] then
      return
    end
    g_stores = {}
    readMovedList({ storeOf(g_signs[ev.buf].path) })
  end,
})
vim.api.nvim_create_user_command("Marks", open, {})

-- lua/keymaps.lua uses toggle for Space m, lua/tree_file.lua uses the others for its marks
return { toggle = toggle, sign = SIGN, noProject = NO_PROJECT }
