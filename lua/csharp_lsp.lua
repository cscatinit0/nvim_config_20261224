-- C# / Razor language server: completion, errors and go-to-definition in .cs, .razor and .cshtml files.
-- Needs roslyn-language-server:  dotnet tool update --global roslyn-language-server --prerelease
-- Loaded by require("csharp_lsp") in init.lua.

-- Download the plugin (confirm = false skips the install prompt)
vim.pack.add({ "https://github.com/seblyng/roslyn.nvim" }, { confirm = false })
require("roslyn").setup({})

-- For the HTML in a .razor file, the server asks Neovim to ask the "html" language server (lua/html_lsp.lua).
-- When that one is missing or still starting, the plugin stops Neovim for up to 5 seconds at each question, and then
-- sends an answer that breaks completion. So here the plugin gets a question only when the html server is ready for it,
-- and the wait for its start does not stop Neovim.
local START_WAIT = 5000   -- the longest wait for the start of the html server, in milliseconds
local CHECK_EVERY = 50
local HTML_QUESTIONS = {
  "textDocument/documentColor", "textDocument/colorPresentation", "textDocument/hover",
  "textDocument/documentHighlight", "textDocument/reference", "textDocument/implementation", "textDocument/definition",
  "textDocument/signatureHelp", "textDocument/formatting", "textDocument/onTypeFormatting",
}
local PluginHandlers = require("roslyn.lsp.handlers")

-- The hidden buffer with the HTML of a .razor file, or nil
---@param uri string
---@return table?
local function findHtmlDocument(uri)
  local suffix = require("roslyn.razor.types").virtualHtmlSuffix
  local result = require("roslyn.razor.documentManager").htmlDocuments[uri .. suffix]

  return result
end

-- Wait until the html server has opened the document. Neovim runs handlers in a coroutine, so you can type meanwhile.
---@async
---@param document table
---@param checksum string
---@return boolean # False when the server is not there, or when the text has changed in the meantime
local function waitForHtmlAsync(document, checksum)
  local thread = coroutine.running()
  local waited = 0
  local isStarted, isSameText
  while true do
    isStarted = #vim.lsp.get_clients({ name = "html", bufnr = document.buf }) == 1
    isSameText = document:getChecksum() == checksum
    if isStarted or not isSameText or waited >= START_WAIT then
      break
    end
    waited = waited + CHECK_EVERY
    vim.defer_fn(function()
      local succeeded, message = coroutine.resume(thread)
      if not succeeded then
        error(debug.traceback(thread, message), 0)
      end
    end, CHECK_EVERY)
    coroutine.yield()
  end
  local result = isStarted and isSameText

  return result
end

-- True when the html server can answer the question
---@async
---@param question table
---@return boolean
local function isHtmlReadyAsync(question)
  local result = false
  local document = question.textDocument and findHtmlDocument(question.textDocument.uri)
  if document and vim.fn.executable(vim.lsp.config.html.cmd[1]) == 1 then
    result = waitForHtmlAsync(document, question.checksum)
  end

  return result
end

-- A handler that asks the html server, or gives the empty answer when that is not possible
---@param method string
---@param emptyAnswer any
---@return function
local function htmlHandler(method, emptyAnswer)
  local function result(err, question, ...)
    local answer
    if isHtmlReadyAsync(question) then
      -- On Windows the two servers write the drive differently (C: and c:), so use the name that the html server knows
      local document = findHtmlDocument(question.textDocument.uri)
      if document and question.request and question.request.textDocument then
        question.request.textDocument.uri = vim.uri_from_bufnr(document.buf)
      end
      answer = PluginHandlers[method](err, question, ...)
    end
    if answer == nil or (type(answer) == "table" and next(answer) == nil) then
      answer = emptyAnswer
    end

    return answer
  end

  return result
end

-- The HTML text of a .razor file, after each change. The hidden buffer with it is never saved, so it must not count as
-- changed: Neovim would refuse to quit.
-- The plugin leaves the \r of Windows line endings in the lines. The html server then counts each line twice, looks at
-- the wrong place, and finds no tags or attributes. So the plugin gets the text without \r.
local function updateHtml(err, update, ...)
  local htmlUpdate = vim.tbl_extend("force", update, { text = update.text:gsub("\r\n", "\n") })
  local result = PluginHandlers["razor/updateHtml"](err, htmlUpdate, ...)
  local document = findHtmlDocument(update.textDocument.uri)
  if document then
    vim.bo[document.buf].modified = false
  end

  return result
end

-- Completion needs an empty list: after vim.NIL the server leaves out components and attributes such as @onclick too.
local g_handlers = {
  ["razor/updateHtml"] = updateHtml,
  ["textDocument/completion"] = htmlHandler("textDocument/completion", { isIncomplete = false, items = {} }),
}
for _, method in ipairs(HTML_QUESTIONS) do
  g_handlers[method] = htmlHandler(method, vim.NIL)
end
-- Folding (lua/folding.lua) needs an empty list too: after vim.NIL the server leaves out its own folds, such as @code
g_handlers["textDocument/foldingRange"] = htmlHandler("textDocument/foldingRange", {})

-- Each Neovim gets its own server. The plugin shares one between all Neovims ("--daemon-mode"): that one keeps running
-- after a restart, so :ReloadNeovim gives no fresh server, and it can send its HTML questions to another Neovim.
local g_command = vim.tbl_filter(function(argument)
  return argument ~= "--daemon-mode"
end, vim.lsp.config.roslyn.cmd)
vim.lsp.config("roslyn", { cmd = g_command, handlers = g_handlers })

-- Start the html server together with the first .razor file, so the first question does not have to wait for it
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    local config = vim.lsp.config.html
    if client and client.name == "roslyn" and vim.bo[ev.buf].filetype == "razor"
      and vim.fn.executable(config.cmd[1]) == 1 then
      local rootDir = vim.fs.root(ev.buf, config.root_markers)
      vim.lsp.start(vim.tbl_extend("force", config, { root_dir = rootDir }), { bufnr = ev.buf, attach = false })
    end
  end,
})


-- A new, renamed or deleted component: the server gets the message about the file, but does not look at its project
-- again, so <My would never suggest a new MyComponent.razor. A message that the project file changed makes it do that.
local WATCHED_FILES = "workspace/didChangeWatchedFiles"
-- Clients whose notify function is already changed
local g_changedClients = setmetatable({}, { __mode = "k" })

-- The messages to add: one for each project with a new or deleted .razor or .cshtml file
---@param changes lsp.FileEvent[]
---@return lsp.FileEvent[]
local function projectChanges(changes)
  local result = {}
  local types = vim.lsp.protocol.FileChangeType
  local found = {}
  for _, change in ipairs(changes) do
    if change.type ~= types.Changed and (change.uri:find("%.razor$") or change.uri:find("%.cshtml$")) then
      local folder = vim.fs.dirname(vim.uri_to_fname(change.uri))
      local project = vim.fs.find(function(name)
        return name:find("%.csproj$") ~= nil
      end, { path = folder, upward = true, type = "file" })[1]
      if project and not found[project] then
        found[project] = true
        table.insert(result, { uri = vim.uri_from_fname(project), type = types.Changed })
      end
    end
  end

  return result
end

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if client and client.name == "roslyn" and not g_changedClients[client] then
      g_changedClients[client] = true
      local notify = client.notify
      ---@diagnostic disable-next-line: duplicate-set-field
      client.notify = function(self, method, params)
        if method == WATCHED_FILES then
          params = { changes = vim.list_extend(projectChanges(params.changes), params.changes) }
        end

        return notify(self, method, params)
      end
    end
  end,
})
