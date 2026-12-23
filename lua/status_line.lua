-- Shows the Git branch and the active language servers in the status line.
-- Loaded by require("status_line") in init.lua.

-- ==================== EDIT LABELS HERE ====================
local branch_label = "git:"
local lsp_label = "lsp:"
-- ==========================================================

local M = {}

-- Read the branch name from the .git folder. This is faster than running git.
local function find_branch(buf)
  local root = vim.fs.root(buf, ".git")
  if not root then return "" end
  local git_dir = root .. "/.git"
  -- In a Git worktree or submodule, .git is a file that holds the real path
  if vim.fn.isdirectory(git_dir) == 0 then
    local path = (vim.fn.readfile(git_dir, "", 1)[1] or ""):match("^gitdir: (.+)")
    if not path then return "" end
    git_dir = vim.fn.isabsolutepath(path) == 1 and path or root .. "/" .. path
  end
  if vim.fn.filereadable(git_dir .. "/HEAD") == 0 then return "" end
  local head = vim.fn.readfile(git_dir .. "/HEAD", "", 1)[1] or ""
  -- Without a branch, HEAD holds a commit id: show its first 7 characters
  return head:match("^ref: refs/heads/(.+)") or head:sub(1, 7)
end

-- Neovim calls this each time it draws a status line
function M.text()
  local parts = {}
  local branch = vim.b.git_branch or ""
  if branch ~= "" then table.insert(parts, branch_label .. branch) end

  local names = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    if not client:is_stopped() then table.insert(names, client.name) end
  end
  if #names > 0 then table.insert(parts, lsp_label .. table.concat(names, ",")) end

  return #parts > 0 and table.concat(parts, "  ") .. "  " or ""
end

-- Look up the branch only when it may have changed, not at every draw
vim.api.nvim_create_autocmd({ "BufEnter", "BufFilePost", "FocusGained", "TermLeave", "ShellCmdPost" }, {
  callback = function()
    vim.b.git_branch = find_branch(0)
    vim.cmd.redrawstatus()
  end,
})

-- Draw again when a language server starts or stops
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
  callback = function() vim.schedule(function() vim.cmd("redrawstatus!") end) end,
})

-- Keep Neovim's own status line and add the text at the start of its right side (%=)
local left, right = vim.o.statusline:match("^(.-%%=)(.*)$")
vim.o.statusline = (left or "%f %h%m%r%=") .. "%{v:lua.require'status_line'.text()}" .. (right or "%l,%c %P")

return M
