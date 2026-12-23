-- Flight list model (spec 039; no WoW API calls, no frames).
-- slots, in drawing order: { heading = text } or { point = point, label = name without its zone }.
-- selected and last are slot numbers; selected is nil when the cursor is on something not listed.
-- area is "list" or "map".
local _, ns = ...

local ipairs, table_sort = ipairs, table.sort

local FlightListState = {}
ns.FlightListState = FlightListState

--- The name before the last ", " and the zone after it, or the whole name and nil.
local function SplitName(name)
  local label, zone = name:match("^(.*), (.*)$")
  if not label or label == "" or zone == "" then return name, nil end
  return label, zone
end

local function Before(a, b)
  local x, y = a:lower(), b:lower()
  if x ~= y then return x < y end
  return a < b
end

local function PointBefore(a, b)
  local x, y = a.label:lower(), b.label:lower()
  if x ~= y then return x < y end
  return a.point.index < b.point.index
end

local function Append(slots, group)
  table_sort(group, PointBefore)
  for _, slot in ipairs(group) do slots[#slots + 1] = slot end
end

local function BuildSlots(points, otherText)
  local zones, names, other = {}, {}, {}
  for _, point in ipairs(points) do
    local label, zone = SplitName(point.name)
    local group = other
    if zone then
      if not zones[zone] then
        zones[zone] = {}
        names[#names + 1] = zone
      end
      group = zones[zone]
    end
    group[#group + 1] = { point = point, label = label }
  end
  table_sort(names, Before)
  local slots = {}
  for _, zone in ipairs(names) do
    slots[#slots + 1] = { heading = zone }
    Append(slots, zones[zone])
  end
  if #names > 0 and #other > 0 then slots[#slots + 1] = { heading = otherText } end
  Append(slots, other)
  return slots
end

--- The first slot whose point passes `test`, or nil.
local function Find(slots, test)
  for i, slot in ipairs(slots) do
    if slot.point and test(slot.point) then return i end
  end
  return nil
end

--- The current point's slot, else the first point's.
local function Default(slots)
  return Find(slots, function(point) return point.current end) or Find(slots, function() return true end)
end

--- Where `point` is now (same index and name), else the default.
local function StillThere(slots, point)
  local at = point and Find(slots, function(p) return p.index == point.index and p.name == point.name end)
  return at or Default(slots)
end

local function PointAt(state, slot)
  return slot and state.slots[slot] and state.slots[slot].point or nil
end

local function Select(state, slot)
  state.selected, state.last = slot, slot
end

function FlightListState.New(points, otherText)
  local slots = BuildSlots(points, otherText)
  local state = { slots = slots, area = "list", otherText = otherText }
  Select(state, Default(slots))
  return state
end

--- Takes a new read, keeping the area and, where the points are still there, selected and last.
function FlightListState.SetPoints(state, points)
  local selected, last = PointAt(state, state.selected), PointAt(state, state.last)
  local unlisted = state.area == "map" and state.selected == nil
  state.slots = BuildSlots(points, state.otherText)
  state.last = StillThere(state.slots, last)
  state.selected = nil
  if not unlisted then state.selected = StillThere(state.slots, selected) end
end

--- One point up (-1) or down (1), skipping headings and stopping at the ends. True when it moved.
function FlightListState.Move(state, step)
  if not state.selected then return false end
  for i = state.selected + step, step < 0 and 1 or #state.slots, step do
    if state.slots[i].point then
      Select(state, i)
      return true
    end
  end
  return false
end

--- Selects the point with this map index, or nothing for nil or an unlisted one.
function FlightListState.Follow(state, index)
  local at = Find(state.slots, function(point) return point.index == index end)
  if at then Select(state, at) else state.selected = nil end
end

function FlightListState.SetArea(state, area)
  state.area = area
  if area == "list" then state.selected = state.last end
end

--- Whether A would fly somewhere.
function FlightListState.CanFly(state)
  local point = PointAt(state, state.selected)
  return point ~= nil and not point.current
end
