-- Text of the project tree, and the keys that edit it like normal text.
-- Loaded by lua/tree_file.lua. The keys are in lua/keymaps.lua.
--
-- A line is: /id, spaces, the sign of a folder, the name. The id is hidden in the window. It says
-- which file the line is, also after the line was moved, copied or got another name.
-- A line without an id is a new file, or a new folder when its name ends with "/".

local M = {
  open_sign = "▾ ", closed_sign = "▸ ",   -- lua/tree_file.lua sets these
  known = {},                             -- id -> path, name and is_dir. Ids are never used again.
}
local last_id = 0

-- With the process number, so lines copied from another Neovim are not taken for files of this one
function M.new_id(path, name, is_dir)
  last_id = last_id + 1
  local id = vim.fn.getpid() .. "-" .. last_id
  M.known[id] = { path = path, name = name, is_dir = is_dir }
  return id
end

local function indent(level)
  return " " .. ("  "):rep(level)
end

function M.format(id, level, is_open, name)
  local sign = "  "
  if M.known[id].is_dir then sign = is_open and M.open_sign or M.closed_sign end
  return "/" .. id .. " " .. indent(level) .. sign .. name
end

-- Returns id, level, is_open, name, and "start": the number of bytes before the name.
-- "broken" means that the hidden part of the line was changed.
function M.parse(text)
  local id = text:match("^/(%d+%-%d+) ")
  local rest = id and text:sub(#id + 3) or text
  local spaces, after = rest:match("^( *)(.*)$")
  local known = M.known[id]
  local line = { id = id, broken = text:find("^/") and not known }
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
  vim.api.nvim_feedkeys("C", "ni", false)   -- "i": before keys that were typed already
end

-- The level of a new line. Below an open folder, it goes into that folder.
local function level_at(number, above)
  local line = M.parse_at(number)
  return line.level + ((line.is_open and not above) and 1 or 0)
end

local function is_empty()
  return vim.fn.line("$") == 1 and vim.fn.getline(1) == ""
end

function M.new_line(above)
  local number = vim.fn.line(".")
  local text = indent(level_at(number, above)) .. "  "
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

-- Delete or yank these lines, together with all lines inside their open folders
local function take(command, first, last)
  local number = first
  while number <= last do
    local line = M.parse_at(number)
    if line.is_open then
      while last < vim.fn.line("$") and last >= number and M.parse_at(last + 1).level > line.level do last = last + 1 end
    end
    number = number + 1
  end
  local register = vim.v.register == '"' and "" or vim.v.register
  vim.cmd(("silent %d,%d%s %s"):format(first, last, command, register))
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

-- Paste lines at the level of the cursor. A folder comes back closed, with everything in it.
function M.paste(above)
  local register = vim.v.register
  if vim.fn.getregtype(register) ~= "V" then
    return vim.cmd('normal! "' .. register .. (above and "P" or "p"))
  end
  local number = vim.fn.line(".")
  local level = is_empty() and 0 or level_at(number, above)
  local new, inside = {}, nil   -- "inside": level of the folder that the next lines belong to
  for _, text in ipairs(vim.fn.getreg(register, 1, true)) do
    local line = M.parse(text)
    if vim.trim(text) ~= "" and not (inside and line.level > inside) then
      inside = line.is_open and line.level or nil
      if M.known[line.id] then
        table.insert(new, M.format(line.id, level, false, line.name))
      else
        table.insert(new, indent(level) .. "  " .. line.name)
      end
    end
  end
  if #new == 0 then return end
  local row = above and number - 1 or number
  if is_empty() then
    vim.api.nvim_buf_set_lines(0, 0, 1, false, new)
    row = 0
  else
    vim.api.nvim_buf_set_lines(0, row, row, false, new)
  end
  vim.api.nvim_win_set_cursor(0, { row + 1, 0 })
  M.fix_cursor()
end

return M
