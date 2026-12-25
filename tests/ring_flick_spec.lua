-- The flick option's "active" rule, the GamePadStickAxisButtons CVar and the header's
-- `flick-enabled` (spec 026 T1: AC2, AC3, AC4; the setting itself, AC1, is in settings_window_spec.lua).
-- Spec 026 F3: the CVar is on only while a ring session is open. Ring.lua's post-hook on the header's
-- OnAttributeChanged tells RingFlick.SessionChanged when `opener-index` is set or cleared; Refresh never
-- turns the CVar on, and restores a saved value only with no session open.
local wow = require("tests.wow_stubs")

local CVAR = "GamePadStickAxisButtons"
local FLICK, RINGS = "ringFlick", "rings.enabled" -- SettingsData ids
local UNAVAILABLE = "Controller Item Rings isn't available on this client."

local THREE = { { kind = "item", id = 111 }, { kind = "spell", id = 222 }, { kind = "item", id = 333 } }

local function Copy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = Copy(v) end
  return copy
end

--- Saved variables with two rings ("1" and "2"), plus `db` as SofaboundDB (nil: none saved).
local function Saved(db, noRings)
  local saved = { SofaboundDB = db }
  if not noRings then
    saved.SofaboundCharDB = { rings = { list = { { id = "1", slices = Copy(THREE) },
      { id = "2", slices = { { kind = "spell", id = 301 } } } } } }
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

--- Changes a setting to a new value, as the Settings window does.
local function Set(ns, id, value) assert.is_true(wow.SetSetting(ns, id, value)) end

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

