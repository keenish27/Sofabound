-- Flyout placement math (no WoW API calls, no frames; spec 023): which matching action bar button
-- was tapped, and where the flyout's center goes. Plain values only: callers check every value with
-- issecretvalue before passing it here.
--
-- Units: a region's coordinates are screen coordinates divided by its effective scale. So a value
-- times its own scale, divided by the flyout's scale, is the same place in the flyout's units, which
-- is what the flyout's SetPoint offsets use. Offsets are from UIParent's bottom left corner, because
-- UIParent may not start at 0, 0 or reach the top of the screen (Blizzard_UIParentUtil/
-- UIParentUtil.lua lowers its top for a notch or the debug bars).
local _, ns = ...

local type, ipairs = type, ipairs
local math_huge, math_min, math_max = math.huge, math.min, math.max

local RingFlyoutLayout = {}
ns.RingFlyoutLayout = RingFlyoutLayout

--- A real, finite number (not NaN or infinity).
function RingFlyoutLayout.IsNumber(value)
  return type(value) == "number" and value > -math_huge and value < math_huge
end
local IsNumber = RingFlyoutLayout.IsNumber

--- A finite number above 0: a scale, width or height.
function RingFlyoutLayout.IsPositive(value)
  return IsNumber(value) and value > 0
end
local IsPositive = RingFlyoutLayout.IsPositive

-- The entries whose `flag` is true, or `list` itself when none has it (the rule can't choose).
local function Narrow(list, flag)
  local kept = {}
  for _, entry in ipairs(list) do
    if entry[flag] == true then kept[#kept + 1] = entry end
  end
  return kept[1] and kept or list
end

--- The tapped button among `matches`, which are tables in bar order then button order: the pushed
--  ones (`pushed` true) if any, then those on the active bar (`active` true) if any, then the first.
--  nil for an empty list or anything that isn't a table.
function RingFlyoutLayout.Choose(matches)
  if type(matches) ~= "table" then return nil end
  return Narrow(Narrow(matches, "pushed"), "active")[1]
end

-- `center` kept at least half of `size` from both ends of 0..`length`, or the middle when it can't fit.
local function Keep(center, size, length)
  if size >= length then return length / 2 end
  return math_max(size / 2, math_min(length - size / 2, center))
end

-- One axis, in the flyout's units: the center's offset from UIParent's edge, kept on screen.
local function Axis(center, buttonScale, edge, length, parentScale, size, flyoutScale)
  local toFlyout = parentScale / flyoutScale
  local offset = center * (buttonScale / flyoutScale) - edge * toFlyout
  return Keep(offset, size, length * toFlyout)
end

--- Where the flyout's center goes, as x, y offsets from UIParent's bottom left in the flyout's units:
--  the button's center, moved only as far as needed to keep the whole flyout inside UIParent.
--   * button: `{ x, y, scale }`, its center in its own units and its effective scale.
--   * parent: `{ left, bottom, width, height, scale }`, UIParent's rectangle (GetRect) and scale.
--   * flyout: `{ width, height, scale }`, its size in its own units and its effective scale.
--  nil when a table or a number is missing or invalid, or the answer isn't finite.
function RingFlyoutLayout.Position(button, parent, flyout)
  if type(button) ~= "table" or type(parent) ~= "table" or type(flyout) ~= "table" then return nil end
  if not (IsNumber(button.x) and IsNumber(button.y) and IsPositive(button.scale)) then return nil end
  if not (IsNumber(parent.left) and IsNumber(parent.bottom) and IsPositive(parent.width)
      and IsPositive(parent.height) and IsPositive(parent.scale)) then
    return nil
  end
  if not (IsPositive(flyout.width) and IsPositive(flyout.height) and IsPositive(flyout.scale)) then return nil end
  local x = Axis(button.x, button.scale, parent.left, parent.width, parent.scale, flyout.width, flyout.scale)
  local y = Axis(button.y, button.scale, parent.bottom, parent.height, parent.scale, flyout.height, flyout.scale)
  if not (IsNumber(x) and IsNumber(y)) then return nil end
  return x, y
end

--- Whether a hint needing `room` above the flyout fits under UIParent's top. `y` is Position's, `parent`
--  and `flyout` are what it got, and `room` is in the flyout's units. True when anything is missing or
--  invalid.
function RingFlyoutLayout.HintFitsAbove(y, parent, flyout, room)
  if type(parent) ~= "table" or type(flyout) ~= "table" then return true end
  if not (IsNumber(y) and IsNumber(room) and IsPositive(parent.height) and IsPositive(parent.scale)
      and IsPositive(flyout.height) and IsPositive(flyout.scale)) then
    return true
  end
  return y + flyout.height / 2 + room <= parent.height * (parent.scale / flyout.scale)
end
