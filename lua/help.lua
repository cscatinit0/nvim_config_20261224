-- :Help lists the commands of this config, and what their modules do.
-- Loaded by require("help") in init.lua. The keys are in lua/keymaps.lua: F1 opens the list.
-- The help of Neovim itself is still :help, with a small h.
--
-- In the list, Enter opens the file of the module, and q or Esc closes.
--
-- The list is read from the files in lua/ each time it opens, so a new module with a
-- command shows up by itself. Modules without a command are not listed.
-- What a module does is the first sentence of its first line, which must be a comment.

local Utils = require("utils")

local FOLDER = vim.fs.normalize(vim.fn.stdpath("config")) .. "/lua"
local g_float   -- the open list window

-- Name, commands and description of each module with a command, sorted by command
---@return { name: string, commands: string, about: string }[]
local function readModules()
  local result = {}
  for file, kind in vim.fs.dir(FOLDER) do
    local name = file:match("^(.+)%.lua$")
    if name and kind ~= "directory" then
      local lines = vim.fn.readfile(FOLDER .. "/" .. file)
      local about = (lines[1] or ""):match("^%-%-%s*(.+)$") or "(no description)"
      local commands = {}
      for command in table.concat(lines, "\n"):gmatch('nvim_create_user_command%(%s*"(%w+)"') do
        table.insert(commands, ":" .. command)
      end
      if #commands > 0 then
        table.insert(result, {
          name = name,
          commands = table.concat(commands, " "),
          about = about:gsub("%.%s.*$", ""):gsub("%.$", ""),
        })
      end
    end
  end
  table.sort(result, function(a, b) return a.commands < b.commands end)

  return result
end

-- Write each module as one line, in columns: commands, module, description
---@param modules table[]
---@return string[]
local function format(modules)
  local result
  local nameWidth, commandsWidth = 0, 0
  for _, module in ipairs(modules) do
    nameWidth = math.max(nameWidth, #module.name)
    commandsWidth = math.max(commandsWidth, #module.commands)
  end
  local pattern = " %-" .. commandsWidth .. "s  %-" .. nameWidth .. "s  %s "
  result = vim.tbl_map(function(module)
    local result = pattern:format(module.commands, module.name, module.about)

    return result
  end, modules)

  return result
end

local function close()
  if g_float and vim.api.nvim_win_is_valid(g_float) then
    vim.api.nvim_win_close(g_float, true)
  end
  g_float = nil
end

local function open()
  if g_float and vim.api.nvim_win_is_valid(g_float) then
    vim.api.nvim_set_current_win(g_float)
    return
  end
  local previous = require("code_window")()
  local modules = readModules()
  local lines = format(modules)

  local buf = vim.api.nvim_create_buf(false, true)
  Utils.setLines(buf, lines)
  vim.bo[buf].bufhidden = "wipe"   -- forget the buffer when the window closes

  local width = 1
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end
  width = math.max(1, math.min(width, vim.o.columns - 4))   -- leave room for the border
  local height = math.max(1, math.min(#lines, vim.o.lines - 6))
  g_float = Utils.openFloat(buf, true, {
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2) - 1),
    border = "single",
    title = " Help | Enter: open the file | q: close ",
  })
  vim.wo[g_float][0].cursorline = true

  -- Going to another window closes the list
  vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = function() vim.schedule(close) end })

  require("keymaps").help(buf, close, function()
    local module = modules[vim.api.nvim_win_get_cursor(0)[1]]
    close()
    if vim.api.nvim_win_is_valid(previous) then
      vim.api.nvim_set_current_win(previous)
    end
    -- "hide" keeps unsaved changes of the file that was in this window
    vim.cmd("hide edit " .. vim.fn.fnameescape(FOLDER .. "/" .. module.name .. ".lua"))
  end)
end

vim.api.nvim_create_user_command("Help", open, {})
