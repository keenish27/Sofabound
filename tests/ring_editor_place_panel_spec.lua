-- RingEditorPlacePanel (spec 033 T2): the Place panel's frames, text, glow, footer and tooltip.
-- The expected numbers are the spec's Design "Place panel" and "Focus glow".
local wow = require("tests.wow_stubs")

local BORDER = {
  topLeft = "UI-Frame-DiamondMetal-CornerTopLeft", topRight = "UI-Frame-DiamondMetal-CornerTopRight",
  bottomLeft = "UI-Frame-DiamondMetal-CornerBottomLeft", bottomRight = "UI-Frame-DiamondMetal-CornerBottomRight",
  top = "_UI-Frame-DiamondMetal-EdgeTop", bottom = "_UI-Frame-DiamondMetal-EdgeBottom",
  left = "!UI-Frame-DiamondMetal-EdgeLeft", right = "!UI-Frame-DiamondMetal-EdgeRight",
}
local GLOW = "gamepad-uiframediamondmetal-focus-small"
local BG = "Interface\\DialogFrame\\UI-DialogBox-Background"
local BG_DARK = BG .. "-Dark"
local TITLE, INSTRUCTION = "Place on Action Bar", "Hold LT, RT or both, then press a button."
local BLIZZARD_TEXT = {
  GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_TITLE = "Bind to Action Bar",
  GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION = "Press the button combination you want to use for:",
  FRAME_ACTION_BACK = "B-Back", FRAME_ACTION_UNBIND = "B-Unbind", FRAME_ACTION_CANCEL = "B-Cancel",
}

