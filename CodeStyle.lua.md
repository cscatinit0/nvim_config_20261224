# Lua coding style

## Variable names

Prefix file-level variables  with `g_` followed by a camelCase name, such as `g_selectedMap`.
Prefix object state fields with `state_` followed by a camelCase name, such as `self.state_selectedMap`.
Keep variables inside functions, and parameters, in camelCase without the prefix.

Declare every variable and helper function with `local`. Lua makes undeclared names global, so a missing `local` leaks state between files.

These names take no prefix:

- Functions: camelCase, such as `getTextDirection`.
- Modules, classes, and enum tables: PascalCase, such as `Result` and `ErrorCode`.
- Constants: UPPER_SNAKE_CASE, such as `FILE_NOT_FOUND`.
- Fields of plain data tables: camelCase, such as `result.value`.

## Functions

### Share one result type

Use the same `Result` module across projects. Keep `result` local to each call so concurrent coroutines never overwrite each other's outcomes.

| Function purpose | Synchronous | Asynchronous (runs in a coroutine) |
| --- | --- | --- |
| Return data or an outcome, and can fail | Returns a `Result` | Yields while waiting, then returns a `Result` |
| Return data, and always succeeds | Returns the plain value | Yields while waiting, then returns the plain value |
| Only change state | Returns nothing | Yields while waiting, then returns nothing |

Return a `Result` only when a function can fail in an expected way, such as reading a line, finding a file, or planning a change. Return a plain value when it always succeeds, such as `isSamePath` or `toSystemPath`. Small helpers can run thousands of times while the user types, and each `Result` creates a table and a message. State the plain type in `---@return`.

Callbacks that Neovim or Lua calls, such as a sort comparison or the status line, also return the plain value the caller expects.

Reserve functions that return nothing for state changes that require no outcome. If a change can be rejected, return a result carrying the updated value or a failure.

```lua
-- result.lua

---@enum ErrorCode
local ErrorCode = {
    Unknown = 0,
    MapMissing = 1,
}

---@class Result
---@field isSuccess boolean
---@field value any Set only on success.
---@field code ErrorCode? Set only on failure.
---@field message string

local Result = {
    ErrorCode = ErrorCode,
}

---@param value any
---@param message string
---@return Result
function Result.success(value, message)
    local result = { isSuccess = true, value = value, message = message }

    return result
end

---@param code ErrorCode
---@param message string
---@return Result
function Result.failure(code, message)
    local result = { isSuccess = false, code = code, message = message }

    return result
end

return Result
```

Use `Result.success` for a value and `Result.failure` for an expected error. Callers check `isSuccess`, not whether `value` is `nil`, and use `code` for decisions. Let cancellation and unexpected errors propagate; do not hide them with a broad `pcall`.

Return one `Result` instead of Lua's `nil, message` pair. When a library returns that pair, convert it where you call the library.

Include a short log message with every successful `Result`. Describe the outcome without including sensitive data or file contents.

Lua does not check types, so annotate functions with `---@param` and `---@return`. State the type of `value` in the return comment.

### Always use multiline blocks

Lua uses `then`, `do`, and `end` instead of braces. Put every control-flow body on its own indented lines, even for a single statement. This applies to `if`, `elseif`, `else`, `for`, `while`, `repeat/until`, and `do`.

```lua
while #pendingUpdates > 0 do
    applyUpdate(table.remove(pendingUpdates, 1))
end
```

Avoid one-line blocks such as `if isReady then start() end`.

### Use a single return at the end

1. Declare `result` as the first statement in a value-returning function.
2. Assign `result` on every normal execution path. Use `if/else` or `if/elseif/else` when the value depends on a condition.
3. End the function with `return result`. Avoid early returns, including guard clauses that return a value.

Leave `result` unassigned when every branch assigns it. Lua does not catch missing assignments: a forgotten branch silently returns `nil`. End every chain that assigns `result` with an `else`.

#### Use `if/else` for two outcomes

```lua
---@param isRightToLeft boolean
---@return string
local function getTextDirection(isRightToLeft)
    local result

    if isRightToLeft then
        result = "rtl"
    else
        result = "ltr"
    end

    return result
end
```

#### Use `if/elseif/else` for several values of one input

Lua has no `switch`. Compare the same input in every branch and use `else` as the default.

```lua
---@param languageCode string
---@return string
local function getWelcomeText(languageCode)
    local result

    if languageCode == "fa" then
        result = "خوش آمدید"
    elseif languageCode == "nl" then
        result = "Welkom"
    else
        result = "Welcome"
    end

    return result
end
```

#### Return a result from an async function

Lua has no `async` or `await`. An async function runs inside a coroutine, yields while it waits, and returns its `Result` directly. End its name with `Async` so callers know it can yield.

Here, `readFileAsync` stands for the file reader your host or async library provides. It yields until the read finishes, then returns `content`, or `nil, message, errorNumber`.

```lua
local FILE_NOT_FOUND = 2

---@async
---@param readFileAsync async fun(path: string): string?, string?, integer?
---@param path string
---@return Result # value: string
local function readMapAsync(readFileAsync, path)
    local result
    local content, message, errorNumber = readFileAsync(path)

    if content ~= nil then
        result = Result.success(content, "Read map file.")
    elseif errorNumber == FILE_NOT_FOUND then
        result = Result.failure(Result.ErrorCode.MapMissing, "Map file not found.")
    else
        error(message)
    end

    return result
end
```

`coroutine.resume` returns `false` and the error instead of raising it. Always check that status, or a failed coroutine goes unnoticed.

```lua
local function resumeChecked(thread, ...)
    local succeeded, message = coroutine.resume(thread, ...)

    if not succeeded then
        error(debug.traceback(thread, message), 0)
    end
end
```

#### Change state without returning an outcome

```lua
local MapView = {}
MapView.__index = MapView

---@param selectedMap string?
---@param refreshAsync async fun()
function MapView.new(selectedMap, refreshAsync)
    local result = setmetatable({}, MapView)
    result.state_selectedMap = selectedMap
    result.state_refreshAsync = refreshAsync

    return result
end

function MapView:clearSelection()
    self.state_selectedMap = nil
end

---@async
function MapView:clearSelectionAsync()
    self:clearSelection()
    self.state_refreshAsync()
end
```
