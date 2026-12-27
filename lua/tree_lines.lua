-- Text of the project tree, and the keys that edit it like normal text.
-- Loaded by lua/tree_file.lua. The keys are in lua/keymaps.lua.
--
-- A line is: /id, spaces, the sign of a folder, the name. The id is hidden in the window. It says
-- which file the line is, also after the line was moved, copied or got another name.
-- After the id comes a space, or * when the line was pasted. Only pasted lines may change their folder.
-- A line without an id is a new file, or a new folder when its name ends with "/".

local Result = require("result")
local Utils = require("utils")

local TreeLines = {
  state_openSign = "▾ ",
  state_closedSign = "▸ ",   -- lua/tree_file.lua sets these
  state_known = {},                           -- id -> path, name and isDir. Ids are never used again.
  state_base = {},                            -- id -> id of its folder, before edits. lua/tree_file.lua sets it.
}
local g_lastId = 0
local g_cut   -- the last deleted lines and their place, to paste them back unchanged

-- With the process number, so lines copied from another Neovim are not taken for files of this one
---@param path string
---@param name string
---@param isDir boolean
---@return string
function TreeLines.newId(path, name, isDir)
  local result
  g_lastId = g_lastId + 1
  local id = ("%d-%06d"):format(vim.fn.getpid(), g_lastId)   -- one width, so all lines scroll sideways alike
  TreeLines.state_known[id] = { path = path, name = name, isDir = isDir }
  result = id

  return result
end

---@param level integer
---@return string
local function indent(level)
  local result = " " .. ("  "):rep(level)

  return result
end

---@param id string
---@param level integer
---@param isOpen? boolean
---@param name string
---@param pasted? boolean
---@return string
function TreeLines.format(id, level, isOpen, name, pasted)
  local result
  local sign = "  "
  if TreeLines.state_known[id].isDir then
    sign = isOpen and TreeLines.state_openSign or TreeLines.state_closedSign
  end
  result = "/" .. id .. (pasted and "*" or " ") .. indent(level) .. sign .. name

  return result
end