describe("RingEditorPlacePanel (spec 033 T2)", function()
  local Panel, tip

  local function Init(opts)
    opts = opts or {}
    Panel = wow.LoadAndInit().RingEditorPlacePanel
    wow.InstallGamepadUI()
    wow.SetInputStyle(opts.style or "Gamepad")
    tip = wow.MakeGameTooltip()
    if not opts.noArt then
      for _, atlas in pairs(BORDER) do wow.knownAtlases[atlas] = true end
      wow.knownAtlases[GLOW] = true
    end
  end

  local function Placing() return { ringID = "Food", icon = 11 } end
  local function Holding(kind, id)
    return { ringID = "Food", name = "Fireball", icon = 22, holding = true,
      tooltip = kind and { kind = kind, id = id } }
  end
  local function HoldingRing() return { ringID = "Food", name = "SB Ring Food", icon = 11, holding = true,
    heldRing = true } end

  local function Show(view)
    assert.is_true(Panel.Draw(view))
    assert.is_true(Panel.Show())
    return Panel.Frame()
  end

  -- The footer's visible prompts in order: key, label.
  local function Footer()
    local footer, out = Panel.Frame().footer, {}
    if not footer:IsVisible() then return out end
    for _, prompt in ipairs(footer.prompts) do
      if prompt.icon:IsShown() then
        out[#out + 1] = prompt.icon.bindingKey .. " " .. prompt.text:GetText()
        assert.is_true(prompt.icon.lookEnabled)
      end
    end
    return out
  end

  local function Glows() return { Panel.Frame().glow:IsVisible(), Panel.Frame().titleBox.glow:IsVisible() } end

  after_each(function()
    for name in pairs(BLIZZARD_TEXT) do _G[name] = nil end
    -- It sets no keys and calls no action API.
    assert.same({}, wow.overrideCalls)
    assert.same({}, wow.actionCalls)
    assert.same({}, wow.blocked)
    assert.same({}, wow.GameTooltipProblems())
  end)

  describe("making it", function()
    it("makes nothing at load, and nothing in combat", function()
      Init()
      assert.is_nil(Panel.Frame())
      assert.is_nil(_G.SofaboundRing_PlacePanel)
      assert.is_false(Panel.Show())
      Panel.Hide()
      wow.inCombat = true
      local count = #wow.frames
      assert.is_false(Panel.Draw(Placing()))
      assert.equal(count, #wow.frames)
      assert.is_nil(Panel.Frame())
    end)

    it("makes its frames once, hidden until Show", function()
      Init()
      assert.is_true(Panel.Draw(Placing()))
      local frame = Panel.Frame()
      assert.equal(_G.SofaboundRing_PlacePanel, frame)
      assert.equal(_G.SofaboundRing_PlaceFooter, frame.footer)
      assert.is_false(frame:IsShown())
      assert.same({}, tip.calls)
      local count = #wow.frames
      Panel.Show()
      Panel.Draw(Holding("spell", 5))
      Panel.Hide()
      Show(Placing())
      assert.equal(count, #wow.frames)
      assert.equal(frame, Panel.Frame())
    end)

    it("inherits no Blizzard template and has nothing to click", function()
      Init()
      local before = #wow.frames
      Show(Placing())
      for i = before + 1, #wow.frames do
        local frame = wow.frames[i]
        assert.is_true(frame.template == nil or frame.template == "SmartNavigationIgnoredTemplate", frame.template)
        assert.equal("Frame", frame:GetObjectType())
        assert.is_false(frame:IsMouseEnabled())
      end
    end)
  end)

  describe("the layout", function()
    it("is 485x180 with its centre 75 above the screen's, and 205 tall while holding with the same top", function()
      Init()
      local frame = Show(Placing())
      assert.same({ UIParent, "DIALOG" }, { frame:GetParent(), frame:GetFrameStrata() })
      assert.same({ 485, 180 }, { frame:GetSize() })
      local function CheckTop()
        assert.equal(1, frame:GetNumPoints())
        assert.same({ "TOP", UIParent, "CENTER", 0, 165 }, { frame:GetPoint(1) }) -- 75 + 180 / 2
      end
      CheckTop()
      Panel.Draw(Holding())
      assert.same({ 485, 205 }, { frame:GetSize() })
      CheckTop()
      Panel.Draw(Placing())
      assert.same({ 485, 180 }, { frame:GetSize() })
    end)

    it("has Blizzard's dialog border and tiled backgrounds on the panel and the title box", function()
      Init()
      local frame = Show(Placing())
      for box, file in pairs({ [frame] = BG, [frame.titleBox] = BG_DARK }) do
        for key, atlas in pairs(BORDER) do assert.equal(atlas, box.border[key]:GetAtlas()) end
        local background = box.background
        assert.same({ file, "REPEAT", "REPEAT", true, true }, { background:GetTexture(),
          background.wrapHorizontal, background.wrapVertical, background:GetHorizTile(), background:GetVertTile() })
        assert.same({ "BACKGROUND", -5 }, { background.layer, background.sublevel })
        assert.same({ "TOPLEFT", box, "TOPLEFT", 7, -7 }, { background:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", box, "BOTTOMRIGHT", -7, 7 }, { background:GetPoint(2) })
        assert.is_nil(box.fallback)
      end
    end)

    it("places each text and the icon", function()
      Init()
      local frame = Show(Holding())
      local title, instruction, name = frame.titleBox.text, frame.instruction, frame.actionName
      assert.same({ "CENTER", frame, "TOP", 0, -7 }, { frame.titleBox:GetPoint(1) })
      assert.same({ "GameFontNormalLarge2", "CENTER", frame.titleBox, "CENTER", 0, 0 },
        { title.template, title:GetPoint(1) })
      assert.same({ "GameFontNormalLarge", "TOP", frame, "TOP", 0, -50 },
        { instruction.template, instruction:GetPoint(1) })
      assert.same({ 1, 1, 1 }, { instruction:GetTextColor() })
      assert.same({ "GameFontNormalLarge2", "CENTER", frame, "TOP", 0, -95 }, { name.template, name:GetPoint(1) })
      assert.same({ 440, false }, { name:GetWidth(), name:CanWordWrap() })
      assert.same({ "TOP", name, "BOTTOM", 0, -10 }, { frame.icon:GetPoint(1) })
      assert.same({ 40, 40 }, { frame.icon:GetSize() })
      assert.same({ "GameFontHighlightSmall", "TOP", frame.icon, "BOTTOM", 0, -10 },
        { frame.status.template, frame.status:GetPoint(1) })
      assert.same({ 440, "CENTER" }, { frame.status:GetWidth(), frame.status:GetJustifyH() })
    end)

    it("sizes the title box from its text at every show", function()
      Init()
      local box = Show(Placing()).titleBox
      assert.same({ 6 * #TITLE + 60, 12 + 34 }, { box:GetSize() })
      Panel.Hide()
      _G.GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_TITLE = "Bind"
      Panel.Show()
      assert.same({ 24 + 60, 46 }, { box:GetSize() })
    end)
  end)

  describe("the text", function()
    it("uses Blizzard's strings, and the fallbacks without them", function()
      Init()
      local frame = Show(Placing())
      assert.same({ TITLE, INSTRUCTION }, { frame.titleBox.text:GetText(), frame.instruction:GetText() })
      assert.same({ "PAD2 Back" }, Footer())
      for name, text in pairs(BLIZZARD_TEXT) do _G[name] = text end
      Panel.Draw(Placing())
      assert.same({ "Bind to Action Bar", "Press the button combination you want to use for:" },
        { frame.titleBox.text:GetText(), frame.instruction:GetText() })
      assert.same({ "PAD2 B-Back" }, Footer())
      Panel.Draw(Holding())
      assert.same({ "PAD3 B-Unbind", "PAD2 B-Cancel" }, Footer())
    end)

    it("draws X Unbind left of B Cancel, by the icons' x offsets (spec 033 F1)", function()
      Init()
      Show(Holding())
      local prompts = Panel.Frame().footer.prompts
      local x = {}
      for _, prompt in ipairs(prompts) do x[prompt.icon.bindingKey] = select(4, prompt.icon:GetPoint(1)) end
      assert.is_true(x.PAD3 < x.PAD2)
    end)

    it("shows the ring, a held action and the held ring", function()
      Init()
      local frame = Show(Placing())
      local function Look()
        local status = frame.status
        return { frame.actionName:GetText(), frame.icon:GetTexture(), status:IsShown() and status:GetText() }
      end
      assert.same({ "Ring Food", 11, false }, Look())
      Panel.Draw(Holding())
      assert.same({ "Fireball", 22, "Ring Food is placed. Place this action somewhere else or unbind it." }, Look())
      assert.equal(TITLE, frame.titleBox.text:GetText())
      assert.equal(INSTRUCTION, frame.instruction:GetText())
      Panel.Draw(HoldingRing())
      assert.same({ "Ring Food", 11, "Place Ring Food somewhere else or unbind it." }, Look())
      Panel.Draw(Placing())
      assert.same({ "Ring Food", 11, false }, Look())
    end)

    it("escapes names, and survives a missing name and icon", function()
      Init()
      local frame = Show({ ringID = "Food", name = "|cffff0000%s|r", holding = true })
      assert.equal("||cffff0000%s||r", frame.actionName:GetText())
      assert.is_nil(frame.icon:GetTexture())
      Panel.Draw({ ringID = "a|b%d", name = nil, holding = true })
      assert.equal("", frame.actionName:GetText())
      assert.equal("Ring a||b%d is placed. Place this action somewhere else or unbind it.", frame.status:GetText())
      Panel.Draw({ ringID = "a|b%d" })
      assert.equal("Ring a||b%d", frame.actionName:GetText())
    end)
  end)

  describe("the footer and the glows", function()
    it("shows B Back, or B Cancel and X Unbind, at the panel's bottom left", function()
      Init()
      local frame = Show(Placing())
      assert.same({ "TOPLEFT", frame, "BOTTOMLEFT", 0, -2 }, { frame.footer:GetPoint(1) })
      assert.equal(1, frame.footer:GetNumPoints())
      assert.same({ "PAD2 Back" }, Footer())
      Panel.Draw(Holding())
      assert.same({ "PAD3 Unbind", "PAD2 Cancel" }, Footer())
      Panel.Draw(HoldingRing())
      assert.same({ "PAD3 Unbind", "PAD2 Cancel" }, Footer())
      Panel.Draw(Placing())
      assert.same({ "PAD2 Back" }, Footer())
    end)

    it("has a glow around the panel and one around the title box, one level below each", function()
      Init()
      local frame = Show(Placing())
      for _, box in ipairs({ frame, frame.titleBox }) do
        local glow = box.glow
        assert.same({ GLOW, 1 }, { glow.texture:GetAtlas(), glow.texture:GetScale() })
        assert.same({ "TOPLEFT", box, "TOPLEFT", -6, 6 }, { glow:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", box, "BOTTOMRIGHT", 6, -6 }, { glow:GetPoint(2) })
        assert.equal(box:GetFrameLevel() - 1, glow:GetFrameLevel())
        assert.is_true(glow:GetFrameLevel() >= 0)
      end
      assert.is_true(frame.titleBox.glow:GetFrameLevel() > frame:GetFrameLevel()) -- over the panel's border
      assert.same({ true, true }, Glows())
    end)

    it("colors the glows from the player's setting at every draw", function()
      Init()
      local frame = Show(Placing())
      for value, color in pairs({ ["1"] = { 1, 0.9, 0.4, 1 }, ["2"] = { 0, 0, 0, 1 }, ["3"] = { 0.3, 0.5, 1, 1 } }) do
        wow.cvars.GamepadFocusStateColor = value
        Panel.Draw(Placing())
        assert.same(color, { frame.glow.texture:GetVertexColor() })
        assert.same(color, { frame.titleBox.glow.texture:GetVertexColor() })
      end
    end)

    it("shows neither outside the gamepad style, asked at every draw", function()
      Init({ style = "Mkb" })
      local frame = Show(Holding())
      assert.is_true(frame:IsVisible())
      assert.same({ false, false }, Glows())
      assert.same({}, Footer())
      wow.SetInputStyle("Gamepad")
      Panel.Draw(Holding())
      assert.same({ true, true }, Glows())
      assert.same({ "PAD3 Unbind", "PAD2 Cancel" }, Footer())
      wow.SetInputStyle("Mkb")
      Panel.Draw(Holding())
      assert.same({ false, false }, Glows())
      assert.same({}, Footer())
    end)
  end)

  describe("the tooltip", function()
    it("shows for a held spell or item only", function()
      Init()
      local frame = Show(Holding("spell", 5))
      assert.same({ true, "SetSpellByID 5", frame }, { GameTooltip:IsShown(), tip.text, GameTooltip:GetOwner() })
      assert.same({ "TOPLEFT", frame, "TOPRIGHT", 5, -15 }, { tip.raw:GetPoint(1) })
      Panel.Draw(Holding("item", 6))
      assert.equal("SetItemByID 6", tip.text)
      local ring = HoldingRing()
      ring.tooltip = { kind = "spell", id = 5 }
      local placing = Placing()
      placing.tooltip = { kind = "spell", id = 5 }
      for _, view in ipairs({ Holding(), Holding("macro", 5), ring, placing }) do
        Panel.Draw(Holding("spell", 5))
        assert.is_true(GameTooltip:IsShown())
        Panel.Draw(view)
        assert.is_false(GameTooltip:IsShown())
      end
    end)

    it("doesn't come back when a tooltip hook hides the panel", function()
      Init()
      Panel.Draw(Holding("spell", 5))
      tip.after.SetOwner = function() Panel.Hide() end
      Panel.Show()
      assert.is_false(Panel.Frame():IsShown())
      assert.is_false(GameTooltip:IsShown())
    end)
  end)

  describe("hiding", function()
    it("hides the tooltip, footer and glows, then calls the function, once", function()
      Init()
      local runs = {}
      Panel.SetOnHide(function()
        local frame = Panel.Frame()
        runs[#runs + 1] = { frame:IsShown(), GameTooltip:IsShown(), frame.footer:IsShown(), frame.glow:IsShown(),
          frame.titleBox.glow:IsShown() }
        Panel.Hide() -- again, from inside
      end)
      Show(Holding("spell", 5))
      Panel.Hide()
      assert.same({ { false, false, false, false, false } }, runs)
      Panel.Hide()
      assert.equal(1, #runs)
      Show(Holding("spell", 5)) -- and it all comes back
      assert.same({ true, true }, Glows())
      assert.same({ "PAD3 Unbind", "PAD2 Cancel" }, Footer())
      assert.is_true(GameTooltip:IsShown())
    end)

    it("stays hidden after Alt-Z", function()
      Init()
      local runs = 0
      Panel.SetOnHide(function() runs = runs + 1 end)
      local frame = Show(Placing())
      UIParent:Hide()
      UIParent:Show()
      assert.is_false(frame:IsShown())
      assert.equal(1, runs)
    end)

    it("leaves something else's tooltip alone", function()
      Init()
      Show(Placing())
      tip.Take({}, "Other")
      Panel.Hide()
      assert.same({ true, "Other" }, { GameTooltip:IsShown(), tip.text })
    end)
  end)

  describe("fallbacks", function()
    it("draws an inset panel over black when the border art is missing, and no glow", function()
      Init({ noArt = true })
      local frame = Show(Holding("spell", 5))
      for _, box in ipairs({ frame, frame.titleBox }) do
        assert.equal("InsetFrameTemplate", box.fallback.template)
        assert.same({ 0, 0, 0, 0.8 }, box.fallback.black.colorTexture)
        assert.equal(box:GetFrameLevel() - 1, box.fallback:GetFrameLevel())
        assert.is_false(box.border)
        assert.is_nil(box.background) -- it would cover the inset
      end
      assert.same({ false, false }, Glows())
      assert.same({ "PAD3 Unbind", "PAD2 Cancel" }, Footer())
      Panel.Hide()
    end)

    it("draws black when a background file is missing", function()
      Init()
      wow.missingTextures = { [BG] = true, [BG_DARK] = true }
      local frame = Show(Placing())
      assert.same({ 0, 0, 0, 0.8 }, frame.background.colorTexture)
      assert.same({ 0, 0, 0, 0.8 }, frame.titleBox.background.colorTexture)
    end)

    it("works with no atlas lookup, templates, tooltip, setting or input style", function()
      Init({ noArt = true })
      wow.missingTemplates = { InsetFrameTemplate = true, SmartNavigationIgnoredTemplate = true }
      local saved = _G.GameTooltip
      _G.C_Texture, _G.GameTooltip, _G.GetCVar, _G.C_InputInterfaceStyle = nil, nil, nil, nil
      local frame = Show(Holding("spell", 5))
      assert.equal("Fireball", frame.actionName:GetText())
      assert.same({ 0, 0, 0, 0.8 }, frame.fallback.black.colorTexture)
      Panel.Hide()
      _G.GameTooltip = saved
    end)
  end)

  describe("the export", function()
    local function Read(path)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n"))
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end

    it("has every atlas, texture and font used, and the dialog's layout", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      Init()
      local frame = Show(Holding())
      local layouts = Read("Blizzard_SharedXML/Mainline/NineSliceLayouts.lua")
      for key in pairs(BORDER) do has(layouts, '{ atlas = "' .. frame.border[key]:GetAtlas() .. '", }') end
      local dialog = Read("Blizzard_SharedXML/Shared/Dialog/DialogTemplates.xml")
      for _, box in ipairs({ frame, frame.titleBox }) do
        has(dialog, 'file="' .. box.background:GetTexture() .. '" horizTile="true" vertTile="true"')
      end
      has(dialog, '<Anchor point="TOPLEFT" x="7" y="-7"/>')
      has(Read("Blizzard_SharedXMLBase/FocusEffectTemplates.xml"),
        '<Texture parentKey="GlowTexture" atlas="' .. frame.glow.texture:GetAtlas() .. '"/>')
      local fonts = Read("Blizzard_Fonts_Shared/Shared/FontStyles.xml")
      for _, text in ipairs({ frame.titleBox.text, frame.instruction, frame.actionName, frame.status }) do
        has(fonts, '<Font name="' .. text.template .. '"')
      end
      has(Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml"), '<Frame name="InsetFrameTemplate"')

      local xml = Read("Blizzard_GamepadActionBars/ActionBarEditFrame.xml")
      has(xml, '<Size x="485" y="180"/>')
      has(xml, '<Anchor point="CENTER" x="0" y="75"/>')
      has(xml, '<Anchor point="CENTER" relativePoint="TOP" x="0" y="-7"/>')
      has(xml, '<Anchor point="TOPLEFT" x="-6" y="6"/>')
      has(xml, '<Anchor point="BOTTOMRIGHT" x="6" y="-6"/>')
      has(xml, '<Size x="40" y="40"/>')
      has(xml, "GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_TITLE")
      has(xml, "GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION")
      local lua = Read("Blizzard_GamepadActionBars/ActionBarEditFrame.lua")
      has(lua, "self.TitleText:GetWidth() + 60;")
      has(lua, "self.TitleText:GetHeight() + 34;")
      for _, name in ipairs({ "FRAME_ACTION_BACK", "FRAME_ACTION_CANCEL", "FRAME_ACTION_UNBIND" }) do has(lua, name) end
    end)
  end)
end)
