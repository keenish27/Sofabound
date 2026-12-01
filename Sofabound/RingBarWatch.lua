-- Wraps the OnClick of the 32 buttons on Blizzard's four gamepad bars with Ring.lua's two bar snippets,
-- so a press on one closes an open ring after Blizzard's click has run (spec 023, item 7).
-- Rings.lua decides when, and Ring.WatchBars turns the snippets on once all 32 wraps are confirmed.
--
-- Rules for this file (tests/static_spec.lua enforces them):
--  * It's the one exception to the rule against hooking Blizzard's bars. All it does to a button is one
--    SecureHandlerWrapScript call. It never writes to a button, sets or hooks its scripts, makes a
--    frameref to it, or unwraps it (something else may have wrapped it since).
--  * Finding and checking the buttons only reads fields and calls four read-only widget methods:
--    HasAccessConstraints, HasAnyForbiddenAspects, IsProtected and GetScript. The methods come from our
--    own header, so a method that Blizzard or an addon put on a button never runs. Everything is
--    looked up when it's needed and runs under pcall. A secret value counts as missing.
--  * Out of combat only. No frame is kept or returned. It prints nothing and raises no errors.
--  * Every button is checked before the first wrap. If a check fails, nothing is wrapped and a later
--    call can try again. Once wrapping starts, this never runs again until a reload, so no button is
--    wrapped twice. If a wrap fails, the rest are skipped and the wraps already made stay off.
--
-- Why a wrap is checked twice (Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua; nothing is copied):
--  * The wrap is made in a frame's OnAttributeChanged script (:430-517, :636-640), so its errors go to
--    the error handler, not to our pcall. The checks made first rule out all of its errors but one:
--    Blizzard's own code being tainted (:505).
--  * A forbidden header would make the button forbidden too (:483-484, :619-620), so the header is
--    checked before each wrap. A button must be explicitly protected, or its snippets never run (:69-70).
--  * So a wrap only counts if GetScript then returns a different function. Two reads before the wrap
--    must match, so only a real change counts. Blizzard also relies on GetScript returning the function
--    that SetScript set (:209, :239-246). Reading it doesn't change or run it.
--
-- The button paths are the same as RingFlyoutButton.lua's, and their sources are listed there.
local _, ns = ...

local type, pcall, ipairs, select = type, pcall, ipairs, select
local InCombatLockdown = InCombatLockdown

local Ring = ns.Ring

local RingBarWatch = {}
ns.RingBarWatch = RingBarWatch

local ANCHORS = { "TopCenteredAnchor", "LeftCenteredAnchor", "RightCenteredAnchor", "BottomCenteredAnchor" }
local SIDES = { "Left", "Right" }
local BUTTONS = { "ActionButton1", "ActionButton2", "ActionButton3", "ActionButton4" }

local started = false -- true from just before the first wrap

local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end

local function ReadKey(owner, key) return owner[key] end

-- A field of `owner`, or nil when `owner` isn't a plain table, the read raises or the value is secret.
local function Field(owner, key)
  if IsSecret(owner) or type(owner) ~= "table" then return nil end
  local ok, value = pcall(ReadKey, owner, key)
  if not ok or IsSecret(value) then return nil end
  return value
end

-- The first two results of the header's widget method `name` run on `frame`, or nil when the method is
-- missing, it raises or either result is secret.
local function Call(header, name, frame, ...)
  local ok, first, second = pcall(Field(header, name), frame, ...)
  if not ok or IsSecret(first) or IsSecret(second) then return nil end
  return first, second
end

-- True when the frame isn't forbidden in any way and is explicitly protected.
local function CanWrap(header, frame)
  return Call(header, "HasAccessConstraints", frame) == false
    and Call(header, "HasAnyForbiddenAspects", frame) == false
    and select(2, Call(header, "IsProtected", frame)) == true
end

-- The frame's OnClick function, or nil when it has none, can't be read or two reads differ.
local function ReadClick(header, frame)
  local first = Call(header, "GetScript", frame, "OnClick")
  local second = Call(header, "GetScript", frame, "OnClick")
  return type(first) == "function" and first == second and first or nil
end

-- The 32 buttons, or nil unless every one is found, is a different frame and can be wrapped.
local function FindButtons(header)
  local found, seen = {}, {}
  local unit = Field(GamepadMainActionBarFrame, "PageUnit")
  for _, anchorKey in ipairs(ANCHORS) do
    local bar = Field(Field(unit, anchorKey), "Bar")
    for _, sideKey in ipairs(SIDES) do
      local side = Field(bar, sideKey)
      for _, buttonKey in ipairs(BUTTONS) do
        local button = Field(side, buttonKey)
        if type(button) ~= "table" or seen[button] then return nil end
        if not CanWrap(header, button) or not ReadClick(header, button) then return nil end
        seen[button] = true
        found[#found + 1] = button
      end
    end
  end
  return found
end

-- Wraps one button. Returns true only if its OnClick changed.
local function WrapButton(header, button)
  local before = ReadClick(header, button)
  if not before or not CanWrap(header, header) or not CanWrap(header, button) then return false end
  SecureHandlerWrapScript(button, "OnClick", header, Ring.BAR_PRE_SNIPPET, Ring.BAR_POST_SNIPPET)
  local after = ReadClick(header, button)
  return after ~= nil and after ~= before
end

local function WrapAll(header)
  if type(SecureHandlerWrapScript) ~= "function" or not CanWrap(header, header) then return false end
  local buttons = FindButtons(header)
  if not buttons then return false end
  started = true
  for _, button in ipairs(buttons) do
    if not WrapButton(header, button) then return false end
  end
  return true
end

--- Wraps all 32 buttons with `header` (Ring.lua's shared header). Returns true only if this call wrapped
-- and confirmed them all. Returns false in combat, once wrapping has started before, or on any failure.
function RingBarWatch.Wrap(header)
  if started or InCombatLockdown() then return false end
  local ok, all = pcall(WrapAll, header)
  return ok and all == true
end
