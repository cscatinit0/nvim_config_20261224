-- Project tree: the folders and files of the project on the right, with a filter.
-- Loaded by require("tree_file") in init.lua. The keys are in lua/keymaps.lua.
-- Needs rg (ripgrep).
--
-- ======================= HOW TO USE =========================
-- Ctrl-[ Ctrl-s, - or :TreeFile   open the tree on the right, with the cursor on the current file
-- :TreeFile folder               open the tree at this folder
--
-- In the tree (most keys are those of oil.nvim, and g? lists them all):
--   Enter      open the file, or open and close the folder; the tree stays open
--   Ctrl-s, Ctrl-h, Ctrl-t   open the file in a split on the right, a split below, a new tab
--   -          go to the folder above
--   _          show the current directory of Neovim
--   `          make the folder at the cursor the current directory (g~ only for this tab)
--   gx         open the file with its program in the system
--   gs         sort by name, or the newest files first
--   Ctrl-l     read the files again
--   Space m    mark the file or folder, or remove its mark
--   Alt-1      go to the marked files, above the tree (Tab too)
--   g.         show or hide hidden files
--   /          go to the filter
--   q, Esc, Ctrl-c   close the tree
--   Ctrl-w Ctrl-w    go to the next window and back; the tree stays open
-- Edit the tree like text, then save it with :w. It shows the changes and asks first:
--   o, O       a new file; a name that ends with "/" is a new folder, and a/b.txt works too
--   i, a, cc   change the name
--   dd, d      delete (d with selected lines); deleted files go to the Recycle Bin
--   dd, then p move; yy, then p copy. On an open or a new folder, p puts it into that folder.
--              Pasted where it was cut, it goes back to its old folder.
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
local width_part = 0.3     -- part of the screen the window covers
local min_width = 36
local max_marks = 8        -- height of the marked files; more of them scroll
local open_sign = "▾ "     -- before the name of an open folder
local closed_sign = "▸ "
local show_hidden = false  -- at the start; g. changes it until Neovim closes
local newest_first = false -- at the start; gs changes it until Neovim closes
-- ============================================================

local text = require("tree_lines")   -- the lines of the tree, and the keys that edit them
text.open_sign, text.closed_sign = open_sign, closed_sign
local windows = vim.fn.has("win32") == 1
local expanded = {}   -- full paths of the open folders, kept while Neovim runs
local space = vim.api.nvim_create_namespace("tree_file")
local view            -- the open window: see open()

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

-- ==================== The tree ====================

-- Folder of the current file, or the folder that this window shows
local function current_dir()
  local file = vim.api.nvim_buf_get_name(0)
  local dir
  if file ~= "" and vim.fn.isdirectory(file) == 1 then
    dir = file
  elseif vim.bo.buftype == "" and file ~= "" then
    dir = vim.fs.dirname(file)
  end
  if not dir or vim.fn.isdirectory(dir) == 0 then dir = vim.fn.getcwd() end
  return (vim.fs.normalize(dir, { expand_env = false }))
end

local function full_path(path)
  return view.root:gsub("/$", "") .. "/" .. path
end

-- Turn the paths from rg into a tree. A folder has "children", a file doesn't.
local function build_tree(output)
  local tree = { children = {} }
  local folders = {}   -- path -> folder

  local function folder_at(path)
    if not path then return tree end
    if not folders[path] then
      local parent, name = path:match("^(.*)/([^/]+)$")
      folders[path] = { name = name or path, path = path, children = {} }
      table.insert(folder_at(parent).children, folders[path])
    end
    return folders[path]
  end

  for path in output:gmatch("[^\r\n]+") do
    path = path:gsub("^%./", "")
    local parent, name = path:match("^(.*)/([^/]+)$")
    table.insert(folder_at(parent).children, { name = name or path, path = path })
  end

  -- Folders first, then by name. children_of() sorts by time.
  local function sort(folder)
    for _, item in ipairs(folder.children) do
      item.key = (item.children and "0" or "1") .. vim.fn.tolower(item.name)
      if item.children then sort(item) end
    end
    table.sort(folder.children, function(a, b)
      if a.key ~= b.key then return a.key < b.key end
      return a.name < b.name
    end)
  end
  sort(tree)
  return tree
end

-- rg finds only files. Add the folders in this folder that have no files at all.
local function add_empty_folders(folder)
  if folder.checked then return end
  folder.checked = true
  local has = {}
  for _, item in ipairs(folder.children) do has[item.name] = true end
  local path = folder.path and full_path(folder.path) or view.root
  for name, kind in vim.fs.dir(path) do
    if kind == "directory" and not has[name] and name ~= ".git" and (show_hidden or name:sub(1, 1) ~= ".") then
      local empty = true
      for _, inside in vim.fs.dir(path .. "/" .. name, { depth = 20 }) do
        if inside ~= "directory" then empty = false break end   -- it has files, but .gitignore hides them
      end
      if empty then
        local item = { name = name, path = (folder.path and folder.path .. "/" or "") .. name, children = {} }
        item.key = "0" .. vim.fn.tolower(name)
        local at = 1
        while folder.children[at] and folder.children[at].key < item.key do at = at + 1 end
        table.insert(folder.children, at, item)
        view.found[item] = true
      end
    end
  end
end

-- What is in a folder, in the order of the list
local function children_of(folder)
  if not view.words[1] then add_empty_folders(folder) end
  if not newest_first then return folder.children end
  local sorted, times = vim.list_slice(folder.children), {}
  for _, item in ipairs(sorted) do
    local stat = vim.uv.fs_stat(full_path(item.path))
    times[item] = stat and stat.mtime.sec or 0
  end
  table.sort(sorted, function(a, b)
    if (a.children ~= nil) ~= (b.children ~= nil) then return a.children ~= nil end
    if times[a] ~= times[b] then return times[a] > times[b] end
    return a.key < b.key
  end)
  return sorted
end

-- Open all folders above this path
local function reveal(path)
  for folder in vim.fs.parents(path) do
    if folder == "." then break end
    expanded[full_path(folder)] = true
  end
end

-- ==================== The marked files ====================

-- A mark is a path inside the project, the newest first. Folders end with "/".
local function key_of(item)
  return item.path .. (item.children and "/" or "")
end

-- Marks outside a project are all in one file, so there they are full paths
local function read_marks()
  local lines = vim.fn.filereadable(view.marks_file) == 1 and vim.fn.readfile(view.marks_file) or {}
  if view.project then return vim.tbl_filter(function(line) return line ~= "" end, lines) end
  local start, marks = full_path(""), {}
  for _, line in ipairs(lines) do
    if vim.startswith(line, start) and line ~= start then table.insert(marks, line:sub(#start + 1)) end
  end
  return marks
end

-- Add the mark, or remove it. The file is read again, to keep the marks of another Neovim.
local function save_mark(key)
  local mark = view.project and key or full_path(key)
  local old = vim.fn.filereadable(view.marks_file) == 1 and vim.fn.readfile(view.marks_file) or {}
  local new = vim.tbl_filter(function(line) return line ~= mark end, old)
  if #new == #old then table.insert(new, 1, mark) end
  vim.fn.mkdir(vim.fs.dirname(view.marks_file), "p")
  vim.fn.writefile(new, view.marks_file)
end

-- ==================== The window ====================

-- Place of each part: from the tab line to the status line, on the right
local function places()
  local tab_line = vim.o.showtabline == 2 or (vim.o.showtabline == 1 and #vim.api.nvim_list_tabpages() > 1)
  local top = tab_line and 1 or 0
  local status_line = vim.o.laststatus > 0 and 1 or 0
  local free = vim.o.lines - vim.o.cmdheight - status_line - top - 5   -- 5 lines are the filter and the borders
  local marks = math.max(1, math.min(#view.marks, max_marks, math.floor(free / 3)))
  local width = math.max(min_width, math.floor(vim.o.columns * width_part))
  width = math.max(1, math.min(width, vim.o.columns - 2))
  local function place(row, height)
    return { relative = "editor", row = row, col = vim.o.columns - width - 2, width = width, height = height }
  end
  return {
    input = place(top, 1),
    marks = place(top + 2, marks),
    list = place(top + 3 + marks, math.max(1, free - marks)),
  }
end

local function set_sign(buf, line)
  vim.api.nvim_buf_set_extmark(buf, space, line - 1, 0,
    { sign_text = require("bookmarks").sign, sign_hl_group = "BookmarkSign" })
end

-- The file or folder on a line of the tree, or nil for a new line
local function item_at(number)
  local line = vim.api.nvim_buf_get_lines(view.bufs.list, number - 1, number, false)[1]
  local id = line and text.parse(line).id
  return id and view.items[id]
end

local function is_edited()
  return view and vim.api.nvim_buf_is_valid(view.bufs.list) and vim.bo[view.bufs.list].modified
end

local function warn_edited()
  warn("Unsaved changes in the tree. :w saves them, :e! drops them")
end

-- Show a sign at the marked lines of the tree
local function draw_signs()
  local marked = {}
  for _, key in ipairs(view.marks) do marked[key] = true end
  vim.api.nvim_buf_clear_namespace(view.bufs.list, space, 0, -1)
  for line = 1, vim.api.nvim_buf_line_count(view.bufs.list) do
    local item = item_at(line)
    if item and marked[key_of(item)] then set_sign(view.bufs.list, line) end
  end
end

-- Show the marked files, and make their part as high as needed
local function show_marks()
  view.marks = read_marks()
  local buf = view.bufs.marks
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.tbl_map(function(key) return " " .. key end, view.marks))
  vim.bo[buf].modifiable = false
  for line in ipairs(view.marks) do set_sign(buf, line) end
  draw_signs()
  for name, place in pairs(places()) do vim.api.nvim_win_set_config(view.wins[name], place) end
  vim.api.nvim_win_set_config(view.wins.marks, { title = (" Alt-1 | Marked: %d | Space m, dd "):format(#view.marks) })
end

local function filter_text()
  return vim.api.nvim_buf_get_lines(view.bufs.input, 0, 1, false)[1]
end

-- Fill view.found with the items that have all words, and the folders above them
local function find(words, ignore_case)
  view.found, view.count = {}, 0
  local function check(folder)
    local any = false
    for _, item in ipairs(folder.children) do
      local path = ignore_case and vim.fn.tolower(item.path) or item.path
      local found = vim.iter(words):all(function(word) return path:find(word, 1, true) end)
      if not item.children and found then view.count = view.count + 1 end
      if item.children and check(item) then found = true end
      if found then view.found[item], any = true, true end
    end
    return any
  end
  check(view.tree)
end

-- With a filter all folders are open, except those closed since the last change of the filter
local function is_open(folder)
  if view.words[1] then return not view.closed[folder.path] end
  return expanded[full_path(folder.path)]
end

-- Lines for what is in a folder, and in the open folders there
local function lines_of(folder, level, lines)
  for _, item in ipairs(children_of(folder)) do
    if view.found[item] then
      if not item.id then item.id = text.new_id(full_path(item.path), item.name, item.children ~= nil) end
      view.items[item.id], view.base[item.id] = item, folder.id or ""
      local opened = item.children and is_open(item)
      table.insert(view.shown, item)
      table.insert(lines, text.format(item.id, level, opened, item.name))
      if opened then lines_of(item, level + 1, lines) end
    end
  end
  return lines
end

-- Write the visible lines of the tree. This drops edits that are not saved.
local function draw()
  view.shown, view.items, view.base = {}, {}, {}
  text.base = view.base
  local list = view.bufs.list
  local undolevels = vim.bo[list].undolevels
  vim.bo[list].modifiable = true
  vim.bo[list].undolevels = -1   -- forget the undo steps of the old lines
  vim.api.nvim_buf_set_lines(list, 0, -1, false, lines_of(view.tree, 0, {}))
  vim.bo[list].undolevels = undolevels
  vim.bo[list].modified = false
  draw_signs()
end

-- The line to start on: the first file with a filter, else the current file
local function start_line()
  for line, item in ipairs(view.shown) do
    if view.words[1] then
      if not item.children then return line end
    elseif item.path == view.current then
      return line
    end
  end
  return 1
end

-- Show what has all words of the filter
local function show()
  local filter = filter_text()
  view.filter, view.closed = filter, {}
  local ignore_case = filter == vim.fn.tolower(filter)
  view.words = vim.split(windows and filter:gsub("\\", "/") or filter, "%s+", { trimempty = true })
  find(view.words, ignore_case)
  draw()

  local win = view.wins.list
  vim.fn.clearmatches(win)
  local hidden = [=[^/\d\+-\d\+[ *]]=]   -- the id at the start of each line
  vim.fn.matchadd("Conceal", hidden, 11, -1, { window = win, conceal = "" })
  local folder_line = ([[%s\zs\V \*\(%s\|%s\)\.\*]]):format(hidden, open_sign, closed_sign)
  vim.fn.matchadd("Directory", folder_line, 9, -1, { window = win })
  for _, word in ipairs(view.words) do
    local pattern = (ignore_case and [[\V\c]] or [[\V\C]]) .. vim.fn.escape(word, [[\]])
    vim.fn.matchadd("Search", pattern, 10, -1, { window = win })
  end
  vim.api.nvim_win_set_cursor(win, { start_line(), 0 })
  local name = vim.fs.basename(view.root)
  if name == "" then name = view.root end   -- top of the drive
  vim.api.nvim_win_set_config(win, { title = (" Alt-2 | %s: %d files "):format(name, view.count) })
end

-- After fast typing, the tree can still be behind the filter
local function update()
  if view.tree and not is_edited() and filter_text() ~= view.filter then show() end
end

-- Is this window one of the parts?
local function is_part(win, parts)
  return vim.tbl_contains(vim.tbl_values(parts), win)
end

local function close()
  if not view then return end
  local old = view
  view = nil
  if old.job then old.job:kill(9) end
  local win = vim.api.nvim_get_current_win()
  if is_part(win, old.wins) and vim.api.nvim_win_is_valid(old.win) then
    vim.api.nvim_set_current_win(old.win)
  end
  for _, part in pairs(old.wins) do
    if vim.api.nvim_win_is_valid(part) then vim.api.nvim_win_close(part, true) end
  end
end

-- For the keys: with unsaved edits, only warn
local function close_saved()
  if is_edited() then return warn_edited() end
  close()
end

-- Files open in the window you came from, unless that is a floating one
local function remember_window()
  local win = vim.fn.win_getid(vim.fn.winnr("#"))
  if view and win ~= 0 and vim.api.nvim_win_get_config(win).relative == "" then view.win = win end
end

-- Open the file in the window you came from, and stay in the tree.
-- "how" is "right", "below" or "tab" to open it in a new window.
local function open_file(item, how)
  local path = full_path(item.path)
  if vim.fn.filereadable(path) == 0 then return warn("File not found: " .. path) end
  if not vim.api.nvim_win_is_valid(view.win) then return warn("The window for the file is closed") end
  local buf = vim.fn.bufadd(path)
  vim.bo[buf].buflisted = true
  if how == "tab" then
    vim.api.nvim_set_current_win(view.win)
    vim.cmd("tab sbuffer " .. buf)
  elseif how then
    local ok, win = pcall(vim.api.nvim_open_win, buf, false, { split = how, win = view.win })
    if not ok then return warn(tostring(win)) end   -- for example, no room for another split
  else
    vim.api.nvim_win_call(view.win, function() vim.cmd("normal! m'") end)   -- Ctrl-o goes back to this place
    vim.api.nvim_win_set_buf(view.win, buf)
  end
  -- Without the filter, the cursor goes to this file
  view.current = item.path
  reveal(item.path)
end

-- The item on the line of the cursor. Warns on a line that is not saved yet.
local function selected()
  local number = vim.api.nvim_win_get_cursor(view.wins.list)[1]
  local item = item_at(number)
  if not item and is_edited() then warn("This line is new. Save the tree with :w first") end
  return item, number
end

-- All lines of the tree, parsed
local function parsed_lines()
  return vim.tbl_map(text.parse, vim.api.nvim_buf_get_lines(view.bufs.list, 0, -1, false))
end

-- Open a folder while there are unsaved edits: add its lines, and keep all others
local function open_edited_folder(item, number)
  local lines = parsed_lines()
  if lines[number].is_open then return warn("Save the tree with :w before you close a folder") end
  local count = vim.iter(lines):filter(function(line) return line.id == item.id end):totable()
  local changes = #count == 1 and require("file_changes").plan(view.root, lines, text.known, view.base)
  local moved = not changes or lines[number].path ~= full_path(item.path)
  if moved then return warn("Save the tree with :w before you open this folder") end
  expanded[full_path(item.path)] = true
  if view.words[1] then view.closed[item.path] = nil end
  local level = lines[number].level
  local new = lines_of(item, level + 1, { text.format(item.id, level, true, item.name, lines[number].pasted) })
  vim.api.nvim_buf_set_lines(view.bufs.list, number - 1, number, false, new)
  draw_signs()
end

-- Open the file on the line of the cursor, or open and close the folder
local function select_item(how)
  update()
  local item, number = selected()
  if not item then return end
  if not item.children then return open_file(item, how) end
  if is_edited() then return open_edited_folder(item, number) end
  if view.words[1] then
    view.closed[item.path] = not view.closed[item.path]
  else
    local path = full_path(item.path)
    expanded[path] = not expanded[path]
  end
  draw()
  vim.api.nvim_win_set_cursor(view.wins.list, { number, 0 })
end

-- Mark the file or folder on the line of the cursor, or remove its mark
local function toggle_mark()
  local in_marks = vim.api.nvim_get_current_buf() == view.bufs.marks
  local line = vim.api.nvim_win_get_cursor(0)[1]
  local key
  if in_marks then
    key = view.marks[line]
  else
    local item = selected()
    key = item and key_of(item)
  end
  if not key then return end
  save_mark(key)
  show_marks()
  if in_marks and #view.marks == 0 then vim.api.nvim_set_current_win(view.wins.list) end
end

-- Open the marked file, or go to the marked folder in the tree
local function select_mark()
  local key = view.marks[vim.api.nvim_win_get_cursor(view.wins.marks)[1]]
  if not key then return end
  local path = key:match("^(.*)/$")
  if not path then return open_file({ path = key }) end
  if not view.tree then return end   -- still loading
  if is_edited() then return warn_edited() end
  reveal(key .. "file")   -- opens the folder too
  vim.api.nvim_buf_set_lines(view.bufs.input, 0, -1, false, { "" })
  show()
  for line, item in ipairs(view.shown) do
    if item.children and item.path == path then
      vim.api.nvim_win_set_cursor(view.wins.list, { line, 0 })
      return vim.api.nvim_set_current_win(view.wins.list)
    end
  end
  warn("Not in the tree: " .. key .. ". It is hidden (g. shows it), empty or gone")
end

-- Pick another line from the filter
local function move(step)
  local line = vim.api.nvim_win_get_cursor(view.wins.list)[1] + step
  line = math.max(1, math.min(line, vim.api.nvim_buf_line_count(view.bufs.list)))
  vim.api.nvim_win_set_cursor(view.wins.list, { line, 0 })
end

-- Open the window of one part
local function open_part(name, border, title)
  local win = vim.api.nvim_open_win(view.bufs[name], name == "list", vim.tbl_extend("error", places()[name], {
    border = border,
    title = title,
    style = "minimal",
    focusable = name == "list",   -- Ctrl-w Ctrl-w skips the filter and the marked files
  }))
  vim.wo[win][0].wrap = false
  vim.wo[win][0].winfixbuf = true   -- never show another file in here
  -- Keep lua/word_highlight.lua from coloring words in here
  vim.wo[win][0].eventignorewin = "CursorMoved,InsertLeave,WinEnter"
  vim.wo[win][0].winhighlight = "NormalFloat:Normal,FloatBorder:Normal,FloatTitle:Normal"
  view.wins[name] = win
end

-- Read the files in the background, then show them
local function load_files()
  local this = view
  if this.job then this.job:kill(9) end
  local command = { "rg", "--files", "--no-config", "--no-messages", "--glob=!.git",
    "--no-require-git", "--path-separator=/" }
  if show_hidden then vim.list_extend(command, { "--hidden", "--no-ignore" }) end
  table.insert(command, ".")
  local job
  job = vim.system(command, { cwd = this.root }, vim.schedule_wrap(function(result)
    if view ~= this or this.job ~= job then return end   -- closed, or started again in the meantime
    this.job = nil
    if result.stderr ~= "" then warn("rg: " .. vim.trim(result.stderr)) end
    if is_edited() then return end
    local item = this.tree and item_at(vim.api.nvim_win_get_cursor(this.wins.list)[1])
    local path = this.go_to or item and item.path
    this.go_to = nil
    this.tree = build_tree(result.stdout)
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
  if is_edited() then return warn_edited() end
  load_files()
end

local function toggle_hidden()
  if is_edited() then return warn_edited() end
  show_hidden = not show_hidden
  load_files()
end

local function toggle_sort()
  if is_edited() then return warn_edited() end
  newest_first = not newest_first
  if view.tree then show() end
  print(newest_first and "Newest files first" or "Sorted by name")
end

-- ==================== Save the edits ====================

-- One line for each change, with paths inside the project
local function describe(changes)
  local start = full_path("")
  local function short(path) return vim.startswith(path, start) and path:sub(#start + 1) or path end
  local names = { create = "CREATE", move = "MOVE  ", copy = "COPY  ", delete = "DELETE" }
  local lines = {}
  for _, change in ipairs(changes) do
    local line = names[change.kind] .. " " .. short(change.from or change.to)
    if change.from and change.to then line = line .. "  ->  " .. short(change.to) end
    table.insert(lines, line .. (change.is_dir and "/" or ""))
  end
  -- Deletes are at the end and are the most important, so say how many there are
  local deletes = vim.iter(changes):filter(function(change) return change.kind == "delete" end):totable()
  if #lines > 20 then lines = vim.list_extend(vim.list_slice(lines, 1, 20), { "... and " .. #lines - 20 .. " more" }) end
  if #deletes > 0 then table.insert(lines, #deletes .. " to the " .. (windows and "Recycle Bin" or "trash")) end
  return table.concat(lines, "\n")
end

-- Marks, open folders and copied lines go along with moved files
local function follow_moves(files, changes)
  for _, file in pairs(text.known) do
    local new = files.new_path(changes, file.path)
    if new then file.path, file.name = new, vim.fs.basename(new) end
  end
  for _, path in ipairs(vim.tbl_keys(expanded)) do
    local new = files.new_path(changes, path)
    if new then expanded[new], expanded[path] = expanded[path], nil end
  end
  if vim.fn.filereadable(view.marks_file) == 0 then return end
  local start = full_path("")
  local old = vim.fn.readfile(view.marks_file)
  local new = vim.tbl_map(function(line)
    local path = view.project and full_path(line) or line
    local slash = path:match("/$") or ""
    local moved = files.new_path(changes, (path:gsub("/$", "")))
    if not moved then return line end
    return (view.project and moved:sub(#start + 1) or moved) .. slash
  end, old)
  if not vim.deep_equal(old, new) then vim.fn.writefile(new, view.marks_file) end
end

-- Read the files after saving. Keys typed in the meantime wait, so they can't edit the old lines.
local function load_saved()
  local this = view
  vim.bo[this.bufs.list].modified = false
  vim.bo[this.bufs.list].modifiable = false   -- draw() turns it on again
  load_files()
  vim.wait(2000, function() return view ~= this or not this.job end, 5)
end

-- :w in the tree. Shows the changes, asks, and then changes the files.
local function save()
  local files = require("file_changes")
  local lines = parsed_lines()
  local changes, err = files.plan(view.root, lines, text.known, view.base)
  if not changes then return warn(err) end
  local line = lines[vim.api.nvim_win_get_cursor(view.wins.list)[1]]
  if #changes == 0 then
    return load_saved()   -- for example, two lines changed their places
  end
  local unsaved = files.unsaved(changes)
  if unsaved then return warn("Save this file first: " .. unsaved) end
  if vim.fn.confirm(describe(changes), "&Yes\n&No", 2) ~= 1 then return print("Nothing was changed") end

  local ok, problem = files.apply(view.root, changes)
  if not ok then return warn("Nothing was changed, except files that are in the trash now: " .. problem) end
  files.update_buffers(changes)
  follow_moves(files, changes)
  if line and line.path then
    view.go_to = line.path:sub(#full_path("") + 1)
    reveal(view.go_to)
  end
  show_marks()
  load_saved()
  print(#changes == 1 and "1 change saved" or #changes .. " changes saved")
end

-- ==================== More keys ====================

local function go_to_parent()
  local number = vim.api.nvim_win_get_cursor(0)[1]
  local level = text.parse_at(number).level
  while number > 1 and level > 0 and text.parse_at(number).level >= level do number = number - 1 end
  if level > 0 then vim.api.nvim_win_set_cursor(0, { number, 0 }) end
end

-- Make the folder at the cursor, or the folder of the file, the current directory
local function change_directory(command)
  local item = selected()
  if not item then return end
  local path = full_path(item.path)
  vim.cmd[command](vim.fn.fnameescape(item.children and path or vim.fs.dirname(path)))
  print(vim.fn.getcwd())
end

local function open_in_system()
  local item = selected()
  if item then vim.ui.open(full_path(item.path)) end
end

-- List the keys of the tree, with the text they have in lua/keymaps.lua
local function show_keys()
  local lines = {}
  for _, mode in ipairs({ "n", "x" }) do
    for _, key in ipairs(vim.api.nvim_buf_get_keymap(view.bufs.list, mode)) do
      table.insert(lines, ("%-10s %s"):format(vim.fn.keytrans(key.lhsraw), key.desc or ""))
    end
  end
  table.sort(lines)
  vim.api.nvim_echo({ { table.concat(lines, "\n") } }, false, {})
end

-- Create the text of the three parts, with their keys
local function create_parts()
  local this = view
  for _, name in ipairs({ "input", "marks", "list" }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    -- After one part is closed, for example with :q, close the others too
    vim.api.nvim_create_autocmd("BufWipeout", {
      buffer = buf,
      callback = function()
        vim.schedule(function() if view == this then close() end end)
      end,
    })
    view.bufs[name] = buf
  end
  local input, marks, list = view.bufs.input, view.bufs.marks, view.bufs.list
  vim.bo[list].modifiable = false   -- until the files are there
  vim.bo[list].buftype = "acwrite"   -- :w runs save(), and :q warns about unsaved edits
  vim.api.nvim_buf_set_name(list, "treefile://list")
  vim.b[list].no_word_highlight = true   -- for lua/word_highlight.lua
  vim.api.nvim_create_autocmd("BufWriteCmd", { buffer = list, callback = save })
  vim.api.nvim_create_autocmd("BufReadCmd", {   -- :e! drops the edits
    buffer = list,
    callback = function()
      vim.schedule(function()
        if view ~= this then return end
        vim.bo[list].buflisted = false   -- :e! turned it on
        if this.tree then show() end
      end)
    end,
  })
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter" },
    { buffer = list, callback = text.fix_cursor })
  vim.api.nvim_create_autocmd("VimResized", {
    callback = function()
      if view ~= this then return true end   -- true removes this autocmd
      for name, place in pairs(places()) do vim.api.nvim_win_set_config(view.wins[name], place) end
    end,
  })
  -- Coming from the filter: no insert mode in the marked files and the tree
  vim.api.nvim_create_autocmd("BufEnter", { buffer = marks, callback = function() vim.cmd.stopinsert() end })
  vim.api.nvim_create_autocmd("BufEnter", {
    buffer = list,
    callback = function()
      vim.cmd.stopinsert()
      remember_window()
    end,
  })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = input,
    callback = function()
      -- Keep the filter on one line, also after pasting several lines
      if vim.api.nvim_buf_line_count(input) > 1 then vim.api.nvim_buf_set_lines(input, 1, -1, false, {}) end
      update()
    end,
  })

  require("keymaps").tree_file(input, marks, list, {
    select = select_item,
    parent = go_to_parent,
    show_directory = function() this.open(vim.fn.getcwd()) end,
    change_directory = change_directory,
    open_in_system = open_in_system,
    toggle_sort = toggle_sort,
    refresh = refresh,
    show_keys = show_keys,
    edit = text,
    select_mark = select_mark,
    toggle_mark = toggle_mark,
    go_to_marks = function()
      update()
      if #view.marks > 0 then vim.api.nvim_set_current_win(view.wins.marks) end
    end,
    move = move,
    close = close_saved,
    toggle_hidden = toggle_hidden,
    go_to_list = function()
      update()
      vim.api.nvim_set_current_win(view.wins.list)
    end,
    go_to_filter = function()
      if is_edited() then return warn_edited() end   -- the filter would drop them
      vim.api.nvim_set_current_win(view.wins.input)
      vim.cmd("startinsert!")   -- "!" types at the end of the filter
    end,
  })
end

-- "folder" is optional: without it, the tree shows the current file
local function open(folder)
  if view then
    local list = view.wins.list
    if is_edited() then
      warn_edited()
      return vim.api.nvim_set_current_win(list)
    end
    if not folder and is_part(vim.api.nvim_get_current_win(), view.wins) then return vim.api.nvim_set_current_win(list) end
    close()   -- open it again, for the file and the project of this window
  end
  if vim.fn.executable("rg") == 0 then return warn(":TreeFile needs rg (ripgrep)") end
  if folder and vim.fn.isdirectory(folder) == 0 then return warn("Not a folder: " .. folder) end
  local dir = folder and vim.fs.normalize(vim.fn.fnamemodify(folder, ":p"), { expand_env = false }) or current_dir()
  local file = folder and dir or vim.fs.normalize(vim.api.nvim_buf_get_name(0), { expand_env = false })
  local projects = require("my_projects")
  local project = projects.find_root(dir)
  local marks_folder = project and projects.folder_of(project)
    or projects.main_folder .. "/" .. require("bookmarks").no_project
  view = {
    win = vim.api.nvim_get_current_win(),   -- where the file opens
    root = project or dir,
    project = project,                      -- nil outside a project
    marks_file = marks_folder .. "/MarkedFiles.txt",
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
  local start = full_path("")
  if vim.startswith(file, start) then
    view.current = file:sub(#start + 1)
    reveal(folder and view.current .. "/file" or view.current)   -- opens the folder itself too
  end
  create_parts()

  view.open = open
  view.marks = read_marks()
  open_part("input", { "┌", "─", "┐", "│", "", "", "", "│" }, " /: filter | g.: hidden | q: close ")
  open_part("marks", { "├", "─", "┤", "│", "", "", "", "│" }, " Marked ")
  open_part("list", { "├", "─", "┤", "│", "┘", "─", "└", "│" }, " Loading... ")
  vim.wo[view.wins.marks][0].cursorline = true
  vim.wo[view.wins.marks][0].signcolumn = "yes:1"
  vim.wo[view.wins.list][0].signcolumn = "yes:1"
  vim.wo[view.wins.list][0].conceallevel = 3   -- hide the ids
  vim.wo[view.wins.list][0].concealcursor = "nvic"
  vim.wo[view.wins.list][0].virtualedit = "none"
  vim.wo[view.wins.list][0].eventignorewin = ""   -- fix_cursor() needs CursorMoved
  vim.fn.matchadd("Directory", [[^.*/$]], 9, -1, { window = view.wins.marks })
  show_marks()
  vim.wo[view.wins.list][0].cursorline = true
  load_files()
end

vim.api.nvim_create_user_command("TreeFile", function(command)
  open(command.args ~= "" and command.args or nil)
end, { nargs = "?", complete = "dir" })

-- Opening a folder as a file, such as "nvim ." or a project of :MyProjects, opens the tree there
vim.api.nvim_create_autocmd("BufEnter", {
  callback = function(ev)
    local path = vim.api.nvim_buf_get_name(ev.buf)
    if vim.bo[ev.buf].buftype ~= "" or path == "" or vim.fn.isdirectory(path) == 0 then return end
    vim.bo[ev.buf].buftype = "nofile"   -- so this happens only once for each buffer
    vim.bo[ev.buf].buflisted = false
    vim.bo[ev.buf].modifiable = false
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == ev.buf then open(path) end
    end)
  end,
})

-- lua/my_projects.lua and lua/module_search.lua open a folder with this
return { open = open }
