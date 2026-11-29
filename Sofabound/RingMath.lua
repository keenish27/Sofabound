-- Ring geometry (no WoW API calls): which slot a stick points at, and where slices sit.
--
-- A ring always has MAX_SLICES (8) fixed slots, 45 degrees apart, slot 1 straight up and the rest
-- clockwise (spec 010). The stick math always splits the circle into those 8 slots, whatever the
-- ring's entry count; each caller ignores slots past its entry count (they're empty).
--
-- PICK_SLICE_SOURCE is shared verbatim with the secure snippet (Ring.lua embeds
-- RingMath.SnippetFragment()), so the slot used and the slot highlighted can't drift.
-- It runs in WoW's restricted environment, so use only `math.*` (radians, NOT the degree-based
-- bare globals atan2/sin/cos), no `function` keyword, no `{}`, and no other globals.
-- Changing it changes both sides.
local _, ns = ...

local type, loadstring, tostring = type, loadstring, tostring
local math_sin, math_cos, math_pi, math_sqrt = math.sin, math.cos, math.pi, math.sqrt

local RingMath = {}
ns.RingMath = RingMath

RingMath.DEAD_ZONE = 0.5
RingMath.MAX_SLICES = 8
-- +1 when +y is up. If the in-game check shows +y is down, flip this to -1 (fixes both sides).
RingMath.Y_SIGN = 1

-- Inputs: locals x, y, dead. Output: assigns local `slice` (the slot 1..MAX_SLICES, nil inside
-- the dead zone). The slot count is a number literal built from MAX_SLICES, so the source reads
-- no count variable. Angle is 0 at the top and grows clockwise; slot 1 is centered on the top.
RingMath.PICK_SLICE_SOURCE = [[
slice = nil
if math.sqrt(x * x + y * y) >= dead then
  local a = math.atan2(x, ]] .. tostring(RingMath.Y_SIGN) .. [[ * y)
  if a < 0 then a = a + 2 * math.pi end
  local w = 2 * math.pi / ]] .. tostring(RingMath.MAX_SLICES) .. [[

  slice = math.floor((a + w / 2) / w) % ]] .. tostring(RingMath.MAX_SLICES) .. [[ + 1
end
]]

local chunk = loadstring("local x, y, dead = ...; local slice; " .. RingMath.PICK_SLICE_SOURCE
  .. " return slice")

local function IsSliceCount(n)
  return type(n) == "number" and n >= 1 and n <= RingMath.MAX_SLICES and n % 1 == 0
end

--- Slot (1..MAX_SLICES) the stick points at, or nil inside the dead zone or on bad input.
-- `dead` is optional (defaults to DEAD_ZONE). The result never depends on a ring's entry count:
-- callers treat a slot past their entry count as empty.
function RingMath.PickSlice(x, y, dead)
  if dead == nil then
    dead = RingMath.DEAD_ZONE
  end
  if type(x) ~= "number" or type(y) ~= "number" or type(dead) ~= "number" then
    return nil
  end
  return chunk(x, y, dead)
end

--- The exact text the secure snippet embeds.
function RingMath.SnippetFragment()
  return RingMath.PICK_SLICE_SOURCE
end

--- x, y offsets from the ring center for slice i of n (slice 1 straight up, clockwise).
function RingMath.SlicePosition(i, n, radius)
  if not IsSliceCount(n) or type(i) ~= "number" or i % 1 ~= 0 or i < 1 or i > n
      or type(radius) ~= "number" then
    return nil
  end
  local angle = (i - 1) * 2 * math_pi / n
  return radius * math_sin(angle), radius * math_cos(angle)
end

--- Width of the widest box of `lines` text lines (each `lineHeight` tall) whose corners still
--- sit inside a circle of `radius`, centered on it. nil for bad input or a box taller than the
--- circle.
function RingMath.TextBoxWidth(radius, lines, lineHeight)
  if type(radius) ~= "number" or type(lines) ~= "number" or type(lineHeight) ~= "number"
      or radius <= 0 or lines < 1 or lineHeight <= 0 then
    return nil
  end
  local half = lines * lineHeight / 2
  if half >= radius then
    return nil
  end
  return 2 * math_sqrt(radius * radius - half * half)
end
