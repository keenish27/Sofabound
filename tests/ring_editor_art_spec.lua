-- RingEditorArt and RingEditorTooltip (spec 033 T2): the ring editor's shared art and tooltip helpers.
local wow = require("tests.wow_stubs")

local KEYS = { "topLeft", "topRight", "bottomLeft", "bottomRight", "top", "bottom", "left", "right" }
local COLOR_CVAR = "GamepadFocusStateColor"
local GOLD, BLACK, BLUE = { 1, 0.9, 0.4, 1 }, { 0, 0, 0, 1 }, { 0.3, 0.5, 1, 1 }

describe("RingEditorArt (spec 033 T2)", function()
  local Art, frame

  -- Made-up atlases, all known, named after their keys.
  local function Atlases()
    local atlases = {}
    for _, key in ipairs(KEYS) do
      atlases[key] = "border-" .. key
      wow.knownAtlases[atlases[key]] = true
    end
    return atlases
  end

  before_each(function()
    Art = wow.LoadAndInit().RingEditorArt
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameLevel(10)
  end)

  it("draws a border: corners at atlas size, edges tiled between them", function()
    local border = Art.NewBorder(frame, Atlases())
    assert.equal(8, #frame.textures)
    for key, point in pairs({ topLeft = "TOPLEFT", topRight = "TOPRIGHT", bottomLeft = "BOTTOMLEFT",
      bottomRight = "BOTTOMRIGHT" }) do
      local corner = border[key]
      assert.same({ "border-" .. key, true, "BORDER" }, { corner:GetAtlas(), corner.useAtlasSize, corner.layer })
      assert.equal(1, corner:GetNumPoints())
      assert.same({ point, frame, point, 0, 0 }, { corner:GetPoint(1) })
      assert.same({ false, false }, { corner:GetHorizTile(), corner:GetVertTile() })
    end
    for key, want in pairs({
      top = { "TOPLEFT", "topLeft", "TOPRIGHT", "topRight", true },
      bottom = { "BOTTOMLEFT", "bottomLeft", "BOTTOMRIGHT", "bottomRight", true },
      left = { "TOPLEFT", "topLeft", "BOTTOMLEFT", "bottomLeft", false },
      right = { "TOPRIGHT", "topRight", "BOTTOMRIGHT", "bottomRight", false },
    }) do
      local edge, from, to = border[key], want[1], want[3]
      assert.same({ "border-" .. key, true, "BORDER" }, { edge:GetAtlas(), edge.useAtlasSize, edge.layer })
      assert.same({ from, border[want[2]], to, 0, 0 }, { edge:GetPoint(1) })
      assert.same({ to, border[want[4]], from, 0, 0 }, { edge:GetPoint(2) })
      assert.same({ want[5], not want[5] }, { edge:GetHorizTile(), edge:GetVertTile() })
    end
  end)

  it("makes no border at all when any atlas is missing or not given", function()
    for _, key in ipairs(KEYS) do
      local atlases = Atlases()
      wow.knownAtlases[atlases[key]] = nil
      assert.is_false(Art.NewBorder(frame, atlases), key)
      atlases[key] = nil
      assert.is_false(Art.NewBorder(frame, atlases), key)
    end
    _G.C_Texture = nil
    assert.is_false(Art.NewBorder(frame, Atlases()))
    assert.is_nil(frame.textures)
  end)

  it("the fallback is Blizzard's inset panel over black, or only black, one level below", function()
    local art = Art.NewFallback(frame)
    assert.equal("InsetFrameTemplate", art.template)
    assert.same({ frame, frame, 9 }, { art:GetParent(), art.allPoints, art:GetFrameLevel() })
    assert.same({ 0, 0, 0, 0.8 }, art.black.colorTexture)
    assert.same({ "BACKGROUND", -7, art }, { art.black.layer, art.black.sublevel, art.black.allPoints })
    wow.missingTemplates.InsetFrameTemplate = true
    art = Art.NewFallback(frame)
    assert.is_nil(art.template)
    assert.same({ 0, 0, 0, 0.8 }, art.black.colorTexture)
  end)

  describe("the focus glow", function()
    local SPEC = { atlas = "glow", scale = 0.5, left = -20, top = 24, right = 14, bottom = -13 }

    before_each(function() wow.knownAtlases.glow = true end)

    it("starts hidden, with the mouse off, around its anchor and one level below it", function()
      local anchor = CreateFrame("Frame", nil, frame)
      anchor:SetFrameLevel(30)
      local glow = Art.NewFocusGlow(frame, anchor, SPEC)
      assert.same({ frame, false, false, 29 },
        { glow:GetParent(), glow:IsShown(), glow:IsMouseEnabled(), glow:GetFrameLevel() })
      assert.same({ "TOPLEFT", anchor, "TOPLEFT", -20, 24 }, { glow:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 14, -13 }, { glow:GetPoint(2) })
      local texture = glow.texture
      assert.same({ "glow", 0.5, glow, "BACKGROUND", -8 },
        { texture:GetAtlas(), texture:GetScale(), texture.allPoints, texture.layer, texture.sublevel })
      assert.equal(1, #glow.textures)
      anchor:SetFrameLevel(0)
      assert.equal(0, Art.NewFocusGlow(frame, anchor, SPEC):GetFrameLevel())
    end)

    it("uses the level it's given", function()
      local spec = { atlas = "glow", scale = 1, left = 0, top = 0, right = 0, bottom = 0, level = 505 }
      assert.equal(505, Art.NewFocusGlow(frame, frame, spec):GetFrameLevel())
    end)

    it("takes the player's color at every show, and is solid", function()
      local glow = Art.NewFocusGlow(frame, frame, SPEC)
      for value, color in pairs({ ["1"] = GOLD, ["2"] = BLACK, ["3"] = BLUE, bad = GOLD }) do
        wow.cvars[COLOR_CVAR] = value
        Art.ShowGlow(glow, true)
        assert.is_true(glow:IsShown())
        assert.same(color, { glow.texture:GetVertexColor() }, value)
        assert.equal(1, glow:GetAlpha())
      end
      Art.ShowGlow(glow, false)
      assert.is_false(glow:IsShown())
    end)

    it("never shows without its atlas", function()
      wow.knownAtlases.glow = nil
      local glow = Art.NewFocusGlow(frame, frame, SPEC)
      Art.ShowGlow(glow, true)
      assert.is_false(glow:IsShown())
      assert.is_nil(glow.textures)
    end)
  end)
end)

describe("RingEditorTooltip (spec 033 T2)", function()
  local Tooltip, tip, owner

  local function Names()
    local names = {}
    for i, call in ipairs(tip.calls) do names[i] = call[1] end
    return names
  end

  local function ShowText(text) return Tooltip.ShowText(owner, "BOTTOMLEFT", "TOPRIGHT", -4, -3, text) end

  before_each(function()
    Tooltip = wow.LoadAndInit().RingEditorTooltip
    tip = wow.MakeGameTooltip()
    owner = CreateFrame("Frame", nil, UIParent)
  end)

  after_each(function() assert.same({}, wow.GameTooltipProblems()) end)

  it("shows a spell or an item to the right of the owner", function()
    for kind, method in pairs({ spell = "SetSpellByID", item = "SetItemByID" }) do
      tip.calls = {}
      assert.is_true(Tooltip.ShowAction(owner, kind, 5))
      assert.same({ "SetOwner", "ClearAllPoints", "SetPoint", method }, Names())
      assert.same({ "SetOwner", owner, "ANCHOR_NONE" }, tip.calls[1])
      assert.equal(1, tip.raw:GetNumPoints())
      assert.same({ "TOPLEFT", owner, "TOPRIGHT", 5, -15 }, { tip.raw:GetPoint(1) })
      assert.same({ true, method .. " 5" }, { GameTooltip:IsShown(), tip.text })
    end
  end)

  it("shows a text where the caller says", function()
    assert.is_true(ShowText("Mounts"))
    assert.same({ "BOTTOMLEFT", owner, "TOPRIGHT", -4, -3 }, { tip.raw:GetPoint(1) })
    assert.same({ true, "Mounts", owner }, { GameTooltip:IsShown(), tip.text, GameTooltip:GetOwner() })
  end)

  it("shows a description beside another frame: a white title, then gold wrapped lines (spec 038)", function()
    local window = CreateFrame("Frame", nil, UIParent)
    assert.is_true(Tooltip.ShowDescription(owner, window, 16, -122, "Title", { "One.", "Two." }))
    assert.same({ "TOPLEFT", window, "TOPRIGHT", 16, -122 }, { tip.raw:GetPoint(1) })
    assert.same({ "SetOwner", "ClearAllPoints", "SetPoint", "SetText", "AddLine", "AddLine", "Show" }, Names())
    assert.same({ "SetText", "Title", 1, 1, 1 }, tip.calls[4])
    assert.same({ { "One.", 1, 0.82, 0, true }, { "Two.", 1, 0.82, 0, true } }, tip.lines)
    assert.equal(owner, GameTooltip:GetOwner())
    _G.NORMAL_FONT_COLOR = nil
    assert.is_true(Tooltip.ShowDescription(owner, window, 0, 0, "Title", { "One." }))
    assert.same({ { "One.", 1, 0.82, 0, true } }, tip.lines)
  end)

  it("a description that can't show hides the owner's old one", function()
    local function Show(title) return Tooltip.ShowDescription(owner, owner, 0, 0, title or "Title", { "One." }) end
    _G.issecretvalue = function(value) return value == "Secret" end
    for _, name in ipairs({ "GetOwner", "SetOwner", "ClearAllPoints", "SetPoint", "SetText", "AddLine", "Show" }) do
      for _, answer in ipairs({ "missing", "raise" }) do
        tip.answers = { [name] = answer }
        assert.is_false(Show(), name)
        assert.is_false(tip.raw:IsShown(), name)
      end
    end
    tip.answers = {}
    for _, title in ipairs({ "", 5, "Secret" }) do
      assert.is_true(Show())
      assert.is_false(Show(title))
      assert.is_false(GameTooltip:IsShown())
    end
    tip.after.AddLine = function() tip.Take({}, "Other") end
    assert.is_false(Show())
    assert.equal("Other", tip.text)
  end)

  it("hides only its owner's tooltip", function()
    ShowText("Mounts")
    Tooltip.Hide({})
    assert.is_true(GameTooltip:IsShown())
    Tooltip.Hide(owner)
    assert.is_false(GameTooltip:IsShown())
    tip.calls = {}
    Tooltip.Hide(owner)
    Tooltip.Hide(nil)
    assert.same({}, tip.calls)
  end)

  it("shows nothing for another kind, a bad ID or no text, and hides the owner's old tooltip", function()
    local bads = {
      function() return Tooltip.ShowAction(owner, "macro", 5) end,
      function() return Tooltip.ShowAction(owner, nil, 5) end,
      function() return Tooltip.ShowAction(owner, "spell", nil) end,
      function() return Tooltip.ShowAction(owner, "item", "5") end,
      function() return ShowText(nil) end,
      function() return ShowText("") end,
      function() return ShowText(5) end,
    }
    for i, bad in ipairs(bads) do
      ShowText("Old")
      tip.calls = {}
      assert.is_false(bad(), i)
      assert.same({ "Hide" }, Names())
      tip.Take({}, "Other")
      assert.is_false(bad(), i)
      assert.equal("Other", tip.text) -- something else's tooltip stays
    end
  end)

  it("never passes on a secret kind, ID or text, and leaves a tooltip with a secret owner alone", function()
    local SECRET = 987
    _G.issecretvalue = function(value) return value == SECRET end
    assert.is_false(Tooltip.ShowAction(owner, "spell", SECRET))
    assert.is_false(Tooltip.ShowAction(owner, SECRET, 5))
    assert.is_false(ShowText(SECRET))
    assert.same({}, tip.calls)
    tip.answers.GetOwner = function() return SECRET end
    assert.is_false(Tooltip.ShowAction(owner, "spell", 5))
    Tooltip.Hide(owner)
    assert.same({ "SetOwner", "ClearAllPoints", "SetPoint" }, Names())
    tip.answers.GetOwner = nil
    -- A secret owner is never compared, even when it's this owner.
    tip.Take(owner, "Ours")
    _G.issecretvalue = function(value) return value == SECRET or value == owner end
    Tooltip.Hide(owner)
    assert.equal("Ours", tip.text)
    _G.issecretvalue = function(value) return value == SECRET end
    Tooltip.Hide(owner)
    assert.is_nil(tip.text)
    tip.answers.SetSpellByID = function() return SECRET end
    assert.is_false(Tooltip.ShowAction(owner, "spell", 5))
  end)

  it("survives every method missing or raising, and no tooltip at all", function()
    local METHODS = { "GetOwner", "SetOwner", "ClearAllPoints", "SetPoint", "SetSpellByID", "SetText", "Show" }
    for _, name in ipairs(METHODS) do
      for _, answer in ipairs({ "missing", "raise" }) do
        tip.answers = { [name] = answer }
        if name ~= "SetText" and name ~= "Show" then
          assert.is_false(Tooltip.ShowAction(owner, "spell", 5), name)
          assert.is_false(GameTooltip:IsShown(), name)
        end
        if name ~= "SetSpellByID" then
          assert.is_false(ShowText("x"), name)
          assert.is_false(tip.raw:IsShown(), name)
        end
      end
    end
    tip.answers = { Hide = "raise" }
    ShowText("x")
    assert.has_no.errors(function() Tooltip.Hide(owner) end)
    tip.answers = {}
    local saved = _G.GameTooltip
    _G.GameTooltip = nil
    assert.is_false(Tooltip.ShowAction(owner, "spell", 5))
    assert.is_false(ShowText("x"))
    Tooltip.Hide(owner)
    _G.GameTooltip = saved
  end)

  it("stops when no data comes back, or other code takes or hides it on the way", function()
    tip.answers.SetItemByID = "none"
    assert.is_false(Tooltip.ShowAction(owner, "item", 5))
    assert.is_false(GameTooltip:IsShown())
    tip.answers.SetItemByID = "stopped"
    assert.is_false(Tooltip.ShowAction(owner, "item", 5))
    assert.is_nil(GameTooltip:GetOwner())
    tip.answers = {}
    tip.after.SetPoint = function() tip.Take({}, "Other") end
    tip.calls = {}
    assert.is_false(Tooltip.ShowAction(owner, "item", 5))
    assert.is_false(ShowText("x"))
    assert.equal("Other", tip.text)
    tip.after = { SetText = function() Tooltip.Hide(owner) end }
    assert.is_false(ShowText("x"))
    assert.is_false(GameTooltip:IsShown())
  end)
end)
