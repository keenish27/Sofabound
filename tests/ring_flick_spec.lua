-- The flick option's "active" rule, the GamePadStickAxisButtons CVar and the header's
-- `flick-enabled` (spec 026 T1: AC2, AC3, AC4; the checkbox itself, AC1, is in settings_spec.lua).
local wow = require("tests.wow_stubs")

local CVAR = "GamePadStickAxisButtons"
local FLICK = "SOFABOUND_RINGS_FLICK"
local RINGS = "SOFABOUND_RINGS_ENABLED"
local UNAVAILABLE = "Controller item rings are unavailable on this client."

local THREE = { { kind = "item", id = 111 }, { kind = "spell", id = 222 }, { kind = "item", id = 333 } }

local function Copy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = Copy(v) end
  return copy
end

--- Saved variables with one ring, plus `db` as SofaboundDB (nil: none saved).
local function Saved(db, noRings)
  local saved = { SofaboundDB = db }
  if not noRings then
    saved.SofaboundCharDB = { rings = { list = { { id = "1", slices = Copy(THREE) } } } }
  end
  return saved
end

local reads -- C_CVar.GetCVar calls: { name, inCombat }

--- Records every C_CVar.GetCVar call (C_CVar is looked up at call time).
local function SpyReads()
  reads = {}
  local cvar = _G.C_CVar
  local get = cvar.GetCVar
  cvar.GetCVar = function(name)
    reads[#reads + 1] = { name = name, inCombat = wow.inCombat }
    return get(name)
  end
end

--- Loads the addon. opts: savedVariables, cvar (the CVar's value before login), inCombat (login in
--  combat), before(ns) (runs just before ADDON_LOADED), noWorld (no PLAYER_ENTERING_WORLD), ns (an
--  already loaded ns: skip loading).
local function Login(opts)
  opts = opts or {}
  local ns = opts.ns or wow.LoadAddon({ savedVariables = opts.savedVariables or Saved() })
  wow.InstallSettings()
  if opts.cvar then wow.cvars[CVAR] = opts.cvar end
  SpyReads()
  wow.inCombat = opts.inCombat == true
  if opts.before then opts.before(ns) end
  wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
  if not opts.noWorld then wow.FireEvent("PLAYER_ENTERING_WORLD", true, false) end
  return ns
end

-- The CVar's value, read from the stub's tables (not through C_CVar, so the spy only sees the addon).
local function Value() return wow.cvars[CVAR] or wow.cvarDefaults[CVAR] end

local function Sets()
  local list = {}
  for i, call in ipairs(wow.cvarSets) do
    assert.equal(CVAR, call.name)
    list[i] = call.value
  end
  return list
end

local function AssertNoCombatCalls()
  for _, call in ipairs(wow.cvarSets) do assert.is_false(call.inCombat) end
  for _, call in ipairs(reads) do assert.is_false(call.inCombat) end
end

local function Setting(variable) return wow.settingsUI.settings[variable] end

local function FlickEnabled(ns)
  local header = ns.Ring.GetHeader()
  assert.is_not_nil(header)
  return header:GetAttribute("flick-enabled")
end

local function EnterCombat()
  wow.FireEvent("PLAYER_REGEN_DISABLED")
  wow.inCombat = true
end

local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end

--- A /reload: the same saved tables, the CVar kept as it is now.
local function Reload(opts)
  opts = opts or {}
  local db, charDB, value = SofaboundDB, SofaboundCharDB, wow.cvars[CVAR]
  opts.savedVariables = { SofaboundDB = db, SofaboundCharDB = charDB }
  opts.cvar = opts.cvar or value
  return Login(opts)
end

--- Like wow.LoadAddon, but RingFlick.lua loads (and so registers its listeners) before Rings.lua.
local function LoadFlickFirst(savedVariables)
  wow.Reset()
  for name, value in pairs(savedVariables) do _G[name] = value end
  local order = {}
  for _, file in ipairs(wow.TocFiles()) do
    if file == "Rings.lua" then order[#order + 1] = "RingFlick.lua" end
    if file ~= "RingFlick.lua" then order[#order + 1] = file end
  end
  local ns = {}
  for _, file in ipairs(order) do
    if file:find("%.xml$") then
      local handle = assert(io.open("Sofabound/" .. file, "r"))
      wow.LoadXML(handle:read("*a"))
      handle:close()
    else
      assert(loadfile("Sofabound/" .. file))(wow.ADDON_NAME, ns)
    end
  end
  return ns
end

describe("RingFlick (spec 026 T1)", function()
  before_each(function() wow.Reset() end)

  after_each(function()
    assert.same({}, wow.blocked)
  end)

  it("loads right after Rings.lua and before Settings.lua", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["Rings.lua"] + 1, pos["RingFlick.lua"])
    assert.is_true(pos["RingFlick.lua"] < pos["Settings.lua"])
  end)

  it("the stubs start the CVar at \"0\" (its default)", function()
    assert.equal("0", _G.C_CVar.GetCVar(CVAR))
  end)

  describe("the pure decisions", function()
    local LONG = string.rep("1", 33)
    local CURRENTS = { { "1" }, { "0" }, { "2" }, { LONG }, { nil } } -- nil: couldn't be read
    local SAVEDS = { { nil }, { "0" }, { "1" }, { LONG }, { 5 }, { true }, { {} } }

    local function Plan(active, current, saved)
      local write, newSaved = wow.LoadAddon().RingFlick.Plan(active, current, saved)
      return { write = write, saved = newSaved }
    end

    it("IsUsableValue: strings up to 32 characters", function()
      local ns = wow.LoadAddon()
      for _, good in ipairs({ "0", "1", "", string.rep("x", 32) }) do
        assert.is_true(ns.RingFlick.IsUsableValue(good), good)
      end
      for _, bad in ipairs({ LONG, 0, 1, true, false, {} }) do
        assert.is_false(ns.RingFlick.IsUsableValue(bad), tostring(bad))
      end
      assert.is_false(ns.RingFlick.IsUsableValue(nil))
    end)

    it("not active: restore a usable saved value and clear it, whatever the CVar reads", function()
      for _, current in ipairs(CURRENTS) do
        for _, saved in ipairs(SAVEDS) do
          local usable = type(saved[1]) == "string" and #saved[1] <= 32
          assert.same({ write = usable and saved[1] or nil, saved = nil }, Plan(false, current[1], saved[1]))
        end
      end
    end)

    it("active: every combination of the CVar's value and the saved value", function()
      local CASES = {
        -- current, saved, expected write, expected saved
        { "1", nil, nil, nil }, { "1", "0", nil, "0" }, { "1", "1", nil, "1" }, { "1", LONG, nil, nil },
        { "1", 5, nil, nil }, { "1", true, nil, nil }, { "1", {}, nil, nil },
        { "0", nil, "1", "0" }, { "0", "0", "1", "0" }, { "0", "2", "1", "2" }, { "0", LONG, "1", "0" },
        { "0", 5, "1", "0" }, { "0", true, "1", "0" }, { "0", {}, "1", "0" },
        { "2", nil, "1", "2" }, { "2", "0", "1", "0" }, { "2", "1", "1", "1" }, { "2", 5, "1", "2" },
        { LONG, nil, "1", nil }, { LONG, "0", "1", "0" }, { LONG, 5, "1", nil },
        { nil, nil, nil, nil }, { nil, "0", nil, "0" }, { nil, LONG, nil, nil }, { nil, 5, nil, nil },
      }
      for i, case in ipairs(CASES) do
        assert.same({ write = case[3], saved = case[4] }, Plan(true, case[1], case[2]), "case " .. i)
      end
    end)
  end)

  describe("IsActive", function()
    it("needs the option on, rings on and rings available", function()
      local ns = Login()
      assert.is_true(ns.RingFlick.IsActive())
      SofaboundDB.ringFlick = false
      assert.is_false(ns.RingFlick.IsActive())
      SofaboundDB.ringFlick = true
      SofaboundDB.rings.enabled = false
      assert.is_false(ns.RingFlick.IsActive())
      SofaboundDB.rings.enabled = true
      local rings = ns.Rings
      ns.Rings = nil
      assert.is_false(ns.RingFlick.IsActive())
      ns.Rings = { IsEnabled = rings.IsEnabled }
      assert.is_false(ns.RingFlick.IsActive())
      ns.Rings = rings
      assert.is_true(ns.RingFlick.IsActive())
    end)

    it("is false before init (rings not set up yet)", function()
      local ns = wow.LoadAddon({ savedVariables = Saved() })
      assert.is_false(ns.RingFlick.IsActive())
    end)
  end)

  describe("AC2: keeps the CVar on while flick is active", function()
    it("at login out of combat, a \"0\" is saved and set to \"1\"", function()
      local ns = Login()
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({ "1" }, Sets())
      AssertNoCombatCalls()
      assert.is_true(FlickEnabled(ns))
    end)

    it("a reload with the CVar set back to \"0\" sets it again and keeps the first saved value", function()
      Login()
      Reload({ cvar = "0" })
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({ "1" }, Sets())
      -- The first value saved wins, even if the player chose something else since.
      Reload({ cvar = "2" })
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
    end)

    it("PLAYER_ENTERING_WORLD (zoning) with the CVar turned off again sets it once more", function()
      Login()
      wow.cvars[CVAR] = "0"
      wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({ "1", "1" }, Sets())
    end)

    it("a CVar already \"1\" saves nothing and isn't set", function()
      local ns = Login({ cvar = "1" })
      assert.equal("1", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({}, Sets())
      assert.is_true(FlickEnabled(ns))
      Reload()
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({}, Sets())
    end)

    it("PLAYER_ENTERING_WORLD in combat reads and sets nothing; PLAYER_REGEN_ENABLED does it", function()
      Login()
      wow.cvars[CVAR] = "0"
      wow.cvarSets = {}
      EnterCombat()
      reads = {}
      wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
      assert.same({}, reads)
      assert.same({}, Sets())
      assert.equal("0", Value())
      LeaveCombat()
      assert.equal("1", Value())
      assert.same({ "1" }, Sets())
      AssertNoCombatCalls()
      LeaveCombat() -- nothing pending any more
      assert.same({ "1" }, Sets())
    end)

    it("a login in combat ends active at PLAYER_REGEN_ENABLED", function()
      local ns = Login({ inCombat = true })
      assert.same({}, reads)
      assert.same({}, Sets())
      assert.is_false(ns.Rings.IsAvailable())
      assert.is_nil(ns.Ring.GetHeader())
      LeaveCombat()
      assert.is_true(ns.Rings.IsAvailable())
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.is_true(FlickEnabled(ns))
      AssertNoCombatCalls()
    end)

    it("a login in combat ends active when RingFlick's listeners run first, too", function()
      local ns = LoadFlickFirst(Saved())
      Login({ ns = ns, inCombat = true })
      assert.same({}, Sets())
      LeaveCombat()
      assert.is_true(ns.Rings.IsAvailable())
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.is_true(FlickEnabled(ns))
      AssertNoCombatCalls()
    end)

    it("a login in combat with the option off restores at PLAYER_REGEN_ENABLED, either order", function()
      for _, flickFirst in ipairs({ false, true }) do
        local saved = Saved({ ringFlick = false, flickCVarRestore = "0" })
        local ns = flickFirst and LoadFlickFirst(saved) or nil
        ns = Login({ ns = ns, savedVariables = saved, cvar = "1", inCombat = true })
        assert.same({}, Sets())
        LeaveCombat()
        assert.equal("0", Value())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.is_false(FlickEnabled(ns))
      end
    end)
  end)

  describe("AC3: puts the player's value back when flick stops being active", function()
    it("turning the option off restores the saved value and clears it; on sets it again", function()
      local ns = Login()
      wow.cvarSets = {}
      Setting(FLICK):SetValue(false)
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ "0" }, Sets())
      assert.is_false(FlickEnabled(ns))
      Setting(FLICK):SetValue(false) -- the same value again (e.g. "Defaults"): harmless
      assert.same({ "0" }, Sets())
      Setting(FLICK):SetValue(true)
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({ "0", "1" }, Sets())
      assert.is_true(FlickEnabled(ns))
      Setting(FLICK):SetValue(true)
      assert.same({ "0", "1" }, Sets())
      AssertNoCombatCalls()
    end)

    it("with nothing saved, turning it off leaves the CVar as it is", function()
      Login({ cvar = "1" })
      Setting(FLICK):SetValue(false)
      assert.equal("1", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({}, Sets())
    end)

    it("a non-string or too long saved value is removed at load and never restored", function()
      for _, bad in ipairs({ 5, true, {}, string.rep("0", 33) }) do
        Login({ savedVariables = Saved({ ringFlick = false, flickCVarRestore = bad }), cvar = "1" })
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, Sets())
        assert.equal("1", Value())
      end
    end)

    it("a non-boolean ringFlick is removed at load, so the default (on) applies", function()
      local ns = Login({ savedVariables = Saved({ ringFlick = "no" }) })
      assert.is_true(SofaboundDB.ringFlick)
      assert.is_true(ns.RingFlick.IsActive())
    end)

    it("a non-string saved value that turns up later is cleared and never passed to SetCVar", function()
      local ns = Login({ cvar = "1" })
      for _, bad in ipairs({ 5, {}, true }) do
        SofaboundDB.flickCVarRestore = bad
        Setting(FLICK):SetValue(false)
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, Sets())
        Setting(FLICK):SetValue(true)
      end
      -- Active, with the CVar turned off: the junk is replaced by the value read.
      SofaboundDB.flickCVarRestore = {}
      wow.cvars[CVAR] = "0"
      ns.RingFlick.Refresh()
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({ "1" }, Sets())
    end)

    it("turning rings off restores the same way; on again (option on) sets the CVar again", function()
      local ns = Login()
      wow.cvarSets = {}
      Setting(RINGS):SetValue(false)
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.is_false(FlickEnabled(ns))
      Setting(RINGS):SetValue(true)
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.is_true(FlickEnabled(ns))
      assert.same({ "0", "1" }, Sets())
    end)

    it("rings back on with the option off sets nothing", function()
      local ns = Login()
      Setting(FLICK):SetValue(false)
      Setting(RINGS):SetValue(false)
      wow.cvarSets = {}
      Setting(RINGS):SetValue(true)
      assert.same({}, Sets())
      assert.equal("0", Value())
      assert.is_false(FlickEnabled(ns))
    end)

    it("turning rings off in combat is applied at PLAYER_REGEN_ENABLED", function()
      local ns = Login()
      wow.cvarSets = {}
      EnterCombat()
      reads = {}
      Setting(RINGS):SetValue(false)
      assert.same({}, Sets())
      assert.same({}, reads)
      assert.is_true(FlickEnabled(ns))
      LeaveCombat()
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.is_false(FlickEnabled(ns))
      assert.same({ "0" }, Sets())
      AssertNoCombatCalls()
    end)

    it("rings unavailable: not active, nothing set, a saved value restored", function()
      local saved = Saved({ flickCVarRestore = "0" })
      local ns = Login({ savedVariables = saved, cvar = "1", before = function()
        _G.SecureHandlerWrapScript = nil
      end })
      assert.is_false(ns.Rings.IsAvailable())
      assert.is_false(ns.RingFlick.IsActive())
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ "0" }, Sets())
      -- Nothing saved: nothing touched.
      Login({ cvar = "0", before = function() _G.SecureHandlerWrapScript = nil end })
      assert.same({}, Sets())
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    it("TurnOff itself tells RingFlick, before its message (not only the later init and login calls)", function()
      local seen = {}
      Login({ savedVariables = Saved({ flickCVarRestore = "0" }), cvar = "1", noWorld = true, before = function(ns)
        _G.SecureHandlerWrapScript = nil
        local refresh = ns.RingFlick.Refresh
        ns.RingFlick.Refresh = function()
          local printed = false
          for _, line in ipairs(wow.chat) do
            if line:find(UNAVAILABLE, 1, true) then printed = true end
          end
          seen[#seen + 1] = { available = ns.Rings.IsAvailable(), printed = printed }
          return refresh()
        end
      end })
      assert.same({ available = false, printed = false }, seen[1])
      assert.equal("0", Value())
    end)

    it("rings turned off when creating them fails: a saved value restored", function()
      local saved = Saved({ flickCVarRestore = "0" })
      local ns = wow.LoadAddon({ savedVariables = saved, beforeLoad = function()
        local create = _G.CreateFrame
        _G.CreateFrame = function(frameType, name, parent, template)
          if template == "SecureActionButtonTemplate" then error("Couldn't find inherited node") end
          return create(frameType, name, parent, template)
        end
      end })
      Login({ ns = ns, cvar = "1" })
      assert.is_false(ns.Rings.IsAvailable())
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      local header = ns.Ring.GetHeader()
      if header then assert.is_false(header:GetAttribute("flick-enabled")) end
    end)

    it("PLAYER_ENTERING_WORLD while not active restores a saved string, and sets nothing with nothing saved", function()
      Login({ savedVariables = Saved({ ringFlick = false, flickCVarRestore = "0" }), cvar = "1" })
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ "0" }, Sets())
      Login({ savedVariables = Saved({ rings = { enabled = false }, flickCVarRestore = "2" }), cvar = "1" })
      assert.equal("2", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      Login({ savedVariables = Saved({ ringFlick = false }), cvar = "1" })
      assert.same({}, Sets())
      assert.equal("1", Value())
      -- The player turned it off in combat and logged out before combat ended: the next login restores.
      Login()
      EnterCombat()
      Setting(FLICK):SetValue(false)
      wow.inCombat = false
      Reload()
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    describe("changes in combat are applied once at PLAYER_REGEN_ENABLED, with the final state", function()
      local function Run(startOn, steps)
        local ns = Login({ savedVariables = Saved({ ringFlick = startOn }) })
        wow.cvarSets = {}
        EnterCombat()
        reads = {}
        for _, value in ipairs(steps) do Setting(FLICK):SetValue(value) end
        assert.same({}, Sets())
        assert.same({}, reads)
        local before = FlickEnabled(ns)
        assert.equal(startOn, before)
        LeaveCombat()
        AssertNoCombatCalls()
        return ns
      end

      it("on to off", function()
        local ns = Run(true, { false })
        assert.same({ "0" }, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.is_false(FlickEnabled(ns))
      end)

      it("off to on", function()
        local ns = Run(false, { true })
        assert.same({ "1" }, Sets())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.is_true(FlickEnabled(ns))
      end)

      it("on, off, on", function()
        local ns = Run(true, { false, true })
        assert.same({}, Sets())
        assert.equal("1", Value())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.is_true(FlickEnabled(ns))
      end)

      it("off, on, off", function()
        local ns = Run(false, { true, false })
        assert.same({}, Sets())
        assert.equal("0", Value())
        assert.is_false(FlickEnabled(ns))
      end)

      it("nothing runs again at a later PLAYER_REGEN_ENABLED", function()
        Run(true, { false })
        EnterCombat()
        LeaveCombat()
        assert.same({ "0" }, Sets())
      end)
    end)

    describe("a missing or failing C_CVar changes nothing, saves nothing and raises nothing", function()
      local CASES = {
        ["C_CVar missing"] = function() _G.C_CVar = nil end,
        ["C_CVar not a table"] = function() _G.C_CVar = "x" end,
        ["GetCVar missing"] = function() _G.C_CVar.GetCVar = nil end,
        ["GetCVar raises"] = function() _G.C_CVar.GetCVar = function() error("boom") end end,
        ["GetCVar returns a non-string"] = function() _G.C_CVar.GetCVar = function() return 0 end end,
        ["SetCVar missing"] = function() _G.C_CVar.SetCVar = nil end,
        ["SetCVar raises"] = function() _G.C_CVar.SetCVar = function() error("boom") end end,
        ["SetCVar returns false"] = function() _G.C_CVar.SetCVar = function() return false end end,
      }
      for label, breakIt in pairs(CASES) do
        it(label, function()
          local ns
          assert.has_no.errors(function()
            ns = Login({ before = breakIt })
            Setting(FLICK):SetValue(false)
            Setting(FLICK):SetValue(true)
            wow.FireEvent("PLAYER_ENTERING_WORLD", false, true)
          end)
          assert.equal("0", Value())
          assert.same({}, wow.cvarSets)
          assert.is_nil(SofaboundDB.flickCVarRestore)
          assert.same({}, wow.errors)
          -- The header still follows the option.
          assert.is_true(FlickEnabled(ns))
        end)
      end

      it("a restore whose SetCVar fails keeps the saved value for the next try", function()
        Login({ savedVariables = Saved({ ringFlick = false, flickCVarRestore = "0" }), cvar = "1",
          before = function() _G.C_CVar.SetCVar = function() error("boom") end end })
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.equal("1", Value())
      end)
    end)

    describe("before the client's CVars load nothing is read, written or saved", function()
      local function NotLoaded() wow.cvarValuesLoaded = false end

      it("init and PLAYER_ENTERING_WORLD wait; VARIABLES_LOADED then sets the real value", function()
        local ns = Login({ before = NotLoaded })
        assert.same({}, reads)
        assert.same({}, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.is_true(FlickEnabled(ns)) -- the header still gets flick-enabled
        -- The stored value arrives with the CVars.
        wow.cvars[CVAR] = "0"
        wow.cvarValuesLoaded = true
        wow.FireEvent("VARIABLES_LOADED")
        assert.equal("1", Value())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.same({ "1" }, Sets())
        assert.is_true(FlickEnabled(ns))
        AssertNoCombatCalls()
      end)

      it("a player's own \"1\" that loads late is left alone and nothing is saved", function()
        Login({ before = NotLoaded })
        wow.cvars[CVAR] = "1"
        wow.cvarValuesLoaded = true
        wow.FireEvent("VARIABLES_LOADED")
        assert.same({}, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
      end)

      it("a later PLAYER_ENTERING_WORLD with CVars loaded does it too", function()
        Login({ before = NotLoaded })
        wow.cvarValuesLoaded = true
        wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
        assert.equal("1", Value())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.same({ "1" }, Sets())
      end)

      it("a restore waits too and keeps the saved value until the CVars load", function()
        local ns = Login({ savedVariables = Saved({ ringFlick = false, flickCVarRestore = "0" }), cvar = "1",
          before = NotLoaded })
        assert.same({}, Sets())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.is_false(FlickEnabled(ns))
        wow.cvarValuesLoaded = true
        wow.FireEvent("VARIABLES_LOADED")
        assert.same({ "0" }, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
      end)

      it("VARIABLES_LOADED in combat is pending until PLAYER_REGEN_ENABLED", function()
        Login({ before = NotLoaded })
        wow.cvarValuesLoaded = true
        EnterCombat()
        wow.FireEvent("VARIABLES_LOADED")
        assert.same({}, reads)
        assert.same({}, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        LeaveCombat()
        assert.equal("1", Value())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.same({ "1" }, Sets())
        AssertNoCombatCalls()
      end)

      it("an AreCVarsLoaded that raises counts as not loaded; a missing one as loaded", function()
        local ns
        assert.has_no.errors(function()
          ns = Login({ before = function() _G.C_CVar.AreCVarsLoaded = function() error("boom") end end })
        end)
        assert.same({}, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, wow.errors)
        assert.is_true(FlickEnabled(ns))
        wow.Reset()
        Login({ before = function() _G.C_CVar.AreCVarsLoaded = nil end })
        assert.same({ "1" }, Sets())
        assert.equal("0", SofaboundDB.flickCVarRestore)
      end)
    end)

    describe("a RingFlick.Refresh that raises doesn't stop Rings' own work", function()
      -- Loading resets the stubs, so this also turns on wow.expectErrors (errors are only recorded).
      local function Breaking(ns)
        wow.expectErrors = true
        ns.RingFlick.Refresh = function() error("flick boom") end
      end

      it("Init still finishes (rings ready, enabled)", function()
        local ns = Login({ before = Breaking })
        assert.is_true(ns.Rings.IsAvailable())
        assert.is_true(ns.Ring.GetHeader():GetAttribute("rings-enabled"))
        assert.is_true(#wow.errors > 0)
      end)

      it("Rings.SettingsChanged still finishes (rings off and closed)", function()
        local ns = Login()
        Breaking(ns)
        wow.RunClickCommand("SofaboundRing1")
        local ring = ns.Rings.Get("1")
        assert.is_true(ring:IsOpen())
        SofaboundDB.rings.enabled = false
        assert.has_no.errors(function() ns.Rings.SettingsChanged() end)
        assert.is_false(ring:IsOpen())
        assert.is_false(ns.Ring.GetHeader():GetAttribute("rings-enabled"))
        assert.is_true(#wow.errors > 0)
      end)

      it("TurnOff still finishes (the unavailable message is printed)", function()
        Login({ before = function(ns)
          Breaking(ns)
          _G.SecureHandlerWrapScript = nil
        end })
        local count = 0
        for _, line in ipairs(wow.chat) do
          if line:find(UNAVAILABLE, 1, true) then count = count + 1 end
        end
        assert.equal(1, count)
        assert.is_true(#wow.errors > 0)
      end)
    end)
  end)

  describe("AC4: the header's flick-enabled follows whether flick is active", function()
    it("after load out of combat it equals IsActive, for each combination", function()
      local CASES = { { nil, nil, true }, { false, nil, false }, { nil, false, false }, { false, false, false } }
      for _, case in ipairs(CASES) do
        local ns = Login({ savedVariables = Saved({ ringFlick = case[1], rings = { enabled = case[2] } }) })
        assert.equal(case[3], ns.RingFlick.IsActive())
        assert.equal(case[3], FlickEnabled(ns))
      end
    end)

    it("toggling the option or rings out of combat updates it", function()
      local ns = Login()
      Setting(FLICK):SetValue(false)
      assert.is_false(FlickEnabled(ns))
      Setting(FLICK):SetValue(true)
      assert.is_true(FlickEnabled(ns))
      Setting(RINGS):SetValue(false)
      assert.is_false(FlickEnabled(ns))
      Setting(RINGS):SetValue(true)
      assert.is_true(FlickEnabled(ns))
    end)

    it("in combat it doesn't change until PLAYER_REGEN_ENABLED", function()
      local ns = Login()
      EnterCombat()
      Setting(FLICK):SetValue(false)
      assert.is_true(FlickEnabled(ns))
      wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
      assert.is_true(FlickEnabled(ns))
      LeaveCombat()
      assert.is_false(FlickEnabled(ns))
    end)

    it("Ring.SetFlickEnabled returns false in combat and changes nothing", function()
      local ns = Login()
      EnterCombat()
      assert.is_false(ns.Ring.SetFlickEnabled(false))
      assert.is_true(FlickEnabled(ns))
      wow.inCombat = false
      assert.is_true(ns.Ring.SetFlickEnabled(false))
      assert.is_false(FlickEnabled(ns))
      assert.is_true(ns.Ring.SetFlickEnabled(1))
      assert.is_true(FlickEnabled(ns)) -- stored as a boolean
      assert.is_true(ns.Ring.SetFlickEnabled(nil))
      assert.is_false(FlickEnabled(ns))
    end)

    it("a header made after SetFlickEnabled gets the value", function()
      for _, on in ipairs({ true, false }) do
        local ns = Login({ savedVariables = Saved({ ringFlick = on }, true) })
        assert.is_nil(ns.Ring.GetHeader())
        assert.is_true((ns.Rings.Create()))
        assert.equal(on, FlickEnabled(ns))
      end
    end)

    it("starts false: a header made before RingFlick applies anything has it off", function()
      local ns = wow.LoadAddon({ savedVariables = Saved() })
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      -- RingFlick's init ran after Rings' Init, so it's on now; a fresh Ring module starts off.
      assert.is_true(FlickEnabled(ns))
      ns = wow.LoadAddon({ savedVariables = Saved() })
      local ring = ns.Ring.New({ id = "1", slices = {} })
      assert.is_not_nil(ring)
      assert.is_false(FlickEnabled(ns))
    end)
  end)
end)
