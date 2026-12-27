-- OwnWindows: the one list of Sofabound's windows that take the controller keys.
local wow = require("tests.wow_stubs")

describe("OwnWindows", function()
  local NAMES = { "RingEditor", "SettingsWindow", "WhatsNew" }
  local ns, Own

  before_each(function()
    ns = wow.LoadAndInit()
    Own = ns.OwnWindows
  end)

  local function Raise() error("no") end

  it("lists every module that can hold the keys", function()
    local found = {}
    for name, module in pairs(ns) do
      if type(module) == "table" and type(module.HoldsKeys) == "function" then
        found[#found + 1] = name
        local real = module.HoldsKeys
        module.HoldsKeys = function() return true end
        assert.is_true(Own.AnyHoldsKeys(), name)
        module.HoldsKeys = real
        assert.is_function(module.Close, name)
        assert.is_function(module.IsShown, name)
      end
    end
    table.sort(found)
    assert.same(NAMES, found)
  end)

  it("AnyHoldsKeys is false with none, nil with one unreadable, and true with one that holds them", function()
    assert.is_false(Own.AnyHoldsKeys())
    ns.RingEditor.HoldsKeys = Raise
    assert.is_nil(Own.AnyHoldsKeys())
    ns.WhatsNew.HoldsKeys = function() return true end
    assert.is_true(Own.AnyHoldsKeys())
  end)

  it("counts a missing window, or one without the function, as not holding them", function()
    ns.RingEditor, ns.SettingsWindow = nil, true
    ns.WhatsNew.HoldsKeys = nil
    assert.is_false(Own.AnyHoldsKeys())
  end)

  it("AnyShown sees each window", function()
    assert.is_false(Own.AnyShown())
    for _, name in ipairs(NAMES) do
      local real = ns[name].IsShown
      ns[name].IsShown = function() return true end
      assert.is_true(Own.AnyShown(), name)
      ns[name].IsShown = real
    end
  end)

  it("CloseOthers closes every window but the named one, and skips a missing one", function()
    local closed = {}
    for _, name in ipairs(NAMES) do
      ns[name].Close = function() closed[#closed + 1] = name end
    end
    for _, name in ipairs(NAMES) do
      closed = {}
      Own.CloseOthers(name)
      local expected = {}
      for _, other in ipairs(NAMES) do
        if other ~= name then expected[#expected + 1] = other end
      end
      assert.same(expected, closed)
    end
    ns.RingEditor, closed = nil, {}
    Own.CloseOthers("WhatsNew")
    assert.same({ "SettingsWindow" }, closed)
  end)
end)
