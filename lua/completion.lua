-- Suggestions while typing, for every language server: opens the list at the first letter, and sorts and limits it.
-- Loaded by init.lua, which calls enable() when a language server attaches to a file.
--
-- Order of the list, for example after typing "p":
--   1. words that start with the typed text, in the same case:  page, private
--   2. words that start with it, in another case:               Page, Program
--   3. words that contain it:                                   Dispose, IsPrime
--   4. words that have its letters in the same order, the most similar first ("wln" finds WriteLine)
-- In groups 1 to 3 the shortest word is first.
--
-- Neovim's own completion shows the list and inserts the word. This module changes the answer of the server before
-- Neovim sees it. "fuzzy" and "nosort" in the completeopt option (init.lua) keep groups 3 and 4, and this order.

-- ==================== Settings ====================
local MAX_RESULTS = 100   -- the most suggestions in the list
local MAX_AGE = 2000      -- how long an answer of the server is used again while you type a word, in milliseconds

-- ==================== Code ====================
local METHOD = "textDocument/completion"
local WORD = "[%w_\128-\255]*$"   -- the word before the cursor; bytes from 128 are letters such as é

local Completion = {}

-- Place of each suggestion in the list. Weak keys: an entry goes away together with its suggestion.
local g_ranks = setmetatable({}, { __mode = "k" })
-- Last full answer of each server, by client id. It is used again while you type in the same word.
local g_answers = {}
-- Servers whose last answer was only a part of their list, by client id
local g_partial = {}
-- Clients whose request function is already changed
local g_changedClients = setmetatable({}, { __mode = "k" })
-- Word and cursor column of the open list, to notice Backspace. Nil after you close the list or accept a word.
---@type { place: string, column: integer }?
local g_openList
-- Number of the last request. An older answer is late: you typed on, or closed the list.
local g_requestNumber = 0

---@return string # The line up to the cursor
local function textBeforeCursor()
  local column = vim.api.nvim_win_get_cursor(0)[2]
  local result = vim.api.nvim_get_current_line():sub(1, column)

  return result
end

-- True when the cursor is after a letter of a word, or after another character that belongs to words in this kind of
-- file, such as the dash in CSS
---@return boolean
local function isInWord()
  local result = vim.fn.match(textBeforeCursor(), [[\k$]]) >= 0

  return result
end

-- A function that gives the typed text that an item replaces. A server can count more than the word, such as "@on".
---@param list table Answer of the server
---@param before string The line up to the cursor
---@param encoding string
---@return fun(item: table): string
local function typedTextReader(list, before, encoding)
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local word = before:match(WORD)
  local defaultRange = list.itemDefaults and list.itemDefaults.editRange
  local texts = {}   -- by start column, because most items have the same one

  local function result(item)
    local text = word
    local range = item.textEdit or defaultRange
    range = range and (range.range or range.insert or range)
    local start = range and range.start
    if start and start.line == row then
      local column = start.character
      texts[column] = texts[column] or before:sub(vim.str_byteindex(before, encoding, column, false) + 1)
      text = texts[column]
    end

    return text
  end

  return result
end

