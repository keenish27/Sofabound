-- What's New's text and whether the player has seen it (spec 041). Pure logic, no WoW API.
local _, ns = ...

local type, tonumber = type, tonumber

local WhatsNewNotes = {}
ns.WhatsNewNotes = WhatsNewNotes

-- `version` is the release these notes are for: a small release can come without new ones, so it may be older than
-- the addon's. tests/whats_new_spec.lua checks the lengths and characters.
WhatsNewNotes.NOTES = {
  version = "0.12.0",
  { heading = "Flight List",
    text = "With a controller, the flight map has a list of places you can fly to, with prices. "
      .. "Press Up or Down to choose, then A to fly. Needs Enable Gamepad UI (Beta)." },
  { heading = "Thank Players for Buffs",
    text = "Your character can use the /thank emote when another player gives you a long buff. "
      .. "It's off by default. Turn it on in Sofabound Settings, on the Social page." },
  { heading = "What's New",
    text = "This window opens once after an update. Type /sofa new to see it again. "
      .. "To stop it opening, go to the General page in Sofabound Settings." },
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
