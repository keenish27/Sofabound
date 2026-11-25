local wow = require("tests.wow_stubs")

describe("TabCycler", function()
  local TC

  local function S(visible, enabled, selected)
    return { visible = visible, enabled = enabled, selected = selected or false }
  end
  local function Row(n, selected)
    local states = {}
    for i = 1, n do states[i] = S(true, true, i == selected) end
    return states
  end

  before_each(function()
    TC = wow.LoadAddon().TabCycler
  end)

  describe("FindTarget", function()
    it("moves to the next and previous tab from the middle", function()
      local states = Row(4, 2)
      assert.equal(3, TC.FindTarget(states, 1))
      assert.equal(1, TC.FindTarget(states, -1))
    end)

    it("stops at the ends", function()
      assert.is_nil(TC.FindTarget(Row(3, 1), -1))
      assert.is_nil(TC.FindTarget(Row(3, 3), 1))
      assert.equal(2, TC.FindTarget(Row(3, 1), 1))
    end)

    it("skips hidden tabs", function()
      local states = Row(4, 1)
      states[2].visible = false
      assert.equal(3, TC.FindTarget(states, 1))
      states = Row(4, 4)
      states[3].visible = false
      assert.equal(2, TC.FindTarget(states, -1))
    end)

    it("skips disabled tabs", function()
      local states = Row(4, 1)
      states[2].enabled = false
      assert.equal(3, TC.FindTarget(states, 1))
      states = Row(4, 4)
      states[3].enabled = false
      assert.equal(2, TC.FindTarget(states, -1))
    end)

    it("returns nil when every other tab is hidden or disabled", function()
      local states = { S(false, true), S(true, true, true), S(true, false) }
      assert.is_nil(TC.FindTarget(states, 1))
      assert.is_nil(TC.FindTarget(states, -1))
    end)

    it("uses a selected tab that is now hidden as the pivot", function()
      local states = Row(5, 3)
      states[3].visible = false
      assert.equal(4, TC.FindTarget(states, 1))
      assert.equal(2, TC.FindTarget(states, -1))
    end)

    it("starts from the ends when nothing is selected", function()
      local states = Row(3)
      assert.equal(1, TC.FindTarget(states, 1))
      assert.equal(3, TC.FindTarget(states, -1))
      states[1].visible = false
      assert.equal(2, TC.FindTarget(states, 1))
    end)

    it("returns nil for an empty list", function()
      assert.is_nil(TC.FindTarget({}, 1))
      assert.is_nil(TC.FindTarget({}, -1))
    end)

    it("returns nil for an invalid offset or states", function()
      local states = Row(3, 2)
      assert.is_nil(TC.FindTarget(states, 0))
      assert.is_nil(TC.FindTarget(states, 2))
      assert.is_nil(TC.FindTarget(states, nil))
      assert.is_nil(TC.FindTarget(states, "1"))
      assert.is_nil(TC.FindTarget(nil, 1))
    end)
  end)

  describe("CanMove", function()
    it("reports both directions at the first tab, last tab and only tab", function()
      assert.same({ false, true }, { TC.CanMove(Row(3, 1)) })
      assert.same({ true, false }, { TC.CanMove(Row(3, 3)) })
      assert.same({ true, true }, { TC.CanMove(Row(3, 2)) })
      assert.same({ false, false }, { TC.CanMove(Row(1, 1)) })
      assert.same({ false, false }, { TC.CanMove({}) })
    end)
  end)

  describe("Snapshot", function()
    local function Tab(opts)
      opts = opts or {}
      local tab = { isDisabled = opts.isDisabled, id = opts.id }
      function tab.IsVisible() return opts.visible ~= false end
      if opts.enabled ~= nil then
        function tab.IsEnabled() return opts.enabled end
      end
      return tab
    end

    it("reads visibility and selection from the tabs", function()
      local tabs = { Tab({ id = 1 }), Tab({ id = 2, visible = false }) }
      local states = TC.Snapshot(tabs, function(tab) return tab.id == 2 end)
      assert.same({ visible = true, selected = false, enabled = true }, states[1])
      assert.same({ visible = false, selected = true, enabled = true }, states[2])
    end)

    it("defaults enabled to not isDisabled and IsEnabled()", function()
      local tabs = { Tab({ isDisabled = true }), Tab({ enabled = false }), Tab({ enabled = true }), Tab() }
      local states = TC.Snapshot(tabs)
      assert.is_false(states[1].enabled)
      assert.is_false(states[2].enabled)
      assert.is_true(states[3].enabled)
      assert.is_true(states[4].enabled)
    end)

    it("uses a custom isEnabled", function()
      local tabs = { Tab({ isDisabled = true }), Tab() }
      local states = TC.Snapshot(tabs, nil, function(tab) return tab.isDisabled == true end)
      assert.is_true(states[1].enabled)
      assert.is_false(states[2].enabled)
    end)

    it("handles nil and empty lists and nil callbacks", function()
      assert.same({}, TC.Snapshot(nil))
      assert.same({}, TC.Snapshot({}))
      local states = TC.Snapshot({ Tab() }, nil, nil)
      assert.is_false(states[1].selected)
    end)
  end)
end)
