-- Placing a ring on the action bar (spec 033 T3), through real key presses: RingEditorPlace.lua with the
-- editor, the Place panel and the bar calls on the client stubs. AC7, AC9 (placing), AC11, and spec 035.
local wow = require("tests.wow_stubs")

local PANEL = "SofaboundRing_PlacePanel"
local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local HINT = "Drag the ring onto an action bar to place it."
local CANT_MOVE = "That action can't be moved. Nothing changed."
local JUMP = "Blizzard doesn't allow changing Jump (A)."
local X_LOCKED = "Blizzard doesn't allow changing Interact (X)."
local NOT_BACK = "Couldn't put %s back on your action bar."
local DOT = " \194\183 "
local LT, RT = "PADLTRIGGER", "PADRTRIGGER"

describe("placing a ring (spec 033 T3)", function()
  local ns, Editor, names

  local function State() return Editor.GetState() end
  local function Panel() return _G[PANEL] end
  local function Slot(page, id) return ns.RingBarActions.StorageSlot(page, id) end
  local function MacroIndex(id) return _G.GetMacroIndexByName(names[id]) end
  local function Press(...)
    for _, key in ipairs({ ... }) do wow.PressKey(key) end
  end
  -- A press with triggers held: PressWith("PADDLEFT", LT, RT).
  local function PressWith(key, ...)
    for _, trigger in ipairs({ ... }) do wow.SetKeyDown(trigger, true) end
    wow.PressKey(key)
    for _, trigger in ipairs({ ... }) do wow.SetKeyDown(trigger, false) end
  end

  -- The owner that has the 8 keys, or nil.
  local function Owner()
    for owner, keys in pairs(wow.overrideBindings) do
      for _, binding in pairs(keys) do
        if binding.button:find("^SofaboundRing_Place_") then return owner end
      end
    end
  end

  -- What each slot holds, as "type id".
  local function Bar()
    local out = {}
    for slot, action in pairs(wow.actions) do out[slot] = action.type .. " " .. tostring(action.id) end
    return out
  end

  local function Reds()
    local out = {}
    for i, line in ipairs(wow.uiErrors) do out[i] = line.text end
    return out
  end

  local function Chat()
    local out = {}
    for i, line in ipairs(wow.chat) do out[i] = line:gsub("^.-: ", "") end
    return out
  end

  -- The labels of the footer's visible prompts, in order.
  local function Footer()
    local out = {}
    for _, prompt in ipairs(Panel().footer.prompts) do
      if prompt.icon:IsShown() then out[#out + 1] = prompt.text:GetText() end
    end
    return out
  end

  local function WindowShown() return Editor.GetFrame():IsShown() end

  -- The window is hidden while placing, but IsShown stays true for the other modules.
  local function IsPlacing()
    local shown = Panel() ~= nil and Panel():IsShown()
    assert.equal(shown, Owner() ~= nil)
    if shown then assert.same({ false, true }, { WindowShown(), Editor.IsShown() }) end
    return shown
  end

  -- Placing is over: the keys are free, nothing is on the cursor, and the editor is back or not.
  local function AssertEnded(editorBack)
    assert.is_false(Panel():IsShown())
    assert.is_nil(Owner())
    assert.is_nil(wow.cursor)
    assert.same({ editorBack, editorBack }, { WindowShown(), Editor.IsShown() })
    if editorBack then assert.is_truthy(wow.overrideBindings[Editor.GetOwner()]) end
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end

  local function EnterCombat(lockdownFirst)
    if lockdownFirst then wow.inCombat = true end
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end

  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  local function Action(kind)
    local actions = {
      spell = { type = "spell", id = 100, texture = 500 }, frost = { type = "spell", id = 101, texture = 501 },
      item = { type = "item", id = 200, texture = 600 }, mount = { type = "summonmount", id = 7, texture = 700 },
      petaction = { type = "spell", id = 900, subType = "pet", texture = 800 },
      flyout = { type = "flyout", id = 84, texture = 700 }, aspects = { type = "flyout", id = 253, texture = 701 },
      equipmentset = { type = "equipmentset", id = "Tank", texture = 750 },
      ring = { type = "macro", id = MacroIndex("1"), texture = 11 },
      food = { type = "macro", id = MacroIndex("Food"), texture = 12 },
    }
    return actions[kind]
  end
  local function Put(page, id, kind) wow.actions[Slot(page, id)] = Action(kind) end

  before_each(function()
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = {
      { id = "1", slices = { { kind = "item", id = 111 }, { kind = "item", id = 222 } } },
      { id = "Food", slices = {} },
    } } } } })
    Editor = ns.RingEditor
    names = { ["1"] = ns.RingData.Names("1").macro, Food = ns.RingData.Names("Food").macro }
    wow.items[111] = { name = "Conjured Bread", icon = 1001 }
    wow.items[222] = { name = "Healing Potion", icon = 1002 }
    wow.items[200] = { name = "Bread", icon = 600 }
    wow.spells[100] = { name = "Fireball", icon = 500 }
    wow.spells[101] = { name = "Frost |cff0000", icon = 501 }
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.InstallMacros()
    wow.InstallActionBar()
    wow.MakeGamepadActionBar()
    wow.AllowBarReads()
    wow.MakeGameTooltip()
    wow.spellbook = {
      lines = { { items = { { spellID = 100, name = "Fireball", icon = 500 },
        { spellID = 101, name = "Frost |cff0000", icon = 501 },
        { spellID = 84, name = "Blessings", icon = 700, itemType = "flyout" },
        { spellID = 253, name = "Aspects", icon = 701, itemType = "flyout" } } } },
      pet = { { spellID = 900, name = "Bite", icon = 800 } },
    }
    wow.flyouts[84], wow.flyouts[253] = { name = "Blessings" }, { name = "Aspects" }
    wow.equipmentSets[3] = { name = "Tank", icon = 750 }
    -- Both macros first: the stub's slots keep a macro's index, which a later macro would move.
    ns.Rings.EnsureMacro(ns.Rings.Get("1"))
    ns.Rings.EnsureMacro(ns.Rings.Get("Food"))
    wow.macroCalls, wow.actionCalls, wow.chat = {}, {}, {}
    Editor.Open()
  end)

  describe("starting", function()
    it("Y starts placing the ring from anywhere, and B brings the same focus back", function()
      local FOCUS = {
        ["a card"] = { {}, "1" },
        ["another card"] = { { "PADDDOWN" }, "Food" },
        ["a slot"] = { { "PADDRIGHT", "PADDRIGHT" }, "1" },
        ["the Style row"] = { { "PADDRIGHT", "PADDRIGHT", "PADDDOWN", "PADDDOWN" }, "1" },
        ["a button"] = { { "PADDRIGHT", "PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN" }, "1" },
      }
      for label, case in pairs(FOCUS) do
        Editor.Close()
        Editor.Open()
        Press(unpack(case[1]))
        local state = State()
        Press("PAD4")
        assert.is_true(IsPlacing(), label)
        assert.is_truthy(Panel().actionName:GetText():find(case[2], 1, true), label)
        local before = { state.area, state.tab, state.slot, state.button, state.styleColumn }
        Press("PAD2")
        AssertEnded(true)
        assert.equal(state, State())
        assert.same(before, { state.area, state.tab, state.slot, state.button, state.styleColumn }, label)
        assert.equal(case[2], ns.Rings.All()[state.selected].id, label)
        assert.equal("browse", state.mode)
      end
      assert.same({}, wow.uiErrors)
      assert.same({}, wow.chat)
      assert.same({}, wow.actionCalls)
    end)

    it("Y acts on the release of a press the editor got", function()
      wow.macros.character = {}
      local function AssertNotStarted()
        assert.is_true(WindowShown())
        assert.is_nil(Panel())
        assert.same({}, wow.macros.character)
      end
      wow.ReleaseKey("PAD4") -- pressed in another window, before the editor opened
      AssertNotStarted()
      wow.KeyDown("PAD4")
      AssertNotStarted()
      wow.ReleaseKey("PAD4")
      assert.is_true(IsPlacing())
      assert.equal(1, #wow.macros.character)
    end)

    it("does nothing in combat", function()
      wow.macros.character = {}
      wow.inCombat = true
      Press("PAD4")
      ns.RingEditorInternal.RunAction({ name = "place", ringIndex = 1 }, ns.RingEditorInternal.LiveRings())
      assert.is_nil(Panel())
      assert.same({}, wow.macros.character)
      assert.same({}, wow.uiErrors)
      assert.same({}, wow.chat)
      assert.same({}, wow.blocked)
    end)

    it("Gamepad UI off or its bar missing: the red drag hint, no macro, the editor stays", function()
      for _, Break in ipairs({ function() wow.SetInputStyle("Mkb") end, function() _G.C_GamepadUI = nil end }) do
        wow.SetInputStyle("Gamepad")
        wow.macros.character, wow.uiErrors = {}, {}
        Break()
        Press("PAD4")
        assert.same({ HINT }, Reds())
        assert.same({}, wow.macros.character)
        assert.is_nil(Panel())
        assert.is_true(WindowShown())
      end
      assert.same({}, wow.chat)
    end)

    it("no room for the macro: the refusal in red, the editor stays", function()
      wow.macros.character = {}
      wow.FillCharacterMacros(30)
      Press("PAD4")
      assert.same({ ns.Rings.CHAR_MACROS_FULL_TEXT }, Reds())
      assert.is_nil(Panel())
      assert.is_true(WindowShown())
    end)

    it("a macro refusal is red and comes before its chat note; an unreadable macro is refused too", function()
      local log = {}
      ns.RingBarActions.ShowError = function(text) log[#log + 1] = "red: " .. text end
      ns.Print = function(text) log[#log + 1] = "chat: " .. text end
      ns.Rings.EnsureMacro = function() return nil, "Macro trouble.", "A note." end
      Press("PAD4")
      ns.Rings.EnsureMacro = function() return nil, "Macro trouble." end
      Press("PAD4")
      ns.Rings.EnsureMacro = function() return 119 end
      Press("PAD4")
      assert.same({ "red: Macro trouble.", "chat: A note.", "red: Macro trouble.",
        "red: " .. ns.Rings.MACRO_FAILED_TEXT }, log)
      assert.is_nil(Panel())
    end)

    it("an old account macro with the ring's name is mentioned, and the character macro is placed", function()
      wow.macros.account[1] = { name = names["1"], icon = 1, body = "", perCharacter = false }
      Press("PAD4", "PADDLEFT")
      assert.is_truthy(Chat()[1]:find("older account macro", 1, true))
      assert.is_true(wow.actions[Slot(1, 1)].id > 120)
    end)
  end)

  describe("the 8 keys", function()
    local function Bound()
      local out = {}
      for key, binding in pairs(wow.overrideBindings[Owner()] or {}) do out[key] = binding.button end
      return out
    end
    local EXPECTED = {}
    for i, key in ipairs(KEYS) do EXPECTED[key] = "SofaboundRing_Place_" .. i end

    it("exactly those are bound, as priority bindings on their own owner; the editor's are free", function()
      Press("PAD4")
      assert.same(EXPECTED, Bound())
      for _, binding in pairs(wow.overrideBindings[Owner()]) do assert.is_true(binding.priority) end
      assert.not_equal(Editor.GetOwner(), Owner())
      assert.is_nil(wow.overrideBindings[Editor.GetOwner()])
      for i = 1, 8 do
        local button = _G["SofaboundRing_Place_" .. i]
        assert.is_false(button:IsMouseEnabled())
        assert.equal(0, button:GetAlpha())
      end
      for _, key in ipairs({ LT, RT, "PADLSHOULDER", "PADRSHOULDER", "PADLSTICK", "PADRSTICK", "PADFORWARD",
          "PADBACK" }) do
        assert.is_false(wow.PressKey(key), key)
      end
    end)

    it("they're the player's keys for the 8 commands, read at each start; a missing one uses Blizzard's", function()
      wow.bindingKeys.GAMEPADACTIONBUTTON1 = { "PADPADDLE1", "PADDLEFT" }
      Press("PAD4")
      assert.equal("SofaboundRing_Place_1", Bound().PADPADDLE1)
      assert.is_nil(Bound().PADDLEFT)
      Press("PADPADDLE1")
      assert.equal("macro", wow.actions[Slot(1, 1)].type)
      for _, Read in ipairs({ function() end, function() return "" end, function() return 5 end,
          function() error("boom") end, false }) do
        _G.GetBindingKey = Read or nil
        Press("PAD4")
        assert.same(EXPECTED, Bound())
        Press("PAD2")
      end
      _G.issecretvalue = function(value) return value == "PADSECRET" end
      _G.GetBindingKey = function() return "PADSECRET" end
      Press("PAD4")
      assert.same(EXPECTED, Bound())
    end)

    it("are taken back when another owner takes one, but not in lockdown or after placing", function()
      Press("PAD4")
      local other = CreateFrame("Button", "TestOther", UIParent)
      local function Steal()
        SetOverrideBindingClick(other, true, "PAD1", "TestOther", "LeftButton")
        return #wow.overrideCalls
      end
      local function Winner() return GetBindingAction("PAD1", true) end
      local calls = #wow.overrideCalls
      wow.AdvanceTime(1)
      assert.equal(calls, #wow.overrideCalls) -- nothing taken, nothing bound again
      Steal()
      wow.AdvanceTime(0.1)
      assert.equal("CLICK TestOther:LeftButton", Winner())
      wow.AdvanceTime(0.2)
      assert.equal("CLICK SofaboundRing_Place_8:LeftButton", Winner())
      wow.inCombat = true
      calls = Steal()
      wow.AdvanceTime(1)
      assert.equal(calls, #wow.overrideCalls)
      wow.inCombat = false
      assert.is_true(wow.CloseSpecialWindows())
      calls = Steal()
      wow.AdvanceTime(1)
      assert.equal(calls, #wow.overrideCalls)
    end)
  end)

  -- Only who has the keys: the stubs can't show that Blizzard then pages the bar.
  describe("keys 1 and 3 with Blizzard's Shortcuts bar (033 F2)", function()
    local FRAME = 0.016
    local LEFT, RIGHT = KEYS[1], KEYS[3]

    -- The other 6 are always on their buttons; 1 and 3 only when they aren't let go.
    local function AssertKeys(letGo, label)
      for i, key in ipairs(KEYS) do
        local expected = "CLICK SofaboundRing_Place_" .. i .. ":LeftButton"
        if letGo and (i == 1 or i == 3) then expected = "" end
        assert.equal(expected, GetBindingAction(key, true), (label or "") .. key)
      end
      assert.same({}, wow.blocked)
    end

    local function ShowBar(name)
      wow.SetGamepadActiveBar(name)
      wow.AdvanceTime(FRAME)
    end

    it("are let go on the next frame, and taken back on the next once it's gone", function()
      Press("PAD4")
      for _ = 1, 3 do
        AssertKeys(false)
        ShowBar("Shortcuts")
        AssertKeys(true)
        local calls = #wow.overrideCalls
        for _ = 1, 40 do wow.AdvanceTime(FRAME) end -- nothing is bound again while it stays
        assert.equal(calls, #wow.overrideCalls)
        AssertKeys(true)
        ShowBar("Top")
      end
      assert.same({}, wow.uiErrors)
      assert.same({}, wow.actionCalls)
      Press("PADDLEFT")
      assert.equal("macro", wow.actions[Slot(1, 1)].type)
      AssertEnded(true)
    end)

    it("are taken back only when both are up", function()
      Press("PAD4")
      for _, held in ipairs({ { LEFT }, { RIGHT }, { LEFT, RIGHT } }) do
        ShowBar("Shortcuts")
        for _, key in ipairs(held) do wow.SetKeyDown(key, true) end
        ShowBar("Top")
        wow.AdvanceTime(1)
        for _, key in ipairs(held) do
          AssertKeys(true, "held: ")
          wow.SetKeyDown(key, false)
          wow.AdvanceTime(FRAME)
        end
        AssertKeys(false)
      end
    end)

    it("a key held down doesn't let them go by itself, and the player's own keys are used", function()
      wow.bindingKeys.GAMEPADACTIONBUTTON1 = { "PADPADDLE1" }
      Press("PAD4")
      wow.SetKeyDown("PADPADDLE1", true)
      wow.AdvanceTime(1)
      assert.equal("CLICK SofaboundRing_Place_1:LeftButton", GetBindingAction("PADPADDLE1", true))
      ShowBar("Shortcuts")
      assert.equal("", GetBindingAction("PADPADDLE1", true))
      wow.SetKeyDown(LEFT, true) -- not one of the 8 now
      ShowBar("Top")
      assert.equal("", GetBindingAction("PADPADDLE1", true))
      wow.SetKeyDown("PADPADDLE1", false)
      wow.AdvanceTime(FRAME)
      assert.equal("CLICK SofaboundRing_Place_1:LeftButton", GetBindingAction("PADPADDLE1", true))
    end)

    it("the other 6 are refused there, and nothing is placed", function()
      Press("PAD4")
      ShowBar("Shortcuts")
      for i, key in ipairs({ "PADDUP", "PADDDOWN", "PAD3", "PAD4", "PAD1" }) do
        Press(key)
        assert.equal(i, #wow.uiErrors, key)
      end
      assert.is_false(wow.PressKey(LEFT))
      assert.is_false(wow.PressKey(RIGHT))
      assert.equal(5, #wow.uiErrors)
      assert.same({}, wow.actionCalls)
      assert.is_true(IsPlacing())
    end)

    it("every other bar keeps all 8, also LB+RB with a trigger, where the trigger's bar is active", function()
      Press("PAD4")
      for _, key in ipairs({ "PADLSHOULDER", "PADRSHOULDER" }) do wow.SetKeyDown(key, true) end
      for _, name in ipairs({ "Left", "Right", "Bottom", "Stance", "Possess", "Top" }) do
        ShowBar(name)
        AssertKeys(false, name .. " ")
      end
      ShowBar(nil)
      AssertKeys(false)
      ShowBar("Shortcuts")
      ShowBar("Left") -- a trigger pressed while LB+RB are held
      AssertKeys(false)
    end)

    it("another owner taking one of the 6 doesn't bring them back, and taking those two is left alone", function()
      Press("PAD4")
      ShowBar("Shortcuts")
      local other = CreateFrame("Button", "TestOther", UIParent)
      SetOverrideBindingClick(other, true, "PAD1", "TestOther", "LeftButton")
      wow.AdvanceTime(0.25)
      AssertKeys(true)
      SetOverrideBindingClick(other, true, LEFT, "TestOther", "LeftButton")
      local calls = #wow.overrideCalls
      wow.AdvanceTime(1)
      assert.equal(calls, #wow.overrideCalls)
      ShowBar("Top")
      AssertKeys(false)
    end)

    it("starting with that bar already active never binds them", function()
      wow.SetGamepadActiveBar("Shortcuts")
      wow.overrideCalls = {}
      Press("PAD4")
      AssertKeys(true)
      for _, call in ipairs(wow.overrideCalls) do
        assert.is_true(call.button == nil or not call.button:find("^SofaboundRing_Place_[13]$"), call.button)
      end
      ShowBar("Top")
      AssertKeys(false)
    end)

    it("keys that can't be read count as up", function()
      Press("PAD4")
      ShowBar("Shortcuts")
      _G.IsKeyDown = function() error("boom") end
      ShowBar("Top")
      AssertKeys(false)
    end)

    it("an ending while they're let go frees the rest, and the next start has all 8", function()
      local ENDINGS = {
        ["B"] = { function() Press("PAD2") end, true },
        ["Escape"] = { function() assert.is_true(wow.CloseSpecialWindows()) end, false },
        ["combat"] = { function() EnterCombat() end, false },
        ["the panel hidden"] = { function() Panel():Hide() end, false },
      }
      for label, case in pairs(ENDINGS) do
        Press("PAD4")
        ShowBar("Shortcuts")
        wow.SetKeyDown(RIGHT, true)
        wow.AdvanceTime(FRAME)
        AssertKeys(true, label .. " ")
        case[1]()
        AssertEnded(case[2])
        wow.SetGamepadActiveBar("Top")
        wow.AdvanceTime(1)
        assert.is_nil(Owner(), label)
        if wow.inCombat then LeaveCombat() end
        if not case[2] then Editor.Open() end
        Press("PAD4") -- D-pad right is still held
        AssertKeys(false, label .. " ")
        wow.AdvanceTime(FRAME)
        AssertKeys(false, label .. " ")
        wow.SetKeyDown(RIGHT, false)
        Press("PAD2")
        AssertEnded(true)
      end
    end)

    it("lockdown: no binding call until it ends, then all are free", function()
      for _, change in ipairs({ { "Top", "Shortcuts" }, { "Shortcuts", "Top" } }) do
        Press("PAD4")
        ShowBar(change[1])
        wow.inCombat = true
        local calls = #wow.overrideCalls
        ShowBar(change[2]) -- lockdown before the event
        wow.AdvanceTime(1)
        EnterCombat()
        wow.AdvanceTime(1)
        assert.equal(calls, #wow.overrideCalls)
        assert.same({}, wow.blocked)
        LeaveCombat()
        AssertEnded(false)
        wow.SetGamepadActiveBar("Top")
        Editor.Open()
        Press("PAD4")
        AssertKeys(false)
        Press("PAD2")
      end
    end)
  end)

  -- They leave the controller keys alone while RingEditor.HoldsKeys() is true.
  describe("other modules while placing", function()
    local function KeyAction(key) return GetBindingAction(key, true) end
    local function Placed(index) return "CLICK SofaboundRing_Place_" .. index .. ":LeftButton" end

    -- Runs `polls` polls; at every step the keys stay on their Place buttons, and nobody sets a binding.
    local function AssertKept(keys, polls)
      local calls = #wow.overrideCalls
      for _ = 1, polls * 4 do
        wow.AdvanceTime(0.05)
        for key, index in pairs(keys) do assert.equal(Placed(index), KeyAction(key)) end
      end
      assert.equal(calls, #wow.overrideCalls)
    end

    local function LoadAH()
      local ah = wow.MakeAuctionHouse()
      local panel = wow.MakeCommoditiesBuyFrame(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetGamepadFocus(ah, true)
      return ah, panel
    end

    it("a ring opened while placing closes at the next check; the 8 keys stay bound", function()
      wow.SetStick(2, 0, 0)
      for _, style in ipairs({ "ring", "flyout" }) do
        local ring = ns.Rings.Get("1")
        assert.is_true((ns.Rings.SetStyle(ring, style)))
        Press("PAD4")
        wow.RunClickCommand("SofaboundRing1")
        assert.is_true(ring:IsOpen(), style)
        wow.AdvanceTime(0.25)
        assert.is_false(ring:IsOpen(), style)
        assert.is_true(IsPlacing())
        local all = {}
        for i, key in ipairs(KEYS) do all[key] = i end
        AssertKept(all, 5)
        Press("PAD2")
        AssertEnded(true)
      end
    end)

    it("the AH Buy dialog doesn't take A and B; it gets them back once the editor is closed", function()
      local BUY_A = "CLICK SofaboundAHBuyConfirmA:LeftButton"
      local dialog = LoadAH().BuyDialog
      dialog:StartPurchase()
      dialog:SetState("PriceConfirmed")
      wow.SetGamepadFocus(Editor.GetFrame(), true)
      assert.equal("CLICK SofaboundRing_Editor_A:LeftButton", KeyAction("PAD1"))
      wow.AdvanceTime(0.35) -- so the two polls don't run in the same frame
      Press("PAD4")
      AssertKept({ PAD1 = 8, PAD2 = 7 }, 5)
      wow.SetGamepadActiveBar("Left")
      PressWith("PAD1", LT)
      assert.equal("macro", wow.actions[Slot(1, 16)].type)
      assert.equal(0, dialog.purchases)
      Press("PAD4")
      assert.is_true(wow.CloseSpecialWindows())
      wow.AdvanceTime(0.25)
      assert.equal(BUY_A, KeyAction("PAD1"))
    end)

    it("the AH X shortcuts leave X to the editor and to placing; X comes back once the editor is closed", function()
      local AH_X = "CLICK SofaboundAHX:LeftButton"
      Editor.Close()
      local ah = LoadAH()
      wow.MakeSellFrames(ah) -- the AH popup reads
      wow.SelectCommodity(ah, 2589, 30)
      wow.AdvanceTime(0.25)
      assert.equal(AH_X, KeyAction("PAD3"))
      Editor.Open()
      wow.AdvanceTime(0.25)
      assert.not_equal(AH_X, KeyAction("PAD3"))
      assert.is_false(ns.AHXShortcuts.IsLive())
      Press("PAD4")
      AssertKept({ PAD3 = 5 }, 5)
      Put(1, 1, "ring")
      Put(1, 2, "spell")
      Press("PADDLEFT", "PADDUP", "PAD3") -- Unbind
      assert.same({ "Unbound Fireball." }, Chat())
      assert.is_false(ns.AHXShortcuts.IsLive())
      Editor.Close()
      wow.AdvanceTime(0.25)
      assert.equal(AH_X, KeyAction("PAD3"))
      assert.same({}, wow.blocked)
    end)
  end)

  describe("pressing a button", function()
    it("an empty slot: each trigger combination and page picks its slot; chat line, editor back", function()
      local CASES = { { {}, "Top", "Top", 2 }, { { LT }, "Left", "LT", 10 }, { { RT }, "Right", "RT", 18 },
        { { LT, RT }, "Bottom", "LT+RT", 26 } }
      for _, page in ipairs({ 1, 2 }) do
        for _, readable in ipairs({ true, false }) do -- false: no active bar, so the triggers and page decide
          for _, case in ipairs(CASES) do
            wow.actions, wow.chat = {}, {}
            wow.SetGamepadPage(page)
            wow.SetGamepadActiveBar(readable and case[2] or nil)
            Press("PADDDOWN", "PAD4")
            PressWith("PADDUP", unpack(case[1]))
            local slot = Slot(page, case[4])
            assert.same({ [slot] = "macro " .. MacroIndex("Food") }, Bar())
            assert.same({ "Ring Food placed on Page " .. page .. DOT .. case[3] .. DOT .. "D-pad Up." }, Chat())
            AssertEnded(true)
            assert.same({ "tabs", 2 }, { State().area, State().tab })
            Press("PADDUP")
          end
        end
      end
      assert.same({}, wow.uiErrors)
    end)

    it("an occupied slot hands its action over, chain-style, until an empty one", function()
      Put(1, 1, "spell")
      Put(1, 2, "item")
      Press("PAD4", "PADDLEFT")
      assert.is_true(IsPlacing())
      assert.equal("Fireball", Panel().actionName:GetText())
      assert.equal(500, Panel().icon:GetTexture())
      assert.same({ "Back" }, Footer())
      assert.is_nil(wow.cursor)
      Press("PADDUP")
      assert.equal("Bread", Panel().actionName:GetText())
      Press("PADDRIGHT")
      assert.same({ [Slot(1, 1)] = "macro " .. MacroIndex("1"), [Slot(1, 2)] = "spell 100", [Slot(1, 3)] = "item 200" },
        Bar())
      AssertEnded(true)
      assert.same({}, wow.chat) -- Blizzard's flow says nothing for an action
      assert.same({}, wow.uiErrors)
    end)

    it("this ring's slot: picked up, then moved or unbound", function()
      Put(1, 1, "ring")
      Press("PAD4", "PADDLEFT")
      assert.same({}, Bar())
      assert.same({ "Unbind", "Cancel" }, Footer())
      assert.equal(ns.Rings.WantedIcon(ns.Rings.Get("1").record), Panel().icon:GetTexture())
      Press("PADDUP")
      assert.same({ [Slot(1, 2)] = "macro " .. MacroIndex("1") }, Bar())
      assert.same({ "Ring 1 placed on Page 1" .. DOT .. "Top" .. DOT .. "D-pad Up." }, Chat())
      wow.chat = {}
      Press("PAD4", "PADDUP", "PAD3")
      assert.same({}, Bar())
      assert.same({ "Removed Ring 1 from Page 1" .. DOT .. "Top" .. DOT .. "D-pad Up." }, Chat())
      AssertEnded(true)
    end)

    it("moving: another ring is held and unbound by its ring name, not its macro's", function()
      Put(1, 1, "ring")
      Put(1, 2, "food")
      Press("PAD4", "PADDLEFT", "PADDUP")
      assert.equal("Ring Food", Panel().actionName:GetText())
      assert.same({ "Unbind", "Cancel" }, Footer())
      Press("PAD3")
      assert.same({ "Unbound Ring Food." }, Chat())
      assert.same({ [Slot(1, 2)] = "macro " .. MacroIndex("1") }, Bar())
      AssertEnded(true)
    end)

    it("X while placing is a locked press, also with an action held (035 AC6)", function()
      Put(1, 1, "spell")
      Press("PAD4", "PAD3", "PADDLEFT")
      local calls, bar = #wow.actionCalls, Bar()
      Press("PAD3")
      assert.same({ X_LOCKED, X_LOCKED }, Reds())
      assert.equal(calls, #wow.actionCalls)
      assert.same(bar, Bar())
      assert.equal("Fireball", Panel().actionName:GetText())
      assert.is_true(IsPlacing())
      assert.same({}, wow.chat)
    end)

    it("a type that can't be held, or a locked slot: red, nothing changes, placing goes on", function()
      Put(1, 1, "mount")
      local before = Bar()
      Press("PAD4", "PADDLEFT")
      assert.same({ CANT_MOVE }, Reds())
      wow.uiErrors = {}
      Press("PAD1")
      assert.same({ JUMP }, Reds())
      wow.uiErrors = {}
      Press("PAD3") -- X with nothing held
      assert.equal(1, #wow.uiErrors)
      assert.same(before, Bar())
      assert.is_true(IsPlacing())
      assert.same({}, wow.chat)
    end)

    it("a possess bar: every button is refused; B still goes back", function()
      wow.SetGamepadActiveBar("Possess")
      Press("PAD4")
      for i, key in ipairs({ "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD1" }) do
        Press(key)
        assert.equal(i, #wow.uiErrors)
      end
      assert.same({}, Bar())
      Press("PAD2")
      AssertEnded(true)
    end)

    it("a slot outside the standard pages (a stance bar) gets the plain chat line", function()
      local slot = Slot(3, 32) + 1
      _G.C_GamepadUI.IsValidGamepadActionStorageSlotIndex = function(index) return index == slot end
      wow.gamepadBar.buttons.Stance.Left[1].id = slot
      wow.SetGamepadActiveBar("Stance")
      Press("PAD4", "PADDLEFT")
      assert.equal("macro", wow.actions[slot].type)
      assert.same({ "Ring 1 placed on that slot." }, Chat())
    end)

    it("B and X only act with no trigger; with one they're slots", function()
      Put(1, 1, "ring")
      local before = Bar()
      wow.SetGamepadActiveBar("Left")
      Press("PAD4")
      PressWith("PAD2", LT) -- LT + B: places
      assert.equal("macro", wow.actions[Slot(1, 15)].type)
      wow.actions[Slot(1, 15)] = nil
      wow.SetGamepadActiveBar("Top")
      Press("PAD4", "PADDLEFT")
      wow.SetGamepadActiveBar("Left")
      wow.invalidActionSlots[Slot(1, 13)], wow.invalidActionSlots[Slot(1, 15)] = true, true
      PressWith("PAD2", LT) -- locked and a trigger: neither Cancel nor Unbind
      PressWith("PAD3", LT)
      assert.equal(2, #wow.uiErrors)
      assert.is_true(IsPlacing())
      wow.SetGamepadActiveBar("Top")
      Press("PAD2")
      assert.same(before, Bar())
      AssertEnded(true)
    end)

    it("a trigger that can't be read counts as up", function()
      for _, Read in ipairs({ function() error("boom") end, function() return nil end, false }) do
        Press("PAD4")
        _G.IsKeyDown = Read or nil
        Press("PAD2")
        AssertEnded(true)
      end
    end)
  end)

  describe("what's held", function()
    local HELD = { petaction = { "Bite", 800 }, flyout = { "Blessings", 700 }, equipmentset = { "Tank", 750 },
      spell = { "Fireball", 500, "SetSpellByID" }, item = { "Bread", 600, "SetItemByID" } }

    it("each type: shown, with a tooltip only for a spell or item, left off the bar by B, and placed", function()
      for kind, want in pairs(HELD) do
        wow.actions, wow.chat = {}, {}
        Put(1, 1, kind)
        local before = Bar()
        Press("PAD4", "PADDLEFT")
        assert.equal(want[1], Panel().actionName:GetText(), kind)
        assert.equal(want[2], Panel().icon:GetTexture(), kind)
        assert.equal(want[3] ~= nil, _G.GameTooltip:IsShown() and true or false, kind)
        Press("PAD2")
        assert.same({ [Slot(1, 1)] = "macro " .. MacroIndex("1") }, Bar(), kind)
        AssertEnded(true)
        assert.is_falsy(_G.GameTooltip:IsShown())
        wow.actions = {}
        Put(1, 1, kind)
        Press("PAD4", "PADDLEFT", "PADDUP")
        assert.equal(before[Slot(1, 1)], Bar()[Slot(1, 2)], kind)
        assert.equal("macro " .. MacroIndex("1"), Bar()[Slot(1, 1)], kind)
        AssertEnded(true)
      end
      assert.same({}, wow.uiErrors)
    end)

    it("the pet dismissed while its action is held: named in red, and it counts as unbound", function()
      Put(1, 1, "petaction")
      Press("PAD4", "PADDLEFT")
      wow.spellbook.pet = {}
      Press("PADDUP")
      assert.same({ NOT_BACK:format("Bite") }, Reds())
      assert.same({ [Slot(1, 1)] = "macro " .. MacroIndex("1") }, Bar())
      AssertEnded(true)
      assert.same({}, wow.chat)
    end)

    it("moving: X on what Blizzard won't unbind: red, still held with the keys bound; then B swaps them", function()
      for _, kind in ipairs({ "petaction", "aspects" }) do
        wow.actions, wow.uiErrors = {}, {}
        wow.petHasActionBar = kind == "petaction"
        Put(1, 1, "ring")
        Put(1, 2, kind)
        local before = Bar()
        Press("PAD4", "PADDLEFT", "PADDUP")
        local shown = Panel().actionName:GetText()
        Press("PAD3")
        assert.same({ "That action can't be unbound." }, Reds())
        assert.is_true(IsPlacing())
        assert.equal(shown, Panel().actionName:GetText())
        Press("PAD2")
        assert.same({ [Slot(1, 1)] = before[Slot(1, 2)], [Slot(1, 2)] = before[Slot(1, 1)] }, Bar())
        AssertEnded(true)
      end
      assert.same({}, wow.chat)
    end)

    it("names with | in them are escaped once, in the panel, chat and the red line", function()
      local function HoldFrost()
        wow.actions = {}
        Put(1, 1, "ring")
        Put(1, 2, "frost")
        Press("PAD4", "PADDLEFT", "PADDUP")
      end
      HoldFrost()
      assert.equal("Frost ||cff0000", Panel().actionName:GetText())
      Press("PAD3")
      assert.same({ "Unbound Frost ||cff0000." }, Chat())
      HoldFrost()
      wow.spells[101] = nil
      Press("PAD2")
      assert.same({ NOT_BACK:format("Frost ||cff0000") }, Reds())
    end)

    it("the footer and icon follow the input style", function()
      Press("PAD4")
      assert.is_true(Panel().footer:IsShown())
      for _, event in ipairs({ "GAME_PAD_ACTIVE_CHANGED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
        wow.SetInputStyle("Mkb")
        wow.FireEvent(event)
        assert.is_false(Panel().footer:IsShown())
        wow.SetInputStyle("Gamepad")
        wow.FireEvent(event)
        assert.is_true(Panel().footer:IsShown())
      end
      assert.is_true(IsPlacing())
    end)
  end)

  describe("ending early", function()
    -- Both leave Bread held. Placing: the ring on slot 1, Fireball on 2. Moving: the ring picked up from
    -- slot 3 and put on 1, Fireball on 2, and 3 empty.
    local HOLD = {
      placing = function()
        wow.actions = {}
        Put(1, 1, "spell")
        Put(1, 2, "item")
        Press("PAD4", "PADDLEFT", "PADDUP")
      end,
      moving = function()
        wow.actions = {}
        Put(1, 1, "spell")
        Put(1, 2, "item")
        Put(1, 3, "ring")
        Press("PAD4", "PADDRIGHT", "PADDLEFT", "PADDUP")
      end,
    }
    local function HoldBread(how)
      HOLD[how or "placing"]()
      assert.equal("Bread", Panel().actionName:GetText())
    end
    local function Placed(third)
      return { [Slot(1, 1)] = "macro " .. MacroIndex("1"), [Slot(1, 2)] = "spell 100", [Slot(1, 3)] = third }
    end

    -- Every way out but a placement or an unbind: true when the editor comes back.
    local ENDINGS = {
      ["B"] = { function() Press("PAD2") end, true },
      ["Escape"] = { function() assert.is_true(wow.CloseSpecialWindows()) end, false },
      ["Alt-Z"] = { function()
        UIParent:Hide()
        UIParent:Show()
      end, false },
      ["something hiding the panel"] = { function() Panel():Hide() end, false },
      ["combat"] = { function() EnterCombat() end, false },
      ["a loading screen"] = { function() wow.FireEvent("LOADING_SCREEN_ENABLED") end, false },
      ["rings turned off"] = { function()
        SofaboundDB.rings.enabled = false
        ns.Rings.SettingsChanged()
      end, false },
      ["the ring deleted"] = { function() assert.is_true(ns.Rings.Delete("1")) end, true },
    }

    for label, case in pairs(ENDINGS) do
      for how in pairs(HOLD) do
        it(label .. ", " .. how .. ": placements stay, only B while moving uses the bar (035 AC1, AC4, AC7)", function()
          HoldBread(how)
          local puts = label == "B" and how == "moving"
          local expected, calls = Placed(puts and "item 200" or nil), #wow.actionCalls
          case[1]()
          assert.same(expected, Bar())
          assert.equal(puts, #wow.actionCalls > calls)
          assert.same({}, wow.uiErrors)
          assert.same({}, wow.chat)
          AssertEnded(case[2])
          if wow.inCombat then LeaveCombat() end
          calls = #wow.actionCalls
          UIParent:Hide()
          UIParent:Show()
          wow.AdvanceTime(1)
          assert.equal(calls, #wow.actionCalls)
          assert.is_false(Panel():IsShown())
        end)
      end

      it(label .. " with nothing held changes nothing", function()
        Put(1, 1, "spell")
        local before = Bar()
        Press("PAD4")
        case[1]()
        assert.same(before, Bar())
        assert.same({}, wow.actionCalls)
        AssertEnded(case[2])
      end)
    end

    it("B straight after the pick-up puts the ring back (035 AC4)", function()
      Put(1, 1, "ring")
      local before = Bar()
      Press("PAD4", "PADDLEFT", "PAD2")
      assert.same(before, Bar())
      assert.same({}, wow.uiErrors)
      AssertEnded(true)
    end)

    it("lockdown already on: no bar call, no red line, and the keys are freed after combat", function()
      for how in pairs(HOLD) do
        Editor.Open()
        HoldBread(how)
        local calls = #wow.actionCalls
        EnterCombat(true)
        assert.is_false(Panel():IsShown())
        assert.same({ false, false }, { WindowShown(), Editor.IsShown() })
        assert.is_truthy(Owner())
        Press("PADDLEFT", "PAD2", "PAD3") -- the keys are still bound but do nothing
        assert.equal(calls, #wow.actionCalls)
        assert.same(Placed(), Bar())
        assert.same({}, wow.blocked)
        LeaveCombat()
        AssertEnded(false)
        assert.same({}, wow.uiErrors)
      end
    end)

    it("lockdown already on with nothing held: no red line", function()
      Press("PAD4")
      EnterCombat(true)
      assert.same({}, wow.uiErrors)
      LeaveCombat()
      AssertEnded(false)
    end)

    it("lockdown, then placing again after combat: the late free doesn't take the new keys", function()
      Press("PAD4")
      EnterCombat(true)
      wow.inCombat = false
      Editor.Open()
      Press("PAD4")
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.is_true(IsPlacing())
    end)

    it("moving: an action that can't go back is named in red, also when its slot was filled (035 AC5)", function()
      for _, why in ipairs({ "gone", "filled" }) do
        wow.uiErrors = {}
        HoldBread("moving")
        if why == "gone" then wow.items[200] = nil else Put(1, 3, "frost") end
        Press("PAD2")
        assert.same({ NOT_BACK:format("Bread") }, Reds())
        assert.same(Placed(why == "filled" and "spell 101" or nil), Bar())
        AssertEnded(true)
        wow.items[200] = { name = "Bread", icon = 600 }
      end
    end)

    it("a failed place that lost the slot's action names it, and B then changes nothing (035 AC9)", function()
      Put(1, 1, "spell")
      Press("PAD4")
      local place = _G.PlaceAction
      _G.PlaceAction = function() end
      Press("PADDLEFT")
      assert.same({ NOT_BACK:format("Fireball") }, Reds())
      assert.is_true(IsPlacing())
      _G.PlaceAction = place
      local calls = #wow.actionCalls
      Press("PAD2")
      assert.equal(calls, #wow.actionCalls)
      assert.equal(1, #wow.uiErrors)
      AssertEnded(true)
    end)

    it("the macro deleted: placing ends on the next frame or at a press, with the macro line", function()
      for _, case in ipairs({ { "event", "placing" }, { "press", "placing" }, { "event", "moving" },
        { "press", "moving" } }) do
        local how = case[1]
        wow.uiErrors = {}
        ns.Rings.EnsureMacro(ns.Rings.Get("1"))
        HoldBread(case[2])
        local bar, calls = Bar(), #wow.actionCalls
        _G.DeleteMacro(MacroIndex("1"))
        if how == "event" then
          wow.FireEvent("UPDATE_MACROS")
          wow.FireEvent("UPDATE_MACROS")
          assert.is_true(IsPlacing())
          wow.AdvanceTime(0)
        else
          Press("PADDRIGHT")
        end
        AssertEnded(true)
        assert.same(bar, Bar())
        assert.equal(calls, #wow.actionCalls)
        assert.same({ "The " .. names["1"] .. " macro no longer exists. Place the ring again to make a new one." },
          Reds())
      end
    end)

    it("UPDATE_MACROS with the macro only moved goes on placing", function()
      Press("PAD4")
      _G.CreateMacro("AAA", 1, "", true)
      wow.FireEvent("UPDATE_MACROS")
      wow.AdvanceTime(0)
      assert.is_true(IsPlacing())
      Press("PADDLEFT")
      assert.equal("macro " .. MacroIndex("1"), Bar()[Slot(1, 1)])
    end)

    it("the ring renamed, also only in case: ended with no macro line; changing its slices isn't a reason",
      function()
        for _, id in ipairs({ "Snacks", "SNACKS" }) do
          Editor.Open(id == "SNACKS" and "Snacks" or "Food")
          wow.actions = {}
          Put(1, 1, "spell")
          Press("PAD4", "PADDLEFT")
          local calls = #wow.actionCalls
          SlashCmdList.SOFABOUND("ring clear " .. ns.Rings.All()[2].id)
          assert.is_true(IsPlacing())
          assert.is_true(ns.Rings.Rename(ns.Rings.All()[2].id, id))
          wow.FireEvent("UPDATE_MACROS")
          AssertEnded(true)
          wow.AdvanceTime(0)
          assert.equal("macro", wow.actions[Slot(1, 1)].type)
          assert.equal(calls, #wow.actionCalls)
          assert.same({}, wow.uiErrors)
        end
      end)

    it("/sofa rings: placing ends with the placements kept, then the editor opens as usual (035 AC7)", function()
      for how in pairs(HOLD) do
        HoldBread(how)
        local calls = #wow.actionCalls
        SlashCmdList.SOFABOUND("rings")
        assert.same(Placed(), Bar())
        assert.equal(calls, #wow.actionCalls)
        assert.same({}, wow.uiErrors)
        AssertEnded(true)
        assert.same({ "tabs", 1 }, { State().area, State().tab })
      end
    end)

    it("a hook that closes the panel while it opens leaves no keys bound", function()
      Press("PAD4", "PAD2")
      Panel():HookScript("OnShow", function(self) self:Hide() end)
      Press("PAD4")
      AssertEnded(false)
    end)
  end)

  it("a whole session saves no binding, writes nothing to the bar, never touches the edit frame", function()
    local touches, EDIT = {}, "GamepadActionBar" .. "EditFrame"
    local function Record(_, key) touches[#touches + 1] = tostring(key) end
    _G[EDIT] = setmetatable({}, { __index = Record, __newindex = Record })
    for _, name in ipairs({ "SaveBindings", "SetBinding", "SetBindingClick" }) do _G[name] = Record end
    Put(1, 1, "spell")
    Put(1, 2, "ring")
    Press("PAD4", "PADDUP", "PAD2") -- moving, then B
    AssertEnded(true)
    Press("PAD4")
    wow.sounds = {}
    Press("PADDUP", "PADDLEFT", "PAD1", "PAD3")
    AssertEnded(true)
    assert.same({}, touches)
    assert.same({}, wow.bindingCalls)
    assert.same({}, wow.gamepadBar.writes)
    assert.same({}, wow.uiPanelCalls)
    assert.same({}, wow.blocked)
    -- Only the editor's own open sound as it returns; placing and unbinding play none (spec 033).
    assert.same({ 839 }, (function()
      local ids = {}
      for n, sound in ipairs(wow.sounds) do ids[n] = sound.id end
      return ids
    end)())
    for _, name in ipairs({ EDIT, "SaveBindings", "SetBinding", "SetBindingClick" }) do _G[name] = nil end
  end)

  it("the panel is in UISpecialFrames once", function()
    for _ = 1, 3 do Press("PAD4", "PAD2") end
    local n = 0
    for _, name in ipairs(UISpecialFrames) do if name == PANEL then n = n + 1 end end
    assert.equal(1, n)
  end)
end)
