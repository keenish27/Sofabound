-- Reads the flight master's points (spec 039). No frames.
local _, ns = ...

local type, tostring, table_concat = type, tostring, table.concat

local FlightListData = {}
ns.FlightListData = FlightListData

--- The count, type and name functions, or nil when one is missing. Looked up at call time.
local function Readers()
  local count, getType, getName = NumTaxiNodes, TaxiNodeGetType, TaxiNodeName
  if type(count) ~= "function" or type(getType) ~= "function" or type(getName) ~= "function" then return nil end
  return count, getType, getName
end

--- The points to list, as { index, name, cost, current }, or nil when none can be flown to.
function FlightListData.Read()
  local count, getType, getName = Readers()
  local getRoutes, getCost = GetNumRoutes, TaxiNodeCost
  if not count or type(getRoutes) ~= "function" or type(getCost) ~= "function" then return nil end
  local points, reachable = {}, false
  for index = 1, count() do
    local kind, name = getType(index), getName(index)
    if (kind == "REACHABLE" or kind == "CURRENT") and type(name) == "string" then
      local point = { index = index, name = name, current = kind == "CURRENT" }
      if not point.current then
        -- The cost of a flight with 2 or more hops reads 0 until its routes have been counted.
        getRoutes(index)
        local cost = getCost(index)
        if type(cost) == "number" and cost > 0 then point.cost = cost end
        reachable = true
      end
      points[#points + 1] = point
    end
  end
  if not reachable then return nil end
  return points
end

--- A string that changes when the points do, or nil when it can't be read. It runs while Blizzard
--  draws routes, so it must never call GetNumRoutes or TaxiNodeCost.
function FlightListData.Signature()
  local count, getType, getName = Readers()
  if not count then return nil end
  local total = count()
  local parts = { tostring(total) }
  for index = 1, total do
    parts[#parts + 1] = tostring(getType(index))
    parts[#parts + 1] = tostring(getName(index))
  end
  return table_concat(parts, "\n")
end