-- Returns id, level, isOpen, name, pasted, "holds" (the next lines can be inside it), and "start":
-- the number of bytes before the name.
-- "broken" means that the hidden part of the line was changed.
---@param text string
---@return table
function TreeLines.parse(text)
  local result
  local id, mark = text:match("^/(%d+%-%d+)([ *])")
  local rest = id and text:sub(#id + 3) or text
  local spaces, after = rest:match("^( *)(.*)$")
  local known = TreeLines.state_known[id]
  local line = { id = id, pasted = mark == "*", broken = text:find("^/") and not known }
  local before = #text - #after
  if known and known.isDir then
    for _, sign in ipairs({ TreeLines.state_openSign, TreeLines.state_closedSign }) do
      if vim.startswith(after, sign) then
        line.isOpen = sign == TreeLines.state_openSign
        line.start, line.name = before + #sign, after:sub(#sign + 1)
        line.level = math.max(0, math.floor((#spaces - 1) / 2))
      end
    end
    if not line.name then
      line.broken = true
    end
  elseif known and vim.endswith(rest, known.name) and rest:sub(1, #rest - #known.name):find("^ +$") then
    -- The same name, which may start with a space
    line.name, line.start = known.name, #text - #known.name
    spaces = rest:sub(1, #rest - #known.name)
  end
  line.name = line.name or after
  line.start = line.start or before
  line.level = line.level or math.max(0, math.floor((#spaces - 3) / 2))
  -- Spaces at the end are not part of a name, unless the file has them
  if not (known and line.name == known.name) then
    line.name = line.name:gsub("%s+$", "")
  end
  line.holds = line.isOpen or not id and line.name:find("/$") ~= nil
  result = line

  return result
end

-- Only the id of a line. This is faster than parse(). Returns nil for a new line.
---@param text string
---@return string?
function TreeLines.idOf(text)
  local result = text:match("^/(%d+%-%d+)[ *]")

  return result
end

---@param number integer
---@return table
function TreeLines.parseAt(number)
  local result = TreeLines.parse(vim.fn.getline(number))

  return result
end

-- ==================== Keys ====================

-- Keep the cursor on the name, away from the hidden id and the sign
function TreeLines.fixCursor()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local start = TreeLines.parse(vim.api.nvim_get_current_line()).start
  if cursor[2] < start then
    vim.api.nvim_win_set_cursor(0, { cursor[1], start })
  end
end

-- Backspace, Ctrl-w and Ctrl-u in insert mode stop at the start of the name
---@param key string
---@return string
function TreeLines.erase(key)
  local result

  local before = vim.fn.col(".") - 1 - TreeLines.parse(vim.api.nvim_get_current_line()).start
  if before <= 0 then
    result = ""
  elseif key ~= "<C-u>" then
    result = key
  else
    local line, col = vim.api.nvim_get_current_line(), vim.fn.col(".") - 1
    result = ("<BS>"):rep(vim.fn.strchars(line:sub(col - before + 1, col)))
  end

  return result
end

-- Type a new name for the current line
function TreeLines.changeName()
  local line = vim.api.nvim_get_current_line()
  vim.api.nvim_win_set_cursor(0, { vim.fn.line("."), TreeLines.parse(line).start })
  -- "_ keeps the files that were cut, so p still pastes them. "i": before keys that were typed already
  vim.api.nvim_feedkeys('"_C', "ni", false)
end

-- The level of a new line. Below an open or a new folder, it goes into that folder.
---@param number integer
---@param above boolean
---@return integer
local function levelAt(number, above)
  local result
  local line = TreeLines.parseAt(number)
  result = line.level + ((line.holds and not above) and 1 or 0)

  return result
end

---@return boolean
local function isEmpty()
  local result = vim.fn.line("$") == 1 and vim.fn.getline(1) == ""

  return result
end

-- "beside": below a new folder, stay next to it
---@param above boolean
---@param beside? boolean
function TreeLines.newLine(above, beside)
  local number = vim.fn.line(".")
  local line = TreeLines.parseAt(number)
  local level = (beside and not line.id) and line.level or levelAt(number, above)
  local text = indent(level) .. "  "
  local row = above and number - 1 or number
  if isEmpty() then
    vim.api.nvim_buf_set_lines(0, 0, 1, false, { text })
    row = 0
  else
    vim.api.nvim_buf_set_lines(0, row, row, false, { text })
  end
  vim.api.nvim_win_set_cursor(0, { row + 1, #text })
  if vim.fn.mode() ~= "i" then
    vim.cmd("startinsert!")
  end
end

-- Delete or yank these lines, together with all lines inside their folders
---@param command string
---@param first integer
---@param last integer
local function take(command, first, last)
  local number = first
  while number <= last do
    local line = TreeLines.parseAt(number)
    if line.holds then
      while last < vim.fn.line("$") and last >= number and TreeLines.parseAt(last + 1).level > line.level do
        last = last + 1
      end
    end
    number = number + 1
  end
  local register = vim.v.register == '"' and "" or vim.v.register
  local lines = vim.api.nvim_buf_get_lines(0, first - 1, last, false)
  vim.cmd(("silent %d,%d%s %s"):format(first, last, command, register))
  if command == "delete" then
    g_cut = { lines = lines, row = first - 1, buf = vim.api.nvim_get_current_buf(), tick = vim.b.changedtick }
  end
end

---@param command string
function TreeLines.takeLines(command)
  local first = vim.fn.line(".")
  take(command, first, math.min(vim.fn.line("$"), first + vim.v.count1 - 1))
end

-- Part of one name, selected with v, is copied as text. All other selections take whole files.
---@param command string
function TreeLines.takeSelection(command)
  if command == "yank" and vim.fn.mode() == "v" and vim.fn.line("v") == vim.fn.line(".") then
    vim.cmd('normal! "' .. vim.v.register .. "y")
    return
  end
  local lines = Utils.takeSelectedLines()
  take(command, lines.first, lines.last)
  if command == "yank" then
    vim.api.nvim_win_set_cursor(0, { lines.first, 0 })
  end
end

-- Are these the lines that were just deleted here?
---@param lines string[]
---@param row integer
---@return boolean?
local function isPutBack(lines, row)
  local result = g_cut and g_cut.buf == vim.api.nvim_get_current_buf() and g_cut.tick == vim.b.changedtick
      and g_cut.row == row and vim.deep_equal(g_cut.lines, lines)

  return result
end

-- Is a file gone from an open folder in these lines, and not anywhere else in the tree?
---@param lines string[]
---@return boolean
local function hasDeleted(lines)
  local result = false
  local there, open = {}, {}
  for _, text in ipairs(lines) do
    local line = TreeLines.parse(text)
    if line.id then
      there[line.id], open[line.id] = true, line.isOpen
    end
  end
  for _, text in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local id = TreeLines.idOf(text)
    if id then
      there[id] = true
    end
  end
  for id, folder in pairs(TreeLines.state_base) do
    if open[folder] and not there[id] then
      result = true
      break
    end
  end

  return result
end

-- Give copied lines the level where they are pasted. A folder gets closed, with everything in it.
-- Fails when that would lose something.
---@param level integer
---@param lines string[]
---@return Result # value: string[]
local function linesAt(level, lines)
  local result
  local edited = "This folder has unsaved changes inside. Press u, and save them with :w first"
  local problem = hasDeleted(lines) and edited or nil
  local new = {}
  local closed      -- level of the closed folder that the next lines belong to
  local newFolder   -- level of the new folder that the next lines belong to
  for _, text in ipairs(lines) do
    local line = TreeLines.parse(text)
    local known = TreeLines.state_known[line.id]
    if line.broken then
      -- As a new line, it would become an empty file
      problem = problem or "These lines are from another Neovim, or from before a restart. Copy them again here"
    end
    if problem then
      break
    end
    if closed and line.level <= closed then
      closed = nil
    end
    if newFolder and line.level <= newFolder then
      newFolder = nil
    end
    if closed then
      if not known or line.pasted or line.name ~= known.name then
        problem = edited
      end
    elseif vim.trim(text) ~= "" then
      local at = level + (newFolder and line.level - newFolder or 0)
      if known then
        table.insert(new, TreeLines.format(line.id, at, false, line.name, true))
        closed = line.isOpen and line.level or nil
      else
        table.insert(new, indent(at) .. "  " .. line.name)
        newFolder = newFolder or line.holds and line.level or nil
      end
    end
  end
  if problem then
    result = Result.failure(Result.ErrorCode.UnsavedChanges, problem)
  else
    result = Result.success(new, "Moved the lines to their new level.")
  end

  return result
end

-- Paste lines at the level of the cursor. Lines that were just deleted here come back unchanged.
---@param above boolean
function TreeLines.paste(above)
  local register = vim.v.register
  if vim.fn.getregtype(register) ~= "V" then
    vim.cmd('normal! "' .. register .. (above and "P" or "p"))
    return
  end
  local number, empty = vim.fn.line("."), isEmpty()
  local row = empty and 0 or above and number - 1 or number
  local lines = vim.fn.getreg(register, 1, true)
  local new
  if isPutBack(lines, row) then
    new = Result.success(lines, "The lines go back unchanged.")
  else
    new = linesAt(empty and 0 or levelAt(number, above), lines)
  end
  if not new.isSuccess then
    Utils.warn(new.message)
  elseif #new.value > 0 then
    vim.api.nvim_buf_set_lines(0, row, empty and 1 or row, false, new.value)
    vim.api.nvim_win_set_cursor(0, { row + 1, 0 })
    TreeLines.fixCursor()
  end
end

return TreeLines
