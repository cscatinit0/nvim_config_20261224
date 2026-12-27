-- Marks lines that differ from the last Git commit, left of the line numbers.
-- Files that are not in the last commit get no marks.
-- Loaded by require("git_signs") in init.lua.
-- Needs git.

local Utils = require("utils")

-- ==================== EDIT MARKS HERE ====================
-- Each entry is: mark, color, color number for terminals with 256 colors
local MARKS = {
  GitAdded   = { "▌", "#6fa06f", 71 },    -- green: new line
  GitChanged = { "▌", "#a8984f", 143 },   -- yellow: changed line
  GitDeleted = { "▌", "#a86060", 131 },   -- red: lines were deleted below this line
}
local WAIT = 200   -- milliseconds after the last key before the marks update
-- =========================================================

local function setColors()
  for name, mark in pairs(MARKS) do
    vim.api.nvim_set_hl(0, name, { fg = mark[2], ctermfg = mark[3] })
  end
end
Utils.keepColors(setColors)

local NAMESPACE = vim.api.nvim_create_namespace("git_signs")
local g_timer = assert(vim.uv.new_timer())
local g_committed = {}   -- buffer -> its text in the last commit

-- Compare the buffer with the last commit and draw the marks
---@param buf integer
local function draw(buf)
  if not vim.api.nvim_buf_is_loaded(buf) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, NAMESPACE, 0, -1)
  if not g_committed[buf] then
    return
  end

  ---@param line integer
  ---@param name string
  local function mark(line, name)
    vim.api.nvim_buf_set_extmark(buf, NAMESPACE, line - 1, 0,
      { sign_text = MARKS[name][1], sign_hl_group = name })
  end

  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  local changes = vim.text.diff(g_committed[buf], text, { result_type = "indices" }) --[[@as integer[][] ]]
  for _, change in ipairs(changes) do
    local oldCount, first, count = change[2], change[3], change[4]
    if count == 0 then
      mark(math.max(first, 1), "GitDeleted")
    end
    for i = 0, count - 1 do
      mark(first + i, i < oldCount and "GitChanged" or "GitAdded")
    end
  end
end

-- Read the committed text in the background, then draw
---@param ev table
local function load(ev)
  local buf = ev.buf
  if vim.bo[buf].buftype ~= "" or not vim.fs.root(buf, ".git") then
    return
  end
  -- The real path also has the right upper and lower case, which git needs
  local path = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(buf))
  if not path then
    return
  end

  local cmd = { "git", "cat-file", "blob", "HEAD:./" .. vim.fs.basename(path) }
  -- pcall: git may be missing
  pcall(vim.system, cmd, { cwd = vim.fs.dirname(path) }, vim.schedule_wrap(function(result)
    if not vim.api.nvim_buf_is_loaded(buf) then
      return
    end
    local text = result.code == 0 and result.stdout or nil
    if text then
      -- Buffer text has no BOM and no Windows line ends, so remove them here too
      text = text:gsub("^\239\187\191", ""):gsub("\r\n", "\n")
      if text:sub(-1) ~= "\n" then
        text = text .. "\n"
      end
    end
    g_committed[buf] = text
    draw(buf)
  end))
end

-- A commit can happen outside Neovim, so read again when you come back to it
vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "FocusGained", "TermLeave" }, { callback = load })

-- While typing: wait until you stop
vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
  callback = function(ev)
    if not g_committed[ev.buf] then
      return
    end
    g_timer:start(WAIT, 0, vim.schedule_wrap(function() draw(ev.buf) end))
  end,
})

vim.api.nvim_create_autocmd("BufUnload", { callback = function(ev) g_committed[ev.buf] = nil end })
