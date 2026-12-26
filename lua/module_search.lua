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

local context = {}   -- where the search was opened: win, buf and dir

-- Listed files, not terminals or folder views
local function opened_buffers()
  return vim.tbl_filter(function(buf)
    return vim.bo[buf].buflisted and vim.bo[buf].buftype == ""
  end, vim.api.nvim_list_bufs())
end

-- ==================== EDIT SETTINGS HERE ====================
local size = 0.9            -- part of the screen the window covers
local min_length = 2        -- shorter phrases are not searched
local max_results = 500
local rank_results = 5000   -- how many of fzf's best rows are sorted by closeness
local max_length = 300      -- cut longer result lines
local name_part = 0.4       -- file names get at most this part of the width
local delay = 50            -- ms to wait after typing before searching

-- To add a scope, add a line. "buffers" returns buffers, "folder" returns a folder.
-- "names = true" searches the names of files and folders, not their text.
local scopes = {
  { name = "current buffer",    buffers = function() return { context.buf } end },
  { name = "opened buffer",     buffers = opened_buffers },
  { name = "current directory", folder = function() return context.dir end },
  { name = "project",           folder = function() return require("my_projects").find_root(context.dir) end },
  { name = "file names",        names = true,
    folder = function() return require("my_projects").find_root(context.dir) or context.dir end },
}

-- Arabic and Persian letters and digits that look alike: each group matches as one letter
local look_alike = { "اأإآٱ", "یيىئ", "کك", "هةۀہھە", "وؤ",
  "۰٠", "۱١", "۲٢", "۳٣", "۴٤", "۵٥", "۶٦", "۷٧", "۸٨", "۹٩" }
-- ============================================================

local space = vim.api.nvim_create_namespace("module_search")
local bufs              -- the three parts: scopes, input, results. Kept while hidden.
local wins              -- their windows, only while the search is visible
local selected = 1      -- number of the selected scope
local case_modes = { "smart case", "match case", "ignore case" }
local case_mode = 1     -- kept until Neovim closes
local regex = false     -- fuzzy or regex, kept until Neovim closes
local searching = false -- true until the results of the last search are shown
local place = ""        -- full path of the searched file or folder
local items = {}        -- the results on screen: { buf or path, line, col }
local result_line = 1   -- the picked result, kept while hidden
local saved_rows = {}   -- rows of the buffer and name scopes, read once per opening
local search_id = 0     -- goes up with every search, so old ones can be ignored
local jobs = {}         -- the running rg and fzf processes

