-- The one list of Sofabound's own windows that take the controller keys. A new window goes in WINDOWS and needs
-- HoldsKeys, IsShown and Close.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type

local OwnWindows = {}
ns.OwnWindows = OwnWindows

-- In the order they close. Functions, because the modules load after this file.
local WINDOWS = {
  { name = "RingEditor", Get = function() return ns.RingEditor end },
  { name = "SettingsWindow", Get = function() return ns.SettingsWindow end },
  { name = "WhatsNew", Get = function() return ns.WhatsNew end },
}

--- Whether one of them holds the controller keys (open and focused, or placing a ring). A missing window counts as
-- no. nil when none says yes and one can't be read: each caller decides what nil means.
function OwnWindows.AnyHoldsKeys()
  local unreadable = false
  for _, entry in ipairs(WINDOWS) do
    local window = entry.Get()
    if type(window) == "table" and type(window.HoldsKeys) == "function" then
      local ok, holds = pcall(window.HoldsKeys)
      if ok and holds == true then return true end
      unreadable = unreadable or not ok
    end
  end
  if unreadable then return nil end
  return false
end

--- Whether one of them is open, with or without focus. Also true while placing a ring.
function OwnWindows.AnyShown()
  for _, entry in ipairs(WINDOWS) do
    local window = entry.Get()
    if window and window.IsShown() then return true end
  end
  return false
end

--- Closes every one but `name`. Call before that window shows: two visible key sets would take the keys from
-- each other.
function OwnWindows.CloseOthers(name)
  for _, entry in ipairs(WINDOWS) do
    local window = entry.name ~= name and entry.Get()
    if window then window.Close() end
  end
end
