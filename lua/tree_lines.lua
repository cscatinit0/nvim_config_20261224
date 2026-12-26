-- Text of the project tree, and the keys that edit it like normal text.
-- Loaded by lua/tree_file.lua. The keys are in lua/keymaps.lua.
--
-- A line is: /id, spaces, the sign of a folder, the name. The id is hidden in the window. It says
-- which file the line is, also after the line was moved, copied or got another name.
-- After the id comes a space, or * when the line was pasted. Only pasted lines may change their folder.
-- A line without an id is a new file, or a new folder when its name ends with "/".

local M = {
  open_sign = "▾ ", closed_sign = "▸ ",   -- lua/tree_file.lua sets these
  known = {},                             -- id -> path, name and is_dir. Ids are never used again.
  base = {},                              -- id -> id of its folder, before edits. lua/tree_file.lua sets it.
}
local last_id = 0
local cut   -- the last deleted lines and their place, to paste them back unchanged

-- With the process number, so lines copied from another Neovim are not taken for files of this one
function M.new_id(path, name, is_dir)
  last_id = last_id + 1
  local id = ("%d-%06d"):format(vim.fn.getpid(), last_id)   -- one width, so all lines scroll sideways alike
  M.known[id] = { path = path, name = name, is_dir = is_dir }
  return id
end

local function indent(level)
  return " " .. ("  "):rep(level)
end

function M.format(id, level, is_open, name, pasted)
  local sign = "  "
  if M.known[id].is_dir then sign = is_open and M.open_sign or M.closed_sign end
  return "/" .. id .. (pasted and "*" or " ") .. indent(level) .. sign .. name
end

