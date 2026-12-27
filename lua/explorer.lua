-- Project tree: the folders and files of the project on the right, with a filter.
-- Loaded by require("explorer") in init.lua. The keys are in lua/keymaps.lua.
-- Needs rg (ripgrep).
--
-- ======================= HOW TO USE =========================
-- Ctrl-[ Ctrl-s, - or :Explorer   open the tree on the right, with the cursor on the current file
-- :Explorer folder               open the tree at this folder
--
-- In the tree (most keys are those of oil.nvim, and g? lists them all):
--   Enter      open the file, or open and close the folder; the tree stays open
--   Ctrl-s, Ctrl-h, Ctrl-t   open the file in a split on the right, a split below, a new tab
--   -          go to the folder above; at the top level, show the tree of the folder above
--   _          show the current directory of Neovim
--   `          make the folder at the cursor the current directory (g~ only for this tab)
--   gx         open the file with its program in the system
--   gs         sort by name, or the newest files first
--   Ctrl-l     read the files again
--   Space m    mark the file or folder, or remove its mark
--   Alt-1      go to the marked files, above the tree (Tab too)
--   g.         show or hide hidden files
--   /          go to the filter
--   <, >       make the window narrower or wider; 3> takes 3 steps. The width is saved.
--   q, Esc, Ctrl-c   close the tree
--   Ctrl-w Ctrl-w    go to the next window and back; the tree stays open
-- Edit the tree like text, then save it with :w. It shows the changes and asks first:
--   o, O       a new file; a name that ends with "/" is a new folder, and a/b.txt works too
--   i, a, cc   change the name
--   dd, d      delete (d with selected lines); deleted files go to the Recycle Bin
--   dd, then p move; yy, then p copy. On an open or a new folder, p puts it into that folder.
--              Pasted where it was cut, it goes back to its old folder.
--   v, then y  copy only the selected text of a name; V, then y copies the file
--   u          undo, before saving
-- In the marked files:
--   Enter      open the file, or show the folder in the tree
--   dd         remove the mark (Space m too)
--   Alt-2      go to the tree (Tab too)
-- In the filter, type words in any order. A capital letter makes it match case:
--   Up, Down   pick a line
--   Enter      as in the tree
--   Esc        go to the tree
--
-- The filter searches the path inside the project, so "lua key" finds lua/keymaps.lua.
-- Hidden files are those that start with a dot, and those that .gitignore names.
-- The .git folder is never shown.
-- The marks are saved in the folder of the project in ~/MyProjects, in MarkedFiles.txt.
-- Outside a project, the tree starts at the folder of the current file.
-- ============================================================

-- ==================== EDIT SETTINGS HERE ====================
local WIDTH_PART = 0.3     -- part of the screen the window covers, until < or > changes the width
local MIN_WIDTH = 36       -- also until then
local MIN_SAVED_WIDTH = 20 -- < stops here
local WIDTH_STEP = 4       -- columns for each < or >
local MAX_MARKS = 8        -- height of the marked files; more of them scroll
local MAX_CHANGES = 20     -- changes to show before saving
local OPEN_SIGN = "▾ "     -- before the name of an open folder
local CLOSED_SIGN = "▸ "
local g_showHidden = false   -- at the start; g. changes it until Neovim closes
local g_newestFirst = false  -- at the start; gs changes it until Neovim closes
-- ============================================================

local Result = require("result")
local TreeLines = require("tree_lines")   -- the lines of the tree, and the keys that edit them
local Utils = require("utils")
TreeLines.state_openSign, TreeLines.state_closedSign = OPEN_SIGN, CLOSED_SIGN
local g_expanded = {}   -- full paths of the open folders, kept while Neovim runs
local NAMESPACE = vim.api.nvim_create_namespace("explorer")
local STATE_FOLDER = vim.fs.normalize(vim.fn.stdpath("state"))
local WIDTH_FILE = STATE_FOLDER .. "/explorer_width.txt"
local g_view            -- the open window: see open()

-- ==================== The tree ====================

---@param path string
---@return string
local function fullPath(path)
  local result = g_view.start .. path

  return result
end

-- Turn the paths from rg into a tree. A folder has "children", a file doesn't.
---@param output string
---@return table
local function buildTree(output)
  local result
  local tree = { children = {} }
  local folders = {}   -- path -> folder

  ---@param path string?
  ---@return table
  local function folderAt(path)
    local result

    if not path then
      result = tree
    else
      if not folders[path] then
        local parent, name = path:match("^(.*)/([^/]+)$")
        folders[path] = { name = name or path, path = path, children = {} }
        table.insert(folderAt(parent).children, folders[path])
      end
      result = folders[path]
    end

    return result
  end

  for path in output:gmatch("[^\r\n]+") do
    path = path:gsub("^%./", "")
    local parent, name = path:match("^(.*)/([^/]+)$")
    table.insert(folderAt(parent).children, { name = name or path, path = path })
  end

  -- Folders first, then by name. childrenOf() sorts by time.
  ---@param folder table
  local function sort(folder)
    for _, item in ipairs(folder.children) do
      item.key = (item.children and "0" or "1") .. vim.fn.tolower(item.name)
      if item.children then
        sort(item)
      end
    end
    table.sort(folder.children, function(a, b)
      local result

      if a.key ~= b.key then
        result = a.key < b.key
      else
        result = a.name < b.name
      end

      return result
    end)
  end
  sort(tree)
  result = tree

  return result
end

-- rg finds only files. Add the folders in this folder that have no files at all.
---@param folder table
local function addEmptyFolders(folder)
  if folder.checked then
    return
  end
  folder.checked = true
  local has = {}
  for _, item in ipairs(folder.children) do
    has[item.name] = true
  end
  local path = folder.path and fullPath(folder.path) or g_view.root
  for name, kind in vim.fs.dir(path) do
    if kind == "directory" and not has[name] and name ~= ".git" and (g_showHidden or name:sub(1, 1) ~= ".") then
      local empty = true
      for _, inside in vim.fs.dir(path .. "/" .. name, { depth = 20 }) do
        if inside ~= "directory" then
          empty = false
          break   -- it has files, but .gitignore hides them
        end
      end
      if empty then
        local item = { name = name, path = (folder.path and folder.path .. "/" or "") .. name, children = {} }
        item.key = "0" .. vim.fn.tolower(name)
        local at = 1
        while folder.children[at] and folder.children[at].key < item.key do
          at = at + 1
        end
        table.insert(folder.children, at, item)
        g_view.found[item] = true
      end
    end
  end
end

-- What is in a folder, in the order of the list
---@param folder table
---@return table[]
local function childrenOf(folder)
  local result = folder.children
  if not g_view.words[1] then
    addEmptyFolders(folder)
  end
  if g_newestFirst then
    local times = {}
    result = vim.list_slice(folder.children)
    for _, item in ipairs(result) do
      local stat = vim.uv.fs_stat(fullPath(item.path))
      times[item] = stat and stat.mtime.sec or 0
    end
    table.sort(result, function(a, b)
      local isBefore
      if (a.children ~= nil) ~= (b.children ~= nil) then
        isBefore = a.children ~= nil
      elseif times[a] ~= times[b] then
        isBefore = times[a] > times[b]
      else
        isBefore = a.key < b.key
      end

      return isBefore
    end)
  end

  return result
end

-- Open all folders above this path
---@param path string
local function reveal(path)
  for folder in vim.fs.parents(path) do
    if folder == "." then
      break
    end
    g_expanded[fullPath(folder)] = true
  end
end

-- ==================== The marked files ====================

-- A mark is a path inside the project, the newest first. Folders end with "/".
---@param item table
---@return string
local function keyOf(item)
  local result = item.path .. (item.children and "/" or "")

  return result
end

-- Marks outside a project are all in one file, so there they are full paths
---@return string[]
local function readMarks()
  local result = {}
  for _, line in ipairs(Utils.readLines(g_view.marksFile)) do
    if g_view.project and line ~= "" then
      table.insert(result, line)
    elseif vim.startswith(line, g_view.start) and line ~= g_view.start then
      table.insert(result, line:sub(#g_view.start + 1))
    end
  end

  return result
end

-- Add the mark, or remove it. The file is read again, to keep the marks of another Neovim.
---@param key string
local function saveMark(key)
  local mark = g_view.project and key or fullPath(key)
  local old = Utils.readLines(g_view.marksFile)
  local new = vim.tbl_filter(function(line) return line ~= mark end, old)
  if #new == #old then
    table.insert(new, 1, mark)
  end
  vim.fn.mkdir(vim.fs.dirname(g_view.marksFile), "p")
  vim.fn.writefile(new, g_view.marksFile)
end

-- ==================== The window ====================

-- The width that < and > saved, or nil
---@return integer?
local function readWidth()
  local result = tonumber((Utils.readLines(WIDTH_FILE)[1] or ""):match("^%d+$"))

  return result
end

-- Width of the window, but never wider than the screen
---@return integer
local function currentWidth()
  local result = g_view.width or math.max(MIN_WIDTH, math.floor(vim.o.columns * WIDTH_PART))
  result = math.max(1, math.min(result, vim.o.columns - 2))

  return result
end

-- Place of each part: from the tab line to the status line, on the right
---@return table<string, vim.api.keyset.win_config>
local function places()
  local result
  local tabLine = vim.o.showtabline == 2 or (vim.o.showtabline == 1 and #vim.api.nvim_list_tabpages() > 1)
  local top = tabLine and 1 or 0
  local statusLine = vim.o.laststatus > 0 and 1 or 0
  local free = vim.o.lines - vim.o.cmdheight - statusLine - top - 5   -- 5 lines are the filter and the borders
  local marks = math.max(1, math.min(#g_view.marks, MAX_MARKS, math.floor(free / 3)))
  local width = currentWidth()
  ---@param row integer
  ---@param height integer
  ---@return table
  local function place(row, height)
    local result = { relative = "editor", row = row, col = vim.o.columns - width - 2, width = width, height = height }

    return result
  end
  result = {
    input = place(top, 1),
    marks = place(top + 2, marks),
    list = place(top + 3 + marks, math.max(1, free - marks)),
  }

  return result
end

-- Move the parts to their places, after the size of something changed
local function placeParts()
  for name, place in pairs(places()) do
    vim.api.nvim_win_set_config(g_view.wins[name], place)
  end
end

-- Make the window wider, or narrower with a step below 0. All projects share the saved width.
---@param steps integer
local function changeWidth(steps)
  local width = math.max(MIN_SAVED_WIDTH, currentWidth() + steps * WIDTH_STEP)
  g_view.width = math.min(width, vim.o.columns - 2)
  placeParts()
  vim.fn.mkdir(STATE_FOLDER, "p")
  vim.fn.writefile({ tostring(g_view.width) }, WIDTH_FILE)
end

---@param buf integer
---@param line integer
local function setSign(buf, line)
  vim.api.nvim_buf_set_extmark(buf, NAMESPACE, line - 1, 0,
    { sign_text = require("bookmarks").sign, sign_hl_group = "BookmarkSign" })
end

-- The file or folder on a line of the tree
---@param number integer
---@return Result # value: table, the file or folder
local function itemAt(number)
  local result
  local line = vim.api.nvim_buf_get_lines(g_view.bufs.list, number - 1, number, false)[1]
  local id = line and TreeLines.idOf(line)
  local item = id and g_view.items[id]
  if item then
    result = Result.success(item, "Found the file of the line.")
  else
    result = Result.failure(Result.ErrorCode.NotFound, "This line is new. Save the tree with :w first")
  end

  return result
end

---@return boolean?
local function isEdited()
  local result = g_view and vim.api.nvim_buf_is_valid(g_view.bufs.list) and vim.bo[g_view.bufs.list].modified

  return result
end

local function warnEdited()
  Utils.warn("Unsaved changes in the tree. :w saves them, :e! drops them")
end

-- Show a sign at the marked lines of the tree
local function drawSigns()
  local list = g_view.bufs.list
  vim.api.nvim_buf_clear_namespace(list, NAMESPACE, 0, -1)
  if #g_view.marks == 0 then
    return
  end
  local marked = {}
  for _, key in ipairs(g_view.marks) do
    marked[key] = true
  end
  for number, line in ipairs(vim.api.nvim_buf_get_lines(list, 0, -1, false)) do
    local id = TreeLines.idOf(line)
    local item = id and g_view.items[id]
    if item and marked[keyOf(item)] then
      setSign(list, number)
    end
  end
end

-- Show the marked files, and make their part as high as needed
local function showMarks()
  g_view.marks = readMarks()
  local buf = g_view.bufs.marks
  Utils.setLines(buf, vim.tbl_map(function(key) return " " .. key end, g_view.marks))
  for line in ipairs(g_view.marks) do
    setSign(buf, line)
  end
  drawSigns()
  placeParts()
  vim.api.nvim_win_set_config(g_view.wins.marks, { title = (" Alt-1 | Marked: %d | Space m, dd "):format(#g_view.marks) })
end

-- Fill g_view.found with the items that have all words, and the folders above them
---@param words string[]
---@param ignoreCase boolean
local function find(words, ignoreCase)
  g_view.found, g_view.count = {}, 0
  ---@param folder table
  ---@return boolean
  local function check(folder)
    local result = false
    for _, item in ipairs(folder.children) do
      local path = ignoreCase and vim.fn.tolower(item.path) or item.path
      local found = Utils.hasWords(path, words)
      if not item.children and found then
        g_view.count = g_view.count + 1
      end
      if item.children and check(item) then
        found = true
      end
      if found then
        g_view.found[item], result = true, true
      end
    end

    return result
  end
  check(g_view.tree)
end

-- With a filter all folders are open, except those closed since the last change of the filter
---@param folder table
---@return boolean?
local function isOpen(folder)
  local result

  if g_view.words[1] then
    result = not g_view.closed[folder.path]
  else
    result = g_expanded[fullPath(folder.path)]
  end

  return result
end

-- Lines for what is in a folder, and in the open folders there
---@param folder table
---@param level integer
---@param lines string[]
---@return string[]
local function linesOf(folder, level, lines)
  local result
  for _, item in ipairs(childrenOf(folder)) do
    if g_view.found[item] then
      if not item.id then
        item.id = TreeLines.newId(fullPath(item.path), item.name, item.children ~= nil)
      end
      g_view.items[item.id], g_view.base[item.id] = item, folder.id or ""
      local opened = item.children and isOpen(item)
      table.insert(g_view.shown, item)
      table.insert(lines, TreeLines.format(item.id, level, opened, item.name))
      if opened then
        linesOf(item, level + 1, lines)
      end
    end
  end
  result = lines

  return result
end

-- Write the visible lines of the tree. This drops edits that are not saved.
local function draw()
  g_view.shown, g_view.items, g_view.base = {}, {}, {}
  TreeLines.state_base = g_view.base
  local list = g_view.bufs.list
  local undolevels = vim.bo[list].undolevels
  vim.bo[list].modifiable = true
  vim.bo[list].undolevels = -1   -- forget the undo steps of the old lines
  vim.api.nvim_buf_set_lines(list, 0, -1, false, linesOf(g_view.tree, 0, {}))
  vim.bo[list].undolevels = undolevels
  vim.bo[list].modified = false
  drawSigns()
end

-- The line to start on: the first file with a filter, else the current file
---@return integer
local function startLine()
  local result = 1
  for line, item in ipairs(g_view.shown) do
    local isStart
    if g_view.words[1] then
      isStart = not item.children
    else
      isStart = item.path == g_view.current
    end
    if isStart then
      result = line
      break
    end
  end

  return result
end

-- Show what has all words of the filter
local function show()
  g_view.filter, g_view.closed = Utils.firstLine(g_view.bufs.input), {}
  -- The paths of the tree have "/", but "\" works too
  local filter = Utils.parseFilter(Utils.IS_WINDOWS and g_view.filter:gsub("\\", "/") or g_view.filter)
  g_view.words = filter.words
  find(filter.words, filter.ignoreCase)
  draw()

  local win = g_view.wins.list
  vim.fn.clearmatches(win)
  local hidden = [=[^/\d\+-\d\+[ *]]=]   -- the id at the start of each line
  vim.fn.matchadd("Conceal", hidden, 11, -1, { window = win, conceal = "" })
  local folderLine = ([[%s\zs\V \*\(%s\|%s\)\.\*]]):format(hidden, OPEN_SIGN, CLOSED_SIGN)
  vim.fn.matchadd("Directory", folderLine, 9, -1, { window = win })
  Utils.highlightWords(win, filter)
  vim.api.nvim_win_set_cursor(win, { startLine(), 0 })
  local name = vim.fs.basename(g_view.root)
  if name == "" then
    name = g_view.root   -- top of the drive
  end
  vim.api.nvim_win_set_config(win, { title = (" Alt-2 | %s: %d files "):format(name, g_view.count) })
end

-- After fast typing, the tree can still be behind the filter
local function update()
  if g_view.tree and not isEdited() and Utils.firstLine(g_view.bufs.input) ~= g_view.filter then
    show()
  end
end

local function close()
  if not g_view then
    return
  end
  local old = g_view
  g_view = nil
  if old.job then
    old.job:kill(9)
  end
  Utils.closeWindows(old.wins, old.win)
end

-- For the keys: with unsaved edits, only warn
local function closeSaved()
  if isEdited() then
    warnEdited()
    return
  end
  close()
end

-- Files open in the window you came from, unless that is a floating one
local function rememberWindow()
  local win = vim.fn.win_getid(vim.fn.winnr("#"))
  if g_view and win ~= 0 and vim.api.nvim_win_get_config(win).relative == "" then
    g_view.win = win
  end
end

-- Open the file in the window you came from, and stay in the tree.
-- "how" is "right", "below" or "tab" to open it in a new window.
---@param item table
---@param how? ("right"|"below"|"tab")
local function openFile(item, how)
  local path = fullPath(item.path)
  if vim.fn.filereadable(path) == 0 then
    Utils.warn("File not found: " .. path)
    return
  end
  if not vim.api.nvim_win_is_valid(g_view.win) then
    Utils.warn("The window for the file is closed")
    return
  end
  local buf = Utils.addBuffer(path)
  if how == "tab" then
    vim.api.nvim_set_current_win(g_view.win)
    vim.cmd("tab sbuffer " .. buf)
  elseif how then
    local split = Utils.openSplit(buf, g_view.win, how)
    if not split.isSuccess then
      Utils.warn(split.message)
      return
    end
  else
    Utils.showBuffer(g_view.win, buf)
  end
  -- Without the filter, the cursor goes to this file
  g_view.current = item.path
  reveal(item.path)
end

-- The item on the line of the cursor. Warns on a line that is not saved yet.
---@return Result # value: table, the file or folder
local function selected()
  local result = itemAt(vim.api.nvim_win_get_cursor(g_view.wins.list)[1])
  if not result.isSuccess and isEdited() then
    Utils.warn(result.message)
  end

  return result
end

-- All lines of the tree, parsed
---@return table[]
local function parsedLines()
  local result = vim.tbl_map(TreeLines.parse, vim.api.nvim_buf_get_lines(g_view.bufs.list, 0, -1, false))

  return result
end

-- Open a folder while there are unsaved edits: add its lines, and keep all others
---@param item table
---@param number integer
local function openEditedFolder(item, number)
  local lines = parsedLines()
  local line = lines[number]
  if line.isOpen then
    Utils.warn("Save the tree with :w before you close a folder")
    return
  end
  local count = 0
  for _, other in ipairs(lines) do
    if other.id == item.id then
      count = count + 1
    end
  end
  local isPlanned = count == 1
      and require("file_changes").plan(g_view.root, lines, TreeLines.state_known, g_view.base).isSuccess
  if not isPlanned or line.path ~= fullPath(item.path) then
    Utils.warn("Save the tree with :w before you open this folder")
    return
  end
  g_expanded[fullPath(item.path)] = true
  if g_view.words[1] then
    g_view.closed[item.path] = nil
  end
  local new = linesOf(item, line.level + 1, { TreeLines.format(item.id, line.level, true, item.name, line.pasted) })
  vim.api.nvim_buf_set_lines(g_view.bufs.list, number - 1, number, false, new)
  drawSigns()
end

-- Open the file on the line of the cursor, or open and close the folder
---@param how? ("right"|"below"|"tab")
local function selectItem(how)
  update()
  local found = selected()
  if not found.isSuccess then
    return
  end
  local item = found.value
  local number = vim.api.nvim_win_get_cursor(g_view.wins.list)[1]
  if not item.children then
    openFile(item, how)
  elseif isEdited() then
    openEditedFolder(item, number)
  else
    if g_view.words[1] then
      g_view.closed[item.path] = not g_view.closed[item.path]
    else
      local path = fullPath(item.path)
      g_expanded[path] = not g_expanded[path]
    end
    draw()
    vim.api.nvim_win_set_cursor(g_view.wins.list, { number, 0 })
  end
end

-- Mark the file or folder on the line of the cursor, or remove its mark
local function toggleMark()
  local isInMarks = vim.api.nvim_get_current_buf() == g_view.bufs.marks
  local key
  if isInMarks then
    key = g_view.marks[vim.api.nvim_win_get_cursor(0)[1]]
  else
    local item = selected()
    key = item.isSuccess and keyOf(item.value)
  end
  if not key then
    return
  end
  saveMark(key)
  showMarks()
  if isInMarks and #g_view.marks == 0 then
    vim.api.nvim_set_current_win(g_view.wins.list)
  end
end

-- Go to a folder in the tree
---@param path string
local function goToFolder(path)
  local found
  for line, item in ipairs(g_view.shown) do
    if item.children and item.path == path then
      found = line
      break
    end
  end
  if found then
    vim.api.nvim_win_set_cursor(g_view.wins.list, { found, 0 })
    vim.api.nvim_set_current_win(g_view.wins.list)
  else
    Utils.warn("Not in the tree: " .. path .. "/. It is hidden (g. shows it), empty or gone")
  end
end

-- Open the marked file, or go to the marked folder in the tree
local function selectMark()
  local key = g_view.marks[vim.api.nvim_win_get_cursor(g_view.wins.marks)[1]]
  if not key then
    return
  end
  local path = key:match("^(.*)/$")
  if not path then
    openFile({ path = key })
  elseif g_view.tree and isEdited() then
    warnEdited()
  elseif g_view.tree then   -- else it is still loading
    reveal(key .. "file")   -- opens the folder too
    vim.api.nvim_buf_set_lines(g_view.bufs.input, 0, -1, false, { "" })
    show()
    goToFolder(path)
  end
end

-- Open the window of one part
---@param name string
---@param border string[]
---@param title string
local function openPart(name, border, title)
  g_view.wins[name] = Utils.openFloat(g_view.bufs[name], name == "list", vim.tbl_extend("error", places()[name], {
    border = border,
    title = title,
    focusable = name == "list",   -- Ctrl-w Ctrl-w skips the filter and the marked files
  }))
end

-- Read the files in the background, then show them
local function loadFiles()
  local this = g_view
  if this.job then
    this.job:kill(9)
  end
  local command = { "rg", "--files", "--no-config", "--no-messages", "--glob=!.git",
    "--no-require-git", "--path-separator=/" }
  if g_showHidden then
    vim.list_extend(command, { "--hidden", "--no-ignore" })
  end
  table.insert(command, ".")
  local job
  job = vim.system(command, { cwd = this.root }, vim.schedule_wrap(function(output)
    if g_view ~= this or this.job ~= job then
      return   -- closed, or started again in the meantime
    end
    this.job = nil
    if output.stderr ~= "" then
      Utils.warn("rg: " .. vim.trim(output.stderr))
    end
    if isEdited() then
      return
    end
    local path = this.goTo
    if not path and this.tree then
      local item = itemAt(vim.api.nvim_win_get_cursor(this.wins.list)[1])
      path = item.isSuccess and item.value.path
    end
    this.goTo = nil
    this.tree = buildTree(output.stdout)
    show()
    -- Stay on the same file or folder
    for line, item in ipairs(this.shown) do
      if item.path == path then
        vim.api.nvim_win_set_cursor(this.wins.list, { line, 0 })
        break
      end
    end
  end))
  this.job = job
end

-- Read the files again, unless there are unsaved edits
local function refresh()
  if isEdited() then
    warnEdited()
    return
  end
  loadFiles()
end

local function toggleHidden()
  if isEdited() then
    warnEdited()
    return
  end
  g_showHidden = not g_showHidden
  loadFiles()
end

local function toggleSort()
  if isEdited() then
    warnEdited()
    return
  end
  g_newestFirst = not g_newestFirst
  if g_view.tree then
    show()
  end
  print(g_newestFirst and "Newest files first" or "Sorted by name")
end

-- ==================== Save the edits ====================

-- One line for each change, with paths inside the project
---@param changes table[]
---@return string
local function describe(changes)
  local result
  ---@param path string
  ---@return string
  local function short(path)
    local result = vim.startswith(path, g_view.start) and path:sub(#g_view.start + 1) or path

    return result
  end
  local names = { create = "CREATE", move = "MOVE  ", copy = "COPY  ", delete = "DELETE" }
  local lines, deletes = {}, 0
  for _, change in ipairs(changes) do
    local line = names[change.kind] .. " " .. short(change.from or change.to)
    if change.from and change.to then
      line = line .. "  ->  " .. short(change.to)
    end
    table.insert(lines, line .. (change.isDir and "/" or ""))
    deletes = deletes + (change.kind == "delete" and 1 or 0)
  end
  if #lines > MAX_CHANGES then
    local more = "... and " .. #lines - MAX_CHANGES .. " more"
    lines = vim.list_slice(lines, 1, MAX_CHANGES)
    table.insert(lines, more)
  end
  -- Deletes are at the end and are the most important, so say how many there are
  if deletes > 0 then
    table.insert(lines, deletes .. " to the " .. (Utils.IS_WINDOWS and "Recycle Bin" or "trash"))
  end
  result = table.concat(lines, "\n")

  return result
end

-- The line of a mark after the changes
---@param files table
---@param changes table[]
---@param line string
---@return string
local function movedMark(files, changes, line)
  local result = line
  local path = g_view.project and fullPath(line) or line
  local slash = path:match("/$") or ""
  local moved = files.newPath(changes, (path:gsub("/$", "")))
  if moved.isSuccess then
    result = (g_view.project and moved.value:sub(#g_view.start + 1) or moved.value) .. slash
  end

  return result
end

-- Marks, open folders and copied lines go along with moved files
---@param files table
---@param changes table[]
local function followMoves(files, changes)
  for _, file in pairs(TreeLines.state_known) do
    local new = files.newPath(changes, file.path)
    if new.isSuccess then
      file.path, file.name = new.value, vim.fs.basename(new.value)
    end
  end
  for _, path in ipairs(vim.tbl_keys(g_expanded)) do
    local new = files.newPath(changes, path)
    if new.isSuccess then
      g_expanded[new.value], g_expanded[path] = g_expanded[path], nil
    end
  end
  local old = Utils.readLines(g_view.marksFile)
  local new = vim.tbl_map(function(line) return movedMark(files, changes, line) end, old)
  if not vim.deep_equal(old, new) then
    vim.fn.writefile(new, g_view.marksFile)
  end
end

-- Read the files after saving. Keys typed in the meantime wait, so they can't edit the old lines.
local function loadSaved()
  local this = g_view
  vim.bo[this.bufs.list].modified = false
  vim.bo[this.bufs.list].modifiable = false   -- draw() turns it on again
  loadFiles()
  vim.wait(2000, function() return g_view ~= this or not this.job end, 5)
end

-- :w in the tree. Shows the changes, asks, and then changes the files.
local function save()
  local files = require("file_changes")
  local lines = parsedLines()
  local plan = files.plan(g_view.root, lines, TreeLines.state_known, g_view.base)
  if not plan.isSuccess then
    Utils.warn(plan.message)
    return
  end
  local changes = plan.value
  local line = lines[vim.api.nvim_win_get_cursor(g_view.wins.list)[1]]
  if #changes == 0 then
    loadSaved()   -- for example, two lines changed their places
    return
  end
  local unsaved = files.findUnsaved(changes)
  if unsaved.isSuccess then
    Utils.warn("Save this file first: " .. unsaved.value)
    return
  end
  if vim.fn.confirm(describe(changes), "&Yes\n&No", 2) ~= 1 then
    print("Nothing was changed")
    return
  end

  local applied = files.apply(g_view.root, changes)
  if not applied.isSuccess then
    Utils.warn("Nothing was changed, except files that are in the trash now: " .. applied.message)
    return
  end
  files.updateBuffers(changes)
  followMoves(files, changes)
  if line and line.path then
    g_view.goTo = line.path:sub(#g_view.start + 1)
    reveal(g_view.goTo)
  end
  showMarks()
  loadSaved()
  print(#changes == 1 and "1 change saved" or #changes .. " changes saved")
end

-- ==================== More keys ====================

-- Show the tree of the folder above, with the cursor on the folder that was open
local function openAbove()
  local old = g_view.root
  local above = vim.fs.dirname(old)
  if above == old then
    print("This is the top folder")
    return
  end
  g_view.open(above)   -- with unsaved edits, this only warns
  if g_view.root ~= old then
    g_view.goTo = old:sub(#g_view.start + 1)
    reveal(g_view.goTo)
  end
end

local function goToParent()
  local number = vim.api.nvim_win_get_cursor(0)[1]
  local level = TreeLines.parseAt(number).level
  while number > 1 and level > 0 and TreeLines.parseAt(number).level >= level do
    number = number - 1
  end
  if level > 0 then
    vim.api.nvim_win_set_cursor(0, { number, 0 })
  else
    openAbove()
  end
end

-- Make the folder at the cursor, or the folder of the file, the current directory
---@param command string
local function changeDirectory(command)
  local item = selected()
  if item.isSuccess then
    local path = fullPath(item.value.path)
    vim.cmd[command](vim.fn.fnameescape(item.value.children and path or vim.fs.dirname(path)))
    print(vim.fn.getcwd())
  end
end

local function openInSystem()
  local item = selected()
  if item.isSuccess then
    vim.ui.open(fullPath(item.value.path))
  end
end

-- List the keys of the tree, with the text they have in lua/keymaps.lua
local function showKeys()
  local lines = {}
  for _, mode in ipairs({ "n", "x" }) do
    for _, key in ipairs(vim.api.nvim_buf_get_keymap(g_view.bufs.list, mode)) do
      table.insert(lines, ("%-10s %s"):format(vim.fn.keytrans(key.lhsraw), key.desc or ""))
    end
  end
  table.sort(lines)
  vim.api.nvim_echo({ { table.concat(lines, "\n") } }, false, {})
end

-- Create the text of the three parts, with their keys
local function createParts()
  local this = g_view
  for _, name in ipairs({ "input", "marks", "list" }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    -- After one part is closed, for example with :q, close the others too
    vim.api.nvim_create_autocmd("BufWipeout", {
      buffer = buf,
      callback = function()
        vim.schedule(function()
          if g_view == this then
            close()
          end
        end)
      end,
    })
    g_view.bufs[name] = buf
  end
  local input, marks, list = g_view.bufs.input, g_view.bufs.marks, g_view.bufs.list
  vim.bo[list].modifiable = false   -- until the files are there
  vim.bo[list].buftype = "acwrite"   -- :w runs save(), and :q warns about unsaved edits
  vim.api.nvim_buf_set_name(list, "explorer://list")
  vim.b[list].no_word_highlight = true   -- for lua/word_highlight.lua
  vim.api.nvim_create_autocmd("BufWriteCmd", { buffer = list, callback = save })
  vim.api.nvim_create_autocmd("BufReadCmd", {   -- :e! drops the edits
    buffer = list,
    callback = function()
      vim.schedule(function()
        if g_view ~= this then
          return
        end
        vim.bo[list].buflisted = false   -- :e! turned it on
        if this.tree then
          show()
        end
      end)
    end,
  })
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter" },
    { buffer = list, callback = TreeLines.fixCursor })
  vim.api.nvim_create_autocmd("VimResized", {
    callback = function()
      local result

      if g_view ~= this then
        result = true
      else
        placeParts()
        result = nil
      end

      return result
    end,
  })
  -- Coming from the filter: no insert mode in the marked files and the tree
  Utils.stopInsertIn(marks)
  vim.api.nvim_create_autocmd("BufEnter", {
    buffer = list,
    callback = function()
      vim.cmd.stopinsert()
      rememberWindow()
    end,
  })

  Utils.onFilterChange(input, update)

  require("keymaps").explorer(input, marks, list, {
    select = selectItem,
    parent = goToParent,
    showDirectory = function() this.open(vim.fn.getcwd()) end,
    changeDirectory = changeDirectory,
    openInSystem = openInSystem,
    toggleSort = toggleSort,
    refresh = refresh,
    showKeys = showKeys,
    edit = TreeLines,
    selectMark = selectMark,
    toggleMark = toggleMark,
    goToMarks = function()
      update()
      if #g_view.marks > 0 then
        vim.api.nvim_set_current_win(g_view.wins.marks)
      end
    end,
    move = function(step) Utils.moveCursor(g_view.wins.list, step) end,
    changeWidth = changeWidth,
    close = closeSaved,
    toggleHidden = toggleHidden,
    goToList = function()
      update()
      vim.api.nvim_set_current_win(g_view.wins.list)
    end,
    goToFilter = function()
      if isEdited() then
        warnEdited()
        return
      end
      Utils.typeIn(g_view.wins.input)
    end,
  })
end

-- "folder" is optional: without it, the tree shows the current file
---@param folder? string
local function open(folder)
  if g_view then
    local list = g_view.wins.list
    if isEdited() then
      warnEdited()
      vim.api.nvim_set_current_win(list)
      return
    end
    if not folder and vim.tbl_contains(vim.tbl_values(g_view.wins), vim.api.nvim_get_current_win()) then
      vim.api.nvim_set_current_win(list)
      return
    end
    close()   -- open it again, for the file and the project of this window
  end
  if vim.fn.executable("rg") == 0 then
    Utils.warn(":Explorer needs rg (ripgrep)")
    return
  end
  if folder and vim.fn.isdirectory(folder) == 0 then
    Utils.warn("Not a folder: " .. folder)
    return
  end
  local dir = folder and Utils.normalize(vim.fn.fnamemodify(folder, ":p")) or Utils.currentDir()
  local file = folder and dir or Utils.normalize(vim.api.nvim_buf_get_name(0))
  local Projects = require("my_projects")
  local project = Projects.findRoot(dir)
  local root = project.isSuccess and project.value or dir
  local marksFolder = project.isSuccess and Projects.folderOf(root)
      or Projects.mainFolder .. "/" .. require("bookmarks").noProject
  g_view = {
    win = vim.api.nvim_get_current_win(),   -- where the file opens
    root = root,
    start = root:gsub("/$", "") .. "/",      -- what all paths in the tree start with
    project = project.value,                -- nil outside a project
    marksFile = marksFolder .. "/MarkedFiles.txt",
    width = readWidth(),                    -- nil until < or > changes it
    marks = {},                             -- the marked files and folders
    tree = nil,                             -- all folders and files, after rg is done
    current = nil,                          -- path of the current file in the project
    words = {},                             -- the words of the filter
    found = {},                             -- the items that the filter finds
    closed = {},                            -- folders closed while there is a filter
    shown = {},                             -- the item of each line, before edits
    items = {},                             -- id -> item, for the lines
    base = {},                              -- id -> id of its folder, before edits
    bufs = {},                              -- the three parts: input, marks, list
    wins = {},
  }
  local start = g_view.start
  if vim.startswith(file, start) then
    g_view.current = file:sub(#start + 1)
    reveal(folder and g_view.current .. "/file" or g_view.current)   -- opens the folder itself too
  end
  createParts()

  g_view.open = open
  g_view.marks = readMarks()
  openPart("input", Utils.BORDER_TOP, " /: filter | g.: hidden | q: close ")
  openPart("marks", Utils.BORDER_MIDDLE, " Marked ")
  openPart("list", Utils.BORDER_BOTTOM, " Loading... ")
  vim.wo[g_view.wins.marks][0].cursorline = true
  vim.wo[g_view.wins.marks][0].signcolumn = "yes:1"
  vim.wo[g_view.wins.list][0].signcolumn = "yes:1"
  vim.wo[g_view.wins.list][0].conceallevel = 3   -- hide the ids
  vim.wo[g_view.wins.list][0].concealcursor = "nvic"
  vim.wo[g_view.wins.list][0].virtualedit = "none"
  vim.wo[g_view.wins.list][0].eventignorewin = ""   -- fixCursor() needs CursorMoved
  vim.fn.matchadd("Directory", [[^.*/$]], 9, -1, { window = g_view.wins.marks })
  showMarks()
  vim.wo[g_view.wins.list][0].cursorline = true
  loadFiles()
end

vim.api.nvim_create_user_command("Explorer", function(command)
  open(command.args ~= "" and command.args or nil)
end, { nargs = "?", complete = "dir" })

-- Opening a folder as a file, such as "nvim ." or a project of :MyProjects, opens the tree there
vim.api.nvim_create_autocmd("BufEnter", {
  callback = function(ev)
    local path = vim.api.nvim_buf_get_name(ev.buf)
    if vim.bo[ev.buf].buftype ~= "" or path == "" or vim.fn.isdirectory(path) == 0 then
      return
    end
    vim.bo[ev.buf].buftype = "nofile"   -- so this happens only once for each buffer
    vim.bo[ev.buf].buflisted = false
    vim.bo[ev.buf].modifiable = false
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == ev.buf then
        open(path)
      end
    end)
  end,
})

-- lua/my_projects.lua and lua/module_search.lua open a folder with this
return { open = open }
