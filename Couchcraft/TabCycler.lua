-- Pure tab-cycling logic (no WoW API calls): picks which tab a bumper press should select.
-- Tab state is passed in as plain tables so this stays unit-testable.
local _, ns = ...

local type = type

local TabCycler = {}
ns.TabCycler = TabCycler

--- Index of the selected entry, even if hidden; or the "before first"/"after last" slot.
local function Pivot(states, offset)
  for i = 1, #states do
    if states[i].selected then
      return i
    end
  end
  return offset == 1 and 0 or (#states + 1)
end

--- Returns the index of the nearest visible, enabled tab beyond the selected one in the
--  `offset` direction (1 = next, -1 = previous), or nil. No wrap-around.
--  `states` is an array of { visible, enabled, selected } in tab order.
function TabCycler.FindTarget(states, offset)
  if type(states) ~= "table" or (offset ~= 1 and offset ~= -1) then
    return nil
  end
  local i = Pivot(states, offset) + offset
  while i >= 1 and i <= #states do
    local state = states[i]
    if state.visible and state.enabled then
      return i
    end
    i = i + offset
  end
  return nil
end

--- Returns canPrev, canNext, used to grey the LB/RB icons.
function TabCycler.CanMove(states)
  return TabCycler.FindTarget(states, -1) ~= nil, TabCycler.FindTarget(states, 1) ~= nil
end

local function DefaultEnabled(tab)
  if tab.isDisabled then
    return false
  end
  if tab.IsEnabled and not tab:IsEnabled() then
    return false
  end
  return true
end

--- Builds `states` from tab objects. `isSelected(tab)` and `isEnabled(tab)` are optional.
function TabCycler.Snapshot(tabs, isSelected, isEnabled)
  local states = {}
  if type(tabs) ~= "table" then
    return states
  end
  if type(isEnabled) ~= "function" then
    isEnabled = DefaultEnabled
  end
  for i = 1, #tabs do
    local tab = tabs[i]
    states[i] = {
      visible = tab:IsVisible() and true or false,
      selected = type(isSelected) == "function" and isSelected(tab) and true or false,
      enabled = isEnabled(tab) and true or false,
    }
  end
  return states
end
