-- Mouse drag and drop in the ring editor (spec 018). This file will hold: drops from the game's
-- cursor onto slots, the slot area and ring tabs; slice drags inside the editor (swap, move to the
-- end, remove off the window); and a ring tab drag that puts the ring's macro on the cursor (the one
-- macro-pickup path, spec 018 T4). The rules it follows:
--   * Browse mode only, out of combat, never while the rename box is open. Anything else ignores a
--     drop or a drag start and leaves the cursor as it was.
--   * Insecure frames only: no secure or action-button templates, no key bindings, nothing of
--     Blizzard's controller state.
--   * A slice is never put on the game cursor, so it can't land on an action bar or in a bag.
--   * Edits go through the editor's own paths (Rings.AddEntry, the swap and move actions).
--
-- What is here so far (T1): the pure mapping from what GetCursorInfo returns to a slice kind and id.
-- Unverified on Forever (check in game): a toy from the toy box is expected to arrive as "item", a
-- profession skill as "spell" with the spellID in the 4th return. Mount (the 2nd return is the
-- mountID) and battle pet (the 2nd return is the petGUID) follow how Blizzard's own code reads
-- them (SharedUIPanelTemplates.lua:1946-1964).
local _, ns = ...

local type = type

local RingEditorDrag = {}
ns.RingEditorDrag = RingEditorDrag

RingEditorDrag.CANT_HOLD_TEXT = "Rings can't hold that."

--- Maps a GetCursorInfo() result to a slice (RingData.KINDS): returns `kind, id`, or nil when a ring
--  can't hold it. Pure: `lookups` supplies hasToy(itemID) and petSpecies(petGUID), which the caller
--  wraps around the WoW APIs. `a`, (unused) and `c` are the 2nd to 4th returns of GetCursorInfo.
function RingEditorDrag.SliceFromCursor(lookups, cursorType, a, _, c)
  if type(lookups) ~= "table" then return nil end
  if cursorType == "item" then
    if type(a) ~= "number" then return nil end
    if type(lookups.hasToy) == "function" and lookups.hasToy(a) == true then return "toy", a end
    return "item", a
  elseif cursorType == "spell" then
    -- The 2nd return is a spellbook slot; the spellID is the 4th.
    if type(c) == "number" then return "spell", c end
  elseif cursorType == "mount" then
    if type(a) == "number" then return "mount", a end
  elseif cursorType == "battlepet" then
    if type(a) == "string" and type(lookups.petSpecies) == "function" then
      local species = lookups.petSpecies(a)
      if type(species) == "number" then return "pet", species end
    end
  end
  return nil
end
