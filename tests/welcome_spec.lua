local wow = require("tests.wow_stubs")

local TEXT = "Welcome to Couchcraft!"

local function DeepCopy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = DeepCopy(v) end
  return copy
end

local function IsWelcomeShown(ns)
  local frame = ns.Welcome.frame
  return frame ~= nil and frame:IsShown()
end

describe("Welcome message", function()
  local ns
  before_each(function() ns = wow.LoadAndInit() end)

  it("AC1: shows the exact text, large font, top-center on UIParent at initial login", function()
    assert.is_nil(ns.Welcome.frame)
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    local frame = ns.Welcome.frame
    assert.is_table(frame)
    assert.is_true(frame:IsShown())
    assert.equal(_G.UIParent, frame:GetParent())
    local point, relativeTo, relativePoint = frame:GetPoint(1)
    assert.equal("TOP", point)
    assert.equal(_G.UIParent, relativeTo)
    assert.equal("TOP", relativePoint)
    assert.equal(1, #frame.fontStrings)
    local text = frame.fontStrings[1]
    assert.equal(TEXT, text:GetText())
    assert.equal("GameFontNormalHuge", text.template)
    assert.is_true(text:IsShown())
    assert.equal(1, frame:GetAlpha())
  end)

  it("AC2: holds about 5 s, fades over about 1 s, then hides", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    local frame = ns.Welcome.frame
    wow.AdvanceTime(4.75)
    assert.is_true(frame:IsShown())
    assert.equal(1, frame:GetAlpha())
    wow.AdvanceTime(1)           -- 5.75 s: fading, not yet hidden
    assert.is_true(frame:IsShown())
    assert.is_true(frame.fadeOut:IsPlaying())
    wow.AdvanceTime(0.25)        -- 6 s: fade complete
    assert.is_false(frame:IsShown())
    assert.is_false(frame.fadeOut:IsPlaying())
  end)

  it("AC3: not shown after /reload", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    assert.is_false(IsWelcomeShown(ns))
  end)

  it("AC4: not shown when zoning", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    assert.is_false(IsWelcomeShown(ns))
  end)

  it("AC5: shown at most once per session", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    local frame = ns.Welcome.frame
    local played = 0
    frame.fadeOut:SetScript("OnPlay", function() played = played + 1 end)

    wow.AdvanceTime(3)
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false) -- duplicate while showing
    assert.equal(0, played)
    wow.AdvanceTime(3)           -- 6 s after the first show: timing not restarted
    assert.is_false(frame:IsShown())

    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false) -- again after hiding
    assert.is_false(frame:IsShown())
    assert.equal(0, played)
    assert.equal(1, #wow.animationGroups)
  end)

  it("zoning after the initial login doesn't show it again", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.AdvanceTime(6)
    assert.is_false(ns.Welcome.frame:IsShown())
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    assert.is_false(ns.Welcome.frame:IsShown())
  end)

  it("AC6: does not intercept mouse clicks", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    assert.is_false(ns.Welcome.frame:IsMouseEnabled())
  end)

  it("shows when logging in during combat", function()
    wow.inCombat = true
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    assert.is_true(ns.Welcome.frame:IsShown())
    assert.equal(TEXT, ns.Welcome.frame.fontStrings[1]:GetText())
    wow.AdvanceTime(6)
    assert.is_false(ns.Welcome.frame:IsShown())
  end)

  it("AC8: leaves SavedVariables unchanged", function()
    local db, charDB = DeepCopy(_G.CouchcraftDB), DeepCopy(_G.CouchcraftCharDB)
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.AdvanceTime(6)
    assert.is_false(ns.Welcome.frame:IsShown())
    assert.same(db, _G.CouchcraftDB)
    assert.same(charDB, _G.CouchcraftCharDB)
  end)

  it("leaves UIParent untouched", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.AdvanceTime(6)
    local ui = _G.UIParent
    assert.equal(0, ui:GetNumPoints())
    assert.equal(1, ui:GetAlpha())
    assert.is_true(ui:IsShown())
    assert.same({}, ui.scripts)
  end)
end)
