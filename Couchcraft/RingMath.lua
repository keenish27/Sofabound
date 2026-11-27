-- Ring geometry (no WoW API calls): which slice a stick points at, and where slices sit.
--
-- PICK_SLICE_SOURCE is shared verbatim with the secure snippet (Ring.lua embeds
-- RingMath.SnippetFragment()), so the slice used and the slice highlighted can't drift.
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

-- Inputs: locals x, y, n, dead. Output: assigns local `slice` (nil inside the dead zone).
-- Angle is 0 at the top and grows clockwise; slice 1 is centered on the top.
RingMath.PICK_SLICE_SOURCE = [[
slice = nil
if math.sqrt(x * x + y * y) >= dead then
  local a = math.atan2(x, ]] .. tostring(RingMath.Y_SIGN) .. [[ * y)
  if a < 0 then a = a + 2 * math.pi end
  local w = 2 * math.pi / n
  slice = math.floor((a + w / 2) / w) % n + 1
end
]]

local chunk = loadstring("local x, y, n, dead = ...; local slice; " .. RingMath.PICK_SLICE_SOURCE
  .. " return slice")

local function IsSliceCount(n)
  return type(n) == "number" and n >= 1 and n <= RingMath.MAX_SLICES and n % 1 == 0
end

--- Slice (1..n) the stick points at, or nil inside the dead zone or on bad input.
function RingMath.PickSlice(x, y, n, dead)
  if dead == nil then
    dead = RingMath.DEAD_ZONE
  end
  if type(x) ~= "number" or type(y) ~= "number" or type(dead) ~= "number" or not IsSliceCount(n) then
    return nil
  end
  return chunk(x, y, n, dead)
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