-- Returns id, level, is_open, name, pasted, "holds" (the next lines can be inside it), and "start":
-- the number of bytes before the name.
-- "broken" means that the hidden part of the line was changed.
function M.parse(text)
  local id, mark = text:match("^/(%d+%-%d+)([ *])")
  local rest = id and text:sub(#id + 3) or text
  local spaces, after = rest:match("^( *)(.*)$")
  local known = M.known[id]
  local line = { id = id, pasted = mark == "*", broken = text:find("^/") and not known }
  local before = #text - #after
  if known and known.is_dir then
    for _, sign in ipairs({ M.open_sign, M.closed_sign }) do
      if vim.startswith(after, sign) then
        line.is_open = sign == M.open_sign
        line.start, line.name = before + #sign, after:sub(#sign + 1)
        line.level = math.max(0, math.floor((#spaces - 1) / 2))
      end
    end
    if not line.name then line.broken = true end
  elseif known and vim.endswith(rest, known.name) and rest:sub(1, #rest - #known.name):find("^ +$") then
    -- The same name, which may start with a space
    line.name, line.start = known.name, #text - #known.name
    spaces = rest:sub(1, #rest - #known.name)
  end
  line.name = line.name or after
  line.start = line.start or before
  line.level = line.level or math.max(0, math.floor((#spaces - 3) / 2))
  -- Spaces at the end are not part of a name, unless the file has them
  if not (known and line.name == known.name) then line.name = line.name:gsub("%s+$", "") end
  line.holds = line.is_open or not id and line.name:find("/$") ~= nil
  return line
end

function M.parse_at(number)
  return M.parse(vim.fn.getline(number))
end

-- ==================== Keys ====================

-- Keep the cursor on the name, away from the hidden id and the sign
function M.fix_cursor()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local start = M.parse(vim.api.nvim_get_current_line()).start
  if cursor[2] < start then vim.api.nvim_win_set_cursor(0, { cursor[1], start }) end
end

-- Backspace, Ctrl-w and Ctrl-u in insert mode stop at the start of the name
function M.erase(key)
  local before = vim.fn.col(".") - 1 - M.parse(vim.api.nvim_get_current_line()).start
  if before <= 0 then return "" end
  if key ~= "<C-u>" then return key end
  local line, col = vim.api.nvim_get_current_line(), vim.fn.col(".") - 1
  return ("<BS>"):rep(vim.fn.strchars(line:sub(col - before + 1, col)))
end

-- Type a new name for the current line
function M.change_name()
  local line = vim.api.nvim_get_current_line()
  vim.api.nvim_win_set_cursor(0, { vim.fn.line("."), M.parse(line).start })
  -- "_ keeps the files that were cut, so p still pastes them. "i": before keys that were typed already
  vim.api.nvim_feedkeys('"_C', "ni", false)
end

-- The level of a new line. Below an open or a new folder, it goes into that folder.
local function level_at(number, above)
  local line = M.parse_at(number)
  return line.level + ((line.holds and not above) and 1 or 0)
end

local function is_empty()
  return vim.fn.line("$") == 1 and vim.fn.getline(1) == ""
end

-- "beside": below a new folder, stay next to it
function M.new_line(above, beside)
  local number = vim.fn.line(".")
  local line = M.parse_at(number)
  local level = (beside and not line.id) and line.level or level_at(number, above)
  local text = indent(level) .. "  "
  local row = above and number - 1 or number
  if is_empty() then
    vim.api.nvim_buf_set_lines(0, 0, 1, false, { text })
    row = 0
  else
    vim.api.nvim_buf_set_lines(0, row, row, false, { text })
  end
  vim.api.nvim_win_set_cursor(0, { row + 1, #text })
  if vim.fn.mode() ~= "i" then vim.cmd("startinsert!") end
end

-- Delete or yank these lines, together with all lines inside their folders
local function take(command, first, last)
  local number = first
  while number <= last do
    local line = M.parse_at(number)
    if line.holds then
      while last < vim.fn.line("$") and last >= number and M.parse_at(last + 1).level > line.level do last = last + 1 end
    end
    number = number + 1
  end
  local register = vim.v.register == '"' and "" or vim.v.register
  local lines = vim.api.nvim_buf_get_lines(0, first - 1, last, false)
  vim.cmd(("silent %d,%d%s %s"):format(first, last, command, register))
  if command == "delete" then
    cut = { lines = lines, row = first - 1, buf = vim.api.nvim_get_current_buf(), tick = vim.b.changedtick }
  end
end

function M.take_lines(command)
  local first = vim.fn.line(".")
  take(command, first, math.min(vim.fn.line("$"), first + vim.v.count1 - 1))
end

function M.take_selection(command)
  local first, last = vim.fn.line("v"), vim.fn.line(".")
  vim.cmd("normal! \27")   -- end the selection
  take(command, math.min(first, last), math.max(first, last))
  if command == "yank" then vim.api.nvim_win_set_cursor(0, { math.min(first, last), 0 }) end
end

-- Are these the lines that were just deleted here?
local function is_put_back(lines, row)
  return cut and cut.buf == vim.api.nvim_get_current_buf() and cut.tick == vim.b.changedtick
    and cut.row == row and vim.deep_equal(cut.lines, lines)
end

-- Is a file gone from an open folder in these lines, and not anywhere else in the tree?
local function has_deleted(lines)
  local there, open = {}, {}
  for _, text in ipairs(lines) do
    local line = M.parse(text)
    if line.id then there[line.id], open[line.id] = true, line.is_open end
  end
  for _, text in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local id = M.parse(text).id
    if id then there[id] = true end
  end
  for id, folder in pairs(M.base) do
    if open[folder] and not there[id] then return true end
  end
  return false
end

-- Give copied lines the level where they are pasted. A folder gets closed, with everything in it.
-- Returns nil and the reason when that would lose something.
local function lines_at(level, lines)
  local edited = "This folder has unsaved changes inside. Press u, and save them with :w first"
  if has_deleted(lines) then return nil, edited end
  local new = {}
  local closed       -- level of the closed folder that the next lines belong to
  local new_folder   -- level of the new folder that the next lines belong to
  for _, text in ipairs(lines) do
    local line = M.parse(text)
    local known = M.known[line.id]
    -- As a new line, it would become an empty file
    if line.broken then return nil, "These lines are from another Neovim, or from before a restart. Copy them again here" end
    if closed and line.level <= closed then closed = nil end
    if new_folder and line.level <= new_folder then new_folder = nil end
    if closed then
      if not known or line.pasted or line.name ~= known.name then return nil, edited end
    elseif vim.trim(text) ~= "" then
      local at = level + (new_folder and line.level - new_folder or 0)
      if known then
        table.insert(new, M.format(line.id, at, false, line.name, true))
        if line.is_open then closed = line.level end
      else
        table.insert(new, indent(at) .. "  " .. line.name)
        if line.holds and not new_folder then new_folder = line.level end
      end
    end
  end
  return new
end

-- Paste lines at the level of the cursor. Lines that were just deleted here come back unchanged.
function M.paste(above)
  local register = vim.v.register
  if vim.fn.getregtype(register) ~= "V" then
    return vim.cmd('normal! "' .. register .. (above and "P" or "p"))
  end
  local number, empty = vim.fn.line("."), is_empty()
  local row = empty and 0 or above and number - 1 or number
  local lines = vim.fn.getreg(register, 1, true)
  local new, problem = lines, nil
  if not is_put_back(lines, row) then
    new, problem = lines_at(empty and 0 or level_at(number, above), lines)
  end
  if not new then return vim.notify(problem, vim.log.levels.WARN) end
  if #new == 0 then return end
  vim.api.nvim_buf_set_lines(0, row, empty and 1 or row, false, new)
  vim.api.nvim_win_set_cursor(0, { row + 1, 0 })
  M.fix_cursor()
end

return M
