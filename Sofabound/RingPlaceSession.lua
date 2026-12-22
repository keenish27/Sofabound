-- One run of placing a ring on the gamepad bar (specs 033, 035): what's held, and what a press does.
-- Pure: every bar and cursor call goes through `ops` (RingBarActions).
-- Safety rule: a failed press puts back what it took off a slot, or names it in the result. What's still
-- held when placing ends is left off the bar, as Blizzard does, except by GoBack while moving.
local _, ns = ...

local setmetatable, ipairs = setmetatable, ipairs

local RingPlaceSession = {}
ns.RingPlaceSession = RingPlaceSession

local Session = {}
Session.__index = Session

--- A new session. `ops` has RingBarActions' ThingAt, TakeOff, PutOn and UnbindRefusal. `ring` is
--  the ring's held thing (RingBarActions.RingThing).
function RingPlaceSession.New(ops, ring)
  return setmetatable({ ops = ops, ring = ring, held = nil, from = nil, origin = nil, over = false }, Session)
end

--- The held thing and the slot it came from, or nil while the ring itself is being placed. Its name is
--  raw: the caller must escape it (RingBarLayout.EscapeName) before showing it.
function Session:Held() return self.held, self.from end

--- True once placing has ended: placed on an empty slot, unbound, cancelled, or the held action is gone.
function Session:IsOver() return self.over end

--- True when the ring was picked up from the bar, until the session ends. Something is then always held.
function Session:IsMoving() return self.origin ~= nil end

function Session:IsThisRing(thing)
  return thing ~= nil and thing.ringID ~= nil and thing.ringID == self.ring.ringID
end

function Session:Hold(thing, slot) self.held, self.from = thing, slot end

--- Ends the session with no bar or cursor call, so it's safe in combat. What's held is left off the bar.
function Session:End() self.held, self.from, self.origin, self.over = nil, nil, nil, true end

local function LostText(...)
  local names = {}
  for i, thing in ipairs({ ... }) do names[i] = ns.RingBarLayout.ThingName(thing) end
  return ns.RingBarLayout.NotPutBackText(names)
end

-- A held action that can't be picked up again counts as unbound. A ring that can't is different: its
-- macro is gone, and the caller ends placing.
function Session:IsLost(why) return why == "gone" and self.held ~= nil and not self:IsThisRing(self.held) end

function Session:PickUpRing(slot)
  local thing, text = self.ops.TakeOff(slot)
  if not thing then return "refused", text end
  self:Hold(thing, slot)
  self.origin = slot
  return "pickedUpRing"
end

function Session:PressEmpty(slot, moving)
  local ok, why, text = self.ops.PutOn(moving, slot)
  if ok then
    local what = self:IsThisRing(moving) and "placedRing" or "placedAction"
    self:End()
    return what
  end
  if self:IsLost(why) then
    self:End()
    return "refused", LostText(moving)
  end
  return "refused", text
end

function Session:PressOccupied(slot, moving)
  local old, refusal = self.ops.TakeOff(slot)
  if not old then return "refused", refusal end
  local ok, why, text = self.ops.PutOn(moving, slot)
  if ok then
    self:Hold(old, slot)
    return "holding"
  end
  local back = self.ops.PutOn(old, slot)
  if self:IsLost(why) then
    self:End()
    if back then return "refused", LostText(moving) end
    return "refused", LostText(moving, old)
  end
  if back then return "refused", text end
  return "refused", LostText(old)
end

--- A press on a valid storage slot. Returns what happened, and the text when refused:
--  "placedRing" / "placedAction" (the session is over), "holding" (the slot's old action is held now),
--  "pickedUpRing" (this ring was on the slot and is held now) or "refused". After a refusal, check
--  IsOver: it's true when the held action is gone.
function Session:Press(slot)
  if self.over then return "refused" end
  local there = self.ops.ThingAt(slot)
  if not self.held and self:IsThisRing(there) then return self:PickUpRing(slot) end
  local moving = self.held or self.ring
  if there then return self:PressOccupied(slot, moving) end
  return self:PressEmpty(slot, moving)
end

--- Drops the held thing for good. Returns it and the slot it came from. nil and a text when Blizzard
--  doesn't allow it (nothing changes), nil alone when nothing is held. The thing's name is raw, as in Held.
function Session:Unbind()
  local held, from = self.held, self.from
  if not held then return nil end
  local refusal = self.ops.UnbindRefusal(held)
  if refusal then return nil, refusal end
  self:End()
  return held, from
end

--- B: ends the session. While moving, the held thing first goes on the slot the ring was picked up from.
--  Returns its name when it couldn't, else nil. The name is raw: show it with RingBarLayout.NotPutBackText.
function Session:GoBack()
  local held, origin = self.held, self.origin
  self:End()
  if not held or not origin then return nil end
  -- PutOn drops what's on a slot, so one that was filled meanwhile is left alone.
  if not self.ops.ThingAt(origin) and self.ops.PutOn(held, origin) then return nil end
  return ns.RingBarLayout.ThingName(held)
end
