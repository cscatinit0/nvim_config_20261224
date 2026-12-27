-- Search window: scopes on top, the search phrase below them, results at the bottom.
-- Loaded by require("module_search") in init.lua.
--
-- ======================= HOW TO USE =========================
-- 1. Press Space s (or run :Search) and type at least 2 characters.
-- 2. Pick a result with Up / Down and press Enter. The search hides.
-- 3. Press Space s again: the same phrase, results and position come back.
--    A new phrase or scope then searches from the file you are in now.
--
-- While typing:
--   Tab, Shift-Tab   next, previous scope (Alt-1 to Alt-9 pick one)
--   Up, Down         pick a result (PageUp, PageDown move faster)
--   Enter            open the result and hide the search
--   Alt-c            change the case rule: smart, match, ignore
--   Alt-r            switch between fuzzy and regex
--   Esc              go to the results
-- In the results, move as in any Vim window:
--   j, k, gg, G      down, up, first, last
--   :45 or 45gg      go to result 45
--   Enter            open the result and hide the search
--   i or a           type again
--   Space s          hide (going to another window hides it too)
--   :q!              close and forget the search
--   Tab and Alt keys work here too
--
-- Fuzzy: letters must be in order, but may have others between them.
--   gtnm             finds getName
--   Results with the letters closest together come first. For equal ones,
--   fzf decides: it prefers the start of words and capitals as in getName.
-- Regex: Alt-r turns it on, until you press it again or close Neovim.
--   get\w+Name       finds getUserName
--   ^\s*public       lines that start with public
--   It is ripgrep's regex, not Vim's. It has no lookahead and no \1.
--   Results are in the order of their path and line.
-- Case: "smart case" ignores case until you type a capital letter.
--   name\c           ignore case for this search, as in Vim's / search
--   name\C           match case for this search
-- Arabic and Persian: letters that look alike find each other, such as ك and ک.
--
-- File names: scope 5 finds files and folders by name, not by their text.
--   Enter opens a folder in the project tree. Empty folders are not found.
--
-- The keys are in lua/keymaps.lua. Needs ripgrep and fzf. The setup script installs both.
-- ============================================================

local Utils = require("utils")

local g_context = {}   -- where the search was opened: win, buf and dir

-- Listed files, not terminals or folder views
---@return integer[]
local function openedBuffers()
  local result = vim.tbl_filter(function(buf)
    local result = vim.bo[buf].buflisted and vim.bo[buf].buftype == ""

    return result
  end, vim.api.nvim_list_bufs())

  return result
end

-- ==================== EDIT SETTINGS HERE ====================
local SIZE_PART = 0.9            -- part of the screen the window covers
local MIN_LENGTH = 2        -- shorter phrases are not searched
local MAX_RESULTS = 500
local RANK_RESULTS = 5000   -- how many of fzf's best rows are sorted by closeness
local MAX_LENGTH = 300      -- cut longer result lines
local NAME_PART = 0.4       -- file names get at most this part of the width
local DELAY = 50            -- ms to wait after typing before searching

-- To add a scope, add a line. "buffers" returns buffers, "folder" returns a folder.
-- "names = true" searches the names of files and folders, not their text.
local SCOPES = {
  { name = "current buffer",    buffers = function() return { g_context.buf } end },
  { name = "opened buffer",     buffers = openedBuffers },
  { name = "current directory", folder = function() return g_context.dir end },
  { name = "project",           folder = function() return require("my_projects").findRoot(g_context.dir).value end },
  {
    name = "file names",
    names = true,
    folder = function() return require("my_projects").findRoot(g_context.dir).value or g_context.dir end
  },
}

-- Arabic and Persian letters and digits that look alike: each group matches as one letter
local LOOK_ALIKE = { "اأإآٱ", "یيىئ", "کك", "هةۀہھە", "وؤ",
  "۰٠", "۱١", "۲٢", "۳٣", "۴٤", "۵٥", "۶٦", "۷٧", "۸٨", "۹٩" }
-- ============================================================

