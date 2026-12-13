-- One run of placing a ring on the gamepad bar (spec 033): what's held, what a press does, and the
-- undo log. Pure: every bar and cursor call goes through `ops` (RingBarActions).
-- Safety rule: an action that comes off the bar is held, back on a slot, or named in the result.
local _, ns = ...

local setmetatable, ipairs = setmetatable, ipairs

local RingPlaceSession = {}
ns.RingPlaceSession = RingPlaceSession

local Session = {}
Session.__index = Session

--- A new session. `ops` has RingBarActions' ThingAt, TakeOff, PutOn, Empty and UnbindRefusal. `ring`
--  is the ring's held thing (RingBarActions.RingThing).
function RingPlaceSession.New(ops, ring)
  return setmetatable({ ops = ops, ring = ring, held = nil, from = nil, log = {}, over = false }, Session)
end

--- The held thing and the slot it came from, or nil while the ring itself is being placed. Its name is
--  raw: the caller must escape it (RingBarLayout.EscapeName) before showing it.
function Session:Held() return self.held, self.from end

--- True once placing has ended: placed on an empty slot, unbound, cancelled, or the held action is gone.
function Session:IsOver() return self.over end

function Session:IsThisRing(thing)
  return thing ~= nil and thing.ringID ~= nil and thing.ringID == self.ring.ringID
end

-- `before` is what was on the slot, nil for an empty one.
function Session:Log(slot, before) self.log[#self.log + 1] = { slot = slot, before = before } end

function Session:Hold(thing, slot) self.held, self.from = thing, slot end

-- Ends the session and returns its undo log. Only Undo uses the log.
function Session:End()
  local log = self.log
  self.held, self.from, self.log, self.over = nil, nil, {}, true
  return log
end

local function LostText(...)
  local names = {}
  for i, thing in ipairs({ ... }) do names[i] = ns.RingBarLayout.ThingName(thing) end
  return ns.RingBarLayout.NotPutBackText(names)
end

-- A held action that can't be picked up again counts as unbound. A ring that can't is different: its
-- macro is gone, and the caller cancels with Undo, so the log must stay.
function Session:IsLost(why) return why == "gone" and self.held ~= nil and not self:IsThisRing(self.held) end

function Session:PickUpRing(slot)
  local thing, text = self.ops.TakeOff(slot)
  if not thing then return "refused", text end
  self:Log(slot, thing)
  self:Hold(thing, slot)
  return "pickedUpRing"
end

function Session:PressEmpty(slot, moving)
  local ok, why, text = self.ops.PutOn(moving, slot)
  if ok then
    local what = self:IsThisRing(moving) and "placedRing" or "placedAction"
    self:Log(slot, nil)
    self.held, self.from, self.over = nil, nil, true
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
    self:Log(slot, old)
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
  self:Log(slot, old) -- it's off its slot now, so Undo tries once more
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

--- Cancels: puts every changed slot back as it was, newest change first. Returns the names of the actions that
--  couldn't be put back (an empty list when all went well, or there was nothing to undo). They're raw:
--  show them with RingBarLayout.NotPutBackText, which escapes them.
function Session:Undo()
  local log = self:End()
  -- The oldest entry of a slot decides: it's what the slot held at the start.
  local slots, lost = {}, {}
  for i = #log, 1, -1 do
    local slot, before = log[i].slot, log[i].before
    if lost[slot] == nil then slots[#slots + 1] = slot end
    lost[slot] = false
    if not before then
      self.ops.Empty(slot)
    elseif not self.ops.PutOn(before, slot) then
      lost[slot] = ns.RingBarLayout.ThingName(before)
    end
  end
  local names = {}
  for _, slot in ipairs(slots) do
    if lost[slot] then names[#names + 1] = lost[slot] end
  end
  return names
end
