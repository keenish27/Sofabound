local wow = require("tests.wow_stubs")

local function Point(name, kind, cost, hops)
  return { name = name, type = kind or "REACHABLE", cost = cost or 100, hops = hops or 1 }
end

local function Listed(index, name, current)
  return { index = index, name = name, current = current or false }
end

--- The slots as strings: "[Zone]" for a heading, "label#index" for a point.
local function Rows(state)
  local rows = {}
  for i, slot in ipairs(state.slots) do
    rows[i] = slot.heading and ("[" .. slot.heading .. "]") or (slot.label .. "#" .. slot.point.index)
  end
  return rows
end

local function Selected(state)
  local slot = state.selected and state.slots[state.selected]
  return slot and slot.point.index
end

describe("FlightListData (spec 039 T1)", function()
  local ns
  before_each(function()
    ns = wow.LoadAddon()
    wow.MakeTaxiMap({
      Point("Far, Barrens", "REACHABLE", 1521, 3),
      Point("Here, Barrens", "CURRENT", 0, 0),
      Point("Away, Durotar", "UNREACHABLE"),
      Point("Nub, Durotar", "DISTANT"),
      Point("Free, Durotar", "REACHABLE", 0),
      Point("Near, Durotar", "REACHABLE", 110),
    })
  end)

  it("reads the reachable and current points with every price right on the first read", function()
    assert.same({
      { index = 1, name = "Far, Barrens", current = false, cost = 1521 },
      { index = 2, name = "Here, Barrens", current = true },
      { index = 5, name = "Free, Durotar", current = false },
      { index = 6, name = "Near, Durotar", current = false, cost = 110 },
    }, ns.FlightListData.Read())
    for _, call in ipairs(wow.taxiCalls) do
      assert.is_true(call.index == 1 or call.index == 5 or call.index == 6, call.method .. " " .. call.index)
    end
    assert.same({}, wow.takenTaxiNodes)
  end)

  it("lists nothing without a reachable point", function()
    wow.SetTaxiPoints({ Point("Here, Barrens", "CURRENT"), Point("Away, Durotar", "UNREACHABLE") })
    assert.is_nil(ns.FlightListData.Read())
  end)

  it("lists nothing when a function is missing", function()
    for _, name in ipairs({ "NumTaxiNodes", "TaxiNodeGetType", "TaxiNodeName", "GetNumRoutes", "TaxiNodeCost" }) do
      local fn = _G[name]
      _G[name] = nil
      assert.is_nil(ns.FlightListData.Read(), name)
      _G[name] = fn
    end
  end)

  it("signs the points by count, type and name without reading routes or costs", function()
    local points = { Point("Far, Barrens", "REACHABLE", 100, 2), Point("Here, Barrens", "CURRENT") }
    wow.SetTaxiPoints(points)
    local first = ns.FlightListData.Signature()
    assert.equal(first, ns.FlightListData.Signature())
    points[1].type = "DISTANT"
    local retyped = ns.FlightListData.Signature()
    assert.are_not.equal(first, retyped)
    points[1].name = "Farther, Barrens"
    assert.are_not.equal(retyped, ns.FlightListData.Signature())
    assert.same({}, wow.taxiCalls)
    _G.TaxiNodeName = nil
    assert.is_nil(ns.FlightListData.Signature())
  end)
end)