-- Draw the scopes in one row, with a box around the selected one
local function draw_scopes()
  local top, middle, bottom = "", "", ""
  for i, scope in ipairs(scopes) do
    local label = " " .. i .. " - " .. scope.name .. " "
    local line = ("─"):rep(#label)
    local blank = (" "):rep(#label + 2)
    local on = i == selected
    top = top .. (on and "┌" .. line .. "┐" or blank)
    middle = middle .. (on and "│" .. label .. "│" or " " .. label .. " ")
    bottom = bottom .. (on and "└" .. line .. "┘" or blank)
  end
  vim.api.nvim_buf_set_lines(bufs.scopes, 0, -1, false, { top, middle, bottom })
end

-- All letters above are 2 bytes long, so replacing one never moves the highlight positions
local arabic = "[\216-\219][\128-\191]"
local same, class = {}, {}   -- for each letter: the first of its group, and its group for rg
for _, group in ipairs(look_alike) do
  for char in group:gmatch(arabic) do
    same[char], class[char] = group:sub(1, 2), "[" .. group .. "]"
  end
end

local function fold(text)
  return (text:gsub(arabic, same))
end

-- fzf knows nothing about look-alike letters, so it gets folded text. Only the text of a
-- row changes, not its path. The real text is kept in originals, to show it in the results.
local function fold_rows(rows, originals)
  return (rows:gsub("([^\n]-\t%d+\t)([^\n]*)", function(head, text)
    local folded = fold(text)
    if folded ~= text then originals[head] = text end
    return head .. folded
  end))
end

-- Lower case for all languages: Lua's lower() only knows A to Z. A letter whose lower
-- case has another size in bytes stays as it is, so the highlight positions don't move.
local function lower(text)
  if not text:find("[\128-\255]") then return text:lower() end   -- fast way
  return (text:gsub("[%z\1-\127\194-\244][\128-\191]*", function(char)
    local small = vim.fn.tolower(char)
    return #small == #char and small or char
  end))
end

-- Find where the letters are closest together: a list of { first, last } bytes
local function find_matches(text, chars)
  local best, best_length = {}, math.huge
  local from = 1
  for _ = 1, 100 do   -- enough tries, also for very long lines
    -- Go forward to where a match ends
    local last = from - 1
    for _, char in ipairs(chars) do
      last = select(2, text:find(char, last + 1, true))
      if not last then return best, best_length end
    end
    -- Go back to its start, to get the shortest match with this end
    local matches, stop = {}, last
    for i = #chars, 1, -1 do
      local char = chars[i]
      while text:sub(last - #char + 1, last) ~= char do last = last - 1 end
      matches[i] = { last - #char + 1, last }
      last = last - #char
    end
    if stop - last < best_length then best, best_length = matches, stop - last end
    from = matches[1][1] + 1   -- look for a shorter match further on
  end
  return best, best_length
end

-- Turn rows from fzf into results, with the closest letters first.
-- A row is: path or buffer number, tab, line number, tab, text
local function rank(rows, phrase, ignore_case, originals)
  local chars = vim.fn.split(fold(ignore_case and lower(phrase) or phrase), [[\zs]])
  local results = {}
  for i, row in ipairs(rows) do
    local source, line, text = row:match("^(.-)\t(%d+)\t(.*)$")
    if source then
      text = originals[source .. "\t" .. line .. "\t"] or text
      local matches, length = find_matches(fold(ignore_case and lower(text) or text), chars)
      table.insert(results, { source = source, line = tonumber(line), text = text,
        matches = matches, length = length, order = i })
    end
  end
  table.sort(results, function(a, b)
    if a.length ~= b.length then return a.length < b.length end
    return a.order < b.order   -- equal: keep the order from fzf
  end)
  return vim.list_slice(results, 1, max_results)
end

-- Cut a long path at its start, because the end says more
local function shorten(path, width)
  local length = vim.fn.strchars(path)
  if length <= width then return path end
  return "…" .. vim.fn.strcharpart(path, length - width + 1)
end

-- What the selected scope searches: a full path, or the number of opened files
local function find_place(scope, dir)
  local path = dir
  if scope.buffers then
    local list = scope.buffers()
    if #list ~= 1 then return #list .. " opened files" end
    path = vim.api.nvim_buf_get_name(list[1])
    if path == "" then return "[No Name]" end
  end
  if not path then return "no " .. scope.name end
  return vim.fn.has("win32") == 1 and path:gsub("/", "\\") or path
end

-- Write the number of results and the searched path above the results
local function draw_title()
  local count = #items >= max_results and max_results .. "+" or #items
  local title = " Results: " .. count .. " in "
  local width = vim.api.nvim_win_get_width(wins.results) - #title - 1
  vim.api.nvim_win_set_config(wins.results, { title = title .. shorten(place, width) .. " " })
end

-- Show the results in columns, or a message when there are none
local function show(results, message, dir)
  items = {}
  searching = false
  local names, lines, marks = {}, {}, {}
  local name_width, line_width = 0, 0
  local max_width = math.floor(vim.api.nvim_win_get_width(wins.results) * name_part)
  local by_name = scopes[selected].names

  -- Collect the file names first, to know how wide the columns must be
  for i, result in ipairs(results) do
    local name = ""
    local first = result.matches[1]
    local item = { line = result.line, col = first and first[1] or 1 }
    if by_name then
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
      if selected ~= 1 then name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(item.buf), ":~:.") end
    end
    name = shorten(name, max_width)
    items[i], names[i] = item, name
    name_width = math.max(name_width, vim.fn.strdisplaywidth(name))
    line_width = math.max(line_width, #tostring(result.line))
  end

  for i, result in ipairs(results) do
    local number = tostring(result.line)
    local prefix = by_name and "" or (" "):rep(line_width - #number) .. number .. "  "
    if name_width > 0 then
      prefix = names[i] .. (" "):rep(name_width - vim.fn.strdisplaywidth(names[i])) .. "  " .. prefix
    end
    local indent = #result.text:match("^%s*")
    lines[i] = prefix .. result.text:sub(indent + 1, indent + max_length):gsub("[%z\r]", " ")
    for _, match in ipairs(result.matches) do
      table.insert(marks, { i, #prefix + match[1] - 1 - indent, #prefix + match[2] - indent })
    end
  end
  if #items == 0 then lines = { message or "" } end

  vim.bo[bufs.results].modifiable = true
  vim.api.nvim_buf_set_lines(bufs.results, 0, -1, false, lines)
  vim.bo[bufs.results].modifiable = false
  vim.bo[bufs.results].modified = false   -- so :ReloadNeovim sees no unsaved changes
  vim.wo[wins.results][0].number = #items > 0
  for _, mark in ipairs(marks) do
    local last = math.min(mark[3], #lines[mark[1]])
    if mark[2] >= 0 and mark[2] < last then
      vim.api.nvim_buf_set_extmark(bufs.results, space, mark[1] - 1, mark[2], { end_col = last, hl_group = "Search" })
    end
  end
  vim.api.nvim_win_set_cursor(wins.results, { 1, 0 })
  draw_title()
end

-- All lines of the buffers, as rows for fzf
local function read_buffers(list)
  local rows = {}
  for _, buf in ipairs(list) do
    local path = vim.api.nvim_buf_get_name(buf)
    local lines = {}
    if vim.api.nvim_buf_is_loaded(buf) then
      lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    elseif vim.fn.filereadable(path) == 1 then
      lines = vim.fn.readfile(path)
    end
    for i, line in ipairs(lines) do
      rows[#rows + 1] = buf .. "\t" .. i .. "\t" .. line
    end
  end
  return table.concat(rows, "\n")
end

-- fzf keeps the rows that match, best first. done gets the rows and an error message.
local function start_fzf(phrase, ignore_case, done)
  local output, count, finished = {}, 0, false
  local function finish(message)
    if finished then return end
    finished = true
    local rows = vim.split(table.concat(output), "\n", { trimempty = true })
    vim.schedule(function() done(vim.list_slice(rows, 1, rank_results), message) end)
  end
  -- "--nth 3.." compares only the text, not the path and line number
  return vim.system({ "fzf", "--filter=" .. phrase, "--no-extended", "--literal",
    ignore_case and "-i" or "+i", "--delimiter=\t", "--nth=3.." }, {
    stdin = true,
    env = { FZF_DEFAULT_OPTS = "", FZF_DEFAULT_OPTS_FILE = "" },   -- ignore personal fzf settings
    stdout = function(_, data)
      if finished or not data then return end
      table.insert(output, data)
      count = count + select(2, data:gsub("\n", ""))
      if count > rank_results then finish() end   -- enough: don't wait for the rest
    end,
  }, function(result)
    -- Exit code 1 means "nothing found"
    finish(result.code > 1 and vim.trim(result.stderr):gsub("\n.*", "") or nil)
  end)
end

-- Sort rows by path and line number
local function sort_rows(text)
  local rows = {}
  for row in text:gmatch("[^\n]+") do
    local path, line = row:match("^(.-)\t(%d+)\t")
    table.insert(rows, { path = path or "", line = tonumber(line) or 0, text = row })
  end
  table.sort(rows, function(a, b)
    if a.path ~= b.path then return a.path < b.path end
    return a.line < b.line
  end)
  return table.concat(vim.tbl_map(function(row) return row.text end, rows), "\n")
end

-- rg quickly finds lines that have the letters in the right order. They go to fzf sorted by
-- path, because fzf keeps that order for equal scores: so every search gives the same list.
local function start_rg(dir, phrase, ignore_case, fzf, prepare)
  local letters = {}
  for _, char in ipairs(vim.fn.split(phrase, [[\zs]])) do
    -- Write signs such as ( and * as codes, so they have no special meaning
    if char:find("^[%p%s]$") then char = ("\\x%02x"):format(char:byte()) end
    table.insert(letters, (char:gsub(arabic, class)))
  end
  local function run(sort, on_data, on_exit)
    return vim.system({ "rg", "--sort=" .. sort, "--no-config", "--no-messages", "--hidden", "--glob=!.git",
      "--no-require-git", "--color=never", "--no-heading", "--with-filename", "--line-number", "--path-separator=/",
      "--field-match-separator=\\t", "--max-columns=1000", "--max-columns-preview",   -- minified files
      ignore_case and "--ignore-case" or "--case-sensitive", "-e", table.concat(letters, ".*"), "." }, {
      cwd = dir,
      stderr = false,
      stdout = function(_, data) on_data(data) end,
    }, on_exit)
  end

  -- Fast way: rg reads files in parallel, in random order, and the few rows are sorted here
  local output, count, rg = {}, 0, nil
  rg = run("none", function(data)
    if not data or count > rank_results then return end
    table.insert(output, data)
    count = count + select(2, data:gsub("\n", ""))
    if count > rank_results then rg:kill("sigterm") end
  end, vim.schedule_wrap(function()
    if jobs[1] ~= fzf then return end   -- a newer search has started
    if count <= rank_results then
      fzf:write(prepare(sort_rows(table.concat(output))))
      fzf:write(nil)
      return
    end
    -- Too many rows to sort here: start again and let rg sort. That uses one thread.
    local rest = ""   -- the start of a line that is not complete yet
    jobs[2] = run("path", function(data)
      if fzf:is_closing() then return end
      if not data then   -- the end
        if rest ~= "" then fzf:write(prepare(rest)) end
        return fzf:write(nil)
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
  return rg
end

-- Rows with the name of every file that rg lists, and of the folders they are in
local function name_rows(text)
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
  return table.concat(rows, "\n")
end

local function list_names(dir, done)
  return vim.system({ "rg", "--files", "--no-config", "--no-messages", "--hidden", "--glob=!.git",
    "--no-require-git", "--path-separator=/", "." }, { cwd = dir, stderr = false },
    vim.schedule_wrap(function(result) done(name_rows(result.stdout or "")) end))
end

-- rg writes text that is not valid UTF-8 as base64
local function json_text(value)
  return value.text or vim.base64.decode(value.bytes)
end

-- Turn the JSON of rg into results. For searched rows, heads and texts hold their parts.
local function read_matches(output, heads, texts)
  local results = {}
  for json in output:gmatch("([^\n]*)\n") do   -- skips a last line that is not complete
    if vim.startswith(json, '{"type":"match"') then
      local data = vim.json.decode(json).data
      local number = data.line_number
      local result = { matches = {} }
      if heads then
        result.source, result.line, result.text = heads[number][1], heads[number][2], texts[number]
      else
        result.source, result.line = json_text(data.path), number
        -- With --json, rg on Windows ignores --path-separator
        if vim.fn.has("win32") == 1 then result.source = result.source:gsub("\\", "/") end
        result.text = json_text(data.lines):gsub("\r?\n$", "")
      end
      for i, match in ipairs(data.submatches) do
        result.matches[i] = { match.start + 1, match["end"] }
      end
      table.insert(results, result)
    end
  end
  if not heads then
    table.sort(results, function(a, b)
      if a.source ~= b.source then return a.source < b.source end
      return a.line < b.line
    end)
  end
  return vim.list_slice(results, 1, max_results)
end

-- Regex search, only with rg: in the files of dir, or in rows when they are given.
-- done gets the results and an error message.
local function start_regex(phrase, mode, dir, rows, done)
  -- Look-alike letters, but not in a range such as [ا-ی]
  local pattern = phrase:gsub("()(" .. arabic .. ")()", function(first, char, after)
    local in_brackets = phrase:sub(1, first - 1):find("%[[^%]]*$")
    local by_dash = phrase:sub(first - 1, first - 1) == "-" or phrase:sub(after, after) == "-"
    if not (in_brackets and by_dash) then return class[char] end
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
        table.insert(input, scopes[selected].names and text:gsub("/$", "") or text)
      end
    end
    vim.list_extend(command, { "--text", "-" })
  else
    vim.list_extend(command, { "--hidden", "--glob=!.git", "--no-require-git", "." })
  end

  -- rg writes at most 3 lines of JSON per match, so this is enough for max_results
  local limit = max_results * 3
  local id = search_id
  local function run(sort)
    local output, count, rg = {}, 0, nil
    rg = vim.system(vim.list_extend({ command[1], "--sort=" .. sort }, command, 2), {
      cwd = not rows and dir or nil,
      stdin = input and table.concat(input, "\n") .. "\n",
      stdout = function(_, data)
        if not data or count > limit then return end
        table.insert(output, data)
        count = count + select(2, data:gsub("\n", ""))
        if count > limit then rg:kill("sigterm") end
      end,
    }, vim.schedule_wrap(function(result)
      if id ~= search_id then return end
      -- Too many: files came in random order, so let rg sort, to get the same results every time
      if count > limit and sort == "none" and not rows then return run("path") end
      local message = result.stderr:match("error: ([^\r\n]+)") or result.stderr:match("[^\r\n]+")
      done(read_matches(table.concat(output), heads, texts), message and "Regex: " .. message)
    end))
    jobs = { rg }
  end
  run("none")
end

local function stop_jobs()
  for _, job in ipairs(jobs) do
    if not job:is_closing() then job:kill("sigterm") end
  end
  jobs = {}
end

-- The phrase without \c or \C at its end, and the number of the case mode
local function read_phrase()
  local phrase = vim.api.nvim_buf_get_lines(bufs.input, 0, 1, false)[1]
  local text, flag = phrase:match("^(.*)\\([cC])$")
  -- In a regex, \\c is a backslash and a c
  if text and not (regex and #text:match("\\*$") % 2 == 1) then return text, flag == "C" and 2 or 3 end
  return phrase, case_mode
end

-- Write fuzzy or regex, and the case rule, above the phrase
local function draw_mode()
  local _, mode = read_phrase()
  vim.api.nvim_win_set_config(wins.input, { title = " Search phrase [" .. (regex and "regex" or "fuzzy") .. ", " .. case_modes[mode] .. "] " })
end

local function search()
  search_id = search_id + 1
  local id = search_id
  stop_jobs()
  searching = true

  local phrase, mode = read_phrase()
  draw_mode()

  local scope = scopes[selected]
  local dir = scope.folder and scope.folder()
  place = find_place(scope, dir)

  if phrase == "" then return show({}) end
  if vim.fn.strchars(phrase) < min_length then
    return show({}, "Type at least " .. min_length .. " characters")
  end
  if vim.fn.executable("fzf") == 0 or vim.fn.executable("rg") == 0 then
    return show({}, "rg or fzf is missing. Run setup-nvim.ps1 (Windows) or setup-nvim.sh (Linux), then restart")
  end

  local ignore_case = mode == 3 or mode == 1 and phrase == vim.fn.tolower(phrase)
  if scope.folder and not dir then return show({}, "No " .. scope.name .. " found") end

  -- Only a phrase with look-alike letters needs folded rows
  local folding = phrase:gsub(arabic, class) ~= phrase
  local originals = {}
  local function prepare(rows)
    return folding and fold_rows(rows, originals) or rows
  end

  vim.defer_fn(function()
    if id ~= search_id then return end
    if regex then
      local function start(rows)
        if id ~= search_id then return end
        saved_rows[selected] = rows
        start_regex(phrase, mode, dir, rows, function(results, message)
          show(results, message or "Nothing found", dir)
        end)
      end
      if saved_rows[selected] then return start(saved_rows[selected]) end
      if scope.names then
        jobs = { list_names(dir, start) }
        return
      end
      return start(not dir and read_buffers(scope.buffers()) or nil)
    end
    local fzf = start_fzf(fold(phrase), ignore_case, function(rows, message)
      if id ~= search_id then return end
      stop_jobs()
      show(rank(rows, phrase, ignore_case, originals), message or "Nothing found", dir)
    end)
    jobs = { fzf }
    local function send(rows)
      if jobs[1] ~= fzf then return end   -- a newer search has started
      saved_rows[selected] = rows
      fzf:write(prepare(rows))
      fzf:write(nil)
    end
    if saved_rows[selected] then
      send(saved_rows[selected])
    elseif scope.names then
      jobs[2] = list_names(dir, send)
    elseif dir then
      jobs[2] = start_rg(dir, phrase, ignore_case, fzf, prepare)
    else
      send(read_buffers(scope.buffers()))
    end
  end, delay)
end

local function change_case()
  case_mode = case_mode % #case_modes + 1
  search()
end

local function change_regex()
  regex = not regex
  search()
end

local function select_scope(number)
  if not scopes[number] then return end
  selected = number
  draw_scopes()
  search()
end

-- Move the selected result up or down
local function move(step)
  local line = vim.api.nvim_win_get_cursor(wins.results)[1] + step
  line = math.max(1, math.min(line, vim.api.nvim_buf_line_count(bufs.results)))
  vim.api.nvim_win_set_cursor(wins.results, { line, 0 })
end

-- Close the windows, but keep the phrase and the results for the next time
local function hide()
  if not wins then return end
  local old = wins
  wins = nil
  search_id = search_id + 1   -- ignore a search that is still running
  stop_jobs()
  saved_rows = {}
  local win = vim.api.nvim_get_current_win()
  if (win == old.input or win == old.results) and vim.api.nvim_win_is_valid(context.win) then
    vim.api.nvim_set_current_win(context.win)
  end
  for _, part in pairs(old) do
    if vim.api.nvim_win_is_valid(part) then
      if part == old.results then result_line = vim.api.nvim_win_get_cursor(part)[1] end
      vim.api.nvim_win_close(part, true)
    end
  end
end

-- Close the search and forget everything
local function close()
  hide()
  for _, buf in pairs(bufs or {}) do
    if vim.api.nvim_buf_is_valid(buf) then vim.api.nvim_buf_delete(buf, { force = true }) end
  end
  bufs, items = nil, {}
end

-- :q! in one part closes everything. Going to another window only hides the search.
local function after_leave()
  if not wins then return end
  local win = vim.api.nvim_get_current_win()
  if not (vim.api.nvim_win_is_valid(wins.input) and vim.api.nvim_win_is_valid(wins.results)) then
    close()
  elseif win ~= wins.input and win ~= wins.results then
    hide()
  end
end

local function open_result()
  local item = items[vim.api.nvim_win_get_cursor(wins.results)[1]]
  if not item then return end
  if item.path and vim.fn.isdirectory(item.path) == 1 then
    hide()
    return require("tree_file").open(item.path)
  end
  local buf = item.buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    if item.path == "" then return vim.notify("This buffer is closed") end
    buf = vim.fn.bufadd(item.path)
  end
  if not vim.api.nvim_buf_is_loaded(buf) then vim.bo[buf].buflisted = true end
  hide()
  vim.cmd("normal! m'")   -- Ctrl-o goes back to this place
  vim.api.nvim_win_set_buf(0, buf)
  if item.line then vim.fn.cursor(item.line, item.col) end
  vim.cmd("normal! zvzz")
end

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
  return (vim.fs.normalize(dir))
end

-- Open the window of one part
local function open_part(name, row, height, border, title)
  local buf = bufs[name]
  local width = math.floor(vim.o.columns * size) - 2
  local win = vim.api.nvim_open_win(buf, name == "input", {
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
  wins[name] = win
end

-- Create the text of the three parts, with their keys
local function create_parts()
  bufs, items, selected, result_line = {}, {}, 1, 1
  for _, name in ipairs({ "scopes", "input", "results" }) do
    bufs[name] = vim.api.nvim_create_buf(false, true)
  end

  local buf = bufs.input
  local last_phrase = ""
  require("keymaps").search(bufs.input, bufs.results, #scopes, {
    select_scope = select_scope,
    next_scope = function(step) select_scope((selected - 1 + step) % #scopes + 1) end,
    change_case = change_case,
    change_regex = change_regex,
    open_result = open_result,
    move = move,
    move_page = function(step) move(step * vim.api.nvim_win_get_height(wins.results)) end,
    go_to_results = function() vim.api.nvim_set_current_win(wins.results) end,
    go_to_input = function()
      vim.api.nvim_set_current_win(wins.input)
      vim.cmd("startinsert!")   -- "!" types at the end of the phrase
    end,
  })
  -- Also after a mouse click: no insert mode in the results
  vim.api.nvim_create_autocmd("BufEnter", { buffer = bufs.results, callback = function() vim.cmd.stopinsert() end })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = buf,
    callback = function()
      -- Keep the phrase on one line, also after pasting several lines
      if vim.api.nvim_buf_line_count(buf) > 1 then
        vim.api.nvim_buf_set_lines(buf, 1, -1, false, {})
      end
      vim.bo[buf].modified = false   -- so :ReloadNeovim sees no unsaved changes
      -- Leaving insert mode also gets here: don't search again for the same phrase
      local phrase = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
      if phrase == last_phrase then return end
      last_phrase = phrase
      search()
    end,
  })
  for _, target in ipairs({ bufs.input, bufs.results }) do
    vim.api.nvim_create_autocmd("WinLeave", { buffer = target, callback = function() vim.schedule(after_leave) end })
  end
end

-- Open the search, or show it again. When it is already visible, hide it.
local function open()
  if wins then return hide() end
  context = { win = require("code_window")(), buf = vim.api.nvim_get_current_buf(), dir = current_dir() }
  for _, buf in pairs(bufs or {}) do
    if not vim.api.nvim_buf_is_valid(buf) then close() break end   -- for example after :%bwipeout
  end
  local is_new = not bufs
  if is_new then create_parts() end
  wins = {}

  -- 7 lines go to the scopes, the input and the borders
  local height = math.max(1, math.floor(vim.o.lines * size) - 7)
  local row = math.max(0, math.floor((vim.o.lines - height - 7) / 2) - 1)
  open_part("scopes", row, 3, { "┌", "─", "┐", "│", "", "", "", "│" },
    " Tab: scope | Alt-c: case | Alt-r: regex | Enter: open | Esc: results (j k gg G :45) | i: type | :q!: close ")
  open_part("results", row + 6, height, { "├", "─", "┤", "│", "┘", "─", "└", "│" }, " Results ")
  open_part("input", row + 4, 1, { "├", "─", "┤", "│", "", "", "", "│" }, " Search phrase ")
  vim.wo[wins.results][0].cursorline = true

  if is_new or searching then
    draw_scopes()
    search()   -- also shows the path, before anything is typed
  else
    draw_title()
    draw_mode()
    vim.wo[wins.results][0].number = #items > 0
    vim.api.nvim_win_set_cursor(wins.results, { result_line, 0 })
  end
  if #items > 0 then
    vim.api.nvim_set_current_win(wins.results)   -- ready to pick the next result
  else
    vim.cmd("startinsert!")
  end
end

vim.api.nvim_create_user_command("Search", open, {})