local NAMESPACE = vim.api.nvim_create_namespace("module_search")
local g_bufs              -- the three parts: scopes, input, results. Kept while hidden.
local g_wins              -- their windows, only while the search is visible
local g_selected = 1      -- number of the selected scope
local CASE_MODES = { "smart case", "match case", "ignore case" }
local g_caseMode = 1     -- kept until Neovim closes
local g_regex = false     -- fuzzy or regex, kept until Neovim closes
local g_searching = false -- true until the results of the last search are shown
local g_place = ""        -- full path of the searched file or folder
local g_items = {}        -- the results on screen: { buf or path, line, col }
local g_resultLine = 1   -- the picked result, kept while hidden
local g_savedRows = {}   -- rows of the buffer and name scopes, read once per opening
local g_searchId = 0     -- goes up with every search, so old ones can be ignored
local g_jobs = {}         -- the running rg and fzf processes

local function drawScopes()
  vim.api.nvim_buf_set_lines(g_bufs.scopes, 0, -1, false, Utils.scopeLines(SCOPES, g_selected))
end

-- All letters above are 2 bytes long, so replacing one never moves the highlight positions
local ARABIC = "[\216-\219][\128-\191]"
local SAME_LETTER, LETTER_CLASS = {}, {}   -- for each letter: the first of its group, and its group for rg
for _, group in ipairs(LOOK_ALIKE) do
  for char in group:gmatch(ARABIC) do
    SAME_LETTER[char], LETTER_CLASS[char] = group:sub(1, 2), "[" .. group .. "]"
  end
end

---@param text string
---@return string
local function fold(text)
  local result = text:gsub(ARABIC, SAME_LETTER)

  return result
end

-- fzf knows nothing about look-alike letters, so it gets folded text. Only the text of a
-- row changes, not its path. The real text is kept in originals, to show it in the results.
---@param rows string
---@param originals table<string, string>
---@return string
local function foldRows(rows, originals)
  local result = rows:gsub("([^\n]-\t%d+\t)([^\n]*)", function(head, text)
    local result
    local folded = fold(text)
    if folded ~= text then
      originals[head] = text
    end
    result = head .. folded

    return result
  end)

  return result
end

local g_lowered = {}   -- letter -> its lower case, so each letter is looked up once
---@param char string
---@return string
local function lowerLetter(char)
  local result = g_lowered[char]
  if not result then
    local small = vim.fn.tolower(char)
    result = #small == #char and small or char
    g_lowered[char] = result
  end

  return result
end

-- Lower case for all languages: Lua's lower() only knows A to Z. A letter whose lower
-- case has another size in bytes stays as it is, so the highlight positions don't move.
---@param text string
---@return string
local function lower(text)
  local result
  if text:find("[\128-\255]") then
    result = text:gsub("[%z\1-\127\194-\244][\128-\191]*", lowerLetter)
  else
    result = text:lower()   -- fast way
  end

  return result
end

