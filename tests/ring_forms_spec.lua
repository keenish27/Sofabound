-- Spec 044 T2: slices that turn Stealth and forms off, and mount picks that leave a form first (RingForms.lua,
-- Ring.lua's macro text action, and when Rings.lua rebuilds the texts).
local wow = require("tests.wow_stubs")

local STICK = 2 -- the stubs' camera stick
local MOUNT, PET, TOY = 7, 40, 54452
local ACTION_ATTRS = { "type", "item", "spell", "toy", "macro", "macrotext", "pet-guid", "mount-id",
  "emote-token" }
local BUTTONS = { "SofaboundRing_FlickUp", "SofaboundRing_FlickDown", "SofaboundRing_FlickLeft",
  "SofaboundRing_FlickRight", "SofaboundRing_Use" }
local DIRS = { "UP", "UP", "RIGHT", "RIGHT", "DOWN", "DOWN", "LEFT", "LEFT" }

-- Each spell's name; the second ID of a name is a lower rank.
local SPELLS = {
  [1784] = "Stealth", [1785] = "Stealth", [2645] = "Ghost Wolf", [15473] = "Shadowform",
  [5215] = "Prowl", [6783] = "Prowl", [5487] = "Bear Form", [9634] = "Dire Bear Form",
  [768] = "Cat Form", [769] = "Cat Form", [783] = "Travel Form", [1066] = "Aquatic Form",
  [24858] = "Moonkin Form", [71] = "Defensive Stance", [2457] = "Battle Stance", [100] = "Smite",
}
local FORMS = { 5487, 1066, 768, 783, 24858 }
local DIRE_FORMS = { 9634, 1066, 768, 783, 24858 }

local function ByAura(name, off)
  return "/cast [" .. off .. "] " .. name .. "\n/stopmacro [" .. off .. "]\n/cancelaura " .. name
end
local function Form(name, n)
  return "/cast [noform:" .. n .. "] " .. name .. "\n/stopmacro [noform:" .. n .. "]\n/cancelform"
end
local DRUID_LEAVE = "/cancelform [form,nocombat]"
local SHAMAN_LEAVE = DRUID_LEAVE .. "\n/cancelaura [nocombat] Ghost Wolf"

-- What `text` does with `state` ({ form = number or nil, stealth, combat }), as a list. It understands only
-- the commands and conditions the texts use.
local function Run(text, state)
  local function Holds(condition)
    local no, word, number = condition:match("^(n?o?)(form):?(%d*)$")
    if not word then no, word = condition:match("^(n?o?)(stealth)$") end
    if not word then no, word = condition:match("^(n?o?)(combat)$") end
    assert(word and (no == "" or no == "no"), "unknown condition " .. condition)
    local value = state[word] and true or false
    if number and number ~= "" then value = state.form == tonumber(number) end
    return value == (no == "")
  end
  local done = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local command, rest = line:match("^/(%a+) ?(.*)$")
    local list, argument = rest:match("^%[(.-)%] ?(.*)$")
    local holds = true
    for condition in (list or ""):gmatch("[^,]+") do holds = holds and Holds(condition) end
    if holds then
      if command == "stopmacro" then return done end
      assert(command == "cast" or command == "cancelaura" or command == "cancelform", command)
      done[#done + 1] = command .. ((argument or rest) ~= "" and " " .. (argument or rest) or "")
    end
  end
  return done
end

local ns, Ring, Rings, ring, writes

local function Setup(o)
  wow.playerClass, wow.forms = o.class, o.forms or {}
  for id, name in pairs(SPELLS) do
    wow.spells[id] = { name = name, icon = id, known = true, usable = true, subtext = "Rank 1" }
  end
  for id, name in pairs(o.names or {}) do wow.spells[id].name = name or nil end
end

-- Logs in with ring 1 holding `o.slices`. `o`: class, forms, names (spell ID -> name, false for none), flick
-- (the mode, default Press A), real (Blizzard's SecureHandlers), before (runs last before the files load).
local function Load(o)
  ns = wow.LoadAddon({
    savedVariables = {
      SofaboundDB = { ringFlick = o.flick or false },
      SofaboundCharDB = { rings = { list = { { id = "1", slices = o.slices } } } },
    },
    beforeLoad = function()
      Setup(o)
      wow.InstallMacros()
      wow.macros.account = { { name = "Heal", icon = 2, body = "/cast Heal" } }
      wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3, isUsable = true, isCollected = true }
      wow.petSpecies[PET] = { name = "Bombay Cat", icon = 4 }
      wow.pets = { { guid = "BattlePet-0-B", speciesID = PET } }
      if o.real then assert(wow.UseRealSecureHandlers()) end
      if o.before then o.before() end
    end,
  })
  Ring, Rings = ns.Ring, ns.Rings
  wow.FireEvent("ADDON_LOADED", "Sofabound")
  if not o.atInit then
    wow.FireEvent("VARIABLES_LOADED")
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.AdvanceTime(0)
  end
  wow.SetStick(STICK, 0, 0)
  ring = Rings.Get("1")
end

local function Spells(...)
  local slices = {}
  for i, id in ipairs({ ... }) do slices[i] = { kind = "spell", id = id } end
  return slices
end

-- Uses slot `slot` once, by a flick or by A as the loaded mode says. Returns the button used.
local function Use(slot, slip)
  local dir = DIRS[slot]
  wow.RunClickCommand("SofaboundRing1")
  assert.is_true(ring:IsOpen())
  local a = (slot - 1) * 2 * math.pi / 8
  wow.SetStick(STICK, math.sin(a), math.cos(a))
  wow.KeyDown("PADRSTICK" .. dir)
  wow.SetStick(STICK, 0, 0)
  -- `slip`: the release arrives as a DOWN (spec 026).
  if slip then wow.KeyDown("PADRSTICK" .. dir) else wow.ReleaseKey("PADRSTICK" .. dir) end
  if Ring.IsPressOpen() then
    wow.KeyDown("PAD1")
    return _G.SofaboundRing_Use
  end
  return _G["SofaboundRing_Flick" .. dir:sub(1, 1) .. dir:sub(2):lower()]
end

local function Action(slot)
  return ring.button:GetAttribute("slice-" .. slot .. "-type"), ring.button:GetAttribute("slice-" .. slot .. "-value")
end

-- Counts attribute writes to the ring and the header in `writes`, except the two mode flags, which
-- RingFlick.lua writes again on PLAYER_ENTERING_WORLD.
local function CountWrites()
  writes = 0
  for _, frame in ipairs({ ring.button, Ring.GetHeader() }) do
    local original = frame.SetAttribute
    frame.SetAttribute = function(self, name, value)
      if name ~= "flick-enabled" and name ~= "press-enabled" then writes = writes + 1 end
      return original(self, name, value)
    end
  end
end

local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end

local function EachWay(name, fn)
  for _, flick in ipairs({ true, false }) do
    for _, combat in ipairs({ false, true }) do
      it(name .. (flick and ", by flick" or ", by A") .. ", combat = " .. tostring(combat), function()
        fn(flick, combat)
      end)
    end
  end
end

describe("forms and Stealth (spec 044 T2)", function()
  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end)

  describe("turning them on and off (AC6)", function()
    -- { class, slice's spell ID, known forms, text, cast, cancel, the state while it's on }
    local ABILITIES = {
      { "ROGUE", 1784, { 1784 }, ByAura("Stealth", "noform"), "cast Stealth", "cancelaura Stealth",
        { form = 1, stealth = true } },
      { "SHAMAN", 2645, { 2645 }, ByAura("Ghost Wolf", "noform"), "cast Ghost Wolf", "cancelaura Ghost Wolf",
        { form = 1 } },
      { "PRIEST", 15473, { 15473 }, ByAura("Shadowform", "noform"), "cast Shadowform", "cancelaura Shadowform",
        { form = 1 } },
      -- Prowl is used in Cat Form, on or off.
      { "DRUID", 5215, FORMS, ByAura("Prowl", "nostealth"), "cast Prowl", "cancelaura Prowl",
        { form = 3, stealth = true }, { form = 3 } },
      { "DRUID", 5487, FORMS, Form("Bear Form", 1), "cast Bear Form", "cancelform", { form = 1 } },
      { "DRUID", 9634, DIRE_FORMS, Form("Dire Bear Form", 1), "cast Dire Bear Form", "cancelform", { form = 1 } },
      { "DRUID", 1066, FORMS, Form("Aquatic Form", 2), "cast Aquatic Form", "cancelform", { form = 2 } },
      { "DRUID", 768, FORMS, Form("Cat Form", 3), "cast Cat Form", "cancelform", { form = 3 } },
      { "DRUID", 783, FORMS, Form("Travel Form", 4), "cast Travel Form", "cancelform", { form = 4 } },
      { "DRUID", 24858, FORMS, Form("Moonkin Form", 5), "cast Moonkin Form", "cancelform", { form = 5 } },
    }
    for _, a in ipairs(ABILITIES) do
      EachWay(SPELLS[a[2]] .. ": casts when off, only cancels when on", function(flick, combat)
        Load({ class = a[1], forms = a[3], slices = Spells(a[2]), flick = flick })
        wow.inCombat = combat
        local button = Use(1)
        assert.equal(1, #wow.secureActions)
        local action = wow.secureActions[1]
        assert.same({ "macrotext", a[4], combat }, { action.type, action.value, action.inCombat })
        assert.equal("macro", button:GetAttribute("type"))
        assert.is_nil(button:GetAttribute("macro"))
        assert.is_false(ring:IsOpen())
        local off, on = a[8] or {}, a[7]
        off.combat, on.combat = combat, combat
        assert.same({ a[5] }, Run(action.value, off))
        assert.same({ a[6] }, Run(action.value, on))
        -- The saved slice and what the display reads stay the same.
        assert.equal("spell", ring.button:GetAttribute("slice-1-kind"))
        assert.equal(a[2], ring.button:GetAttribute("slice-1-id"))
        assert.same(Spells(a[2]), SofaboundCharDB.rings.list[1].slices)
      end)
    end

    it("in another form, a form's slice casts", function()
      assert.same({ "cast Cat Form" }, Run(Form("Cat Form", 3), { form = 1 }))
    end)

    it("a lower rank gives the same text", function()
      Load({ class = "DRUID", forms = FORMS, slices = Spells(768, 769, 5215, 6783) })
      assert.same({ "macrotext", Form("Cat Form", 3) }, { Action(2) })
      assert.same({ Action(1) }, { Action(2) })
      assert.same({ Action(3) }, { Action(4) })
      Load({ class = "ROGUE", slices = Spells(1784, 1785) })
      assert.same({ Action(1) }, { Action(2) })
    end)

    it("Bear Form uses Dire Bear Form once it's known; Dire Bear Form never uses Bear Form", function()
      Load({ class = "DRUID", forms = { 1066, 9634 }, slices = Spells(5487, 9634) })
      assert.same({ "macrotext", Form("Dire Bear Form", 2) }, { Action(1) })
      assert.same({ "macrotext", Form("Dire Bear Form", 2) }, { Action(2) })
      Load({ class = "DRUID", forms = FORMS, slices = Spells(5487, 9634) })
      assert.same({ "macrotext", Form("Bear Form", 1) }, { Action(1) })
      assert.same({ "spell", 9634 }, { Action(2) })
    end)

    it("names in another language are used as they are", function()
      Load({ class = "DRUID", forms = FORMS, slices = Spells(768, 5215),
        names = { [768] = "Katzengestalt", [5215] = "Schleichen" } })
      assert.same({ "macrotext", Form("Katzengestalt", 3) }, { Action(1) })
      assert.same({ "macrotext", ByAura("Schleichen", "nostealth") }, { Action(2) })
    end)
  end)

  describe("every other spell is cast by its ID (AC7)", function()
    EachWay("a warrior's stance", function(flick, combat)
      Load({ class = "WARRIOR", forms = { 2457, 71 }, slices = Spells(71), flick = flick })
      wow.inCombat = combat
      local button = Use(1)
      assert.equal("spell", button:GetAttribute("type"))
      assert.is_nil(button:GetAttribute("macrotext"))
      assert.equal(1, #wow.secureActions)
      assert.same({ "spell", 71 }, { wow.secureActions[1].type, wow.secureActions[1].value })
    end)

    it("ordinary spells, other classes' abilities and unknown forms", function()
      for _, case in ipairs({ { "ROGUE", 100 }, { "SHAMAN", 100 }, { "PRIEST", 100 }, { "DRUID", 100 },
          { "ROGUE", 2645 }, { "PRIEST", 1784 }, { "SHAMAN", 768 }, { "MAGE", 1784 }, { "DRUID", 1784 },
          { "DRUID", 1066 } }) do
        Load({ class = case[1], forms = { 5487, 768 }, slices = Spells(case[2]) })
        assert.same({ "spell", case[2] }, { Action(1) }, case[1] .. case[2])
      end
    end)

    -- Readings that can't be used. Each leaves Cat Form's slice a plain spell.
    local SECRET = "secret"
    local BAD = {
      ["no class"] = function() wow.playerClass = nil end,
      ["a secret class"] = function() _G.issecretvalue = function(v) return v == "DRUID" end end,
      ["a class of the wrong type"] = function() _G.UnitClass = function() return "x", 11 end end,
      ["no UnitClass"] = function() _G.UnitClass = nil end,
      ["UnitClass raises"] = function() _G.UnitClass = function() error("x") end end,
      ["no name"] = function() wow.spells[768].name = nil end,
      ["an empty name"] = function() wow.spells[768].name = "" end,
      ["a secret name"] = function() _G.issecretvalue = function(v) return v == "Cat Form" end end,
      ["a name of the wrong type"] = function() wow.spells[768].name = 5 end,
      ["no GetSpellName"] = function() _G.C_Spell.GetSpellName = nil end,
      ["GetSpellName raises"] = function() _G.C_Spell.GetSpellName = function() error("Cat Form", 0) end end,
      ["no form count"] = function() _G.GetNumShapeshiftForms = nil end,
      ["the form count raises"] = function() _G.GetNumShapeshiftForms = function() error(3, 0) end end,
      ["a secret form count"] = function()
        _G.GetNumShapeshiftForms = function() return SECRET end
        _G.issecretvalue = function(v) return v == SECRET end
      end,
      ["no form info"] = function() _G.GetShapeshiftFormInfo = nil end,
      ["form info raises"] = function() _G.GetShapeshiftFormInfo = function() error("x") end end,
      ["a form with no spell ID"] = function() _G.GetShapeshiftFormInfo = function() return 1, false, true end end,
      ["a secret form spell ID"] = function() _G.issecretvalue = function(v) return v == 768 end end,
    }
    for name, break_ in pairs(BAD) do
      it("with " .. name, function()
        ns = wow.LoadAddon({ beforeLoad = function() Setup({ class = "DRUID", forms = FORMS }) end })
        assert.equal(Form("Cat Form", 3), ns.RingForms.MacroText(768))
        break_()
        assert.is_nil(ns.RingForms.MacroText(768))
        assert.same({ "spell", 768 }, { ns.Ring.SliceAction({ kind = "spell", id = 768 }) })
      end)
    end

    it("a form that can't be read doesn't move the numbers after it", function()
      Load({ class = "DRUID", forms = FORMS, slices = Spells(768), names = { [1066] = false } })
      assert.same({ "macrotext", Form("Cat Form", 3) }, { Action(1) })
    end)
  end)

  describe("when the texts are rebuilt (AC8)", function()
    local MIXED = { { kind = "spell", id = 768 }, { kind = "item", id = 111 }, { kind = "mount", id = MOUNT } }

    it("a new form that moves the numbers rewrites them; in combat, once it ends", function()
      Load({ class = "DRUID", forms = { 5487, 768 }, slices = MIXED })
      assert.equal(Form("Cat Form", 2), select(2, Action(1)))
      wow.forms = { 5487, 1066, 768 }
      wow.FireEvent("UPDATE_SHAPESHIFT_FORMS")
      assert.equal(Form("Cat Form", 3), select(2, Action(1)))
      wow.RunClickCommand("SofaboundRing1")
      CountWrites()
      wow.inCombat = true
      wow.forms = { 5487, 1066, 783, 768 }
      wow.FireEvent("UPDATE_SHAPESHIFT_FORMS")
      wow.FireEvent("SPELLS_CHANGED")
      assert.equal(0, writes)
      assert.is_true(ring:IsOpen())
      LeaveCombat()
      assert.equal(Form("Cat Form", 4), select(2, Action(1)))
    end)

    it("changed and changed back in combat writes nothing and leaves the ring open", function()
      Load({ class = "DRUID", forms = { 5487, 768 }, slices = MIXED })
      wow.RunClickCommand("SofaboundRing1")
      CountWrites()
      local sets, original = 0, ring.SetSlices
      ring.SetSlices = function(...)
        sets = sets + 1
        return original(...)
      end
      wow.inCombat = true
      wow.forms = { 768 }
      wow.FireEvent("UPDATE_SHAPESHIFT_FORMS")
      wow.forms = { 5487, 768 }
      wow.FireEvent("UPDATE_SHAPESHIFT_FORMS")
      LeaveCombat()
      assert.equal(0, sets)
      assert.is_true(ring:IsOpen())
      assert.equal(Form("Cat Form", 2), select(2, Action(1)))
    end)

    for _, combat in ipairs({ false, true }) do
      it("with nothing changed, no event writes or closes anything, combat = " .. tostring(combat), function()
        for _, case in ipairs({ { "DRUID", FORMS }, { "SHAMAN", { 2645 } }, { "WARRIOR", { 71 } } }) do
          Load({ class = case[1], forms = case[2], slices = MIXED })
          wow.RunClickCommand("SofaboundRing1")
          CountWrites()
          wow.inCombat = combat
          for _, active in ipairs({ 1, 0 }) do -- into a form, and out
            wow.activeForm = active
            for _, event in ipairs({ "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS", "SPELLS_CHANGED",
                "PLAYER_ENTERING_WORLD", "SPELL_DATA_LOAD_RESULT" }) do
              wow.FireEvent(event, 768, true)
              assert.equal(0, writes, case[1] .. event)
              assert.is_true(ring:IsOpen(), event)
            end
          end
        end
      end)
    end

    it("forms that weren't ready at Init are found on entering the world", function()
      Load({ class = "DRUID", slices = MIXED, atInit = true })
      assert.same({ "spell", 768 }, { Action(1) })
      wow.forms = FORMS
      wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
      assert.same({ "macrotext", Form("Cat Form", 3) }, { Action(1) })
    end)

    it("a late name is asked for once, and fills in when it loads", function()
      Load({ class = "SHAMAN", slices = { { kind = "spell", id = 2645 }, { kind = "mount", id = MOUNT } },
        names = { [2645] = false } })
      assert.same({ "spell", 2645 }, { Action(1) })
      assert.equal(DRUID_LEAVE, Ring.GetHeader():GetAttribute("leave-form-text"))
      wow.FireEvent("SPELLS_CHANGED")
      local asked = 0
      for _, id in ipairs(wow.spellLoadRequests) do asked = asked + (id == 2645 and 1 or 0) end
      assert.equal(1, asked)
      wow.spells[2645].name = "Ghost Wolf"
      wow.FireEvent("SPELL_DATA_LOAD_RESULT", 100, true) -- another spell
      assert.same({ "spell", 2645 }, { Action(1) })
      wow.FireEvent("SPELL_DATA_LOAD_RESULT", 2645, true)
      assert.same({ "macrotext", ByAura("Ghost Wolf", "noform") }, { Action(1) })
      assert.equal(SHAMAN_LEAVE, Ring.GetHeader():GetAttribute("leave-form-text"))
    end)

    it("the leave text waits for combat to end too", function()
      Load({ class = "SHAMAN", slices = MIXED, names = { [2645] = false } })
      wow.inCombat = true
      assert.is_false(Ring.SetLeaveFormText("x"))
      wow.spells[2645].name = "Ghost Wolf"
      wow.FireEvent("SPELL_DATA_LOAD_RESULT", 2645, true)
      assert.equal(DRUID_LEAVE, Ring.GetHeader():GetAttribute("leave-form-text"))
      LeaveCombat()
      assert.equal(SHAMAN_LEAVE, Ring.GetHeader():GetAttribute("leave-form-text"))
    end)

    it("a login in combat builds everything when it ends", function()
      Load({ class = "DRUID", forms = FORMS, slices = MIXED, before = function() wow.inCombat = true end })
      assert.is_nil(ring)
      LeaveCombat()
      ring = Rings.Get("1")
      assert.same({ "macrotext", Form("Cat Form", 3) }, { Action(1) })
      assert.equal(DRUID_LEAVE, Ring.GetHeader():GetAttribute("leave-form-text"))
    end)

    it("a class with no list does no rebuild check, nor does any class before rings are ready", function()
      Load({ class = "WARRIOR", forms = { 71 }, slices = Spells(71) })
      local checks = 0
      ns.Rings.RefreshActions = function() checks = checks + 1 end
      local EVENTS = { "UPDATE_SHAPESHIFT_FORMS", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" }
      for _, event in ipairs(EVENTS) do wow.FireEvent(event) end
      wow.FireEvent("SPELL_DATA_LOAD_RESULT", 71, true)
      assert.equal(0, checks)
      ns = wow.LoadAddon({ beforeLoad = function() Setup({ class = "DRUID", forms = FORMS }) end })
      ns.Rings.RefreshActions = function() checks = checks + 1 end
      for _, event in ipairs(EVENTS) do wow.FireEvent(event) end
      assert.equal(0, checks)
    end)
  end)

  describe("mounting from a form (AC9)", function()
    local SLICES = { { kind = "mount", id = MOUNT } }

    for class, text in pairs({ DRUID = DRUID_LEAVE, SHAMAN = SHAMAN_LEAVE }) do
      EachWay(class .. ": leaves the form, then summons on the same press", function(flick, combat)
        for _, slip in ipairs({ false, flick }) do
          Load({ class = class, forms = FORMS, slices = SLICES, flick = flick })
          wow.inCombat = combat
          local actionsAtSummon
          local summon = _G.C_MountJournal.SummonByID
          _G.C_MountJournal.SummonByID = function(...)
            actionsAtSummon = #wow.secureActions
            return summon(...)
          end
          Use(1, slip)
          assert.equal(1, #wow.secureActions)
          assert.same({ "macrotext", text }, { wow.secureActions[1].type, wow.secureActions[1].value })
          if combat then
            assert.is_nil(actionsAtSummon)
            assert.same({}, wow.mountSummons)
            assert.same({}, wow.dismounts)
          else
            assert.equal(1, actionsAtSummon)
            assert.same({ { mountID = MOUNT, inCombat = false, secure = false } }, wow.mountSummons)
          end
        end
      end)
    end

    it("the texts leave a form out of combat only", function()
      assert.same({ "cancelform" }, Run(DRUID_LEAVE, { form = 3 }))
      assert.same({ "cancelform", "cancelaura Ghost Wolf" }, Run(SHAMAN_LEAVE, { form = 1 }))
      assert.same({}, Run(DRUID_LEAVE, {}))
      for _, text in ipairs({ DRUID_LEAVE, SHAMAN_LEAVE }) do
        assert.same({}, Run(text, { form = 1, combat = true }))
        assert.same({}, Run(text, { combat = true }))
      end
    end)

    for _, flick in ipairs({ true, false }) do
      it("in combat only the mount being ridden is dismounted, flick = " .. tostring(flick), function()
        Load({ class = "DRUID", forms = FORMS, slices = SLICES, flick = flick })
        wow.mounts[MOUNT].isActive = true
        wow.inCombat = true
        Use(1)
        assert.equal(1, #wow.dismounts)
        assert.same({}, wow.mountSummons)
      end)

      it("a rogue's, priest's or warrior's mount pick sets no secure action, flick = " .. tostring(flick), function()
        for _, class in ipairs({ "ROGUE", "PRIEST", "WARRIOR" }) do
          Load({ class = class, forms = { 15473 }, slices = SLICES, flick = flick })
          wow.activeForm = 1
          local button = Use(1)
          assert.is_nil(button:GetAttribute("type"), class)
          assert.is_nil(button:GetAttribute("macrotext"), class)
          assert.same({}, wow.secureActions)
          assert.equal(1, #wow.mountSummons)
        end
      end)
    end

    it("a header made later gets the text", function()
      ns = wow.LoadAddon()
      assert.is_true(ns.Ring.SetLeaveFormText(DRUID_LEAVE))
      ns.Ring.New({ id = "9", slices = {} })
      assert.equal(DRUID_LEAVE, ns.Ring.GetHeader():GetAttribute("leave-form-text"))
    end)
  end)

  describe("nothing is left for the next slice (AC10)", function()
    local OTHERS = {
      { { kind = "item", id = 111 }, "item", "item:111", "item" },
      { { kind = "spell", id = 100 }, "spell", 100, "spell" },
      { { kind = "toy", id = TOY }, "toy", TOY, "toy" },
      { { kind = "macro", id = "account:Heal" }, "macro", "Heal", "macro" },
      { { kind = "pet", id = PET }, "pet-guid", "BattlePet-0-B" },
      { { kind = "emote", id = "DANCE" }, "emote-token", "DANCE" },
    }

    -- Only `name` = `value` and `type` are on `button`.
    local function AssertOnly(button, name, value, actionType)
      for _, attr in ipairs(ACTION_ATTRS) do
        local want
        if attr == "type" then want = actionType elseif attr == name then want = value end
        assert.equal(want, button:GetAttribute(attr), attr)
      end
    end

    EachWay("after a form slice and after a mount slice", function(flick, combat)
      for _, first in ipairs({ { kind = "spell", id = 768 }, { kind = "mount", id = MOUNT } }) do
        for _, other in ipairs(OTHERS) do
          -- Slots 1 and 2 share a flick button, UP.
          Load({ class = "DRUID", forms = FORMS, slices = { first, other[1] }, flick = flick })
          wow.inCombat = combat
          local button = Use(1)
          assert.is_not_nil(button:GetAttribute("macrotext"))
          assert.equal(button, Use(2))
          AssertOnly(button, other[2], other[3], other[4])
          -- A cancelled press: nothing lit for A, and a push for a flick.
          Use(1)
          wow.RunClickCommand("SofaboundRing1")
          if flick then
            wow.SetStick(STICK, 0, 1)
            wow.KeyDown("PADRSTICKUP")
          else
            wow.KeyDown("PAD1")
          end
          AssertOnly(button)
        end
      end
    end)

    it("no text ever reaches a ring's own button", function()
      Load({ class = "DRUID", forms = FORMS, slices = Spells(768) })
      Use(1)
      for _, attr in ipairs(ACTION_ATTRS) do assert.is_nil(ring.button:GetAttribute(attr), attr) end
      for _, name in ipairs(BUTTONS) do assert.is_nil(_G[name]:GetAttribute("macro"), name) end
    end)
  end)

  EachWay("with Blizzard's SecureHandlers.lua, a form slice then a mount slice", function(flick, combat)
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    Load({ class = "DRUID", forms = FORMS, flick = flick, real = true,
      slices = { { kind = "spell", id = 768 }, { kind = "mount", id = MOUNT }, { kind = "item", id = 111 } } })
    wow.inCombat = combat
    for slot = 1, 3 do Use(slot) end
    local used = {}
    for i, action in ipairs(wow.secureActions) do used[i] = { action.type, action.value } end
    assert.same({ { "macrotext", Form("Cat Form", 3) }, { "macrotext", DRUID_LEAVE }, { "item", "item:111" } }, used)
    assert.equal(combat and 0 or 1, #wow.mountSummons)
  end)
end)
