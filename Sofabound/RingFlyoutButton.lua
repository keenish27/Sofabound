-- Finds the action bar button that was tapped to open a ring as a flyout, with reads only (spec 023).
-- The secure click doesn't say which button ran the macro, so this looks at Blizzard's gamepad bars
-- when the flyout is shown. RingBarActions.HoldsRing recognizes the ring's macro and
-- RingFlyoutLayout.Choose picks among several matches.
--
-- Rules for this file (tests/static_spec.lua enforces them):
--  * Blizzard's bars are protected and read-only, in and out of combat. This file reads only the
--    fields named below and calls only the widget methods IsVisible, GetButtonState, GetCenter and
--    GetEffectiveScale. It never calls another method, including Blizzard's mixin methods (such as
--    GetActiveBar), and never writes to, hooks, anchors to or moves anything.
--  * Only this file, RingBarWatch.lua (which wraps the buttons' clicks and has its own rules) and
--    RingBarReader.lua (which reads storage slots, spec 033) name GamepadMainActionBarFrame. No
--    Blizzard frame leaves this file or is kept: Find returns a new table of plain values, or nil.
--  * It creates no frames, sets no scripts and prints nothing.
--  * Every field is read and every method is called under pcall, and every value is checked with
--    issecretvalue before it is compared, tested or used. A secret value counts as missing.
--  * What a bad value does: a bar, side or button that's missing, hidden or unreadable, or whose
--    action isn't a plain positive integer, is skipped. An unreadable button state counts as not
--    pushed. Without activeBar, no button counts as on the active bar. If the chosen button's center
--    or scale can't be used, Find returns nil and doesn't try the next one.
--
-- Where each name comes from (Blizzard UI export, Blizzard_GamepadActionBars; nothing is copied):
--  * GamepadMainActionBarFrame and PageUnit: MainActionBarFrame.xml:3, :12.
--  * Top/Left/Right/BottomCenteredAnchor and each one's Bar: ActionBarTemplates.xml:597-703. Left and
--    Right and their ActionButton1 to 4: :151-298. Bar order: PageUnit.lua:155.
--  * activeBar: PageUnit.lua:528. It can be an override bar, which matches none of the four.
--  * activeButtonShape, "Square" or "Circle": ActionBarButton.lua:125-129, :244, :299.
--  * action: a storage slot that follows the bar page, set by UpdateAction
--    (Blizzard_ActionBar/Shared/ActionButton.lua:539-545). It is 0 on the top bar's four reserved
--    face buttons (ActionBarButton.lua:871-875), which HoldsRing rejects.
--  * "PUSHED" is set before the down click and cleared before the up click
--    (MainActionBarFrame.lua:690-729), so with ActionButtonUseKeyDown off no button is pushed by then.
--  * GetCenter can return nothing or secret values (SimpleScriptRegionAPIDocumentation.lua:145-158).
--    The other three can return secret values too (SimpleFrameAPIDocumentation.lua:381, :969;
--    SimpleButtonAPIDocumentation.lua:72).
--
-- Not searched: the stance, possess and target bars, and the keyboard bars.
local _, ns = ...

local type, pcall, ipairs = type, pcall, ipairs

local RingFlyoutButton = {}
ns.RingFlyoutButton = RingFlyoutButton

local ANCHORS = { "TopCenteredAnchor", "LeftCenteredAnchor", "RightCenteredAnchor", "BottomCenteredAnchor" }
local SIDES = { "Left", "Right" }
local BUTTONS = { "ActionButton1", "ActionButton2", "ActionButton3", "ActionButton4" }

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

-- The first two results of one of the four allowed methods, or nil when it's missing, it raises or
-- either result is secret.
local function Call(owner, key)
  local method = Field(owner, key)
  if type(method) ~= "function" then return nil end
  local ok, first, second = pcall(method, owner)
  if not ok or IsSecret(first) or IsSecret(second) then return nil end
  return first, second
end

-- Where the button is and its shape, as plain values. nil when its center or scale can't be used.
local function Place(button)
  local layout = ns.RingFlyoutLayout
  local x, y = Call(button, "GetCenter")
  local scale = Call(button, "GetEffectiveScale")
  if not (layout.IsNumber(x) and layout.IsNumber(y) and layout.IsPositive(scale)) then return nil end
  local shape = Field(button, "activeButtonShape") == "Square" and "square" or "circular"
  return { x = x, y = y, scale = scale, shape = shape }
end

-- The button as a possible match, in plain values: nil unless it's visible and holds the ring's macro.
local function Match(button, ringID, active)
  if Call(button, "IsVisible") ~= true then return nil end
  if not ns.RingBarActions.HoldsRing(Field(button, "action"), ringID) then return nil end
  return { pushed = Call(button, "GetButtonState") == "PUSHED", active = active, place = Place(button) }
end

--- The visible gamepad bar button holding the ring's macro (the tapped one, when several do):
--  `{ x, y, scale, shape }`, its center in its own units, its effective scale, and "square" or
--  "circular". nil when there's none or its center or scale can't be used. Never raises.
function RingFlyoutButton.Find(ringID)
  local unit = Field(GamepadMainActionBarFrame, "PageUnit")
  local activeBar = Field(unit, "activeBar")
  local matches = {}
  for _, anchorKey in ipairs(ANCHORS) do
    local bar = Field(Field(unit, anchorKey), "Bar")
    local active = bar ~= nil and bar == activeBar
    for _, sideKey in ipairs(SIDES) do
      local side = Field(bar, sideKey)
      for _, buttonKey in ipairs(BUTTONS) do
        matches[#matches + 1] = Match(Field(side, buttonKey), ringID, active)
      end
    end
  end
  local chosen = ns.RingFlyoutLayout.Choose(matches)
  return chosen and chosen.place or nil
end
