-- What's New's text and whether the player has seen it (spec 041). Pure logic, no WoW API.
local _, ns = ...

local type, tonumber = type, tonumber

local WhatsNewNotes = {}
ns.WhatsNewNotes = WhatsNewNotes

-- `version` is the release these notes are for: a small release can come without new ones, so it may be older than
-- the addon's. tests/whats_new_spec.lua checks the lengths and characters.
WhatsNewNotes.NOTES = {
  version = "0.12.1",
  { heading = "Macros in Rings",
    text = "Rings can now hold your macros. In the ring editor, choose one on the new Macros tab, or "
      .. "drag it from the Macro window. Macros that open a ring can't be added." },
  { heading = "Press A to Use a Slice",
    text = "New choice for Use Slices With, on the Rings page of Sofabound Settings: push the right "
      .. "stick toward a slice, let go, then press A to use it or B to close the ring." },
  { heading = "Tapping Again Closes the Ring",
    text = "Tapping a ring's button again now only closes it. If you had Tap Only, you now have "
      .. "Press A. Flick or Tap is now Flick: let go of the stick to use a slice." },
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
