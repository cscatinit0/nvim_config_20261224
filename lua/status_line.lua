-- Shows the Git branch and the active language servers in the status line.
-- Loaded by require("status_line") in init.lua.

local Result = require("result")
local Utils = require("utils")

-- ==================== EDIT LABELS HERE ====================
local BRANCH_LABEL = "git:"
local LSP_LABEL = "lsp:"
-- ==========================================================

local StatusLine = {}

-- The .git folder of a project. In a Git worktree or submodule, .git is a file that holds the real path.
---@param root string
---@return Result # value: string
local function findGitDir(root)
  local result
  local gitDir = root .. "/.git"
  if vim.fn.isdirectory(gitDir) == 1 then
    result = Result.success(gitDir, "Found the .git folder.")
  else
    local path = (Utils.readLines(gitDir, 1)[1] or ""):match("^gitdir: (.+)")
    if not path then
      result = Result.failure(Result.ErrorCode.NotFound, "The .git file has no path")
    elseif vim.fn.isabsolutepath(path) == 1 then
      result = Result.success(path, "Found the path in the .git file.")
    else
      result = Result.success(root .. "/" .. path, "Found the path in the .git file.")
    end
  end

  return result
end

-- Read the branch name from the .git folder, or "" without one. This is faster than running git.
---@param buf integer
---@return string
local function findBranch(buf)
  local result = ""
  local root = vim.fs.root(buf, ".git")
  local gitDir = root and findGitDir(root)
  if gitDir and gitDir.isSuccess then
    local head = Utils.readLines(gitDir.value .. "/HEAD", 1)[1] or ""
    -- Without a branch, HEAD holds a commit id: show its first 7 characters
    result = head:match("^ref: refs/heads/(.+)") or head:sub(1, 7)
  end

  return result
end

-- Neovim calls this each time it draws a status line
---@return string
function StatusLine.text()
  local result
  local parts = {}
  local branch = vim.b.git_branch or ""
  if branch ~= "" then
    table.insert(parts, BRANCH_LABEL .. branch)
  end

  local names = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    if not client:is_stopped() then
      table.insert(names, client.name)
    end
  end
  if #names > 0 then
    table.insert(parts, LSP_LABEL .. table.concat(names, ","))
  end

  result = #parts > 0 and table.concat(parts, "  ") .. "  " or ""

  return result
end

-- Look up the branch only when it may have changed, not at every draw
vim.api.nvim_create_autocmd({ "BufEnter", "BufFilePost", "FocusGained", "TermLeave", "ShellCmdPost" }, {
  callback = function()
    vim.b.git_branch = findBranch(0)
    vim.cmd.redrawstatus()
  end,
})

-- Draw again when a language server starts or stops
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
  callback = function() vim.schedule(function() vim.cmd("redrawstatus!") end) end,
})

-- Keep Neovim's own status line and add the text at the start of its right side (%=)
local g_left, g_right = vim.o.statusline:match("^(.-%%=)(.*)$")
vim.o.statusline = (g_left or "%f %h%m%r%=") .. "%{v:lua.require'status_line'.text()}" .. (g_right or "%l,%c %P")

return StatusLine
