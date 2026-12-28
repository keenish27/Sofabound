-- What's New's text and whether the player has seen it (spec 041). Pure logic, no WoW API.
local _, ns = ...

local type, tonumber = type, tonumber

local WhatsNewNotes = {}
ns.WhatsNewNotes = WhatsNewNotes

-- `version` is the release these notes are for: a small release can come without new ones, so it may be older than
-- the addon's. tests/whats_new_spec.lua checks the lengths and characters.
WhatsNewNotes.NOTES = {
  version = "0.12.3",
  { heading = "Ring Sounds",
    text = "Rings now sound like Blizzard's Start menu when they open, close and move between "
      .. "slices. Flyouts stay silent." },
  { heading = "Clearer Button Hints",
    text = "The ring editor and the settings now only show X, Y, LB and RB when they do something." },
  { heading = "Thank-You Delay",
    text = "If your character thanks players for buffs, they now wait 2 seconds first. Pick another "
      .. "delay, or none, on the Social page of Sofabound Settings." },
  { heading = "Bumpers in Options",
    text = "With a controller, press LB and RB in Blizzard's Options window to switch between the "
      .. "game's options and AddOns." },
  { heading = "Tell Me if It Doesn't Work",
    text = "I couldn't test 0.12.2's Stealth, form and mount fixes myself. If one doesn't work for "
      .. "you, please leave a comment on Sofabound's CurseForge page." },
}

--- The three numbers of a version like "0.12.0", or nil.
local function Parse(version)
  if type(version) ~= "string" then return nil end
  local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)$")
  if not major then return nil end
  return { tonumber(major), tonumber(minor), tonumber(patch) }
end

--- Whether the notes are newer than `seen`, the version last seen. True when `seen` isn't a valid version.
function WhatsNewNotes.IsUnseen(seen)
  local old, new = Parse(seen), Parse(WhatsNewNotes.NOTES.version)
  if not old then return true end
  for i = 1, 3 do
    if old[i] ~= new[i] then return old[i] < new[i] end
  end
  return false
end
