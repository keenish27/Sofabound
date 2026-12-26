-- What's New's text and whether the player has seen it (spec 041). Pure logic, no WoW API.
local _, ns = ...

local type, tonumber = type, tonumber

local WhatsNewNotes = {}
ns.WhatsNewNotes = WhatsNewNotes

-- `version` is the release these notes are for: a small release can come without new ones, so it may be older than
-- the addon's. tests/whats_new_spec.lua checks the lengths and characters.
WhatsNewNotes.NOTES = {
  version = "0.12.2",
  { heading = "Cooldowns in Combat",
    text = "Spells on your rings and flyouts now show their cooldown in combat too, and stay greyed "
      .. "until they're ready." },
  { heading = "Turn Stealth and Forms Off",
    text = "Using the slice again should now turn it off, in combat too. This is for Stealth, Prowl, "
      .. "druid forms, Ghost Wolf and Shadowform." },
  { heading = "Mount From a Form",
    text = "Druids and shamans: out of combat, pick a mount on a ring while in a form. You should "
      .. "leave the form and mount up in one go." },
  { heading = "Tell Me if It Doesn't Work",
    text = "I couldn't test the Stealth, form and mount fixes myself. If one doesn't work for you, "
      .. "please leave a comment on Sofabound's CurseForge page." },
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
