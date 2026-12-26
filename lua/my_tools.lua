-- :MyTools lists the modules of this config that have a command, and what they do.
-- Loaded by require("my_tools") in init.lua. The keys are in lua/keymaps.lua.
--
-- In the list, Enter opens the file of the module, and q or Esc closes.
--
-- The list is read from the files in lua/ each time it opens, so a new module with a
-- command shows up by itself. Modules without a command are not listed.
-- What a module does is the first sentence of its first line, which must be a comment.

local folder = vim.fs.normalize(vim.fn.stdpath("config")) .. "/lua"
local float   -- the open list window

-- Name, commands and description of each module with a command, sorted by name
local function read_modules()
  local modules = {}
  for file, kind in vim.fs.dir(folder) do
    local name = file:match("^(.+)%.lua$")
    if name and kind ~= "directory" then
      local lines = vim.fn.readfile(folder .. "/" .. file)
      local about = (lines[1] or ""):match("^%-%-%s*(.+)$") or "(no description)"
      local commands = {}
      for command in table.concat(lines, "\n"):gmatch('nvim_create_user_command%(%s*"(%w+)"') do
        table.insert(commands, ":" .. command)
      end
      if #commands > 0 then
        table.insert(modules, {
          name = name,
          commands = table.concat(commands, " "),
          about = about:gsub("%.%s.*$", ""):gsub("%.$", ""),
        })
      end
    end
  end
  table.sort(modules, function(a, b) return a.name < b.name end)
  return modules
end

-- Write each module as one line, in columns
local function format(modules)
  local name_width, commands_width = 0, 0
  for _, module in ipairs(modules) do
    name_width = math.max(name_width, #module.name)
    commands_width = math.max(commands_width, #module.commands)
  end
  local pattern = " %-" .. name_width .. "s  %-" .. commands_width .. "s  %s "
  return vim.tbl_map(function(module)
    return pattern:format(module.name, module.commands, module.about)
  end, modules)
end

local function close()
  if float and vim.api.nvim_win_is_valid(float) then vim.api.nvim_win_close(float, true) end
  float = nil
end

local function open()
  if float and vim.api.nvim_win_is_valid(float) then return vim.api.nvim_set_current_win(float) end
  local previous = require("code_window")()
  local modules = read_modules()
  local lines = format(modules)

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"   -- forget the buffer when the window closes

  local width = 1
  for _, line in ipairs(lines) do width = math.max(width, vim.fn.strdisplaywidth(line)) end
  width = math.max(1, math.min(width, vim.o.columns - 4))   -- leave room for the border
  local height = math.max(1, math.min(#lines, vim.o.lines - 6))
  float = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2) - 1),
    border = "single",
    title = " My tools: " .. #modules .. " | Enter: open the file | q: close ",
    style = "minimal",
  })
  vim.wo[float][0].wrap = false
  vim.wo[float][0].cursorline = true
  vim.wo[float][0].winfixbuf = true   -- never show another file in here
  -- Keep lua/word_highlight.lua from coloring words in here
  vim.wo[float][0].eventignorewin = "CursorMoved,InsertLeave,WinEnter"
  vim.wo[float][0].winhighlight = "NormalFloat:Normal,FloatBorder:Normal,FloatTitle:Normal"

  -- Going to another window closes the list
  vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = function() vim.schedule(close) end })

  require("keymaps").tools(buf, close, function()
    local module = modules[vim.api.nvim_win_get_cursor(0)[1]]
    close()
    if vim.api.nvim_win_is_valid(previous) then vim.api.nvim_set_current_win(previous) end
    -- "hide" keeps unsaved changes of the file that was in this window
    vim.cmd("hide edit " .. vim.fn.fnameescape(folder .. "/" .. module.name .. ".lua"))
  end)
end

vim.api.nvim_create_user_command("MyTools", open, {})