-- Find where the letters are closest together: a list of { first, last } bytes, and their length
---@param text string
---@param chars string[]
---@return { matches: integer[][], length: number }
local function findMatches(text, chars)
  local result = { matches = {}, length = math.huge }
  local from = 1
  for _ = 1, 100 do   -- enough tries, also for very long lines
    -- Go forward to where a match ends
    local last = from - 1
    for _, char in ipairs(chars) do
      last = select(2, text:find(char, last + 1, true))
      if not last then
        break
      end
    end
    if not last then
      break
    end
    -- Go back to its start, to get the shortest match with this end
    local matches, stop = {}, last
    for i = #chars, 1, -1 do
      local char = chars[i]
      while text:sub(last - #char + 1, last) ~= char do
        last = last - 1
      end
      matches[i] = { last - #char + 1, last }
      last = last - #char
    end
    if stop - last < result.length then
      result.matches, result.length = matches, stop - last
    end
    from = matches[1][1] + 1   -- look for a shorter match further on
  end

  return result
end

-- Turn rows from fzf into results, with the closest letters first.
-- A row is: path or buffer number, tab, line number, tab, text
---@param rows string[]
---@param phrase string
---@param ignoreCase boolean
---@param originals table<string, string>
---@return table[]
local function rank(rows, phrase, ignoreCase, originals)
  local result = {}
  local chars = vim.fn.split(fold(ignoreCase and lower(phrase) or phrase), [[\zs]])
  for i, row in ipairs(rows) do
    local source, line, text = row:match("^(.-)\t(%d+)\t(.*)$")
    if source then
      text = originals[source .. "\t" .. line .. "\t"] or text
      local best = findMatches(fold(ignoreCase and lower(text) or text), chars)
      table.insert(result, {
        source = source,
        line = tonumber(line),
        text = text,
        matches = best.matches,
        length = best.length,
        order = i
      })
    end
  end
  table.sort(result, function(a, b)
    local isBefore

    if a.length ~= b.length then
      isBefore = a.length < b.length
    else
      isBefore = a.order < b.order
    end

    return isBefore   -- equal: keep the order from fzf
  end)
  result = vim.list_slice(result, 1, MAX_RESULTS)

  return result
end

-- Cut a long path at its start, because the end says more
---@param path string
---@param width integer
---@return string
local function shorten(path, width)
  local result

  local length = vim.fn.strchars(path)
  if length <= width then
    result = path
  else
    result = "…" .. vim.fn.strcharpart(path, length - width + 1)
  end

  return result
end

-- What the selected scope searches: a full path, or the number of opened files
---@param scope table
---@param dir? string
---@return string
local function findPlace(scope, dir)
  local result
  local bufs = scope.buffers and scope.buffers()
  if bufs and #bufs ~= 1 then
    result = #bufs .. " opened files"
  elseif bufs then
    local name = vim.api.nvim_buf_get_name(bufs[1])
    result = name == "" and "[No Name]" or Utils.toSystemPath(name)
  elseif dir then
    result = Utils.toSystemPath(dir)
  else
    result = "no " .. scope.name
  end

  return result
end

-- Write the number of results and the searched path above the results
local function drawTitle()
  local count = #g_items >= MAX_RESULTS and MAX_RESULTS .. "+" or #g_items
  local title = " Results: " .. count .. " in "
  local width = vim.api.nvim_win_get_width(g_wins.results) - #title - 1
  vim.api.nvim_win_set_config(g_wins.results, { title = title .. shorten(g_place, width) .. " " })
end

-- Show the results in columns, or a message when there are none
---@param results table[]
---@param message? string
---@param dir? string
local function show(results, message, dir)
  g_items = {}
  g_searching = false
  local names, lines, marks = {}, {}, {}
  local nameWidth, lineWidth = 0, 0
  local maxWidth = math.floor(vim.api.nvim_win_get_width(g_wins.results) * NAME_PART)
  local byName = SCOPES[g_selected].names

  -- Collect the file names first, to know how wide the columns must be
  for i, result in ipairs(results) do
    local name = ""
    local first = result.matches[1]
    local item = { line = result.line, col = first and first[1] or 1 }
    if byName then
      -- Show the whole path, and move the highlights to the name at its end
      item = { path = dir .. "/" .. result.source }
      local before = #result.source - #result.text
      result.text = result.source
      for _, match in ipairs(result.matches) do
        match[1], match[2] = match[1] + before, match[2] + before
      end
    elseif dir then
      name = result.source:gsub("^%./", "")
      item.path = dir .. "/" .. name
    else
      item.buf = tonumber(result.source)
      item.path = vim.api.nvim_buf_get_name(item.buf)
      if g_selected ~= 1 then
        name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(item.buf), ":~:.")
      end
    end
    name = shorten(name, maxWidth)
    g_items[i], names[i] = item, name
    nameWidth = math.max(nameWidth, vim.fn.strdisplaywidth(name))
    lineWidth = math.max(lineWidth, #tostring(result.line))
  end

  for i, result in ipairs(results) do
    local number = tostring(result.line)
    local prefix = byName and "" or (" "):rep(lineWidth - #number) .. number .. "  "
    if nameWidth > 0 then
      prefix = names[i] .. (" "):rep(nameWidth - vim.fn.strdisplaywidth(names[i])) .. "  " .. prefix
    end
    local indent = #result.text:match("^%s*")
    lines[i] = prefix .. result.text:sub(indent + 1, indent + MAX_LENGTH):gsub("[%z\r]", " ")
    for _, match in ipairs(result.matches) do
      table.insert(marks, { i, #prefix + match[1] - 1 - indent, #prefix + match[2] - indent })
    end
  end
  if #g_items == 0 then
    lines = { message or "" }
  end

  Utils.setLines(g_bufs.results, lines)
  vim.bo[g_bufs.results].modified = false   -- so :ReloadNeovim sees no unsaved changes
  vim.wo[g_wins.results][0].number = #g_items > 0
  for _, mark in ipairs(marks) do
    local last = math.min(mark[3], #lines[mark[1]])
    if mark[2] >= 0 and mark[2] < last then
      vim.api.nvim_buf_set_extmark(g_bufs.results, NAMESPACE, mark[1] - 1, mark[2], { end_col = last, hl_group = "Search" })
    end
  end
  vim.api.nvim_win_set_cursor(g_wins.results, { 1, 0 })
  drawTitle()
end

-- All lines of the buffers, as rows for fzf
---@param list integer[]
---@return string
local function readBuffers(list)
  local result
  local rows = {}
  for _, buf in ipairs(list) do
    for i, line in ipairs(Utils.bufferLines(buf)) do
      rows[#rows + 1] = buf .. "\t" .. i .. "\t" .. line
    end
  end
  result = table.concat(rows, "\n")

  return result
end

-- fzf keeps the rows that match, best first. done gets the rows and an error message.
---@param phrase string
---@param ignoreCase boolean
---@param done function
---@return vim.SystemObj
local function startFzf(phrase, ignoreCase, done)
  local result
  local output, count, finished = {}, 0, false
  ---@param message string?
  local function finish(message)
    if finished then
      return
    end
    finished = true
    local rows = vim.split(table.concat(output), "\n", { trimempty = true })
    vim.schedule(function() done(vim.list_slice(rows, 1, RANK_RESULTS), message) end)
  end
  -- "--nth 3.." compares only the text, not the path and line number
  result = vim.system({ "fzf", "--filter=" .. phrase, "--no-extended", "--literal",
    ignoreCase and "-i" or "+i", "--delimiter=\t", "--nth=3.." }, {
    stdin = true,
    env = { FZF_DEFAULT_OPTS = "", FZF_DEFAULT_OPTS_FILE = "" },   -- ignore personal fzf settings
    stdout = function(_, data)
      if finished or not data then
        return
      end
      table.insert(output, data)
      count = count + select(2, data:gsub("\n", ""))
      if count > RANK_RESULTS then
        finish()   -- enough: don't wait for the rest
      end
    end,
  }, function(result)
    -- Exit code 1 means "nothing found"
    finish(result.code > 1 and vim.trim(result.stderr):gsub("\n.*", "") or nil)
  end)

  return result
end

-- Sort rows by path and line number
---@param text string
---@return string
local function sortRows(text)
  local result
  local rows = {}
  for row in text:gmatch("[^\n]+") do
    local path, line = row:match("^(.-)\t(%d+)\t")
    table.insert(rows, { path = path or "", line = tonumber(line) or 0, text = row })
  end
  table.sort(rows, function(a, b)
    local result

    if a.path ~= b.path then
      result = a.path < b.path
    else
      result = a.line < b.line
    end

    return result
  end)
  result = table.concat(vim.tbl_map(function(row) return row.text end, rows), "\n")

  return result
end

-- rg quickly finds lines that have the letters in the right order. They go to fzf sorted by
-- path, because fzf keeps that order for equal scores: so every search gives the same list.
---@param dir string
---@param phrase string
---@param ignoreCase boolean
---@param fzf vim.SystemObj
---@param prepare fun(rows: string): string
---@return vim.SystemObj
local function startRg(dir, phrase, ignoreCase, fzf, prepare)
  local result
  local letters = {}
  for _, char in ipairs(vim.fn.split(phrase, [[\zs]])) do
    -- Write signs such as ( and * as codes, so they have no special meaning
    if char:find("^[%p%s]$") then
      char = ("\\x%02x"):format(char:byte())
    end
    table.insert(letters, (char:gsub(ARABIC, LETTER_CLASS)))
  end
  ---@param sort string
  ---@param onData fun(data: string?)
  ---@param onExit function?
  ---@return vim.SystemObj
  local function run(sort, onData, onExit)
    local result = vim.system({ "rg", "--sort=" .. sort, "--no-config", "--no-messages", "--hidden", "--glob=!.git",
      "--no-require-git", "--color=never", "--no-heading", "--with-filename", "--line-number", "--path-separator=/",
      "--field-match-separator=\\t", "--max-columns=1000", "--max-columns-preview",   -- minified files
      ignoreCase and "--ignore-case" or "--case-sensitive", "-e", table.concat(letters, ".*"), "." }, {
      cwd = dir,
      stderr = false,
      stdout = function(_, data) onData(data) end,
    }, onExit)

    return result
  end

  -- Fast way: rg reads files in parallel, in random order, and the few rows are sorted here
  local output, count, rg = {}, 0, nil
  rg = run("none", function(data)
    if not data or count > RANK_RESULTS then
      return
    end
    table.insert(output, data)
    count = count + select(2, data:gsub("\n", ""))
    if count > RANK_RESULTS then
      rg:kill("sigterm")
    end
  end, vim.schedule_wrap(function()
    if g_jobs[1] ~= fzf then
      return   -- a newer search has started
    end
    if count <= RANK_RESULTS then
      fzf:write(prepare(sortRows(table.concat(output))))
      fzf:write(nil)
      return
    end
    -- Too many rows to sort here: start again and let rg sort. That uses one thread.
    local rest = ""   -- the start of a line that is not complete yet
    g_jobs[2] = run("path", function(data)
      if fzf:is_closing() then
        return
      end
      if not data then   -- the end
        if rest ~= "" then
          fzf:write(prepare(rest))
        end
        fzf:write(nil)
        return
      end
      local lines, tail = (rest .. data):match("^(.*\n)([^\n]*)$")
      if not lines then
        rest = rest .. data
        return
      end
      rest = tail
      fzf:write(prepare(lines))
    end)
  end))
  result = rg

  return result
end

-- Rows with the name of every file that rg lists, and of the folders they are in
---@param text string
---@return string
local function nameRows(text)
  local result
  local rows, seen = {}, {}
  for path in text:gmatch("[^\r\n]+") do
    path = path:gsub("^%./", "")
    while path and not seen[path] do
      seen[path] = true
      table.insert(rows, path .. "\t1\t" .. path:match("[^/]+/?$"))
      path = path:match("^(.*/)[^/]+/?$")   -- the folder; nil at the top
    end
  end
  table.sort(rows)   -- the same order every time, also for equal results
  result = table.concat(rows, "\n")

  return result
end

---@param dir string
---@param done function
---@return vim.SystemObj
local function listNames(dir, done)
  local result = vim.system({ "rg", "--files", "--no-config", "--no-messages", "--hidden", "--glob=!.git",
      "--no-require-git", "--path-separator=/", "." }, { cwd = dir, stderr = false },
    vim.schedule_wrap(function(result) done(nameRows(result.stdout or "")) end))

  return result
end

-- rg writes text that is not valid UTF-8 as base64
---@param value table
---@return string
local function jsonText(value)
  local result = value.text or vim.base64.decode(value.bytes)

  return result
end

-- Turn the JSON of rg into results. For searched rows, heads and texts hold their parts.
---@param output string
---@param heads? table[]
---@param texts? string[]
---@return table[]
local function readMatches(output, heads, texts)
  local result = {}
  for json in output:gmatch("([^\n]*)\n") do   -- skips a last line that is not complete
    if vim.startswith(json, '{"type":"match"') then
      local data = vim.json.decode(json).data
      local number = data.line_number
      local found = { matches = {} }
      if heads then
        found.source, found.line, found.text = heads[number][1], heads[number][2], texts[number]
      else
        found.source, found.line = jsonText(data.path), number
        -- With --json, rg on Windows ignores --path-separator
        if Utils.IS_WINDOWS then
          found.source = found.source:gsub("\\", "/")
        end
        found.text = jsonText(data.lines):gsub("\r?\n$", "")
      end
      for i, match in ipairs(data.submatches) do
        found.matches[i] = { match.start + 1, match["end"] }
      end
      table.insert(result, found)
    end
  end
  if not heads then
    table.sort(result, function(a, b)
      local isBefore

      if a.source ~= b.source then
        isBefore = a.source < b.source
      else
        isBefore = a.line < b.line
      end

      return isBefore
    end)
  end
  result = vim.list_slice(result, 1, MAX_RESULTS)

  return result
end

-- Regex search, only with rg: in the files of dir, or in rows when they are given.
-- done gets the results and an error message.
---@param phrase string
---@param mode integer
---@param dir? string
---@param rows? string
---@param done function
local function startRegex(phrase, mode, dir, rows, done)
  -- Look-alike letters, but not in a range such as [ا-ی]
  local pattern = phrase:gsub("()(" .. ARABIC .. ")()", function(first, char, after)
    local result

    local inBrackets = phrase:sub(1, first - 1):find("%[[^%]]*$")
    local byDash = phrase:sub(first - 1, first - 1) == "-" or phrase:sub(after, after) == "-"
    if not (inBrackets and byDash) then
      result = LETTER_CLASS[char]
    else
      result = nil
    end

    return result
  end)
  local command = { "rg", "--json", "--line-number", "--crlf", "--no-config", "--no-messages",
    ({ "--smart-case", "--case-sensitive", "--ignore-case" })[mode], "-e", pattern }

  -- rg gets only the text of the rows, so that ^ means the start of the line
  local heads, texts, input
  if rows then
    heads, texts, input = {}, {}, {}
    for row in (rows .. "\n"):gmatch("([^\n]*)\n") do
      local source, line, text = row:match("^(.-)\t(%d+)\t(.*)$")
      if source then
        table.insert(heads, { source, tonumber(line) })
        table.insert(texts, text)
        -- Without the "/" after a folder name, so that $ finds its end
        table.insert(input, SCOPES[g_selected].names and text:gsub("/$", "") or text)
      end
    end
    vim.list_extend(command, { "--text", "-" })
  else
    vim.list_extend(command, { "--hidden", "--glob=!.git", "--no-require-git", "." })
  end

  -- rg writes at most 3 lines of JSON per match, so this is enough for MAX_RESULTS
  local limit = MAX_RESULTS * 3
  local id = g_searchId
  ---@param sort string
  local function run(sort)
    local output, count, rg = {}, 0, nil
    rg = vim.system(vim.list_extend({ command[1], "--sort=" .. sort }, command, 2), {
      cwd = not rows and dir or nil,
      stdin = input and table.concat(input, "\n") .. "\n",
      stdout = function(_, data)
        if not data or count > limit then
          return
        end
        table.insert(output, data)
        count = count + select(2, data:gsub("\n", ""))
        if count > limit then
          rg:kill("sigterm")
        end
      end,
    }, vim.schedule_wrap(function(result)
      if id ~= g_searchId then
        return
      end
      -- Too many: files came in random order, so let rg sort, to get the same results every time
      if count > limit and sort == "none" and not rows then
        run("path")
        return
      end
      local message = result.stderr:match("error: ([^\r\n]+)") or result.stderr:match("[^\r\n]+")
      done(readMatches(table.concat(output), heads, texts), message and "Regex: " .. message)
    end))
    g_jobs = { rg }
  end
  run("none")
end

local function stopJobs()
  for _, job in ipairs(g_jobs) do
    if not job:is_closing() then
      job:kill("sigterm")
    end
  end
  g_jobs = {}
end

-- The phrase without \c or \C at its end, and the number of the case mode
---@return { text: string, mode: integer }
local function readPhrase()
  local result
  local phrase = Utils.firstLine(g_bufs.input)
  result = { text = phrase, mode = g_caseMode }
  local text, flag = phrase:match("^(.*)\\([cC])$")
  -- In a regex, \\c is a backslash and a c
  if text and not (g_regex and #text:match("\\*$") % 2 == 1) then
    result = { text = text, mode = flag == "C" and 2 or 3 }
  end

  return result
end

-- Write fuzzy or regex, and the case rule, above the phrase
local function drawMode()
  local kind = g_regex and "regex" or "fuzzy"
  local title = (" Search phrase [%s, %s] "):format(kind, CASE_MODES[readPhrase().mode])
  vim.api.nvim_win_set_config(g_wins.input, { title = title })
end

local function search()
  g_searchId = g_searchId + 1
  local id = g_searchId
  stopJobs()
  g_searching = true

  local typed = readPhrase()
  local phrase, mode = typed.text, typed.mode
  drawMode()

  local scope = SCOPES[g_selected]
  local dir = scope.folder and scope.folder()
  g_place = findPlace(scope, dir)

  if phrase == "" then
    show({})
    return
  end
  if vim.fn.strchars(phrase) < MIN_LENGTH then
    show({}, "Type at least " .. MIN_LENGTH .. " characters")
    return
  end
  if vim.fn.executable("fzf") == 0 or vim.fn.executable("rg") == 0 then
    show({}, "rg or fzf is missing. Run setup-nvim.ps1 (Windows) or setup-nvim.sh (Linux), then restart")
    return
  end

  local ignoreCase = mode == 3 or mode == 1 and phrase == vim.fn.tolower(phrase)
  if scope.folder and not dir then
    show({}, "No " .. scope.name .. " found")
    return
  end

  -- Only a phrase with look-alike letters needs folded rows
  local folding = phrase:gsub(ARABIC, LETTER_CLASS) ~= phrase
  local originals = {}
  ---@param rows string
  ---@return string
  local function prepare(rows)
    local result = folding and foldRows(rows, originals) or rows

    return result
  end

  vim.defer_fn(function()
    if id ~= g_searchId then
      return
    end
    if g_regex then
      ---@param rows string?
      local function start(rows)
        if id ~= g_searchId then
          return
        end
        g_savedRows[g_selected] = rows
        startRegex(phrase, mode, dir, rows, function(results, message)
          show(results, message or "Nothing found", dir)
        end)
      end
      if g_savedRows[g_selected] then
        start(g_savedRows[g_selected])
        return
      end
      if scope.names then
        g_jobs = { listNames(dir, start) }
        return
      end
      start(not dir and readBuffers(scope.buffers()) or nil)
      return
    end
    local fzf = startFzf(fold(phrase), ignoreCase, function(rows, message)
      if id ~= g_searchId then
        return
      end
      stopJobs()
      show(rank(rows, phrase, ignoreCase, originals), message or "Nothing found", dir)
    end)
    g_jobs = { fzf }
    ---@param rows string
    local function send(rows)
      if g_jobs[1] ~= fzf then
        return   -- a newer search has started
      end
      g_savedRows[g_selected] = rows
      fzf:write(prepare(rows))
      fzf:write(nil)
    end
    if g_savedRows[g_selected] then
      send(g_savedRows[g_selected])
    elseif scope.names then
      g_jobs[2] = listNames(dir, send)
    elseif dir then
      g_jobs[2] = startRg(dir, phrase, ignoreCase, fzf, prepare)
    else
      send(readBuffers(scope.buffers()))
    end
  end, DELAY)
end

local function changeCase()
  g_caseMode = g_caseMode % #CASE_MODES + 1
  search()
end

local function changeRegex()
  g_regex = not g_regex
  search()
end

---@param number integer
local function selectScope(number)
  if not SCOPES[number] then
    return
  end
  g_selected = number
  drawScopes()
  search()
end

-- Move the selected result up or down
---@param step integer
local function move(step)
  Utils.moveCursor(g_wins.results, step)
end

-- Close the windows, but keep the phrase and the results for the next time
local function hide()
  if not g_wins then
    return
  end
  local old = g_wins
  g_wins = nil
  g_searchId = g_searchId + 1   -- ignore a search that is still running
  stopJobs()
  g_savedRows = {}
  if vim.api.nvim_win_is_valid(old.results) then
    g_resultLine = vim.api.nvim_win_get_cursor(old.results)[1]
  end
  Utils.closeWindows(old, g_context.win)
end

-- Close the search and forget everything
local function close()
  hide()
  for _, buf in pairs(g_bufs or {}) do
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end
  g_bufs, g_items = nil, {}
end

-- :q! in one part closes everything. Going to another window only hides the search.
local function afterLeave()
  if not g_wins then
    return
  end
  local win = vim.api.nvim_get_current_win()
  if not (vim.api.nvim_win_is_valid(g_wins.input) and vim.api.nvim_win_is_valid(g_wins.results)) then
    close()
  elseif win ~= g_wins.input and win ~= g_wins.results then
    hide()
  end
end

local function openResult()
  local item = g_items[vim.api.nvim_win_get_cursor(g_wins.results)[1]]
  if not item then
    return
  end
  if item.path and vim.fn.isdirectory(item.path) == 1 then
    hide()
    require("tree_file").open(item.path)
    return
  end
  local buf = item.buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    if item.path == "" then
      vim.notify("This buffer is closed")
      return
    end
    buf = vim.fn.bufadd(item.path)
  end
  if not vim.api.nvim_buf_is_loaded(buf) then
    vim.bo[buf].buflisted = true
  end
  hide()
  Utils.showBuffer(0, buf)
  if item.line then
    vim.fn.cursor(item.line, item.col)
  end
  vim.cmd("normal! zvzz")
end

-- Create the text of the three parts, with their keys
local function createParts()
  g_bufs, g_items, g_selected, g_resultLine = {}, {}, 1, 1
  for _, name in ipairs({ "scopes", "input", "results" }) do
    g_bufs[name] = vim.api.nvim_create_buf(false, true)
  end
  local input, results = g_bufs.input, g_bufs.results

  require("keymaps").search(input, results, #SCOPES, {
    selectScope = selectScope,
    nextScope = function(step) selectScope((g_selected - 1 + step) % #SCOPES + 1) end,
    changeCase = changeCase,
    changeRegex = changeRegex,
    openResult = openResult,
    move = move,
    movePage = function(step) move(step * vim.api.nvim_win_get_height(g_wins.results)) end,
    goToResults = function() vim.api.nvim_set_current_win(g_wins.results) end,
    goToInput = function() Utils.typeIn(g_wins.input) end,
  })
  Utils.stopInsertIn(results)

  local lastPhrase = ""
  Utils.onFilterChange(input, function()
    vim.bo[input].modified = false   -- so :ReloadNeovim sees no unsaved changes
    -- Leaving insert mode also gets here: don't search again for the same phrase
    local phrase = Utils.firstLine(input)
    if phrase ~= lastPhrase then
      lastPhrase = phrase
      search()
    end
  end)
  for _, buf in ipairs({ input, results }) do
    vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, callback = function() vim.schedule(afterLeave) end })
  end
end

-- Open the windows of the three parts, with the cursor in the search phrase
local function openParts()
  -- 7 lines go to the scopes, the input and the borders
  local height = math.max(1, math.floor(vim.o.lines * SIZE_PART) - 7)
  local row = math.max(0, math.floor((vim.o.lines - height - 7) / 2) - 1)
  local place = Utils.centerColumns(SIZE_PART)
  g_wins = {}
  g_wins.scopes = Utils.openFloat(g_bufs.scopes, false, vim.tbl_extend("error", place, {
    row = row,
    height = 3,
    border = Utils.BORDER_TOP,
    title = " Tab: scope | Alt-c: case | Alt-r: regex | Enter: open | Esc: results (j k gg G :45) | i: type | :q!: close ",
    focusable = false,
  }))
  g_wins.results = Utils.openFloat(g_bufs.results, false, vim.tbl_extend("error", place,
    { row = row + 6, height = height, border = Utils.BORDER_BOTTOM, title = " Results " }))
  g_wins.input = Utils.openFloat(g_bufs.input, true, vim.tbl_extend("error", place,
    { row = row + 4, height = 1, border = Utils.BORDER_MIDDLE, title = " Search phrase " }))
  vim.wo[g_wins.results][0].cursorline = true
end

-- Open the search, or show it again. When it is already visible, hide it.
local function open()
  if g_wins then
    hide()
    return
  end
  g_context = { win = require("code_window")(), buf = vim.api.nvim_get_current_buf(), dir = Utils.currentDir() }
  for _, buf in pairs(g_bufs or {}) do
    if not vim.api.nvim_buf_is_valid(buf) then
      close()   -- for example after :%bwipeout
      break
    end
  end
  local isNew = not g_bufs
  if isNew then
    createParts()
  end
  openParts()

  if isNew or g_searching then
    drawScopes()
    search()   -- also shows the path, before anything is typed
  else
    drawTitle()
    drawMode()
    vim.wo[g_wins.results][0].number = #g_items > 0
    vim.api.nvim_win_set_cursor(g_wins.results, { g_resultLine, 0 })
  end
  if #g_items > 0 then
    vim.api.nvim_set_current_win(g_wins.results)   -- ready to pick the next result
  else
    vim.cmd("startinsert!")
  end
end

vim.api.nvim_create_user_command("Search", open, {})
