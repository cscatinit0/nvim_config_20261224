-- Lines up the selected lines in columns.
-- Select lines, then type one or more separators, each between slashes:
--   :Tab /=/          at the assignment
--   :Tab / = /        only at "=" with a space on both sides
--   :Tab /as/         at the word "as" (not inside "class")
--   :Tab /=/ /as/     first at "=", then at "as" inside each column
--   :Tab /\//         at a slash
-- A separator is a Vim search pattern. The full command name is :Tabularize.
-- Loaded by require("tabularize") in init.lua.

-- For /=/ skip ==, =>, <=, += and so on
local ASSIGN = [[[-=<>!+*/%&|^?~:]\@<!=[=>~]\@!]]

-- Turn "/=/ /as/" into a list of separators; nil if it is not written correctly
local function read_separators(args)
  args = args:gsub("\\/", "\1")   -- hide \/ so it does not end a separator
  if not args:find("/") then args = "/" .. args .. "/" end
  if args:gsub("/[^/]+/", ""):find("%S") then return nil end

  local seps = {}
  for sep in args:gmatch("/([^/]+)/") do
    sep = sep:gsub("\1", "/")
    local pattern = sep
    if sep == "=" then pattern = ASSIGN
    elseif sep:find("^%a+$") then pattern = [[\C\<]] .. sep .. [[\>]]   -- whole word
    elseif sep:find("^ +$") then pattern = [[ \+]] end                  -- any number of spaces
    local ok, regex = pcall(vim.regex, pattern)
    if not ok then return nil end
    -- Only the first "=" of a line counts, so strings like "a = b" stay intact
    table.insert(seps, { regex = regex, first_only = vim.trim(sep) == "=" })
  end
  return seps
end

-- Cut a text into { text, separator, text, separator, text ... } without outer spaces
local function split(text, sep)
  local indent, rest = text:match("^(%s*)(.-)%s*$")
  local parts = {}
  while true do
    local from, to = sep.regex:match_str(rest)
    if not from or to == from then break end   -- no match, or an empty one
    table.insert(parts, vim.trim(rest:sub(1, from)))
    table.insert(parts, vim.trim(rest:sub(from + 1, to)))
    rest = rest:sub(to + 1)
    if sep.first_only then break end
  end
  table.insert(parts, vim.trim(rest))
  parts[1] = indent .. parts[1]   -- keep the indent of the line
  return parts
end

-- Line up the texts at separator number n, then each column at the next separators.
-- Working inside the columns keeps the earlier separators lined up.
local function align(texts, seps, n)
  if not seps[n] then return texts end

  -- A text without the separator goes whole into column 1, as if the separator were at its end
  local columns = {}
  for i, text in pairs(texts) do
    for c, part in ipairs(split(text, seps[n])) do
      columns[c] = columns[c] or {}
      columns[c][i] = part
    end
  end

  local result = {}
  local gap = ""   -- becomes a space after the first column that has text
  for c, column in ipairs(columns) do
    if c % 2 == 1 then column = align(column, seps, n + 1) end   -- odd: text, even: separator
    local width, has_text = 0, false
    for i, part in pairs(column) do
      local size = vim.fn.strdisplaywidth(part)
      -- No separator in this text: the next column may start right at its end, without a space
      if c == 1 and columns[2] and not columns[2][i] then size = size - 1 end
      width = math.max(width, size)
      has_text = has_text or part:find("%S") ~= nil
    end
    for i, part in pairs(column) do
      local before = result[i] or ""
      if has_text then
        result[i] = before .. gap .. part .. (" "):rep(width - vim.fn.strdisplaywidth(part))
      else
        result[i] = before .. part   -- empty column: only the indent, if any
      end
    end
    if has_text then gap = " " end
  end
  return result
end

local function tabularize(opts)
  if opts.range == 0 then return vim.notify("Select lines first") end
  local seps = read_separators(opts.args)
  if not seps then return vim.notify("Bad separator. Example: :Tab /=/ /as/") end

  local lines = vim.api.nvim_buf_get_lines(0, opts.line1 - 1, opts.line2, false)
  local result = align(lines, seps, 1)
  for i, line in ipairs(result) do
    result[i] = line:gsub("%s+$", "")
  end
  vim.api.nvim_buf_set_lines(0, opts.line1 - 1, opts.line2, false, result)
end

vim.api.nvim_create_user_command("Tabularize", tabularize, { nargs = 1, range = true })
