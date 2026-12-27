-- The outcome of a function that can fail: a value, or an error code with a message.
-- Loaded by the modules with such functions. CodeStyle.lua.md says when to use it.

---@enum ErrorCode
local ErrorCode = {
  Unknown = 0,
  NotFound = 1,
  InvalidInput = 2,
  UnsavedChanges = 3,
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