describe("FlightListState (spec 039 T1)", function()
  local State
  before_each(function() State = wow.LoadAddon().FlightListState end)

  -- Drawn: [Barrens] 2 Crossroads, 3 ratchet, [durotar] 5 Orgrimmar.
  local function Sample()
    return { Listed(1, "Orgrimmar, durotar"), Listed(2, "ratchet, Barrens"),
      Listed(3, "Crossroads, Barrens", true) }
  end

  it("sorts zones and points A to Z ignoring case, with Other last", function()
    local state = State.New({
      Listed(1, "zeta, stranglethorn"), Listed(2, "Booty Bay, Stranglethorn Vale"), Listed(3, "Loose"),
      Listed(4, "beta, Barrens"), Listed(5, "Alpha, Barrens"), Listed(6, "Trailing, "), Listed(7, ", Leading"),
      Listed(8, "Gate, North, Ashenvale"),
    }, "Other")
    assert.same({ "[Ashenvale]", "Gate, North#8", "[Barrens]", "Alpha#5", "beta#4", "[stranglethorn]", "zeta#1",
      "[Stranglethorn Vale]", "Booty Bay#2", "[Other]", ", Leading#7", "Loose#3", "Trailing, #6" }, Rows(state))
  end)

  it("has no headings when no name has a zone", function()
    assert.same({ "alpha#2", "Beta#1" }, Rows(State.New({ Listed(1, "Beta"), Listed(2, "alpha") }, "Other")))
  end)

  it("keeps two points with the same name apart, in index order", function()
    local state = State.New({ Listed(9, "Post, Barrens"), Listed(4, "Post, Barrens") }, "Other")
    assert.same({ "[Barrens]", "Post#4", "Post#9" }, Rows(state))
  end)

  it("starts on the current point, or the first without one, and moves to the ends", function()
    local state = State.New(Sample(), "Other")
    assert.equal("list", state.area)
    assert.equal(3, Selected(state))
    assert.is_false(State.CanFly(state))
    assert.is_false(State.Move(state, -1))
    assert.equal(3, Selected(state))
    assert.is_true(State.Move(state, 1))
    assert.equal(2, Selected(state))
    assert.is_true(State.CanFly(state))
    assert.is_true(State.Move(state, 1)) -- over the durotar heading
    assert.equal(1, Selected(state))
    assert.is_false(State.Move(state, 1))
    assert.is_true(State.Move(state, -1))
    assert.equal(2, Selected(state))
    assert.equal(state.selected, state.last)
    local plain = State.New({ Listed(1, "B, Zone"), Listed(2, "A, Zone") }, "Other")
    assert.equal(2, Selected(plain))
  end)

  it("follows the cursor, and going back to the list selects the last row", function()
    local state = State.New(Sample(), "Other")
    State.SetArea(state, "map")
    State.Follow(state, 1)
    assert.equal(1, Selected(state))
    for _, index in ipairs({ 99, "nil" }) do
      State.Follow(state, tonumber(index))
      assert.is_nil(state.selected)
      assert.is_false(State.CanFly(state))
    end
    State.SetArea(state, "list")
    assert.equal(1, Selected(state))
  end)

  it("keeps the selection through new points while it is still there", function()
    local state = State.New(Sample(), "Other")
    State.Move(state, 1)
    local points = Sample()
    points[#points + 1] = Listed(4, "Astranaar, Ashenvale")
    State.SetPoints(state, points)
    assert.equal(2, Selected(state))
    assert.equal(state.selected, state.last)

    -- Gone, then the same index under another name: the current point each time.
    for _, change in ipairs({ { Sample()[1], Sample()[3] },
        { Sample()[1], Listed(2, "Renamed, Barrens"), Sample()[3] } }) do
      local other = State.New(Sample(), "Other")
      State.Move(other, 1)
      State.SetPoints(other, change)
      assert.equal(3, Selected(other))
      assert.equal(other.selected, other.last)
    end
  end)

  it("prefers the current point over the first row", function()
    local function Points(second)
      local points = { Listed(1, "Alpha, Barrens"), Listed(3, "Zeta, Durotar", true) }
      points[#points + 1] = second and Listed(2, second) or nil
      return points
    end
    -- Gone, then the same index under another name.
    for _, renamed in ipairs({ false, "Gamma, Barrens" }) do
      local state = State.New(Points("Beta, Barrens"), "Other")
      assert.equal(3, Selected(state))
      State.Move(state, -1)
      assert.equal(2, Selected(state))
      State.SetPoints(state, Points(renamed))
      assert.equal(3, Selected(state))
      assert.equal(state.selected, state.last)
    end
  end)

  it("keeps the area and an unlisted cursor through new points", function()
    local state = State.New(Sample(), "Other")
    State.SetArea(state, "map")
    State.Follow(state, 1)
    State.Follow(state, nil)
    local points = Sample()
    points[#points + 1] = Listed(4, "Astranaar, Ashenvale")
    State.SetPoints(state, points)
    assert.equal("map", state.area)
    assert.is_nil(state.selected)
    State.SetArea(state, "list")
    assert.equal(1, Selected(state))
  end)
end)
