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

--- Blizzard's own wording: `globals[name]` when it is a string, else `fallback`. The caller passes `_G`.
function Util.Text(globals, name, fallback)
  local value = type(globals) == "table" and globals[name] or nil
  if type(value) == "string" and value ~= "" then return value end
  return fallback
end

local BUTTON_WORDS = {
  Select = "ACTION_LABEL_SELECT", Back = "FRAME_ACTION_BACK",
  Close = "FRAME_ACTION_CLOSE", Cancel = "FRAME_ACTION_CANCEL",
}

--- Blizzard's footer word for "Select", "Back", "Close" or "Cancel", else that English word.
function Util.ButtonText(globals, word)
  return Util.Text(globals, BUTTON_WORDS[word], word)
end
