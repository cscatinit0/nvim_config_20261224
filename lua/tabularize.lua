-- Lines up the selected lines in columns.
-- Select lines, then type one or more separators, each between slashes:
--   :Tab /=/          at the assignment
--   :Tab / = /        only at "=" with a space on both sides
--   :Tab /as/         at the word "as" (not inside "class")
--   :Tab /=/ /as/     first at "=", then at "as" inside each column
--   :Tab /\//         at a slash
-- A separator is a Vim search pattern. The full command name is :Tabularize.
-- Loaded by require("tabularize") in init.lua.

local Result = require("result")

-- For /=/ skip ==, =>, <=, += and so on
local ASSIGN = [[[-=<>!+*/%&|^?~:]\@<!=[=>~]\@!]]

-- The search pattern for a separator
---@param sep string
---@return string
local function patternOf(sep)
  local result
  if sep == "=" then
    result = ASSIGN
  elseif sep:find("^%a+$") then
    result = [[\C\<]] .. sep .. [[\>]]   -- whole word
  elseif sep:find("^ +$") then
    result = [[ \+]]   -- any number of spaces
  else
    result = sep
  end

  return result
end

-- Turn "/=/ /as/" into a list of separators
---@param args string
---@return Result # value: { regex: vim.regex, firstOnly: boolean }[]
local function readSeparators(args)
  local result
  args = args:gsub("\\/", "\1")   -- hide \/ so it does not end a separator
  if not args:find("/") then
    args = "/" .. args .. "/"
  end
  local seps = {}
  local isValid = not args:gsub("/[^/]+/", ""):find("%S")
  for sep in args:gmatch("/([^/]+)/") do
    sep = sep:gsub("\1", "/")
    local isPattern, regex = pcall(vim.regex, patternOf(sep))
    isValid = isValid and isPattern
    -- Only the first "=" of a line counts, so strings like "a = b" stay intact
    table.insert(seps, { regex = regex, firstOnly = vim.trim(sep) == "=" })
  end
  if isValid then
    result = Result.success(seps, "Read the separators.")
  else
    result = Result.failure(Result.ErrorCode.InvalidInput, "Bad separator. Example: :Tab /=/ /as/")
  end

  return result
end

-- Cut a text into { text, separator, text, separator, text ... } without outer spaces
---@param text string
---@param sep table
---@return string[]
local function split(text, sep)
  local result = {}
  local indent, rest = text:match("^(%s*)(.-)%s*$")
  while true do
    local from, to = sep.regex:match_str(rest)
    if not from or to == from then
      break   -- no match, or an empty one
    end
    table.insert(result, vim.trim(rest:sub(1, from)))
    table.insert(result, vim.trim(rest:sub(from + 1, to)))
    rest = rest:sub(to + 1)
    if sep.firstOnly then
      break
    end
  end
  table.insert(result, vim.trim(rest))
  result[1] = indent .. result[1]   -- keep the indent of the line

  return result
end

-- Cut each text at a separator. A text without the separator goes whole into column 1,
-- as if the separator were at its end.
---@param texts table<integer, string>
---@param sep table
---@return table<integer, table<integer, string>>
local function splitColumns(texts, sep)
  local result = {}
  for i, text in pairs(texts) do
    for c, part in ipairs(split(text, sep)) do
      result[c] = result[c] or {}
      result[c][i] = part
    end
  end

  return result
end

-- Line up the texts at separator number n, then each column at the next separators.
-- Working inside the columns keeps the earlier separators lined up.
---@param texts table<integer, string>
---@param seps table[]
---@param n integer
---@return table<integer, string>
local function align(texts, seps, n)
  local result = {}
  local columns = seps[n] and splitColumns(texts, seps[n]) or {}
  if not seps[n] then
    result = texts
  end
  local gap = ""   -- becomes a space after the first column that has text
  for c, column in ipairs(columns) do
    if c % 2 == 1 then
      column = align(column, seps, n + 1)   -- odd: text, even: separator
    end
    local width, hasText = 0, false
    for i, part in pairs(column) do
      local size = vim.fn.strdisplaywidth(part)
      -- No separator in this text: the next column may start right at its end, without a space
      if c == 1 and columns[2] and not columns[2][i] then
        size = size - 1
      end
      width = math.max(width, size)
      hasText = hasText or part:find("%S") ~= nil
    end
    for i, part in pairs(column) do
      local before = result[i] or ""
      if hasText then
        result[i] = before .. gap .. part .. (" "):rep(width - vim.fn.strdisplaywidth(part))
      else
        result[i] = before .. part   -- empty column: only the indent, if any
      end
    end
    if hasText then
      gap = " "
    end
  end

  return result
end

---@param opts? table
local function tabularize(opts)
  if opts.range == 0 then
    vim.notify("Select lines first")
    return
  end
  local seps = readSeparators(opts.args)
  if not seps.isSuccess then
    vim.notify(seps.message)
    return
  end

  local lines = vim.api.nvim_buf_get_lines(0, opts.line1 - 1, opts.line2, false)
  local aligned = {}
  for i, line in ipairs(align(lines, seps.value, 1)) do
    aligned[i] = line:gsub("%s+$", "")
  end
  vim.api.nvim_buf_set_lines(0, opts.line1 - 1, opts.line2, false, aligned)
end

vim.api.nvim_create_user_command("Tabularize", tabularize, { nargs = 1, range = true })
