-- RingFlyoutButton: finding the tapped gamepad bar button (spec 023 T2: AC14, AC16, AC17).
local wow = require("tests.wow_stubs")

describe("RingFlyoutButton (spec 023 T2)", function()
  local ns, F, bar, buttons, macros, names
  local NAN, INF = 0 / 0, math.huge

  local function AddMacro(ringID)
    local n = ns.RingData.Names(ringID)
    CreateMacro(n.macro, 11, "/click " .. n.button, true)
    return GetMacroIndexByName(n.macro)
  end

  -- Puts ring `ringID`'s macro in the slot this button shows.
  local function Hold(button, ringID)
    wow.actions[button.action] = { type = "macro", id = macros[ringID] }
  end

  -- The button Find picked, as "Top Left 1": every button has its own center (see before_each).
  local function Found(ringID)
    local found = F.Find(ringID or "1")
    return found and names[found.x] or nil
  end

  local function Answer(value) return function() return value end end
  local function Raise() error("raised for the test") end

  before_each(function()
    ns = wow.LoadAndInit()
    wow.InstallMacros()
    wow.InstallActionBar()
    bar = wow.MakeGamepadActionBar()
    buttons = bar.buttons
    F = ns.RingFlyoutButton
    macros, names = {}, {}
    for _, id in ipairs({ "1", "10", "Food" }) do macros[id] = AddMacro(id) end
    local x = 0
    for name, sides in pairs(buttons) do
      for side, list in pairs(sides) do
        for i, button in ipairs(list) do
          x = x + 1
          button.stubCenter, names[x] = { x, 500 + x }, name .. " " .. side .. " " .. i
        end
      end
    end
    wow.chat, wow.actionCalls, wow.macroCalls = {}, {}, {}
  end)

  -- Every test: nothing written, called, hooked, anchored, blocked, changed or printed.
  after_each(function()
    assert.same({}, wow.GamepadActionBarProblems())
    assert.same({}, wow.blocked)
    assert.same({}, wow.chat)
    assert.same({}, wow.uiErrors)
    assert.same({}, wow.errors)
    assert.same({}, wow.actionCalls)
    assert.same({}, wow.macroCalls)
  end)

  it("loads right after RingBarActions.lua and RingPlaceSession.lua", function()
    local pos = {}
    for i, file in ipairs(wow.TocFiles()) do pos[file] = i end
    assert.equal(pos["RingBarActions.lua"] + 2, pos["RingFlyoutButton.lua"])
  end)

  describe("matching (AC14)", function()
    it("no slot holds the macro: nil", function()
      assert.is_nil(F.Find("1"))
      Hold(buttons.Top.Left[1], "Food")
      assert.is_nil(F.Find("1"))
    end)

    it("finds each of the 28 slots that can hold a macro", function()
      for name, sides in pairs(buttons) do
        for side, list in pairs(sides) do
          for i, button in ipairs(list) do
            if button.action and button.action > 0 then
              Hold(button, "1")
              assert.equal(name .. " " .. side .. " " .. i, Found())
              wow.actions[button.action] = nil
            end
          end
        end
      end
    end)

    it("another ring's macro never matches, including 1 and 10", function()
      Hold(buttons.Top.Left[1], "10")
      Hold(buttons.Left.Left[1], "1")
      Hold(buttons.Right.Left[1], "Food")
      assert.equal("Left Left 1", Found("1"))
      assert.equal("Top Left 1", Found("10"))
      assert.equal("Right Left 1", Found("Food"))
      assert.is_nil(Found("food"))
    end)

    it("a macro whose second GetActionInfo value is a spell or item ID still matches by name", function()
      local button = buttons.Right.Right[2]
      wow.actions[button.action] = { type = "macro", id = macros["1"], subType = "spell", spellID = macros["10"] }
      assert.equal("Right Right 2", Found("1"))
      assert.is_nil(Found("10"))
      wow.actions[button.action] = { type = "macro", id = macros["1"], subType = "item", itemID = 5 }
      assert.equal("Right Right 2", Found("1"))
    end)

    it("a hidden button, side, bar, anchor or root doesn't match", function()
      local button = buttons.Left.Right[3]
      Hold(button, "1")
      local root, unit = bar.root, bar.unit
      for _, frame in ipairs({ button, bar.sides.Left.Right, bar.bars.Left, bar.bars.Left.parent, unit, root }) do
        frame:Hide()
        assert.is_nil(F.Find("1"))
        frame:Show()
        assert.equal("Left Right 3", Found())
      end
    end)

    it("compact layout: only the active bar is visible, and it's the one that matches", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Right.Left[1], "1")
      for _, name in ipairs({ "Top", "Left", "Bottom" }) do bar.bars[name]:Hide() end
      wow.SetGamepadActiveBar("Right")
      assert.equal("Right Left 1", Found())
    end)

    it("follows a page change: the button's current action is what's read", function()
      local button = buttons.Top.Left[1]
      Hold(button, "1")
      button.action = button.action + 28
      assert.is_nil(F.Find("1"))
      Hold(button, "1")
      assert.equal("Top Left 1", Found())
    end)

    it("the stance and possess bars aren't searched, even while shown and active", function()
      for _, name in ipairs({ "Stance", "Possess" }) do
        local button = buttons[name].Left[1]
        bar.bars[name]:Show()
        button.action = 1
        button:SetButtonState("PUSHED")
        Hold(button, "1")
        wow.SetGamepadActiveBar(name)
        assert.is_nil(F.Find("1"))
      end
      Hold(buttons.Bottom.Left[1], "1")
      assert.equal("Bottom Left 1", Found())
    end)

    it("action 0 and every other action that isn't a positive integer are never looked up", function()
      local looked = {}
      _G.GetActionInfo = function(slot)
        looked[#looked + 1] = slot
        return "macro", macros["1"]
      end
      for _, sides in pairs(buttons) do
        for _, list in pairs(sides) do
          for _, button in ipairs(list) do button.action = nil end
        end
      end
      for _, bad in ipairs({ 0, -1, 1.5, NAN, INF, -INF, "157", true, {} }) do
        buttons.Top.Right[1].action = bad
        assert.is_nil(F.Find("1"))
      end
      assert.same({}, looked)
    end)

    it("a ring ID that's missing, invalid or secret finds nothing", function()
      Hold(buttons.Top.Left[1], "1")
      for _, bad in ipairs({ 1, true, {}, "", "nope" }) do assert.is_nil(F.Find(bad)) end
      assert.is_nil(F.Find(nil))
      _G.issecretvalue = function(v) return v == "1" end
      assert.is_nil(F.Find("1"))
    end)
  end)

  describe("choosing among several (AC14)", function()
    it("bar order is Top, Left, Right, Bottom; then Left 1 to 4, then Right 1 to 4", function()
      wow.SetGamepadActiveBar(nil)
      local order = {}
      for _, name in ipairs({ "Top", "Left", "Right", "Bottom" }) do
        for _, side in ipairs({ "Left", "Right" }) do
          for i = 1, 4 do
            local button = buttons[name][side][i]
            if button.action > 0 then
              order[#order + 1] = { button = button, name = name .. " " .. side .. " " .. i }
              Hold(button, "1")
            end
          end
        end
      end
      assert.equal(28, #order)
      for _, entry in ipairs(order) do
        assert.equal(entry.name, Found())
        wow.actions[entry.button.action] = nil
      end
      assert.is_nil(F.Find("1"))
    end)

    it("pushed wins, even on a bar that isn't active", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Bottom.Right[4], "1")
      assert.equal("Top Left 1", Found())
      buttons.Bottom.Right[4]:SetButtonState("PUSHED")
      assert.equal("Bottom Right 4", Found())
    end)

    it("the active bar breaks a tie between pushed buttons, then order does", function()
      for _, button in ipairs({ buttons.Top.Left[2], buttons.Right.Left[3], buttons.Right.Right[1] }) do
        Hold(button, "1")
        button:SetButtonState("PUSHED")
      end
      wow.SetGamepadActiveBar("Right")
      assert.equal("Right Left 3", Found())
      wow.SetGamepadActiveBar("Left") -- none of them is on it
      assert.equal("Top Left 2", Found())
    end)

    it("with none pushed, the active bar wins, then order", function()
      Hold(buttons.Top.Left[2], "1")
      Hold(buttons.Left.Left[4], "1")
      Hold(buttons.Left.Right[1], "1")
      wow.SetGamepadActiveBar("Left")
      assert.equal("Left Left 4", Found())
      wow.SetGamepadActiveBar("Stance")
      assert.equal("Top Left 2", Found())
    end)

    it("a pushed button that's hidden or holds something else doesn't count", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Left.Left[1], "1")
      buttons.Left.Left[1]:SetButtonState("PUSHED")
      buttons.Left.Left[1]:Hide()
      Hold(buttons.Right.Left[1], "10")
      buttons.Right.Left[1]:SetButtonState("PUSHED")
      assert.equal("Top Left 1", Found())
    end)
  end)

  describe("the result", function()
    it("has the button's raw center, its scale and its shape, and nothing else (AC16)", function()
      local square, circle = buttons.Top.Left[1], buttons.Left.Right[1]
      Hold(square, "1")
      square.stubCenter, square.effectiveScale = { 12.5, 34 }, 0.8
      assert.same({ x = 12.5, y = 34, scale = 0.8, shape = "square" }, F.Find("1"))
      Hold(circle, "Food")
      circle.stubCenter, circle.effectiveScale = { -3, 0 }, 1.5
      assert.same({ x = -3, y = 0, scale = 1.5, shape = "circular" }, F.Find("Food"))
    end)

    it("is a new table every time, read again every time", function()
      local button = buttons.Top.Left[1]
      Hold(button, "1")
      local first = F.Find("1")
      first.x = 999
      button.stubCenter = { 7, 8 }
      local second = F.Find("1")
      assert.are_not.equal(first, second)
      assert.same({ x = 7, y = 8, scale = 1, shape = "square" }, second)
    end)

    it("a shape that's missing, unknown, invalid, secret or raises is circular (AC16)", function()
      local button = buttons.Top.Left[1]
      Hold(button, "1")
      local secret = {}
      _G.issecretvalue = function(v) return rawequal(v, secret) or v == "Square" end
      for _, fault in ipairs({ Answer(nil), Answer("Circle"), Answer("square"), Answer(5), Answer({}), Answer(secret),
        Answer("Square"), Raise }) do
        button.faults.activeButtonShape = fault
        assert.equal("circular", F.Find("1").shape)
      end
    end)
  end)

  describe("missing, invalid, secret or raising data (AC14)", function()
    local SECRET
    before_each(function()
      -- Any use of it but passing it on raises, where plain Lua allows that.
      SECRET = setmetatable({}, {
        __index = Raise, __newindex = Raise, __eq = Raise, __lt = Raise, __le = Raise, __concat = Raise,
        __add = Raise, __sub = Raise, __mul = Raise, __div = Raise, __mod = Raise, __unm = Raise, __call = Raise,
        __tostring = Raise,
      })
      _G.issecretvalue = function(v) return rawequal(v, SECRET) end
    end)

    local function BadFields() return { Answer(nil), Answer(5), Answer("x"), Answer(false), Answer(SECRET), Raise } end
    -- A method that's missing or not a function, then one that raises or returns something bad.
    local function BadMethods(...)
      local list = BadFields()
      list[#list + 1] = Answer(Raise)
      list[#list + 1] = Answer(function() end)
      list[#list + 1] = Answer(function() return SECRET, SECRET end)
      for _, value in ipairs({ ... }) do list[#list + 1] = Answer(function() return value, value end) end
      return list
    end

    it("the root frame or PageUnit: nil", function()
      Hold(buttons.Top.Left[1], "1")
      local root = _G.GamepadMainActionBarFrame
      for _, fault in ipairs(BadFields()) do
        bar.root.faults.PageUnit = fault
        assert.is_nil(F.Find("1"))
      end
      bar.root.faults.PageUnit = nil
      for _, value in ipairs({ 5, "x", true, {}, SECRET }) do
        _G.GamepadMainActionBarFrame = value
        assert.is_nil(F.Find("1"))
      end
      _G.GamepadMainActionBarFrame = nil
      assert.is_nil(F.Find("1"))
      _G.GamepadMainActionBarFrame = root
      assert.equal("Top Left 1", Found())
    end)

    it("an anchor, bar, side or button: skipped, and the search goes on", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Bottom.Right[4], "1")
      for _, case in ipairs({ { bar.unit, "TopCenteredAnchor" }, { bar.bars.Top.parent, "Bar" },
        { bar.bars.Top, "Left" }, { bar.sides.Top.Left, "ActionButton1" } }) do
        for i, fault in ipairs(BadFields()) do
          case[1].faults[case[2]] = fault
          assert.equal("Bottom Right 4", Found(), case[2] .. " " .. i)
        end
        case[1].faults[case[2]] = nil
      end
      assert.equal("Top Left 1", Found())
    end)

    it("action or IsVisible: only that button is skipped", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Top.Left[2], "1")
      for i, fault in ipairs(BadFields()) do
        buttons.Top.Left[1].faults.action = fault
        assert.equal("Top Left 2", Found(), "action " .. i)
      end
      buttons.Top.Left[1].faults.action = nil
      for i, fault in ipairs(BadMethods(false, 1, "true", {})) do
        buttons.Top.Left[1].faults.IsVisible = fault
        assert.equal("Top Left 2", Found(), "IsVisible " .. i)
      end
    end)

    it("GetButtonState: the button counts as not pushed", function()
      local first, second = buttons.Top.Left[1], buttons.Left.Left[1]
      for _, button in ipairs({ first, second }) do
        Hold(button, "1")
        button:SetButtonState("PUSHED")
      end
      assert.equal("Top Left 1", Found())
      for i, fault in ipairs(BadMethods("NORMAL", "DISABLED", "pushed", true, 1)) do
        first.faults.GetButtonState = fault
        second.faults.GetButtonState = nil
        assert.equal("Left Left 1", Found(), "one " .. i)
        second.faults.GetButtonState = fault -- neither is pushed: the active bar (Top) decides
        assert.equal("Top Left 1", Found(), "both " .. i)
      end
    end)

    it("activeBar: that rule is skipped", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Left.Left[1], "1")
      wow.SetGamepadActiveBar("Left")
      assert.equal("Left Left 1", Found())
      for i, fault in ipairs(BadFields()) do
        bar.unit.faults.activeBar = fault
        assert.equal("Top Left 1", Found(), "activeBar " .. i)
      end
    end)

    it("activeBar and a bar both missing: the other bars are still searched", function()
      wow.SetGamepadActiveBar(nil)
      bar.unit.faults.TopCenteredAnchor = Answer(nil)
      Hold(buttons.Left.Left[1], "1")
      assert.equal("Left Left 1", Found())
    end)

    it("the chosen button's center or scale: nil, without trying the next button", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Left.Left[1], "1")
      for _, method in ipairs({ "GetCenter", "GetEffectiveScale" }) do
        for i, fault in ipairs(BadMethods(NAN, INF, -INF, "5", true, {})) do
          buttons.Top.Left[1].faults[method] = fault
          assert.is_nil(F.Find("1"), method .. " " .. i)
        end
        buttons.Top.Left[1].faults[method] = nil
      end
      for _, scale in ipairs({ 0, -1 }) do
        buttons.Top.Left[1].effectiveScale = scale
        assert.is_nil(F.Find("1"))
      end
      buttons.Top.Left[1].effectiveScale = nil
      for _, case in ipairs({ { 5 }, { nil, 5 }, { SECRET, 5 }, { 5, SECRET }, { 5, NAN } }) do
        buttons.Top.Left[1].faults.GetCenter = Answer(function() return case[1], case[2] end)
        assert.is_nil(F.Find("1"))
      end
      -- A bad center on a button that isn't chosen changes nothing.
      buttons.Left.Left[1]:SetButtonState("PUSHED")
      assert.equal("Left Left 1", Found())
    end)

    it("GetActionInfo, GetActionText and GetMacroInfo: no match, or the fallback RingBarActions uses", function()
      local button = buttons.Top.Left[1]
      Hold(button, "1")
      local getInfo = _G.GetActionInfo
      for _, bad in ipairs({ Raise, function() end, Answer(SECRET), Answer(5),
        function() return "macro", SECRET end, function() return "macro", macros["1"], SECRET end }) do
        _G.GetActionInfo = bad
        assert.is_nil(F.Find("1"))
      end
      _G.GetActionInfo = nil
      assert.is_nil(F.Find("1"))
      _G.GetActionInfo = getInfo
      -- Without the slot's text, a macro index that can be trusted gives the name.
      for _, bad in ipairs({ Raise, function() end, Answer(SECRET), Answer(5), Answer("") }) do
        _G.C_ActionBar.GetActionText = bad
        assert.equal("Top Left 1", Found())
      end
      for _, api in ipairs({ false, {}, 5 }) do
        _G.C_ActionBar = api or nil
        assert.equal("Top Left 1", Found())
      end
      for _, bad in ipairs({ Raise, function() end, Answer(SECRET), Answer(5), false }) do
        _G.GetMacroInfo = bad or nil
        assert.is_nil(F.Find("1"))
      end
    end)

    -- Like the client's, these secrets keep their type and would be accepted if they weren't
    -- checked. Makes issecretvalue answer true for exactly the given values.
    local function MarkSecret(...)
      local list = { ... }
      _G.issecretvalue = function(v)
        for _, secret in ipairs(list) do
          if rawequal(v, secret) then return true end
        end
        return false
      end
    end

    it("a secret number for the center's x, its y or the scale: nil", function()
      local button = buttons.Top.Left[1]
      Hold(button, "1")
      Hold(buttons.Left.Left[1], "1")
      button.stubCenter, button.effectiveScale = { 1234.5, 2345.5 }, 0.75
      assert.same({ x = 1234.5, y = 2345.5, scale = 0.75, shape = "square" }, F.Find("1"))
      for _, secret in ipairs({ 1234.5, 2345.5, 0.75 }) do
        MarkSecret(secret)
        assert.is_nil(F.Find("1"), "secret " .. secret)
      end
    end)

    it("a secret \"PUSHED\" counts as not pushed, and a secret true from IsVisible as hidden", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Left.Left[1], "1")
      buttons.Left.Left[1]:SetButtonState("PUSHED")
      assert.equal("Left Left 1", Found())
      MarkSecret("PUSHED")
      assert.equal("Top Left 1", Found())
      MarkSecret(true)
      assert.is_nil(F.Find("1"))
    end)

    it("a secret number for action: only that button is skipped", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Top.Left[2], "1")
      MarkSecret(buttons.Top.Left[1].action)
      assert.equal("Top Left 2", Found())
    end)

    it("a secret root or PageUnit: nil. A secret anchor, bar, side or button: skipped", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Bottom.Right[4], "1")
      assert.equal("Top Left 1", Found())
      for _, frame in ipairs({ bar.root, bar.unit }) do
        MarkSecret(bar.proxies[frame])
        assert.is_nil(F.Find("1"))
      end
      for _, frame in ipairs({ bar.bars.Top.parent, bar.bars.Top, bar.sides.Top.Left, buttons.Top.Left[1] }) do
        MarkSecret(bar.proxies[frame])
        assert.equal("Bottom Right 4", Found())
      end
    end)

    it("a secret activeBar that is one of the bars: that rule is skipped, and the bar is still searched", function()
      Hold(buttons.Top.Left[1], "1")
      Hold(buttons.Left.Left[1], "1")
      wow.SetGamepadActiveBar("Left")
      assert.equal("Left Left 1", Found())
      -- The frame is secret only when read from activeBar. It's plain again once the search reads the
      -- first anchor, so the same frame read as LeftCenteredAnchor.Bar can still be used.
      local left, top = bar.proxies[bar.bars.Left], bar.proxies[bar.bars.Top.parent]
      local secretNow = false
      bar.unit.faults.activeBar = function()
        secretNow = true
        return left
      end
      bar.unit.faults.TopCenteredAnchor = function()
        secretNow = false
        return top
      end
      _G.issecretvalue = function(v) return secretNow and rawequal(v, left) end
      assert.equal("Top Left 1", Found())
      buttons.Top.Left[1]:Hide()
      assert.equal("Left Left 1", Found())
    end)

    it("a secret method is never called", function()
      local button = buttons.Top.Left[1]
      Hold(button, "1")
      local calls = 0
      local function Method()
        calls = calls + 1
        return true
      end
      button.faults.IsVisible = Answer(Method)
      assert.equal("Top Left 1", Found())
      assert.equal(1, calls)
      MarkSecret(Method)
      assert.is_nil(F.Find("1"))
      assert.equal(1, calls)
    end)

    it("works without issecretvalue", function()
      Hold(buttons.Top.Left[1], "1")
      _G.issecretvalue = nil
      assert.equal("Top Left 1", Found())
    end)
  end)

  describe("read-only, in and out of combat (AC17)", function()
    local ALLOWED = {
      PageUnit = true, TopCenteredAnchor = true, LeftCenteredAnchor = true, RightCenteredAnchor = true,
      BottomCenteredAnchor = true, Bar = true, Left = true, Right = true, ActionButton1 = true,
      ActionButton2 = true, ActionButton3 = true, ActionButton4 = true, activeBar = true, action = true,
      activeButtonShape = true, IsVisible = true, GetButtonState = true, GetCenter = true,
      GetEffectiveScale = true,
    }

    -- Fails if `value`, or anything in it, is one of the fake bars' frames.
    local function NoFrames(value)
      for raw, proxy in pairs(bar.proxies) do
        assert.is_false(rawequal(value, raw) or rawequal(value, proxy), "holds a Blizzard frame")
      end
      if type(value) == "table" then
        for k, v in pairs(value) do
          NoFrames(k)
          NoFrames(v)
        end
      end
    end

    for _, inCombat in ipairs({ false, true }) do
      it("reads only the allowed names, creates nothing " .. (inCombat and "in combat" or "out of combat"), function()
        Hold(buttons.Top.Left[1], "1")
        Hold(buttons.Bottom.Right[2], "1")
        buttons.Bottom.Right[2]:SetButtonState("PUSHED")
        wow.inCombat = inCombat
        bar.reads = {}
        local state, frames = bar, #wow.frames
        local seen = {}
        for _, proxy in pairs(state.proxies) do
          local meta = getmetatable(proxy)
          local index = meta.__index
          meta.__index = function(t, key)
            seen[key] = true
            return index(t, key)
          end
        end
        local found = F.Find("1")
        assert.equal("Bottom Right 2", names[found.x])
        NoFrames(found)
        assert.equal(frames, #wow.frames)
        for key in pairs(seen) do assert.is_true(ALLOWED[key], "read " .. tostring(key)) end
        for key in pairs(ALLOWED) do assert.is_true(seen[key], "never read " .. key) end
      end)
    end

    it("Find leaves the module and every field of the addon table as they were", function()
      local function Copy(source)
        local copy = {}
        for key, value in pairs(source) do copy[key] = value end
        return copy
      end
      local function AssertSame(before, now, what)
        for key, value in pairs(now) do
          assert.is_true(rawequal(before[key], value), what .. "." .. tostring(key) .. " was added or replaced")
        end
        for key in pairs(before) do assert.is_not_nil(now[key], what .. "." .. tostring(key) .. " was removed") end
      end
      local addon, module = Copy(ns), Copy(F)
      local function Check()
        assert.is_true(rawequal(F, ns.RingFlyoutButton))
        for key, value in pairs(ns.RingFlyoutButton) do assert.equal("function", type(value), key) end
        AssertSame(addon, ns, "ns")
        AssertSame(module, F, "RingFlyoutButton")
      end
      for _, inCombat in ipairs({ false, true }) do
        wow.inCombat = inCombat
        wow.actions = {}
        assert.is_nil(F.Find("1"))
        Check()
        Hold(buttons.Top.Left[1], "1")
        assert.equal("Top Left 1", Found())
        Check()
      end
    end)

    it("keeps no frame: the module holds only functions, and a later bar frame is used", function()
      Hold(buttons.Top.Left[1], "1")
      assert.equal("Top Left 1", Found())
      for key, value in pairs(F) do assert.equal("function", type(value), key) end
      -- No function in the file keeps one either.
      local checked = {}
      local function CheckUpvalues(fn)
        if checked[fn] then return end
        checked[fn] = true
        for i = 1, 60 do
          local name, value = debug.getupvalue(fn, i)
          if not name then return end
          if type(value) == "function" then
            CheckUpvalues(value)
          elseif name ~= "ns" then
            NoFrames(value)
          end
        end
      end
      CheckUpvalues(F.Find)
      local root = _G.GamepadMainActionBarFrame
      _G.GamepadMainActionBarFrame = nil
      assert.is_nil(F.Find("1"))
      _G.GamepadMainActionBarFrame = root
      assert.equal("Top Left 1", Found())
    end)
  end)
end)