-- Group of the name in the order of the list, or nil when only a fuzzy search can tell if it fits
---@param name string
---@param typed string
---@param typedLower string
---@return integer?
local function groupOf(name, typed, typedLower)
  local result
  local at = name:lower():find(typedLower, 1, true)
  if name:sub(1, #typed) == typed then
    result = 1
  elseif at == 1 then
    result = 2
  elseif at then
    result = 3
  else
    result = nil
  end

  return result
end

-- Fuzzy scores of the names that fit the typed text
---@param names table<string, string[]> Names, by typed text
---@return table<string, table<string, number>>
local function fuzzyScores(names)
  local result = {}
  for typed, list in pairs(names) do
    local found = vim.fn.matchfuzzypos(list, typed)
    result[typed] = {}
    for i, name in ipairs(found[1]) do
      result[typed][name] = found[3][i]
    end
  end

  return result
end

---@param a table
---@param b table
---@return boolean
local function isBetter(a, b)
  local result
  if a.group ~= b.group then
    result = a.group < b.group
  elseif a.score ~= b.score then
    result = a.score > b.score
  elseif a.length ~= b.length then
    result = a.length < b.length
  elseif a.order ~= b.order then
    result = a.order < b.order
  else
    result = a.index < b.index
  end

  return result
end

-- The best items for the typed text, in the order of the list
---@param list table Answer of the server
---@param before string The line up to the cursor
---@param encoding string
---@return table[]
local function bestItems(list, before, encoding)
  local result = {}
  local typedText = typedTextReader(list, before, encoding)
  local entries, fuzzyNames = {}, {}
  for i, item in ipairs(list.items) do
    local typed = typedText(item)
    local hasFilter = item.filterText and item.filterText ~= ""
    local name = hasFilter and item.filterText or item.label:match("^[^(]+") or item.label   -- without "(arguments)"
    local entry = { item = item, index = i, name = name, typed = typed, score = 0, length = #name, order = name }
    if typed:find("[%w\128-\255]") then
      entry.group = groupOf(name, typed, typed:lower())
      if not entry.group then
        fuzzyNames[typed] = fuzzyNames[typed] or {}
        table.insert(fuzzyNames[typed], name)
      end
    else   -- nothing typed yet, such as after a dot: keep the order of the server
      entry.group, entry.length = 1, 0
      entry.order = item.sortText and item.sortText ~= "" and item.sortText or item.label
    end
    entries[i] = entry
  end

  local scores = fuzzyScores(fuzzyNames)
  local fitting = {}
  for _, entry in ipairs(entries) do
    if not entry.group then
      entry.score = scores[entry.typed][entry.name]
      entry.group = entry.score and 4
    end
    if entry.group then
      table.insert(fitting, entry)
    end
  end
  table.sort(fitting, isBetter)
  for i = 1, math.min(#fitting, MAX_RESULTS) do
    result[i] = fitting[i].item
    g_ranks[fitting[i].item] = i
  end

  return result
end

-- The answer for Neovim. "isIncomplete" makes it ask again after each letter, so the list is always sorted and
-- limited for what is typed now.
---@param list table Answer of the server
---@param encoding string
---@return table
local function shortAnswer(list, encoding)
  local result = {
    isIncomplete = true,
    items = bestItems(list, textBeforeCursor(), encoding),
    itemDefaults = list.itemDefaults,
    applyKind = list.applyKind,
  }

  return result
end

-- Where the word at the cursor starts. Two requests with the same place can use the same answer.
---@param buf integer
---@return string
local function placeOfWord(buf)
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local beforeWord = textBeforeCursor():gsub(WORD, "")
  local result = table.concat({ buf, row, beforeWord }, "\n")

  return result
end

local function rememberOpenList()
  g_openList = { place = placeOfWord(vim.api.nvim_get_current_buf()), column = vim.api.nvim_win_get_cursor(0)[2] }
end

-- The short answer from the last full one, or nil when the server must be asked again: for another word, for an old
-- answer, or when nothing in it fits. A server that is still loading the project answers without the components, and
-- that answer must not hide them for the rest of the word.
---@param client vim.lsp.Client
---@param place string
---@return table?
local function answerAgain(client, place)
  local result
  local answer = g_answers[client.id]
  if answer and answer.place == place and vim.uv.now() - answer.time <= MAX_AGE then
    local short = shortAnswer(answer.list, client.offset_encoding)
    result = #short.items > 0 and short or nil
  else
    result = nil
  end

  return result
end

-- Sort and limit the answers of the server
---@param client vim.lsp.Client
local function changeAnswers(client)
  local request = client.request

  -- Keeps the answer, and gives Neovim the short one. Leaves out a late answer, which would open a closed list again.
  -- An answer to a character such as a space can be a special, short list, so it is not kept for the next letters.
  local function shortHandler(handler, buf, place, canKeep)
    g_requestNumber = g_requestNumber + 1
    local number = g_requestNumber

    local function result(err, list, ...)
      if number ~= g_requestNumber then
        return
      end
      g_answers[client.id] = nil
      local isUsable = not err and type(list) == "table" and vim.api.nvim_get_current_buf() == buf
      if isUsable then
        local full = list.items and list or { items = list }
        if type(full.items) == "table" then
          g_partial[client.id] = full.isIncomplete
          if canKeep and not full.isIncomplete then
            g_answers[client.id] = { place = place, list = full, time = vim.uv.now() }
          end
          list = shortAnswer(full, client.offset_encoding)
          rememberOpenList()
        end
      end
      handler(err, list, ...)
    end

    return result
  end

  ---@diagnostic disable-next-line: duplicate-set-field
  client.request = function(self, method, params, handler, buf)
    local success, requestId
    if method ~= METHOD or not handler or buf ~= vim.api.nvim_get_current_buf() then
      success, requestId = request(self, method, params, handler, buf)
    else
      local kinds = vim.lsp.protocol.CompletionTriggerKind
      local kind = params.context and params.context.triggerKind
      local place = placeOfWord(buf)
      local answer = kind ~= kinds.TriggerCharacter and answerAgain(client, place)
      if kind == kinds.TriggerForIncompleteCompletions and not isInWord() then
        success = true
        handler(nil, { isIncomplete = false, items = {} })   -- the word has ended, such as after a space
      elseif answer then
        success = true
        rememberOpenList()
        handler(nil, answer)
      else
        if kind == kinds.TriggerForIncompleteCompletions and not g_partial[client.id] then
          params.context = { triggerKind = kinds.Invoked }   -- only we called the list incomplete, not the server
        end
        local canKeep = kind ~= kinds.TriggerCharacter
        success, requestId = request(self, method, params, shortHandler(handler, buf, place, canKeep), buf)
      end
    end

    return success, requestId
  end
end

-- Open the list when a word starts. Neovim itself does this only after characters such as a dot.
local function openAtWord()
  local word = textBeforeCursor():match(WORD)
  local isTyping = vim.api.nvim_get_mode().mode:sub(1, 1) == "i"
  if isTyping and word:find("^[^%d]") and vim.fn.pumvisible() == 0 then
    vim.lsp.completion.get()
  end
end

-- After Backspace, look again for the shorter word. Neovim closes the list when you delete a letter.
local function updateAfterBackspace()
  local column = vim.api.nvim_win_get_cursor(0)[2]
  if g_openList and column < g_openList.column then
    local isSameWord = g_openList.place == placeOfWord(vim.api.nvim_get_current_buf())
    g_openList = nil
    if isSameWord and isInWord() then
      vim.lsp.completion.get()
    end
  end
end

-- The list closed: Backspace opens it again only when it closed by itself
local function forgetOpenList()
  if vim.v.event.reason == "accept" or vim.v.event.reason == "cancel" then
    g_openList = nil
    g_requestNumber = g_requestNumber + 1
  end
end

-- Neovim sorts the suggestions of all servers together with this
---@param a table
---@param b table
---@return boolean
local function isEarlier(a, b)
  local itemA = vim.tbl_get(a, "user_data", "nvim", "lsp", "completion_item")
  local itemB = vim.tbl_get(b, "user_data", "nvim", "lsp", "completion_item")
  local result = (g_ranks[itemA] or math.huge) < (g_ranks[itemB] or math.huge)

  return result
end

-- Some suggestions ask for a new list after you accept them, such as the values of a CSS property.
-- The name comes from VS Code.
vim.lsp.commands["editor.action.triggerSuggest"] = function()
  vim.schedule(function()
    if vim.api.nvim_get_mode().mode:sub(1, 1) == "i" then
      vim.lsp.completion.get()
    end
  end)
end

---@param client vim.lsp.Client
---@param buf integer
function Completion.enable(client, buf)
  if not g_changedClients[client] then
    g_changedClients[client] = true
    changeAnswers(client)
  end
  vim.lsp.completion.enable(true, client.id, buf, { autotrigger = true, cmp = isEarlier })

  local group = vim.api.nvim_create_augroup("completion_" .. buf, { clear = true })
  vim.api.nvim_create_autocmd("InsertCharPre", {
    group = group,
    buffer = buf,
    callback = function()
      if vim.v.char:find("^[%w_\128-\255]") and vim.fn.pumvisible() == 0 then
        vim.schedule(openAtWord)   -- the letter is not in the line yet
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "TextChangedI", "TextChangedP" }, {
    group = group,
    buffer = buf,
    callback = updateAfterBackspace,
  })
  vim.api.nvim_create_autocmd("CompleteDone", { group = group, buffer = buf, callback = forgetOpenList })
  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    buffer = buf,
    callback = function()
      g_answers = {}
      g_openList = nil
    end,
  })
end

return Completion
