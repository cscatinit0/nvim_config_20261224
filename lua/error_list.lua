-- Lists the errors, warnings, info and notes (hints) of all files, in that order and in aligned columns.
-- The colors are in colors/quiet_custom.vim: error, warning, info, note and list_line.
-- The keys are in lua/keymaps.lua, which loads this file when the list opens the first time.

local title = "Diagnostics"   -- lua/keymaps.lua knows the list by this title
local type_names = { E = "error", W = "warning", I = "info", N = "note" }

-- Text of the lines: file | line:column type | message
local function align(info)
  local items = vim.fn.getqflist({ id = info.id, items = 0 }).items
  local rows, widths = {}, { 0, 0, 0 }
  for i = info.start_idx, info.end_idx do
    local item = items[i]
    local file = vim.fn.fnamemodify(vim.fn.bufname(item.bufnr), ":~:.")
    local row = { file, tostring(item.lnum), tostring(item.col), type_names[item.type] or "",
      (item.text:gsub("%s*\n%s*", " ")) }
    for column = 1, 3 do
      widths[column] = math.max(widths[column], vim.fn.strdisplaywidth(row[column]))
    end
    table.insert(rows, row)
  end

  return vim.tbl_map(function(row)
    local function space(column) return (" "):rep(widths[column] - vim.fn.strdisplaywidth(row[column])) end
    return ("%s%s | %s%s:%s%s %-7s | %s"):format(row[1], space(1), space(2), row[2], row[3], space(3), row[4], row[5])
  end, rows)
end

return function()
  local items = {}
  for _, severity in ipairs({ "ERROR", "WARN", "INFO", "HINT" }) do
    -- toqflist sorts by file and line
    vim.list_extend(items, vim.diagnostic.toqflist(vim.diagnostic.get(nil, { severity = severity })))
  end
  -- Use the same list again if it is the current one, or make a new one
  local action = vim.fn.getqflist({ title = 0 }).title == title and "r" or " "
  vim.fn.setqflist({}, action, { title = title, items = items, quickfixtextfunc = align })

  -- If the list is open in another tab, go there. Don't open a second one.
  if vim.fn.getqflist({ winid = 0 }).winid == 0 then
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if vim.fn.win_gettype(win) == "quickfix" then vim.api.nvim_set_current_win(win) end
    end
  end
  vim.cmd("botright cwindow")   -- opens the list, or closes it if it is empty
end
