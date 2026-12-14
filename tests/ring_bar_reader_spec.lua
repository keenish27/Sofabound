-- RingBarReader: the active bar's storage slots and the page (spec 033 T1: AC7 c, i).
local wow = require("tests.wow_stubs")

describe("RingBarReader (spec 033 T1)", function()
  local R, bar

  local function Raise() error("raised for the test") end

  before_each(function()
    local ns = wow.LoadAndInit()
    wow.InstallActionBar()
    bar = wow.MakeGamepadActionBar()
    wow.AllowBarReads()
    wow.chat = {}
    R = ns.RingBarReader
  end)

  -- Every test: nothing written, hooked, anchored, called but the reads, blocked or printed.
  after_each(function()
    assert.same({}, wow.GamepadActionBarProblems())
    assert.same({}, wow.blocked)
    assert.same({}, wow.actionCalls)
    assert.same({}, wow.chat)
    assert.same({}, wow.errors)
  end)

  it("reads each of the 8 buttons on each bar and page; the Top face buttons are 0", function()
    for page = 1, 3 do
      wow.SetGamepadPage(page)
      assert.equal(page, R.Page())
      local start = 157 + 28 * (page - 1)
      for name, first in pairs({ Top = start, Left = start + 4, Right = start + 12, Bottom = start + 20 }) do
        wow.SetGamepadActiveBar(name)
        for index = 1, 8 do
          local expected = name == "Top" and index > 4 and 0 or first + index - 1
          assert.equal(expected, R.ActiveSlot(index), name .. " " .. index)
        end
      end
    end
  end)

  it("reads a stance bar's own slots, and the same in combat", function()
    for side, offset in pairs({ Left = 0, Right = 4 }) do
      for i, button in ipairs(bar.buttons.Stance[side]) do button:SetID(300 + offset + i) end
    end
    wow.SetGamepadActiveBar("Stance")
    for index = 1, 8 do assert.equal(300 + index, R.ActiveSlot(index)) end
    wow.inCombat = true
    assert.equal(301, R.ActiveSlot(1))
  end)

  it("the possess bar reads pet slot numbers, and the special page reads 4", function()
    wow.SetGamepadActiveBar("Possess")
    wow.SetGamepadPage(4)
    for index = 1, 8 do assert.equal(wow.gamepadFirstPetSlot + index - 1, R.ActiveSlot(index)) end
    assert.equal(4, R.Page())
  end)

  it("IsShortcutsActive is true only while that bar is the active one, in combat too", function()
    for name in pairs(bar.bars) do
      wow.SetGamepadActiveBar(name)
      assert.equal(name == "Shortcuts", R.IsShortcutsActive(), name)
    end
    wow.SetGamepadActiveBar("Shortcuts")
    wow.inCombat = true
    assert.is_true(R.IsShortcutsActive())
  end)

  it("IsShortcutsActive is false when a part is missing, raises, or is secret or something else", function()
    wow.SetGamepadActiveBar("Shortcuts")
    local secret, shortcuts = {}, bar.proxies[bar.bars.Shortcuts]
    _G.issecretvalue = function(value) return value == secret end
    local function Returns(value) return function() return value end end
    local BAD = { missing = Returns(nil), raises = Raise, secret = Returns(secret), text = Returns("x"),
      off = Returns(false) }
    for _, part in ipairs({ { bar.root, "PageUnit" }, { bar.unit, "ShortcutsActionBar" },
      { bar.unit, "GetActiveBar" } }) do
      for what, fault in pairs(BAD) do
        part[1].faults[part[2]] = fault
        assert.is_false(R.IsShortcutsActive(), part[2] .. " " .. what)
      end
      part[1].faults[part[2]] = nil
      assert.is_true(R.IsShortcutsActive())
    end
    for what, answer in pairs(BAD) do
      bar.unit.faults.GetActiveBar = Returns(answer)
      assert.is_false(R.IsShortcutsActive(), "answer " .. what)
      bar.unit.faults.ShortcutsActionBar = answer ~= Raise and answer or nil -- both bad, and equal
      assert.is_false(R.IsShortcutsActive(), "both " .. what)
      bar.unit.faults.ShortcutsActionBar = nil
    end
    bar.unit.faults.GetActiveBar = nil
    -- A secret frame isn't compared, even when both reads give the same one.
    _G.issecretvalue = function(value) return value == shortcuts end
    assert.is_false(R.IsShortcutsActive())
    _G.issecretvalue = nil
    for _, frame in ipairs({ "text", 5, false }) do
      _G.GamepadMainActionBarFrame = frame
      assert.is_false(R.IsShortcutsActive())
    end
    _G.GamepadMainActionBarFrame = nil
    assert.is_false(R.IsShortcutsActive())
  end)

  it("is nil for a bad index, with nothing read", function()
    bar.reads = {}
    for _, index in ipairs({ 0, 9, 1.5, "1", -1 }) do assert.is_nil(R.ActiveSlot(index)) end
    assert.is_nil(R.ActiveSlot(nil))
    assert.same({}, bar.reads)
  end)

  it("is nil for a missing frame, part or active bar", function()
    wow.SetGamepadActiveBar(nil)
    assert.is_nil(R.ActiveSlot(1))
    bar.root.faults.PageUnit = function() return nil end
    assert.is_nil(R.ActiveSlot(1))
    assert.is_nil(R.Page())
    for _, bad in ipairs({ "text", 5, false }) do
      _G.GamepadMainActionBarFrame = bad
      assert.is_nil(R.ActiveSlot(1))
      assert.is_nil(R.Page())
    end
    _G.GamepadMainActionBarFrame = nil
    assert.is_nil(R.ActiveSlot(1))
    assert.is_nil(R.Page())
  end)

  it("is nil when a method is missing, raises, or answers a secret or something else", function()
    local secret = {}
    _G.issecretvalue = function(value) return value == secret end
    local button = bar.buttons.Top.Left[1]
    local function Returns(value) return function() return function() return value end end end
    for _, part in ipairs({ { bar.unit, "GetActiveBar" }, { bar.bars.Top, "GetActionButtonByIndex" },
      { button, "GetID" }, { bar.unit, "GetCurrentPage" } }) do
      local frame, key = part[1], part[2]
      local read = key == "GetCurrentPage" and R.Page or function() return R.ActiveSlot(1) end
      assert.is_number(read())
      for what, fault in pairs({ missing = function() return nil end, ["unreadable"] = Raise,
        raises = function() return Raise end, secretMethod = function() return secret end,
        secretAnswer = Returns(secret), text = Returns("157"), none = Returns(nil) }) do
        frame.faults[key] = fault
        assert.is_nil(read(), key .. " " .. what)
      end
      frame.faults[key] = nil
    end
  end)

  it("calls only the four read methods and keeps no frame", function()
    bar.readCalls = {}
    R.ActiveSlot(2)
    R.Page()
    R.IsShortcutsActive()
    assert.same({ "GetActiveBar", "GetActionButtonByIndex", "GetID", "GetCurrentPage", "GetActiveBar" }, bar.readCalls)
    for key, value in pairs(R) do assert.equal("function", type(value), key) end
    for _, fn in ipairs({ R.ActiveSlot, R.Page, R.IsShortcutsActive }) do
      for i = 1, 20 do
        local name, value = debug.getupvalue(fn, i)
        if not name then break end
        assert.is_true(type(value) ~= "table", name)
      end
    end
  end)
end)
