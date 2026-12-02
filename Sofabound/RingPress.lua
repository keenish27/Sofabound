-- Follows controller button presses while a ring is open, so Rings.lua can close it after one ends
-- (spec 023). It calls no WoW APIs. Rings.lua passes in `read(key)`, which returns true (down),
-- false (up) or nil (can't be used).
--
--  * Only a press that starts after the ring opened counts: the key is read as up, then as down.
--    Any other key that's down is "held" and doesn't count until it's released and pressed again.
--  * The close comes one check after the release is seen, so a click made by that release can run
--    first, whether it comes before or after the check that sees it. If that click closes the ring,
--    Rings.lua stops checking, and the next opening calls Start, which drops the waiting close.
--  * A nil reading forgets that key, even between its release and the close. The next reading then
--    only says whether the key is held or up.
local _, ns = ...

local ipairs = ipairs

local RingPress = {}
ns.RingPress = RingPress

-- The buttons in spec 025's table (16 names): A, B, X, Y, the D-pad, the bumpers, the triggers, the
-- stick clicks and the two menu buttons. The others (PAD5, PAD6, the paddles, PADSYSTEM, PADSOCIAL)
-- never close it. Reading a button with IsKeyDown doesn't block its normal action (spec 023; spec 025's
-- probe read the eight new ones in game). A press on a watched action bar button, or B while it's bound
-- to the close button, has already closed the ring by the release (Ring.lua). A button that's still
-- down when a ring opens counts as held: a bumper, trigger or stick click that opened it, or a trigger
-- held to reach a trigger bar. So this covers the other presses, such as those on temporary bars.
RingPress.KEYS = {
  "PAD1", "PAD2", "PAD3", "PAD4", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT",
  "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK",
  "PADFORWARD", "PADBACK",
}

-- A key's state. No state (nil) means it can't be used, or hasn't been read yet.
local UP, HELD, PRESSED, RELEASED = "up", "held", "pressed", "released"

--- Drops everything `press` (a plain table, kept between calls) was following and takes the starting
-- readings. With `opening` true, a key that was up here but is down at the first Step counts as held:
-- it could be the press that opened the ring, if that press isn't readable yet.
function RingPress.Start(press, read, opening)
  press.opening = opening
  for _, key in ipairs(RingPress.KEYS) do
    press[key] = nil
  end
  for _, key in ipairs(RingPress.KEYS) do
    local down = read(key)
    if down ~= nil then
      press[key] = down and HELD or UP
    end
  end
end

local function Next(was, down, opening)
  if down == nil then
    return nil
  elseif not down then
    return was == PRESSED and RELEASED or UP
  elseif was == PRESSED or (was == UP and not opening) then
    return PRESSED
  end
  return HELD
end

--- One check (every frame while the ring is open). Returns true when a press that counts was released
-- at the previous check.
function RingPress.Step(press, read)
  local opening, close = press.opening, false
  press.opening = false
  for _, key in ipairs(RingPress.KEYS) do
    local was, down = press[key], read(key)
    if was == RELEASED and down ~= nil then
      close = true
    end
    press[key] = Next(was, down, opening)
  end
  return close
end
