" Name:         quiet_custom
" Description:  Neovim's "quiet" colorscheme with all colors in a palette at the top.
" Based on:     quiet.vim by Maxence Weynans (https://github.com/vim/colorschemes)
" License:      Vim License (see `:help license`)

" ============================ EDIT COLORS HERE ============================
" Each entry is [GUI hex color, 256-color terminal number].
" The hex color is used when 'termguicolors' is on, the number when it is off.

" Used when &background is 'dark'
let s:dark = {}
let s:dark.fg           = ['#dadada', 253]  " main text
let s:dark.bg           = ['#000000',  16]  " background
let s:dark.flow         = ['#5f87ff',  69]  " if / else / for / while / return ... and their brackets
let s:dark.muted        = ['#707070', 242]  " dim text: folds, ~ lines, separators
let s:dark.line_nr      = ['#585858', 240]  " line numbers
let s:dark.color_column = ['#1c1c1c', 234]  " colorcolumn background
let s:dark.cursor_line  = ['#1e3a5c',  17]  " cursor line / column background
let s:dark.bar_bg       = ['#a8a8a8', 248]  " popup menu background
let s:dark.menu_match   = ['#d7005f', 161]  " matched text in popup menu
let s:dark.menu_sbar    = ['#585858', 240]  " popup menu scrollbar track
let s:dark.title_bg     = ['#4c4c4c', 237]  " title bar
let s:dark.title_nc_bg  = ['#3c3c3c', 236]  " title bar, inactive
let s:dark.search       = ['#00afff',  39]  " search matches
let s:dark.cur_search   = ['#ff5fff', 207]  " match under cursor
let s:dark.list_line    = ['#803080',  90]  " selected line in the error list (quickfix)
let s:dark.warning      = ['#ffaf00', 214]  " "warning" in the error list
let s:dark.info         = ['#00afff',  39]  " "info" in the error list
let s:dark.note         = ['#5faf87',  72]  " "note" (hint) in the error list
let s:dark.select       = ['#ffaf00', 214]  " visual selection, incremental search
let s:dark.match_paren  = ['#ff00af', 199]  " matching bracket
let s:dark.todo         = ['#00ffaf',  49]  " TODO / FIXME
let s:dark.error        = ['#ff005f', 197]  " errors
let s:dark.cursor_im    = ['#afff00', 154]  " cursor in IME mode
let s:dark.diff_add     = ['#00af00',  34]  " diff: added
let s:dark.diff_change  = ['#87afd7', 110]  " diff: changed line
let s:dark.diff_delete  = ['#d75f5f', 167]  " diff: deleted
let s:dark.diff_text    = ['#d787d7', 176]  " diff: changed text
let s:dark.spell_bad    = ['#d7005f', 161]  " misspelled
let s:dark.spell_cap    = ['#0087d7',  32]  " missing capital
let s:dark.spell_local  = ['#d787d7', 176]  " wrong region
let s:dark.spell_rare   = ['#00afaf',  37]  " rare word

" Used when &background is 'light'
let s:light = {}
let s:light.fg           = ['#000000',  16]  " main text
let s:light.bg           = ['#d7d7d7', 188]  " background
let s:light.flow         = ['#005fd7',  26]  " if / else / for / while / return ... and their brackets
let s:light.muted        = ['#626262', 241]  " dim text: folds, ~ lines, separators
let s:light.line_nr      = ['#a8a8a8', 248]  " line numbers
let s:light.color_column = ['#e4e4e4', 254]  " colorcolumn background
let s:light.cursor_line  = ['#afd7ff', 153]  " cursor line / column background
let s:light.bar_bg       = ['#a8a8a8', 248]  " popup menu, inactive status / tab line background
let s:light.bar_fg       = ['#eeeeee', 255]  " active status / tab line text
let s:light.menu_match   = ['#d70000', 160]  " matched text in popup menu
let s:light.menu_sbar    = ['#e4e4e4', 254]  " popup menu scrollbar track
let s:light.title_bg     = ['#ececec', 255]  " title bar
let s:light.title_nc_bg  = ['#e7e7e7', 255]  " title bar, inactive
let s:light.search       = ['#00afff',  39]  " search matches
let s:light.cur_search   = ['#ff5fff', 207]  " match under cursor
let s:light.list_line    = ['#d787d7', 176]  " selected line in the error list (quickfix)
let s:light.warning      = ['#ffaf00', 214]  " "warning" in the error list
let s:light.info         = ['#5fafff',  75]  " "info" in the error list
let s:light.note         = ['#5faf87',  72]  " "note" (hint) in the error list
let s:light.select       = ['#ffaf00', 214]  " visual selection, incremental search
let s:light.match_paren  = ['#ff00af', 199]  " matching bracket
let s:light.todo         = ['#00ffaf',  49]  " TODO / FIXME
let s:light.error        = ['#ff005f', 197]  " errors
let s:light.cursor_im    = ['#afff00', 154]  " cursor in IME mode
let s:light.diff_add     = ['#87d787', 114]  " diff: added
let s:light.diff_change  = ['#afafd7', 146]  " diff: changed line
let s:light.diff_delete  = ['#d78787', 174]  " diff: deleted
let s:light.diff_text    = ['#d787d7', 176]  " diff: changed text
let s:light.spell_bad    = ['#af0000', 124]  " misspelled
let s:light.spell_cap    = ['#005faf',  25]  " missing capital
let s:light.spell_local  = ['#870087',  90]  " wrong region
let s:light.spell_rare   = ['#008787',  30]  " rare word

" Colors of :terminal, in order: black red green yellow blue magenta cyan white,
" then the bright version of each.
let s:term_dark = [
      \ '#000000', '#d7005f', '#00af5f', '#d78700', '#0087d7', '#d787d7', '#00afaf', '#dadada',
      \ '#707070', '#ff005f', '#00d75f', '#ffaf00', '#5fafff', '#ff87ff', '#00d7d7', '#ffffff']