-- Ring taps (the ring's action-bar macro), the right stick and its direction keys.
local STICK = 2 -- the stubs' camera stick
local function Tap(id) return wow.RunClickCommand("SofaboundRing" .. (id or "1")) end
local function AimAt(s)
  local a = (s - 1) * 2 * math.pi / 8
  wow.SetStick(STICK, math.sin(a), math.cos(a))
end
local function Center() wow.SetStick(STICK, 0, 0) end
local function OpenerIndex(ns) return ns.Ring.GetHeader():GetAttribute("opener-index") end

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

    it("PlanRestore: a usable saved value, otherwise nothing", function()
      local ns = wow.LoadAddon()
      for _, saved in ipairs(SAVEDS) do
        local usable = type(saved[1]) == "string" and #saved[1] <= 32
        assert.equal(usable and saved[1] or nil, ns.RingFlick.PlanRestore(saved[1]))
      end
    end)

    it("PlanOpen: every combination of the CVar's value and the saved value", function()
      local ON, KICK = { "1" }, { "0", "1" }
      local CASES = {
        -- current, saved, expected writes, expected saved
        { "1", nil, KICK, nil }, { "1", "0", KICK, "0" }, { "1", "1", KICK, "1" }, { "1", LONG, KICK, nil },
        { "1", 5, KICK, nil }, { "1", true, KICK, nil }, { "1", {}, KICK, nil },
        { "0", nil, ON, "0" }, { "0", "0", ON, "0" }, { "0", "2", ON, "2" }, { "0", LONG, ON, "0" },
        { "0", 5, ON, "0" }, { "0", true, ON, "0" }, { "0", {}, ON, "0" },
        { "2", nil, ON, "2" }, { "2", "0", ON, "0" }, { "2", "1", ON, "1" }, { "2", 5, ON, "2" },
        { LONG, nil, ON, nil }, { LONG, "0", ON, "0" }, { LONG, 5, ON, nil },
        { nil, nil, nil, nil }, { nil, "0", nil, "0" }, { nil, LONG, nil, nil }, { nil, 5, nil, nil },
      }
      local ns = wow.LoadAddon()
      for i, case in ipairs(CASES) do
        local writes, saved = ns.RingFlick.PlanOpen(case[1], case[2])
        assert.same({ writes = case[3], saved = case[4] }, { writes = writes, saved = saved }, "case " .. i)
      end
      for _, current in ipairs(CURRENTS) do -- never anything but "0" and "1"
        local writes = ns.RingFlick.PlanOpen(current[1], nil)
        for _, value in ipairs(writes or {}) do assert.is_true(value == "0" or value == "1") end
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

    it("IsOptionOn goes by the option alone, whether or not rings are on (spec 042)", function()
      local ns = Login()
      SofaboundDB.rings.enabled = false
      assert.is_true(ns.RingFlick.IsOptionOn())
      SofaboundDB.ringFlick = false
      assert.is_false(ns.RingFlick.IsOptionOn())
      SofaboundDB.rings.enabled = true
      assert.is_false(ns.RingFlick.IsOptionOn())
    end)

    it("IsPressActive needs the option off, rings on and rings available (spec 043)", function()
      local ns = Login()
      local rings = ns.Rings
      assert.is_false(ns.RingFlick.IsPressActive())
      SofaboundDB.ringFlick = false
      assert.is_true(ns.RingFlick.IsPressActive())
      SofaboundDB.rings.enabled = false
      assert.is_false(ns.RingFlick.IsPressActive())
      SofaboundDB.rings.enabled = true
      ns.Rings = { IsEnabled = rings.IsEnabled }
      assert.is_false(ns.RingFlick.IsPressActive())
      ns.Rings = rings
    end)

    it("is false before init (rings not set up yet)", function()
      local ns = wow.LoadAddon({ savedVariables = Saved() })
      assert.is_false(ns.RingFlick.IsActive())
      assert.is_false(ns.RingFlick.IsPressActive())
    end)
  end)

  describe("F3: Refresh never turns the CVar on", function()
    it("a login out of combat writes nothing and saves nothing, with the CVar \"0\" or \"1\"", function()
      for _, value in ipairs({ "0", "1" }) do
        local ns = Login({ cvar = value })
        assert.equal(value, Value())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, Sets())
        assert.is_true(FlickEnabled(ns))
        Reload()
        assert.same({}, Sets())
      end
    end)

    it("PLAYER_ENTERING_WORLD, VARIABLES_LOADED and the option or rings changing write nothing", function()
      local ns = Login()
      wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
      wow.FireEvent("VARIABLES_LOADED")
      for _, variable in ipairs({ FLICK, RINGS }) do
        Set(ns, variable, false)
        Set(ns, variable, true)
      end
      ns.RingFlick.SettingsChanged() -- nothing changed
      ns.Rings.SettingsChanged()
      ns.RingFlick.Refresh()
      assert.same({}, Sets())
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.is_true(FlickEnabled(ns))
    end)

    it("the build that kept it on: a login with \"0\" saved and the CVar \"1\" puts \"0\" back", function()
      local ns = Login({ savedVariables = Saved({ flickCVarRestore = "0" }), cvar = "1" })
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ "0" }, Sets())
      assert.is_true(FlickEnabled(ns))
      AssertNoCombatCalls()
    end)

    it("a /reload with a ring open: the saved value is put back at the next login", function()
      Login()
      Tap()
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      local ns = Reload() -- the new UI has no ring open
      assert.is_nil(OpenerIndex(ns))
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    it("Refresh with a ring open leaves the saved value; the close restores it", function()
      local ns = Login()
      Tap()
      wow.cvarSets = {}
      ns.RingFlick.Refresh()
      wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
      assert.same({}, Sets())
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      Center()
      Tap()
      assert.same({ "0" }, Sets())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    it("a login in combat with a saved value restores at PLAYER_REGEN_ENABLED, either listener order", function()
      for _, flickFirst in ipairs({ false, true }) do
        for _, option in ipairs({ true, false }) do
          local saved = Saved({ ringFlick = option, flickCVarRestore = "0" })
          local ns = flickFirst and LoadFlickFirst(saved) or nil
          ns = Login({ ns = ns, savedVariables = saved, cvar = "1", inCombat = true })
          assert.same({}, reads)
          assert.same({}, Sets())
          LeaveCombat()
          assert.is_true(ns.Rings.IsAvailable())
          assert.equal("0", Value())
          assert.is_nil(SofaboundDB.flickCVarRestore)
          assert.same({ "0" }, Sets())
          assert.equal(option, FlickEnabled(ns))
          AssertNoCombatCalls()
        end
      end
    end)
  end)

  describe("AC2 (F3): opening a ring turns the CVar on", function()
    it("with flick-enabled and the CVar \"0\": saves \"0\" and sets \"1\"", function()
      local ns = Login()
      assert.is_true(Tap())
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({ "1" }, Sets())
      AssertNoCombatCalls()
    end)

    it("with the CVar already \"1\": writes \"0\" then \"1\" and saves nothing; the close writes nothing", function()
      Login({ cvar = "1" })
      Tap()
      assert.equal("1", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ "0", "1" }, Sets())
      Center()
      Tap()
      assert.same({ "0", "1" }, Sets())
      assert.equal("1", Value())
    end)

    it("with a value left by a crash and the CVar \"1\": toggles, keeps it, and the close restores it", function()
      local ns = Login({ savedVariables = Saved({ flickCVarRestore = "0" }), cvar = "1", noWorld = true,
        before = function(loaded)
          loaded.RingFlick.Refresh = function() end -- no restore at login, as if the ring opened first
        end })
      ns.Ring.SetFlickEnabled(true)
      Tap()
      assert.same({ "0", "1" }, Sets())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      Center()
      Tap()
      assert.same({ "0", "1", "0" }, Sets())
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    it("with the option off (Press A) opens and closes like Flick, in and out of combat (spec 043)", function()
      local ns = Login({ savedVariables = Saved({ ringFlick = false }) })
      assert.is_false(FlickEnabled(ns))
      for _, combat in ipairs({ false, true }) do
        wow.inCombat = combat
        wow.cvarSets = {}
        Tap()
        assert.same({ "1" }, Sets())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.is_true(wow.PressKey("PAD2"))
        assert.same({ "1", "0" }, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
      end
      assert.same({}, wow.errors)
    end)

    it("with neither flag set reads and writes nothing", function()
      local ns = Login()
      ns.Ring.SetFlickEnabled(false)
      reads = {}
      Tap()
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      assert.same({}, reads)
      Center()
      Tap()
      wow.inCombat = true
      Tap()
      Center()
      Tap()
      assert.same({}, Sets())
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    it("in combat, opening and closing still write (and nothing is blocked)", function()
      local ns = Login()
      EnterCombat()
      Tap()
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      Center()
      Tap()
      assert.is_false(ns.Rings.Get("1"):IsOpen())
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ { name = CVAR, value = "1", inCombat = true }, { name = CVAR, value = "0", inCombat = true } },
        wow.cvarSets)
      assert.same({}, wow.errors)
    end)

    it("opening another ring: a close, then an open (restore, then on)", function()
      local ns = Login()
      Tap("1")
      Center()
      Tap("2")
      assert.is_true(ns.Rings.Get("2"):IsOpen())
      assert.same({ "1", "0", "1" }, Sets())
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
    end)

    it("a failed write at the open saves nothing", function()
      for _, start in ipairs({ "0", "1" }) do
        local ns = Login({ cvar = start })
        _G.C_CVar.SetCVar = function() return false end
        assert.has_no.errors(function() Tap() end)
        assert.is_true(ns.Rings.Get("1"):IsOpen())
        assert.equal(start, Value())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, wow.errors)
      end
    end)

    it("a kick whose second write fails writes the value read back and saves nothing", function()
      for _, failure in ipairs({ "false", "raises" }) do
        local ns = Login({ cvar = "1" })
        local set, failed = _G.C_CVar.SetCVar, false
        _G.C_CVar.SetCVar = function(name, value)
          if value == "1" and not failed then -- only the kick's "1" fails
            failed = true
            if failure == "raises" then error("boom") end
            return false
          end
          return set(name, value)
        end
        assert.has_no.errors(function() Tap() end)
        assert.is_true(ns.Rings.Get("1"):IsOpen())
        assert.same({ "0", "1" }, Sets(), failure)
        assert.equal("1", Value())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        Center()
        Tap() -- the close: nothing saved, so nothing written
        assert.same({ "0", "1" }, Sets(), failure)
        assert.same({}, wow.errors)
      end
    end)

    it("a kick whose second write and write-back both fail tries once and saves nothing", function()
      Login({ cvar = "1" })
      local set, attempts = _G.C_CVar.SetCVar, {}
      _G.C_CVar.SetCVar = function(name, value)
        attempts[#attempts + 1] = value
        if value == "1" then return false end
        return set(name, value)
      end
      Tap()
      assert.same({ "0", "1", "1" }, attempts)
      assert.same({ "0" }, Sets())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    it("before the client's CVars load, an open reads and writes nothing", function()
      local ns = Login({ before = function() wow.cvarValuesLoaded = false end })
      reads = {}
      Tap()
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      assert.same({}, reads)
      assert.same({}, Sets())
      Center()
      Tap()
      wow.cvarValuesLoaded = true
      wow.FireEvent("VARIABLES_LOADED")
      Tap()
      assert.same({ "1" }, Sets())
      assert.equal("0", SofaboundDB.flickCVarRestore)
    end)
  end)

  describe("AC3 (F3): every close path puts the saved value back and clears it", function()
    local paths = {
      { "second tap, centered", function() Center(); Tap() end, true },
      { "second tap, aimed", function() AimAt(2); Tap() end, true },
      { "use by flick", function()
        AimAt(1)
        assert.is_true(wow.KeyDown("PADRSTICKUP"))
        Center()
        assert.is_true(wow.ReleaseKey("PADRSTICKUP"))
      end, true },
      { "B", function() assert.is_true(wow.PressKey("PAD2")) end, true },
      { "state driver", function() wow.SetMacroConditions({ ["@player"] = { dead = true } }) end, true },
      { "state driver with the UI hidden (Alt-Z)", function()
        _G.UIParent:Hide()
        wow.SetMacroConditions({ ["@player"] = { dead = true } })
      end, true },
      { "CloseAll", function(ns) assert.is_true(ns.Ring.CloseAll()) end },
      { "SetSlices", function(ns) assert.is_true(ns.Rings.Get("1"):SetSlices(THREE)) end },
      { "Retire", function(ns) assert.is_true(ns.Rings.Get("1"):Retire()) end },
      { "rings turned off", function(ns) Set(ns, RINGS, false) end },
    }
    for _, path in ipairs(paths) do
      for _, combat in ipairs(path[3] and { false, true } or { false }) do
        it(path[1] .. ", combat = " .. tostring(combat), function()
          local ns = Login()
          Tap()
          assert.equal("1", Value())
          wow.cvarSets = {}
          if combat then EnterCombat() end
          path[2](ns)
          assert.is_nil(OpenerIndex(ns))
          assert.is_false(ns.Rings.Get("1"):IsOpen())
          assert.equal("0", Value())
          assert.is_nil(SofaboundDB.flickCVarRestore)
          assert.same({ { name = CVAR, value = "0", inCombat = combat } }, wow.cvarSets)
          assert.same({}, wow.errors)
        end)
      end
    end

    for _, combat in ipairs({ false, true }) do
      it("a watched action bar press (spec 023 AC30 BAR_POST), combat = " .. tostring(combat), function()
        local ns = wow.LoadAddon({ savedVariables = Saved(),
          beforeLoad = function() wow.MakeGamepadActionBar() end })
        wow.AddGamepadClicks()
        Login({ ns = ns })
        wow.FireEvent("VARIABLES_LOADED")
        wow.AdvanceTime(0)
        Center()
        assert.is_true(ns.Ring.GetHeader():GetAttribute("bars-watched"))
        Tap()
        assert.equal("1", Value())
        wow.cvarSets = {}
        if combat then EnterCombat() end
        wow.SetGamepadActiveBar("Right")
        wow.SetGamepadKey("PAD1", true)
        wow.SetGamepadKey("PAD1", false)
        assert.is_nil(OpenerIndex(ns))
        assert.is_false(ns.Rings.Get("1"):IsOpen())
        assert.equal("0", Value())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({ { name = CVAR, value = "0", inCombat = combat } }, wow.cvarSets)
        assert.same({}, wow.errors)
      end)

      it("a Flyout-style ring: the open turns it on and B restores it, combat = " .. tostring(combat), function()
        local ns = Login({ savedVariables = Saved({ rings = { style = "flyout" } }) })
        local ring = ns.Rings.Get("1")
        assert.equal("flyout", ring.style)
        if combat then EnterCombat() end
        Tap()
        assert.is_true(ring:IsOpen())
        assert.equal("1", Value())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.is_true(wow.PressKey("PAD2"))
        assert.is_false(ring:IsOpen())
        assert.equal("0", Value())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({ { name = CVAR, value = "1", inCombat = combat },
          { name = CVAR, value = "0", inCombat = combat } }, wow.cvarSets)
        assert.same({}, wow.errors)
      end)
    end

    it("the option turned off with a ring open: flick-enabled off, the CVar kept until the close", function()
      local ns = Login()
      Tap()
      wow.cvarSets = {}
      Set(ns, FLICK, false)
      assert.is_false(FlickEnabled(ns))
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({}, Sets())
      Center()
      Tap()
      assert.same({ "0" }, Sets())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      Tap() -- the next ring opens in Press A mode, which needs the CVar too (spec 043)
      assert.same({ "0", "1" }, Sets())
    end)

    it("a close whose write fails keeps the saved value; the next Refresh with no ring open restores it", function()
      local ns = Login()
      Tap()
      local set = _G.C_CVar.SetCVar
      _G.C_CVar.SetCVar = function() error("boom") end
      Center()
      assert.has_no.errors(function() Tap() end)
      assert.is_false(ns.Rings.Get("1"):IsOpen())
      assert.equal("1", Value())
      assert.equal("0", SofaboundDB.flickCVarRestore)
      _G.C_CVar.SetCVar = set
      wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({}, wow.errors)
    end)

    it("a close with junk saved clears it and writes nothing", function()
      for _, bad in ipairs({ 5, true, {}, string.rep("0", 33) }) do
        Login()
        Tap()
        SofaboundDB.flickCVarRestore = bad
        wow.cvarSets = {}
        Center()
        Tap()
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, Sets())
        assert.equal("1", Value())
      end
    end)

    it("a close with nothing saved writes nothing (also a close-all with no ring open)", function()
      local ns = Login({ cvar = "1" })
      wow.cvarSets = {}
      assert.is_true(ns.Ring.CloseAll())
      assert.same({}, Sets())
      assert.equal("1", Value())
    end)
  end)

  describe("F3: the header's OnAttributeChanged hook", function()
    local function Spy(ns)
      local calls = {}
      ns.RingFlick.SessionChanged = function(open) calls[#calls + 1] = open end
      return calls
    end

    it("calls SessionChanged only when opener-index changes: (closed, open) at an open, closed at a close", function()
      local ns = Login()
      local calls = Spy(ns)
      Tap()
      assert.same({ false, true }, calls)
      AimAt(1)
      wow.KeyDown("PADRSTICKUP") -- flick-aim and flick-key-* change: no call
      assert.same({ false, true }, calls)
      wow.inCombat = false
      ns.Ring.SetFlickEnabled(false)
      ns.Rings.SettingsChanged() -- other header attributes: no call
      assert.same({ false, true }, calls)
      wow.PressKey("PAD2")
      assert.same({ false, true, false }, calls)
    end)

    it("Ring.IsSessionOpen and Ring.IsFlickEnabled read the header (false with no header), in combat too", function()
      local ns = wow.LoadAddon({ savedVariables = Saved() })
      assert.is_false(ns.Ring.IsSessionOpen())
      assert.is_false(ns.Ring.IsFlickEnabled())
      ns = Login()
      assert.is_false(ns.Ring.IsSessionOpen())
      assert.is_true(ns.Ring.IsFlickEnabled())
      wow.inCombat = true
      Tap()
      assert.is_true(ns.Ring.IsSessionOpen())
      wow.PressKey("PAD2")
      assert.is_false(ns.Ring.IsSessionOpen())
      wow.inCombat = false
      ns.Ring.SetFlickEnabled(false)
      assert.is_false(ns.Ring.IsFlickEnabled())
    end)

    it("missing Ring.IsFlickEnabled: an open writes nothing; missing Ring.IsSessionOpen: Refresh restores", function()
      local ns = Login()
      local isFlick = ns.Ring.IsFlickEnabled
      ns.Ring.IsFlickEnabled = nil
      Tap()
      assert.same({}, Sets())
      ns.Ring.IsFlickEnabled = isFlick
      Center()
      Tap()
      Tap() -- opened again, with the flag readable
      assert.same({ "1" }, Sets())
      ns.Ring.IsSessionOpen = nil -- reads as no session: Refresh restores even with the ring open
      ns.RingFlick.Refresh()
      assert.same({ "1", "0" }, Sets())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    it("is a post-hook set once on the header; a SessionChanged that raises or is missing breaks nothing", function()
      for _, breakIt in ipairs({
        function(ns) ns.RingFlick.SessionChanged = function() error("flick boom") end end,
        function(ns) ns.RingFlick.SessionChanged = nil end,
        function(ns) ns.RingFlick = nil end,
      }) do
        for _, combat in ipairs({ false, true }) do
          local ns = Login()
          assert.is_function(ns.Ring.GetHeader().scripts.OnAttributeChanged)
          local raises = ns.RingFlick ~= nil
          breakIt(ns)
          raises = raises and ns.RingFlick ~= nil and ns.RingFlick.SessionChanged ~= nil
          wow.expectErrors = raises
          wow.inCombat = combat
          assert.has_no.errors(function() Tap() end)
          assert.is_true(ns.Rings.Get("1"):IsOpen())
          assert.has_no.errors(function() wow.PressKey("PAD2") end)
          assert.is_false(ns.Rings.Get("1"):IsOpen())
          if raises then
            -- Each call is reported to the error handler, not swallowed: (closed, open) at the tap, closed at B.
            assert.equal(3, #wow.errors)
            for _, err in ipairs(wow.errors) do assert.matches("flick boom", tostring(err), 1, true) end
          else
            assert.same({}, wow.errors)
          end
          assert.same({}, Sets())
        end
      end
    end)
  end)

  describe("AC3: puts the player's value back with no ring open", function()
    it("turning the option off with a value saved (no ring open) restores and clears it; on sets nothing", function()
      local ns = Login({ cvar = "1" })
      SofaboundDB.flickCVarRestore = "2" -- e.g. a close whose write failed
      wow.cvarSets = {}
      Set(ns, FLICK, false)
      assert.equal("2", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ "2" }, Sets())
      assert.is_false(FlickEnabled(ns))
      ns.RingFlick.SettingsChanged() -- nothing changed: harmless
      Set(ns, FLICK, true)
      assert.same({ "2" }, Sets())
      assert.is_true(FlickEnabled(ns))
      AssertNoCombatCalls()
    end)

    it("with nothing saved, turning it off leaves the CVar as it is", function()
      local ns = Login({ cvar = "1" })
      Set(ns, FLICK, false)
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
        Set(ns, FLICK, false)
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, Sets())
        Set(ns, FLICK, true)
      end
      -- At an open with the CVar turned off: the junk is replaced by the value read.
      SofaboundDB.flickCVarRestore = {}
      wow.cvars[CVAR] = "0"
      Tap()
      assert.equal("0", SofaboundDB.flickCVarRestore)
      assert.same({ "1" }, Sets())
      assert.is_true(ns.Rings.Get("1"):IsOpen())
    end)

    it("turning rings off and on with no ring open writes nothing; with a value saved it's restored", function()
      local ns = Login()
      Set(ns, RINGS, false)
      assert.is_false(FlickEnabled(ns))
      Set(ns, RINGS, true)
      assert.is_true(FlickEnabled(ns))
      assert.same({}, Sets())
      SofaboundDB.flickCVarRestore = "0"
      wow.cvars[CVAR] = "1"
      Set(ns, RINGS, false)
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ "0" }, Sets())
    end)

    it("rings back on with the option off sets nothing", function()
      local ns = Login()
      Set(ns, FLICK, false)
      Set(ns, RINGS, false)
      wow.cvarSets = {}
      Set(ns, RINGS, true)
      assert.same({}, Sets())
      assert.equal("0", Value())
      assert.is_false(FlickEnabled(ns))
    end)

    it("turning rings off in combat with a ring open: the close in combat restores", function()
      local ns = Login()
      Tap()
      wow.cvarSets = {}
      EnterCombat()
      Set(ns, RINGS, false)
      assert.is_true(FlickEnabled(ns)) -- out of combat only
      Center()
      Tap()
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
      assert.same({ { name = CVAR, value = "0", inCombat = true } }, wow.cvarSets)
      LeaveCombat()
      assert.is_false(FlickEnabled(ns))
      assert.same({ "0" }, Sets())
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
      local ns = Login()
      EnterCombat()
      Set(ns, FLICK, false)
      wow.inCombat = false
      Reload()
      assert.equal("0", Value())
      assert.is_nil(SofaboundDB.flickCVarRestore)
    end)

    describe("changes in combat are applied once at PLAYER_REGEN_ENABLED, with the final state", function()
      local function Run(startOn, steps)
        local ns = Login({ savedVariables = Saved({ ringFlick = startOn }) })
        SofaboundDB.flickCVarRestore = "2" -- e.g. left by a crash: restored at the first Refresh
        wow.cvarSets = {}
        EnterCombat()
        reads = {}
        for _, value in ipairs(steps) do Set(ns, FLICK, value) end
        assert.same({}, Sets())
        assert.same({}, reads)
        assert.equal(startOn, FlickEnabled(ns))
        LeaveCombat()
        assert.same({ "2" }, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        AssertNoCombatCalls()
        return ns
      end

      it("on to off", function() assert.is_false(FlickEnabled(Run(true, { false }))) end)
      it("off to on", function() assert.is_true(FlickEnabled(Run(false, { true }))) end)
      it("on, off, on", function() assert.is_true(FlickEnabled(Run(true, { false, true }))) end)
      it("off, on, off", function() assert.is_false(FlickEnabled(Run(false, { true, false }))) end)

      it("nothing runs again at a later PLAYER_REGEN_ENABLED", function()
        Run(true, { false })
        EnterCombat()
        LeaveCombat()
        assert.same({ "2" }, Sets())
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
            Set(ns, FLICK, false)
            Set(ns, FLICK, true)
            wow.FireEvent("PLAYER_ENTERING_WORLD", false, true)
            Tap() -- a ring opens and closes, out of and in combat
            Center()
            Tap()
            wow.inCombat = true
            Tap()
            Center()
            Tap()
            wow.inCombat = false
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

      it("init and PLAYER_ENTERING_WORLD wait; after VARIABLES_LOADED an open sets the real value", function()
        local ns = Login({ before = NotLoaded })
        assert.same({}, reads)
        assert.same({}, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.is_true(FlickEnabled(ns)) -- the header still gets flick-enabled
        wow.cvars[CVAR] = "2" -- the stored value arrives with the CVars
        wow.cvarValuesLoaded = true
        wow.FireEvent("VARIABLES_LOADED")
        assert.same({}, Sets())
        Tap()
        assert.equal("1", Value())
        assert.equal("2", SofaboundDB.flickCVarRestore)
        assert.same({ "1" }, Sets())
        AssertNoCombatCalls()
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

      it("a close before the CVars load keeps the saved value for the next Refresh", function()
        local ns = Login()
        Tap()
        wow.cvarValuesLoaded = false
        Center()
        Tap()
        assert.is_false(ns.Rings.Get("1"):IsOpen())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        assert.same({ "1" }, Sets())
        wow.cvarValuesLoaded = true
        wow.FireEvent("VARIABLES_LOADED")
        assert.same({ "1", "0" }, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
      end)

      it("VARIABLES_LOADED in combat is pending until PLAYER_REGEN_ENABLED", function()
        Login({ savedVariables = Saved({ flickCVarRestore = "0" }), cvar = "1", before = NotLoaded })
        wow.cvarValuesLoaded = true
        EnterCombat()
        wow.FireEvent("VARIABLES_LOADED")
        assert.same({}, reads)
        assert.same({}, Sets())
        assert.equal("0", SofaboundDB.flickCVarRestore)
        LeaveCombat()
        assert.equal("0", Value())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({ "0" }, Sets())
        AssertNoCombatCalls()
      end)

      it("an AreCVarsLoaded that raises counts as not loaded; a missing one as loaded", function()
        local ns
        assert.has_no.errors(function()
          ns = Login({ before = function() _G.C_CVar.AreCVarsLoaded = function() error("boom") end end })
          Tap()
        end)
        assert.same({}, Sets())
        assert.is_nil(SofaboundDB.flickCVarRestore)
        assert.same({}, wow.errors)
        assert.is_true(FlickEnabled(ns))
        wow.Reset()
        Login({ before = function() _G.C_CVar.AreCVarsLoaded = nil end })
        Tap()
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
        local press = case[1] == false and case[2] ~= false -- spec 043 AC1: a saved false is Press A
        assert.equal(press, ns.Ring.IsPressEnabled())
      end
    end)

    it("toggling the option or rings out of combat updates it", function()
      local ns = Login()
      Set(ns, FLICK, false)
      assert.is_false(FlickEnabled(ns))
      Set(ns, FLICK, true)
      assert.is_true(FlickEnabled(ns))
      Set(ns, RINGS, false)
      assert.is_false(FlickEnabled(ns))
      Set(ns, RINGS, true)
      assert.is_true(FlickEnabled(ns))
    end)

    it("in combat it doesn't change until PLAYER_REGEN_ENABLED", function()
      local ns = Login()
      EnterCombat()
      Set(ns, FLICK, false)
      assert.is_true(FlickEnabled(ns))
      assert.is_false(ns.Ring.IsPressEnabled())
      wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
      assert.is_true(FlickEnabled(ns))
      LeaveCombat()
      assert.is_false(FlickEnabled(ns))
      assert.is_true(ns.Ring.IsPressEnabled())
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
        assert.equal(not on, ns.Ring.IsPressEnabled())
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
