-- Pure helpers with no WoW API calls, so they can be unit-tested directly.
local _, ns = ...

local type, pairs = type, pairs

local Util = {}
ns.Util = Util

--- Fills in any keys missing from `saved` using `defaults`, recursively.
-- Existing values are kept. A saved value whose type doesn't match its default
-- (e.g. corrupted or from an old schema) is replaced with the default.
-- Returns the (possibly new) saved table.
function Util.MergeDefaults(saved, defaults)
  if type(saved) ~= "table" then
    saved = {}
  end
  for key, default in pairs(defaults) do
    local current = saved[key]
    if type(default) == "table" then
      saved[key] = Util.MergeDefaults(current, default)
    elseif current == nil or type(current) ~= type(default) then
      saved[key] = default
    end
  end
  return saved
end