let s:term_light = [
      \ '#000000', '#af0000', '#005f00', '#af5f00', '#005faf', '#870087', '#008787', '#d7d7d7',
      \ '#626262', '#d70000', '#008700', '#d78700', '#0087d7', '#af00af', '#00afaf', '#ffffff']
" ============================== END OF COLORS ==============================

source $VIMRUNTIME/colors/vim.lua " Nvim: revert to Vim default color scheme
let g:colors_name = 'quiet_custom'

let s:t_Co = &t_Co
let s:tgc = has('termguicolors') && &termguicolors
let s:c = &background == 'dark' ? s:dark : s:light

" s:Hi(group, fg, bg, style [, underline color])
function! s:Hi(group, fg, bg, style, ...) abort
  let l:none = ['NONE', 'NONE']
  let l:fg = type(a:fg) == v:t_list ? a:fg : l:none
  let l:bg = type(a:bg) == v:t_list ? a:bg : l:none
  let l:sp = a:0 ? a:1 : l:none
  execute 'hi' a:group
        \ 'guifg=' .. l:fg[0] 'guibg=' .. l:bg[0] 'guisp=' .. l:sp[0] 'gui=' .. a:style
        \ 'ctermfg=' .. l:fg[1] 'ctermbg=' .. l:bg[1]
        \ 'cterm=' .. substitute(a:style, 'undercurl', 'underline', '')
endfunction

" ---------------------------- Control flow ----------------------------
" Keywords that change code flow, plus the ( ) and { } that belong to them.
call s:Hi('ControlFlow', s:c.flow, 'NONE', 'NONE')
if !s:tgc && s:t_Co < 256
  hi ControlFlow ctermfg=blue
endif
hi! link @keyword.conditional ControlFlow
hi! link @keyword.repeat ControlFlow
hi! link @keyword.return ControlFlow
hi! link @keyword.exception ControlFlow

" Highlight groups cannot tell an if's brackets from any others, so this
" scans the code. It only shows while ControlFlow is defined (this theme).
lua << LUA
local FILE_TYPES = { cs = true, c = true, cpp = true, java = true }
local MAX_BYTES = 1024 * 1024 -- skip huge files
local NAMESPACE = vim.api.nvim_create_namespace("control_flow")

-- What may follow each keyword: p = "(", b = "{"
local KEYWORDS = {
  ["if"] = "pb", ["for"] = "pb", ["foreach"] = "pb", ["while"] = "pb",
  ["switch"] = "pb", ["catch"] = "pb", ["try"] = "pb",
  ["else"] = "b", ["do"] = "b", ["finally"] = "b",
  ["case"] = "", ["break"] = "", ["continue"] = "", ["return"] = "",
  ["goto"] = "", ["throw"] = "",
}
local ONLY = { foreach = "cs", finally = "cs java", ["goto"] = "cs c cpp" }
local NOT_C = { try = true, catch = true, throw = true }

-- Call "mark" with the start and end of each keyword and bracket to color, in increasing order
---@param text string
---@param fileType string
---@param mark fun(first: integer, last: integer)
local function scan(text, fileType, mark)
  local length = #text
  local stack = {}
  local pending -- brackets the last keyword is still waiting for
  local previous = "" -- previous token
  local skipString

  -- Return the position after a string; p is after the opening quote
  ---@param p integer
  ---@param quote string
  ---@return integer
  local function skipQuoted(p, quote)
    local result

    while not result do
      local char = text:sub(p, p)
      if char == "\\" then
        p = p + 2
      elseif char == quote then
        result = p + 1
      elseif char == "\n" or p > length then
        result = p
      else
        p = p + 1
      end
    end

    return result
  end

  -- Skip the code inside an interpolated string's { }; p is after the "{"
  ---@param p integer
  ---@return integer
  local function skipHole(p)
    local result
    local depth = 1

    while not result do
      local after = skipString(p)
      local char = text:sub(p, p)
      if p > length then
        result = p
      elseif after then
        p = after
      elseif char == "}" and depth == 1 then
        result = p + 1
      else
        if char == "{" then
          depth = depth + 1
        elseif char == "}" then
          depth = depth - 1
        end
        p = p + 1
      end
    end

    return result
  end

  -- Skip a string between three or more quotes; p is after the opening quotes
  ---@param p integer
  ---@param quotes string
  ---@return integer
  local function skipRaw(p, quotes)
    local result

    while not result do
      local first, last = text:find(quotes, p, true)
      if not first then
        result = length + 1
      elseif fileType == "java" and text:sub(first - 1, first - 1) == "\\" then
        p = first + 1
      else
        result = text:match('^"*()', last + 1)
      end
    end

    return result
  end

  -- Skip a C# string that starts with @ or $; p is after the opening quote
  ---@param p integer
  ---@param isVerbatim boolean
  ---@param isInterpolated boolean
  ---@return integer
  local function skipPrefixed(p, isVerbatim, isInterpolated)
    local result

    while not result do
      local char, two = text:sub(p, p), text:sub(p, p + 1)
      if p > length then
        result = p
      elseif isVerbatim and two == '""' then
        p = p + 2
      elseif not isVerbatim and char == "\\" then
        p = p + 2
      elseif char == '"' then
        result = p + 1
      elseif char == "\n" and not isVerbatim then
        result = p
      elseif isInterpolated and two == "{{" then
        p = p + 2
      elseif isInterpolated and char == "{" then
        p = skipHole(p + 1)
      else
        p = p + 1
      end
    end

    return result
  end

  -- If a string or char starts at p, return the position after it
  ---@param p integer
  ---@return integer?
  function skipString(p)
    local result
    local delimiter, rawStart
    if fileType == "cpp" then
      delimiter, rawStart = text:match('^R"([^%s()\\]*)%(()', p)
    end

    if text:sub(p, p) == "'" then
      result = skipQuoted(p + 1, "'")
    elseif delimiter then
      local _, last = text:find(")" .. delimiter .. '"', rawStart, true)
      result = (last or length) + 1
    else
      local prefix, quotes, start = text:match('^([$@]*)("+)()', p)
      if quotes and (prefix == "" or fileType == "cs") then
        local isVerbatim = prefix:find("@", 1, true) ~= nil
        local isInterpolated = prefix:find("$", 1, true) ~= nil
        if #quotes >= 3 and fileType == "java" then
          result = skipRaw(p + 3, '"""')
        elseif #quotes >= 3 and fileType == "cs" and not isVerbatim then
          result = skipRaw(start, quotes)
        elseif isVerbatim or isInterpolated then
          result = skipPrefixed(p + #prefix + 1, isVerbatim, isInterpolated)
        else
          result = skipQuoted(p + 1, '"')
        end
      end
    end

    return result
  end

  -- What may follow a word (see KEYWORDS), or nil when it is not a keyword here; p is after the word
  ---@param word string
  ---@param p integer
  ---@return string?
  local function followers(word, p)
    local result = KEYWORDS[word]

    if result and ONLY[word] and not (" " .. ONLY[word] .. " "):find(" " .. fileType .. " ", 1, true) then
      result = nil
    end
    if fileType == "c" and NOT_C[word] then
      result = nil
    end
    if fileType == "cs" and word == "when" then
      if pending and pending.catch then
        result = "p"
      elseif not text:find("^%s*[=;,.)]", p) then
        result = ""
      end
    elseif fileType == "cs" and word == "yield" then
      if text:find("^%s+return%f[^%w_]", p) or text:find("^%s+break%f[^%w_]", p) then
        result = ""
      end
    elseif word == "default" then
      if previous == "goto" or text:find("^%s*:[^:]", p) or (fileType == "java" and text:find("^%s*%->", p)) then
        result = ""
      end
    end
    if previous == "." then
      result = nil
    end

    return result
  end

  -- Mark a bracket that belongs to a keyword
  ---@param char string
  ---@param p integer
  local function readBracket(char, p)
    local following
    if char == "(" or char == "{" then
      local flow = pending and pending[char == "(" and "p" or "b"] and pending
      if flow then
        mark(p, p + 1)
      end
      stack[#stack + 1] = { char = char, flow = flow }
    elseif char == ")" then
      local top = stack[#stack]
      if top and top.char == "(" then
        stack[#stack] = nil
        if top.flow then
          mark(p, p + 1)
          following = { b = true, catch = top.flow.catch }
        end
      end
    elseif char == "}" then
      while #stack > 0 and stack[#stack].char ~= "{" do
        stack[#stack] = nil
      end
      local top = table.remove(stack)
      if top and top.flow then
        mark(p, p + 1)
      end
    end
    pending, previous = following, char
  end

  local pos = text:find("%S")
  while pos do
    local char, two = text:sub(pos, pos), text:sub(pos, pos + 1)
    local afterString = skipString(pos)

    if two == "//" then
      pos = text:find("\n", pos, true) or length + 1
    elseif two == "/*" then
      local _, last = text:find("*/", pos + 2, true)
      pos = (last or length) + 1
    elseif char == "#" and fileType ~= "java" then -- preprocessor line
      repeat
        local lineEnd = text:find("\n", pos, true) or length + 1
        local isContinued = fileType ~= "cs" and text:sub(lineEnd - 1, lineEnd - 1) == "\\"
        pos = lineEnd + 1
      until not isContinued or pos > length
    elseif afterString then
      pos, pending, previous = afterString, nil, "string"
    elseif char:find("%d") then
      pos = text:match(fileType == "cpp" and "^[%w_']+()" or "^[%w_]+()", pos)
      pending, previous = nil, "number"
    elseif char:find("[%a_@\128-\255]") then
      local word, after = text:match("^(@?[%w_\128-\255]*)()", pos)
      local takes = followers(word, after)
      if takes then
        mark(pos, after)
        pending = { p = takes:find("p"), b = takes:find("b"), catch = word == "catch" }
      elseif not (fileType == "cpp" and word == "constexpr") then -- if constexpr (
        pending = nil
      end
      pos, previous = after, word
    else
      readBracket(char, pos)
      pos = pos + 1
    end
    pos = text:find("%S", pos)
  end
end

-- Color the keywords and brackets of a buffer again
---@param buf integer
local function refresh(buf)
  if not vim.api.nvim_buf_is_loaded(buf) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, NAMESPACE, 0, -1)
  local fileType = vim.bo[buf].filetype
  if not FILE_TYPES[fileType] then
    return
  end
  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  if #text > MAX_BYTES then
    return
  end
  local row, lineStart = 0, 1
  local lineEnd = text:find("\n", 1, true)
  scan(text, fileType, function(first, last)
    while lineEnd and lineEnd < first do
      row, lineStart = row + 1, lineEnd + 1
      lineEnd = text:find("\n", lineStart, true)
    end
    vim.api.nvim_buf_set_extmark(buf, NAMESPACE, row, first - lineStart, {
      end_col = last - lineStart,
      hl_group = "ControlFlow",
      priority = 200, -- above language server colors (125)
      undo_restore = false,
    })
  end)
end

-- Survives re-running :colorscheme, so buffers are only attached once
local g_state = _G._control_flow or { attached = {}, queued = {} }
_G._control_flow = g_state
g_state.refresh = refresh

-- Refresh a buffer soon, and only once for several changes
---@param buf integer
local function queue(buf)
  if g_state.queued[buf] then
    return
  end
  g_state.queued[buf] = true
  vim.schedule(function()
    g_state.queued[buf] = nil
    g_state.refresh(buf)
  end)
end

-- Refresh a buffer now and after each change
---@param buf integer
local function attach(buf)
  if not vim.api.nvim_buf_is_loaded(buf) then
    return
  end
  if FILE_TYPES[vim.bo[buf].filetype] and not g_state.attached[buf] then
    g_state.attached[buf] = vim.api.nvim_buf_attach(buf, false, {
      on_lines = function() queue(buf) end,
      on_reload = function() queue(buf) end,
      on_detach = function() g_state.attached[buf] = nil end,
    })
  end
  queue(buf)
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("control_flow", { clear = true }),
  callback = function(ev) attach(ev.buf) end,
})
for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  attach(buf)
end
LUA

hi! link Added Normal
hi! link Boolean Constant
hi! link Changed Normal
hi! link Character Constant
hi! link Conditional ControlFlow
hi! link Debug Special
hi! link Define PreProc
hi! link Delimiter Special
hi! link Exception ControlFlow
hi! link Float Constant
hi! link Function Identifier
hi! link Include PreProc
hi! link Keyword Statement
hi! link Label ControlFlow
hi! link Macro PreProc
hi! link MessageWindow Pmenu
hi! link Number Constant
hi! link Operator Statement
hi! link PopupNotification Todo
hi! link PreCondit PreProc
hi! link Removed Normal
hi! link Repeat ControlFlow
hi! link SpecialChar Special
hi! link SpecialComment Special
hi! link StatusLineTerm StatusLine
hi! link StatusLineTermNC StatusLineNC
hi! link StorageClass Type
hi! link String Constant
hi! link Structure Type
hi! link Tag Special
hi! link Terminal Normal
hi! link Typedef Type
hi! link debugBreakpoint ModeMsg
hi! link debugPC CursorLine
hi! link lCursor Cursor

if &background == 'dark'
  let g:terminal_ansi_colors = s:term_dark
  " Nvim uses g:terminal_color_{0-15} instead
  for i in range(g:terminal_ansi_colors->len())
    let g:terminal_color_{i} = g:terminal_ansi_colors[i]
  endfor

  call s:Hi('Normal', s:c.fg, s:c.bg, 'NONE')
  call s:Hi('ColorColumn', 'NONE', s:c.color_column, 'NONE')
  call s:Hi('Comment', s:c.muted, 'NONE', 'bold')
  call s:Hi('Conceal', 'NONE', 'NONE', 'NONE')
  call s:Hi('Constant', s:c.fg, 'NONE', 'NONE')
  call s:Hi('CurSearch', s:c.cur_search, s:c.bg, 'reverse')
  call s:Hi('Cursor', 'NONE', 'NONE', 'reverse')
  call s:Hi('CursorColumn', 'NONE', s:c.cursor_line, 'NONE')
  call s:Hi('CursorIM', s:c.bg, s:c.cursor_im, 'NONE')
  call s:Hi('CursorLine', 'NONE', s:c.cursor_line, 'NONE')
  call s:Hi('CursorLineNr', s:c.fg, s:c.cursor_line, 'NONE')
  call s:Hi('DiffAdd', s:c.diff_add, s:c.bg, 'reverse')
  call s:Hi('DiffChange', s:c.diff_change, s:c.bg, 'reverse')
  call s:Hi('DiffDelete', s:c.diff_delete, s:c.bg, 'reverse')
  call s:Hi('DiffText', s:c.diff_text, s:c.bg, 'reverse')
  call s:Hi('Directory', s:c.fg, 'NONE', 'NONE')
  call s:Hi('EndOfBuffer', s:c.muted, 'NONE', 'NONE')
  call s:Hi('Error', s:c.error, s:c.bg, 'bold,reverse')
  call s:Hi('ErrorMsg', s:c.fg, s:c.bg, 'reverse')
  call s:Hi('FoldColumn', s:c.muted, 'NONE', 'NONE')
  call s:Hi('Folded', s:c.muted, s:c.bg, 'NONE')
  call s:Hi('Identifier', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Ignore', s:c.fg, 'NONE', 'NONE')
  call s:Hi('IncSearch', s:c.select, s:c.bg, 'reverse')
  call s:Hi('LineNr', s:c.line_nr, 'NONE', 'NONE')
  call s:Hi('MatchParen', s:c.match_paren, 'NONE', 'bold')
  call s:Hi('ModeMsg', s:c.fg, 'NONE', 'bold')
  call s:Hi('MoreMsg', s:c.fg, 'NONE', 'NONE')
  call s:Hi('NonText', s:c.muted, 'NONE', 'NONE')
  call s:Hi('Pmenu', s:c.bg, s:c.bar_bg, 'NONE')
  call s:Hi('PmenuExtra', s:c.bg, s:c.bar_bg, 'NONE')
  call s:Hi('PmenuExtraSel', s:c.bg, s:c.fg, 'NONE')
  call s:Hi('PmenuKind', s:c.bg, s:c.bar_bg, 'bold')
  call s:Hi('PmenuKindSel', s:c.bg, s:c.fg, 'bold')
  call s:Hi('PmenuMatch', s:c.menu_match, s:c.bar_bg, 'NONE')
  call s:Hi('PmenuMatchSel', s:c.menu_match, s:c.fg, 'bold')
  call s:Hi('PmenuSbar', s:c.muted, s:c.menu_sbar, 'NONE')
  call s:Hi('PmenuSel', s:c.bg, s:c.fg, 'NONE')
  call s:Hi('PmenuThumb', s:c.fg, s:c.fg, 'NONE')
  call s:Hi('PreProc', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Question', s:c.fg, 'NONE', 'NONE')
  call s:Hi('QuickFixLine', s:c.fg, s:c.list_line, 'NONE')
  call s:Hi('qfError', s:c.bg, s:c.error, 'bold')
  call s:Hi('qfWarning', s:c.bg, s:c.warning, 'bold')
  call s:Hi('qfInfo', s:c.bg, s:c.info, 'bold')
  call s:Hi('qfNote', s:c.bg, s:c.note, 'bold')
  call s:Hi('Search', s:c.search, s:c.bg, 'reverse')
  call s:Hi('SignColumn', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Special', s:c.fg, 'NONE', 'NONE')
  call s:Hi('SpecialKey', s:c.muted, 'NONE', 'bold')
  call s:Hi('SpellBad', s:c.spell_bad, 'NONE', 'undercurl', s:c.spell_bad)
  call s:Hi('SpellCap', s:c.spell_cap, 'NONE', 'undercurl', s:c.spell_cap)
  call s:Hi('SpellLocal', s:c.spell_local, 'NONE', 'undercurl', s:c.spell_local)
  call s:Hi('SpellRare', s:c.spell_rare, 'NONE', 'undercurl', s:c.spell_rare)
  call s:Hi('Statement', s:c.fg, 'NONE', 'NONE')
  call s:Hi('StatusLine', s:c.bg, s:c.fg, 'bold')
  call s:Hi('StatusLineNC', s:c.muted, s:c.bg, 'reverse')
  call s:Hi('TabLine', s:c.muted, s:c.bg, 'reverse')
  call s:Hi('TabLineFill', s:c.fg, 'NONE', 'NONE')
  call s:Hi('TabLineSel', s:c.bg, s:c.fg, 'bold')
  call s:Hi('Title', 'NONE', 'NONE', 'NONE')
  call s:Hi('TitleBar', s:c.fg, s:c.title_bg, 'NONE')
  call s:Hi('TitleBarNC', s:c.muted, s:c.title_nc_bg, 'NONE')
  call s:Hi('Todo', s:c.todo, 'NONE', 'bold,reverse')
  call s:Hi('ToolbarButton', s:c.fg, s:c.bg, 'bold')
  call s:Hi('ToolbarLine', 'NONE', s:c.bg, 'NONE')
  call s:Hi('Type', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Underlined', s:c.fg, 'NONE', 'underline')
  call s:Hi('VertSplit', s:c.muted, s:c.bg, 'NONE')
  call s:Hi('Visual', s:c.select, s:c.bg, 'reverse')
  call s:Hi('VisualNOS', 'NONE', s:c.cursor_line, 'NONE')
  call s:Hi('WarningMsg', s:c.fg, 'NONE', 'NONE')
  call s:Hi('WildMenu', s:c.search, s:c.bg, 'bold')

  if s:tgc || s:t_Co >= 256
    finish
  endif

  if s:t_Co >= 16
    hi Normal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi ColorColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Comment ctermfg=darkgrey ctermbg=NONE cterm=bold
    hi Conceal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Constant ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CurSearch ctermfg=magenta ctermbg=black cterm=reverse
    hi Cursor ctermfg=NONE ctermbg=NONE cterm=reverse
    hi CursorColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorIM ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLine ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLineNr ctermfg=NONE ctermbg=NONE cterm=bold
    hi DiffAdd ctermfg=darkgreen ctermbg=black cterm=reverse
    hi DiffChange ctermfg=darkblue ctermbg=black cterm=reverse
    hi DiffDelete ctermfg=darkred ctermbg=black cterm=reverse
    hi DiffText ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Directory ctermfg=NONE ctermbg=NONE cterm=NONE
    hi EndOfBuffer ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Error ctermfg=darkred ctermbg=black cterm=bold,reverse
    hi ErrorMsg ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi FoldColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Folded ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Identifier ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Ignore ctermfg=NONE ctermbg=NONE cterm=NONE
    hi IncSearch ctermfg=yellow ctermbg=black cterm=reverse
    hi LineNr ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi MatchParen ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi ModeMsg ctermfg=NONE ctermbg=NONE cterm=bold
    hi MoreMsg ctermfg=NONE ctermbg=NONE cterm=NONE
    hi NonText ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Pmenu ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtra ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtraSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuKind ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi PmenuKindSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuMatch ctermfg=NONE ctermbg=darkred cterm=reverse
    hi PmenuMatchSel ctermfg=darkred ctermbg=NONE cterm=bold
    hi PmenuSbar ctermfg=darkgrey ctermbg=NONE cterm=reverse
    hi PmenuSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuThumb ctermfg=NONE ctermbg=NONE cterm=NONE
    hi PreProc ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Question ctermfg=NONE ctermbg=NONE cterm=standout
    hi QuickFixLine ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Search ctermfg=cyan ctermbg=black cterm=reverse
    hi SignColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Special ctermfg=NONE ctermbg=NONE cterm=NONE
    hi SpecialKey ctermfg=darkgrey ctermbg=NONE cterm=bold
    hi SpellBad ctermfg=darkred ctermbg=NONE cterm=underline
    hi SpellCap ctermfg=darkblue ctermbg=NONE cterm=underline
    hi SpellLocal ctermfg=darkmagenta ctermbg=NONE cterm=underline
    hi SpellRare ctermfg=darkcyan ctermbg=NONE cterm=underline
    hi Statement ctermfg=NONE ctermbg=NONE cterm=NONE
    hi StatusLine ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi StatusLineNC ctermfg=darkgrey ctermbg=NONE cterm=reverse
    hi TabLine ctermfg=darkgrey ctermbg=NONE cterm=reverse
    hi TabLineFill ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TabLineSel ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi Title ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TitleBar ctermfg=grey ctermbg=black cterm=NONE
    hi TitleBarNC ctermfg=darkgrey ctermbg=black cterm=NONE
    hi Todo ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarButton ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarLine ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Type ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Underlined ctermfg=NONE ctermbg=NONE cterm=underline
    hi VertSplit ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Visual ctermfg=darkyellow ctermbg=black cterm=reverse
    hi VisualNOS ctermfg=NONE ctermbg=NONE cterm=NONE
    hi WarningMsg ctermfg=NONE ctermbg=NONE cterm=standout
    hi WildMenu ctermfg=NONE ctermbg=NONE cterm=bold
    finish
  endif

  if s:t_Co >= 8
    hi Normal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi ColorColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Comment ctermfg=NONE ctermbg=NONE cterm=bold
    hi Conceal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Constant ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CurSearch ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Cursor ctermfg=NONE ctermbg=NONE cterm=reverse
    hi CursorColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorIM ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLine ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLineNr ctermfg=NONE ctermbg=NONE cterm=bold
    hi DiffAdd ctermfg=darkgreen ctermbg=black cterm=reverse
    hi DiffChange ctermfg=darkblue ctermbg=black cterm=reverse
    hi DiffDelete ctermfg=darkred ctermbg=black cterm=reverse
    hi DiffText ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Directory ctermfg=NONE ctermbg=NONE cterm=NONE
    hi EndOfBuffer ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Error ctermfg=darkred ctermbg=black cterm=bold,reverse
    hi ErrorMsg ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi FoldColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Folded ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Identifier ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Ignore ctermfg=NONE ctermbg=NONE cterm=NONE
    hi IncSearch ctermfg=darkyellow ctermbg=black cterm=reverse
    hi LineNr ctermfg=NONE ctermbg=NONE cterm=NONE
    hi MatchParen ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi ModeMsg ctermfg=NONE ctermbg=NONE cterm=bold
    hi MoreMsg ctermfg=NONE ctermbg=NONE cterm=NONE
    hi NonText ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Pmenu ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtra ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtraSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuKind ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi PmenuKindSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuMatch ctermfg=NONE ctermbg=darkred cterm=reverse
    hi PmenuMatchSel ctermfg=darkred ctermbg=NONE cterm=bold
    hi PmenuSbar ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuThumb ctermfg=NONE ctermbg=NONE cterm=NONE
    hi PreProc ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Question ctermfg=NONE ctermbg=NONE cterm=standout
    hi QuickFixLine ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Search ctermfg=darkcyan ctermbg=black cterm=reverse
    hi SignColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Special ctermfg=NONE ctermbg=NONE cterm=NONE
    hi SpecialKey ctermfg=NONE ctermbg=NONE cterm=bold
    hi SpellBad ctermfg=darkred ctermbg=NONE cterm=underline
    hi SpellCap ctermfg=darkblue ctermbg=NONE cterm=underline
    hi SpellLocal ctermfg=darkmagenta ctermbg=NONE cterm=underline
    hi SpellRare ctermfg=darkcyan ctermbg=NONE cterm=underline
    hi Statement ctermfg=NONE ctermbg=NONE cterm=NONE
    hi StatusLine ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi StatusLineNC ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi TabLine ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi TabLineFill ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TabLineSel ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi Title ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TitleBar ctermfg=grey ctermbg=black cterm=NONE
    hi TitleBarNC ctermfg=darkgrey ctermbg=black cterm=NONE
    hi Todo ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarButton ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarLine ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Type ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Underlined ctermfg=NONE ctermbg=NONE cterm=underline
    hi VertSplit ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Visual ctermfg=darkyellow ctermbg=black cterm=reverse
    hi VisualNOS ctermfg=NONE ctermbg=NONE cterm=NONE
    hi WarningMsg ctermfg=NONE ctermbg=NONE cterm=standout
    hi WildMenu ctermfg=NONE ctermbg=NONE cterm=bold
    finish
  endif

  if s:t_Co >= 0
    hi CursorLineFold term=underline
    hi CursorLineSign term=underline
    hi Float term=NONE
    hi Function term=NONE
    hi Number term=NONE
    hi StatusLineTerm term=bold,reverse
    hi StatusLineTermNC term=bold,underline
    hi Terminal term=NONE
    finish
  endif

  finish
endif

if &background == 'light'
  let g:terminal_ansi_colors = s:term_light
  " Nvim uses g:terminal_color_{0-15} instead
  for i in range(g:terminal_ansi_colors->len())
    let g:terminal_color_{i} = g:terminal_ansi_colors[i]
  endfor

  call s:Hi('Normal', s:c.fg, s:c.bg, 'NONE')
  call s:Hi('ColorColumn', 'NONE', s:c.color_column, 'NONE')
  call s:Hi('Comment', s:c.fg, 'NONE', 'bold')
  call s:Hi('Conceal', 'NONE', 'NONE', 'NONE')
  call s:Hi('Constant', s:c.fg, 'NONE', 'NONE')
  call s:Hi('CurSearch', s:c.cur_search, s:c.fg, 'reverse')
  call s:Hi('Cursor', 'NONE', 'NONE', 'reverse')
  call s:Hi('CursorColumn', 'NONE', s:c.cursor_line, 'NONE')
  call s:Hi('CursorIM', s:c.fg, s:c.cursor_im, 'NONE')
  call s:Hi('CursorLine', 'NONE', s:c.cursor_line, 'NONE')
  call s:Hi('CursorLineNr', s:c.fg, s:c.cursor_line, 'NONE')
  call s:Hi('DiffAdd', s:c.diff_add, s:c.fg, 'reverse')
  call s:Hi('DiffChange', s:c.diff_change, s:c.fg, 'reverse')
  call s:Hi('DiffDelete', s:c.diff_delete, s:c.fg, 'reverse')
  call s:Hi('DiffText', s:c.diff_text, s:c.fg, 'reverse')
  call s:Hi('Directory', s:c.fg, 'NONE', 'NONE')
  call s:Hi('EndOfBuffer', s:c.muted, 'NONE', 'NONE')
  call s:Hi('Error', s:c.error, s:c.fg, 'bold,reverse')
  call s:Hi('ErrorMsg', s:c.fg, s:c.bg, 'reverse')
  call s:Hi('FoldColumn', s:c.muted, 'NONE', 'NONE')
  call s:Hi('Folded', s:c.muted, s:c.bg, 'NONE')
  call s:Hi('Identifier', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Ignore', s:c.fg, 'NONE', 'NONE')
  call s:Hi('IncSearch', s:c.select, s:c.fg, 'reverse')
  call s:Hi('LineNr', s:c.line_nr, 'NONE', 'NONE')
  call s:Hi('MatchParen', s:c.match_paren, s:c.bg, 'bold')
  call s:Hi('ModeMsg', s:c.fg, 'NONE', 'bold')
  call s:Hi('MoreMsg', s:c.fg, 'NONE', 'NONE')
  call s:Hi('NonText', s:c.muted, 'NONE', 'NONE')
  call s:Hi('Pmenu', s:c.fg, s:c.bar_bg, 'NONE')
  call s:Hi('PmenuExtra', s:c.fg, s:c.bar_bg, 'NONE')
  call s:Hi('PmenuExtraSel', s:c.bg, s:c.fg, 'NONE')
  call s:Hi('PmenuKind', s:c.fg, s:c.bar_bg, 'bold')
  call s:Hi('PmenuKindSel', s:c.bg, s:c.fg, 'bold')
  call s:Hi('PmenuMatch', s:c.menu_match, s:c.bar_bg, 'NONE')
  call s:Hi('PmenuMatchSel', s:c.menu_match, s:c.fg, 'bold')
  call s:Hi('PmenuSbar', s:c.fg, s:c.menu_sbar, 'NONE')
  call s:Hi('PmenuSel', s:c.bg, s:c.fg, 'NONE')
  call s:Hi('PmenuThumb', s:c.fg, s:c.fg, 'NONE')
  call s:Hi('PreProc', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Question', s:c.fg, 'NONE', 'NONE')
  call s:Hi('QuickFixLine', s:c.fg, s:c.list_line, 'NONE')
  call s:Hi('qfError', s:c.fg, s:c.error, 'bold')
  call s:Hi('qfWarning', s:c.fg, s:c.warning, 'bold')
  call s:Hi('qfInfo', s:c.fg, s:c.info, 'bold')
  call s:Hi('qfNote', s:c.fg, s:c.note, 'bold')
  call s:Hi('Search', s:c.search, s:c.fg, 'reverse')
  call s:Hi('SignColumn', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Special', s:c.fg, 'NONE', 'NONE')
  call s:Hi('SpecialKey', s:c.muted, 'NONE', 'bold')
  call s:Hi('SpellBad', s:c.spell_bad, s:c.bg, 'undercurl', s:c.spell_bad)
  call s:Hi('SpellCap', s:c.spell_cap, s:c.bg, 'undercurl', s:c.spell_cap)
  call s:Hi('SpellLocal', s:c.spell_local, s:c.bg, 'undercurl', s:c.spell_local)
  call s:Hi('SpellRare', s:c.spell_rare, s:c.bg, 'undercurl', s:c.spell_rare)
  call s:Hi('Statement', s:c.fg, 'NONE', 'NONE')
  call s:Hi('StatusLine', s:c.bar_fg, s:c.fg, 'bold')
  call s:Hi('StatusLineNC', s:c.fg, s:c.bar_bg, 'NONE')
  call s:Hi('TabLine', s:c.fg, s:c.bar_bg, 'NONE')
  call s:Hi('TabLineFill', s:c.fg, s:c.bg, 'NONE')
  call s:Hi('TabLineSel', s:c.bar_fg, s:c.fg, 'bold')
  call s:Hi('Title', 'NONE', 'NONE', 'NONE')
  call s:Hi('TitleBar', s:c.fg, s:c.title_bg, 'NONE')
  call s:Hi('TitleBarNC', s:c.muted, s:c.title_nc_bg, 'NONE')
  call s:Hi('Todo', s:c.todo, s:c.fg, 'bold,reverse')
  call s:Hi('ToolbarButton', s:c.fg, s:c.bg, 'bold')
  call s:Hi('ToolbarLine', 'NONE', s:c.bg, 'NONE')
  call s:Hi('Type', s:c.fg, 'NONE', 'NONE')
  call s:Hi('Underlined', s:c.fg, 'NONE', 'underline')
  call s:Hi('VertSplit', s:c.muted, s:c.bg, 'NONE')
  call s:Hi('Visual', s:c.select, s:c.fg, 'reverse')
  call s:Hi('VisualNOS', 'NONE', s:c.cursor_line, 'NONE')
  call s:Hi('WarningMsg', s:c.fg, 'NONE', 'NONE')
  call s:Hi('WildMenu', s:c.fg, s:c.cursor_line, 'bold')

  if s:tgc || s:t_Co >= 256
    finish
  endif

  if s:t_Co >= 16
    hi Normal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi ColorColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Comment ctermfg=NONE ctermbg=NONE cterm=bold
    hi Conceal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Constant ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CurSearch ctermfg=magenta ctermbg=black cterm=reverse
    hi Cursor ctermfg=NONE ctermbg=NONE cterm=reverse
    hi CursorColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorIM ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLine ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLineNr ctermfg=NONE ctermbg=NONE cterm=bold
    hi DiffAdd ctermfg=darkgreen ctermbg=black cterm=reverse
    hi DiffChange ctermfg=darkblue ctermbg=black cterm=reverse
    hi DiffDelete ctermfg=darkred ctermbg=black cterm=reverse
    hi DiffText ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Directory ctermfg=NONE ctermbg=NONE cterm=NONE
    hi EndOfBuffer ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Error ctermfg=darkred ctermbg=black cterm=bold,reverse
    hi ErrorMsg ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi FoldColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Folded ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Identifier ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Ignore ctermfg=NONE ctermbg=NONE cterm=NONE
    hi IncSearch ctermfg=yellow ctermbg=black cterm=reverse
    hi LineNr ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi MatchParen ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi ModeMsg ctermfg=NONE ctermbg=NONE cterm=bold
    hi MoreMsg ctermfg=NONE ctermbg=NONE cterm=NONE
    hi NonText ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Pmenu ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtra ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtraSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuKind ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi PmenuKindSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuMatch ctermfg=NONE ctermbg=darkred cterm=reverse
    hi PmenuMatchSel ctermfg=darkred ctermbg=NONE cterm=bold
    hi PmenuSbar ctermfg=darkgrey ctermbg=NONE cterm=reverse
    hi PmenuSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuThumb ctermfg=NONE ctermbg=NONE cterm=NONE
    hi PreProc ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Question ctermfg=NONE ctermbg=NONE cterm=standout
    hi QuickFixLine ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Search ctermfg=cyan ctermbg=black cterm=reverse
    hi SignColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Special ctermfg=NONE ctermbg=NONE cterm=NONE
    hi SpecialKey ctermfg=darkgrey ctermbg=NONE cterm=bold
    hi SpellBad ctermfg=darkred ctermbg=NONE cterm=underline
    hi SpellCap ctermfg=darkblue ctermbg=NONE cterm=underline
    hi SpellLocal ctermfg=darkmagenta ctermbg=NONE cterm=underline
    hi SpellRare ctermfg=darkcyan ctermbg=NONE cterm=underline
    hi Statement ctermfg=NONE ctermbg=NONE cterm=NONE
    hi StatusLine ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi StatusLineNC ctermfg=darkgrey ctermbg=NONE cterm=reverse
    hi TabLine ctermfg=darkgrey ctermbg=NONE cterm=reverse
    hi TabLineFill ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TabLineSel ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi Title ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TitleBar ctermfg=black ctermbg=white cterm=NONE
    hi TitleBarNC ctermfg=darkgrey ctermbg=white cterm=NONE
    hi Todo ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarButton ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarLine ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Type ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Underlined ctermfg=NONE ctermbg=NONE cterm=underline
    hi VertSplit ctermfg=darkgrey ctermbg=NONE cterm=NONE
    hi Visual ctermfg=darkyellow ctermbg=black cterm=reverse
    hi VisualNOS ctermfg=NONE ctermbg=NONE cterm=NONE
    hi WarningMsg ctermfg=NONE ctermbg=NONE cterm=standout
    hi WildMenu ctermfg=NONE ctermbg=NONE cterm=bold
    finish
  endif

  if s:t_Co >= 8
    hi Normal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi ColorColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Comment ctermfg=NONE ctermbg=NONE cterm=bold
    hi Conceal ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Constant ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CurSearch ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Cursor ctermfg=NONE ctermbg=NONE cterm=reverse
    hi CursorColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorIM ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLine ctermfg=NONE ctermbg=NONE cterm=NONE
    hi CursorLineNr ctermfg=NONE ctermbg=NONE cterm=bold
    hi DiffAdd ctermfg=darkgreen ctermbg=black cterm=reverse
    hi DiffChange ctermfg=darkblue ctermbg=black cterm=reverse
    hi DiffDelete ctermfg=darkred ctermbg=black cterm=reverse
    hi DiffText ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Directory ctermfg=NONE ctermbg=NONE cterm=NONE
    hi EndOfBuffer ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Error ctermfg=darkred ctermbg=black cterm=bold,reverse
    hi ErrorMsg ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi FoldColumn ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Folded ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Identifier ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Ignore ctermfg=NONE ctermbg=NONE cterm=NONE
    hi IncSearch ctermfg=darkyellow ctermbg=black cterm=reverse
    hi LineNr ctermfg=NONE ctermbg=NONE cterm=NONE
    hi MatchParen ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi ModeMsg ctermfg=NONE ctermbg=NONE cterm=bold
    hi MoreMsg ctermfg=NONE ctermbg=NONE cterm=NONE
    hi NonText ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Pmenu ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtra ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuExtraSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuKind ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi PmenuKindSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuMatch ctermfg=NONE ctermbg=darkred cterm=reverse
    hi PmenuMatchSel ctermfg=darkred ctermbg=NONE cterm=bold
    hi PmenuSbar ctermfg=NONE ctermbg=NONE cterm=reverse
    hi PmenuSel ctermfg=NONE ctermbg=NONE cterm=bold
    hi PmenuThumb ctermfg=NONE ctermbg=NONE cterm=NONE
    hi PreProc ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Question ctermfg=NONE ctermbg=NONE cterm=standout
    hi QuickFixLine ctermfg=darkmagenta ctermbg=black cterm=reverse
    hi Search ctermfg=darkcyan ctermbg=black cterm=reverse
    hi SignColumn ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Special ctermfg=NONE ctermbg=NONE cterm=NONE
    hi SpecialKey ctermfg=NONE ctermbg=NONE cterm=bold
    hi SpellBad ctermfg=darkred ctermbg=NONE cterm=underline
    hi SpellCap ctermfg=darkblue ctermbg=NONE cterm=underline
    hi SpellLocal ctermfg=darkmagenta ctermbg=NONE cterm=underline
    hi SpellRare ctermfg=darkcyan ctermbg=NONE cterm=underline
    hi Statement ctermfg=NONE ctermbg=NONE cterm=NONE
    hi StatusLine ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi StatusLineNC ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi TabLine ctermfg=NONE ctermbg=NONE cterm=bold,underline
    hi TabLineFill ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TabLineSel ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi Title ctermfg=NONE ctermbg=NONE cterm=NONE
    hi TitleBar ctermfg=black ctermbg=white cterm=NONE
    hi TitleBarNC ctermfg=darkgrey ctermbg=white cterm=NONE
    hi Todo ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarButton ctermfg=NONE ctermbg=NONE cterm=bold,reverse
    hi ToolbarLine ctermfg=NONE ctermbg=NONE cterm=reverse
    hi Type ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Underlined ctermfg=NONE ctermbg=NONE cterm=underline
    hi VertSplit ctermfg=NONE ctermbg=NONE cterm=NONE
    hi Visual ctermfg=darkyellow ctermbg=black cterm=reverse
    hi VisualNOS ctermfg=NONE ctermbg=NONE cterm=NONE
    hi WarningMsg ctermfg=NONE ctermbg=NONE cterm=standout
    hi WildMenu ctermfg=NONE ctermbg=NONE cterm=bold
    finish
  endif

  if s:t_Co >= 0
    hi CursorLineFold term=underline
    hi CursorLineSign term=underline
    hi Float term=NONE
    hi Function term=NONE
    hi Number term=NONE
    hi StatusLineTerm term=bold,reverse
    hi StatusLineTermNC term=bold,underline
    hi Terminal term=NONE
    finish
  endif

endif

" vim: et ts=8 sw=2 sts=2
