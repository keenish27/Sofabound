-- ControllerUI (spec 006 T1): the stateless controller-prompt and secure-click-button helpers
-- moved out of TabSwitch. None of these tests need Blizzard's UI export.
local wow = require("tests.wow_stubs")

describe("ControllerUI", function()
  local ns, UI

  before_each(function()
    ns = wow.LoadAddon()
    UI = ns.ControllerUI
  end)

  it("loads in TOC order after TabCycler and before TabSwitch", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.is_number(pos["ControllerUI.lua"])
    assert.is_true(pos["ControllerUI.lua"] > pos["TabCycler.lua"])
    assert.is_true(pos["ControllerUI.lua"] < pos["TabSwitch.lua"])
  end)

  it("exposes only functions, the shared icon measurements and the key order (holds no state)", function()
    assert.is_table(UI)
    local constants = {
      BUTTON_ICON_SIZE = 17, BUTTON_ICON_GAP = 3,
      KEY_ORDER = { "PAD1", "PAD3", "PAD4", "PADLSHOULDER", "PADRSHOULDER", "PAD2" },
    }
    for key, value in pairs(UI) do
      if constants[key] then
        assert.same(constants[key], value)
      else
        assert.is_function(value, "ControllerUI." .. tostring(key))
      end
    end
  end)

  describe("TryCreateFrame", function()
    it("uses the template when it exists", function()
      local frame, used = UI.TryCreateFrame("Frame", "SofaboundTestFrame", _G.UIParent,
        "SmartNavigationIgnoredTemplate")
      assert.is_true(used)
      assert.equal("SmartNavigationIgnoredTemplate", frame.template)
      assert.equal(frame, _G.SofaboundTestFrame)
    end)

    it("falls back when the template raises", function()
      local before = #wow.frames
      local frame, used = UI.TryCreateFrame("Button", "SofaboundTestButton", _G.UIParent, "NoSuchTemplate",
        "SecureActionButtonTemplate")
      assert.is_false(used)
      assert.equal("SecureActionButtonTemplate", frame.template)
      assert.equal(before + 1, #wow.frames) -- the failed try created nothing
    end)
  end)

  describe("NewSecureClickButton", function()
    it("is a 1x1, transparent, mouse-off, shown, protected button on UIParent with no points", function()
      local button = UI.NewSecureClickButton("SofaboundTestSecure")
      assert.equal(button, _G.SofaboundTestSecure)
      assert.equal("Button", button:GetObjectType())
      assert.equal(_G.UIParent, button:GetParent())
      assert.equal(0, button:GetNumPoints())
      assert.same({ 1, 1 }, { button:GetSize() })
      assert.equal(0, button:GetAlpha())
      assert.is_false(button:IsMouseEnabled())
      assert.is_true(button:IsShown())
      assert.is_true(button.protected)
      assert.same({ "SecureActionButtonTemplate", "SmartNavigationIgnoredTemplate" }, button.templates)
    end)

    it("sets type=click, useOnKeyDown=true and registers AnyDown/AnyUp", function()
      local button = UI.NewSecureClickButton("SofaboundTestSecure")
      assert.equal("click", button:GetAttribute("type"))
      assert.is_true(button:GetAttribute("useOnKeyDown"))
      assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
      assert.is_nil(button:GetAttribute("clickbutton"))
    end)

    it("runs PostClick after the delegated click, and never sets a PreClick", function()
      local log = {}
      local target = _G.CreateFrame("Button", nil, _G.UIParent)
      target:SetScript("OnClick", function() log[#log + 1] = wow.inSecureClick and "target(secure)" or "target" end)
      local button = UI.NewSecureClickButton("SofaboundTestSecure", function() log[#log + 1] = "post" end)
      assert.is_nil(button:GetScript("PreClick"))
      UI.SetClickTarget(button, target)
      button:Click("LeftButton", true)
      assert.same({ "target(secure)", "post" }, log)
      assert.equal(1, #wow.secureClicks)
    end)

    it("sets no PostClick when postClick isn't a function", function()
      local button = UI.NewSecureClickButton("SofaboundTestSecure", "not a function")
      assert.is_nil(button:GetScript("PostClick"))
    end)

    it("falls back to SecureActionButtonTemplate when SmartNavigationIgnoredTemplate errors", function()
      local realCreateFrame = _G.CreateFrame
      _G.CreateFrame = function(frameType, name, parent, template)
        if template and template:find("SmartNavigationIgnoredTemplate", 1, true) then
          error("Couldn't find inherited node")
        end
        return realCreateFrame(frameType, name, parent, template)
      end
      local button = UI.NewSecureClickButton("SofaboundTestSecure")
      assert.equal("SecureActionButtonTemplate", button.template)
      assert.is_true(button.protected)
      assert.equal(_G.UIParent, button:GetParent())
      assert.equal("click", button:GetAttribute("type"))
    end)
  end)

  describe("SetClickTarget", function()
    it("writes the clickbutton attribute only when it changes", function()
      local button = UI.NewSecureClickButton("SofaboundTestSecure")
      local target = _G.CreateFrame("Button", nil, _G.UIParent)
      local writes = {}
      local realSet = button.SetAttribute
      button.SetAttribute = function(self, name, value)
        writes[#writes + 1] = { name, value }
        return realSet(self, name, value)
      end
      UI.SetClickTarget(button, target)
      UI.SetClickTarget(button, target)
      assert.equal(1, #writes)
      assert.equal(target, button:GetAttribute("clickbutton"))
      UI.SetClickTarget(button, nil)
      UI.SetClickTarget(button, nil)
      assert.equal(2, #writes)
      assert.is_nil(button:GetAttribute("clickbutton"))
    end)
  end)

  describe("LookupAtlas", function()
    it("is nil without InputIconTextureSetUtility", function()
      assert.is_nil(UI.LookupAtlas("PADLSHOULDER", true))
    end)

    it("returns the normal and disabled atlases after InstallInputIcons", function()
      wow.InstallInputIcons()
      assert.equal("test-PAD1-normal", UI.LookupAtlas("PAD1", true))
      assert.equal("test-PAD1-disabled", UI.LookupAtlas("PAD1", false))
    end)

    it("passes an icon variant through (NoShadow gives the flat atlas; none means Standard)", function()
      wow.InstallInputIcons()
      local variants = _G.InputDeviceIconVariant
      assert.equal("test-PAD1-flat-normal", UI.LookupAtlas("PAD1", true, variants.NoShadow))
      assert.equal("test-PAD1-flat-disabled", UI.LookupAtlas("PAD1", false, variants.NoShadow))
      assert.equal("test-PAD1-normal", UI.LookupAtlas("PAD1", true, variants.Standard))
      assert.equal("test-PAD1-normal", UI.LookupAtlas("PAD1", true))
    end)

    it("uses the fallback state values when InputIconTextureState is missing", function()
      wow.InstallInputIcons()
      _G.InputIconTextureState = nil
      assert.equal("test-PAD2-normal", UI.LookupAtlas("PAD2", true))
      assert.equal("test-PAD2-disabled", UI.LookupAtlas("PAD2", false))
    end)

    it("is nil when the lookup raises or returns nothing usable", function()
      wow.InstallInputIcons()
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function() error("boom") end
      assert.is_nil(UI.LookupAtlas("PAD1", true))
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function() return nil end
      assert.is_nil(UI.LookupAtlas("PAD1", true))
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function() return { [1] = "" } end
      assert.is_nil(UI.LookupAtlas("PAD1", true))
    end)
  end)

  describe("NewKeyIcon and SetIconLook", function()
    local function NewIcon()
      return UI.NewKeyIcon("SofaboundTestIcon", _G.UIParent, "PAD1", "A")
    end

    it("builds a plain 26x26 frame with an icon texture, a label and the binding key", function()
      local icon = NewIcon()
      assert.equal(icon, _G.SofaboundTestIcon)
      assert.equal("Frame", icon:GetObjectType())
      assert.equal(_G.UIParent, icon:GetParent())
      assert.equal("SmartNavigationIgnoredTemplate", icon.template)
      assert.is_nil(icon.protected)
      assert.same({ 26, 26 }, { icon:GetSize() })
      assert.equal("PAD1", icon.bindingKey)
      assert.equal("Texture", icon.icon:GetObjectType())
      assert.equal("A", icon.label:GetText())
      assert.equal("GameFontNormal", icon.label.template)
      assert.is_nil(icon:GetScript("OnClick"))
    end)

    it("does without SmartNavigationIgnoredTemplate if it's missing", function()
      local realCreateFrame = _G.CreateFrame
      _G.CreateFrame = function(frameType, name, parent, template)
        if template and template:find("SmartNavigationIgnoredTemplate", 1, true) then
          error("Couldn't find inherited node")
        end
        return realCreateFrame(frameType, name, parent, template)
      end
      local icon = NewIcon()
      assert.is_nil(icon.template)
      assert.equal("A", icon.label:GetText())
    end)

    it("shows the text in gold when enabled and grey when not, without the icon lookup", function()
      local icon = NewIcon()
      UI.SetIconLook(icon, true)
      assert.is_true(icon.lookEnabled)
      assert.is_false(icon.icon:IsShown())
      assert.is_true(icon.label:IsShown())
      assert.same({ 1, 0.82, 0, 1 }, { icon.label:GetTextColor() })
      UI.SetIconLook(icon, false)
      assert.is_false(icon.lookEnabled)
      assert.same({ 0.5, 0.5, 0.5, 1 }, { icon.label:GetTextColor() })
    end)

    it("shows the key's atlas and hides the text when the lookup has one", function()
      wow.InstallInputIcons()
      local icon = NewIcon()
      UI.SetIconLook(icon, true)
      assert.equal("test-PAD1-normal", icon.icon:GetAtlas())
      assert.is_true(icon.icon:IsShown())
      assert.is_false(icon.label:IsShown())
      UI.SetIconLook(icon, false)
      assert.equal("test-PAD1-disabled", icon.icon:GetAtlas())
      assert.is_false(icon.lookEnabled)
    end)

    describe("padded 76 x 75 art (spec 036 F1)", function()
      local PADDED, LEGACY = { width = 76, height = 75 }, { width = 64, height = 64 }
      local NORMAL, DISABLED = "test-PAD1-normal", "test-PAD1-disabled"
      local icon

      before_each(function()
        wow.InstallInputIcons()
        icon = UI.NewKeyIcon(nil, _G.UIParent, "PAD1", "A", 17, true)
      end)

      local function AssertArt(over)
        assert.is_nil(icon.icon.allPoints)
        assert.same({
          { "TOPLEFT", icon, "TOPLEFT", -over, over },
          { "BOTTOMRIGHT", icon, "BOTTOMRIGHT", over, -over },
        }, icon.icon.points)
        assert.same({ 17, 17 }, { icon:GetSize() })
      end

      it("is drawn 5 px past an icon that opted in, both ways as the art changes", function()
        wow.knownAtlases[NORMAL], wow.knownAtlases[DISABLED] = PADDED, LEGACY
        UI.SetIconLook(icon, true)
        AssertArt(5)
        UI.SetIconLook(icon, false)
        AssertArt(0)
        UI.SetIconLook(icon, true)
        AssertArt(5)
      end)

      it("art of another size, or whose size can't be read, stays on the icon", function()
        for _, size in ipairs({ LEGACY, { width = 76, height = 76 }, { width = 75, height = 75 } }) do
          wow.knownAtlases[NORMAL] = size
          UI.SetIconLook(icon, true)
          AssertArt(0)
        end
        wow.knownAtlases[NORMAL] = nil
        UI.SetIconLook(icon, true)
        AssertArt(0)
        wow.knownAtlases[NORMAL] = PADDED
        for _, api in ipairs({ { GetAtlasInfo = function() error("boom") end }, {}, false }) do
          _G.C_Texture = api
          UI.SetIconLook(icon, true)
          AssertArt(0)
        end
      end)

      it("never moves the art of an icon that didn't opt in", function()
        wow.knownAtlases[NORMAL] = PADDED
        local plain = NewIcon()
        local footer = UI.NewFooter(nil, _G.UIParent, { { bindingKey = "PAD1", fallbackText = "A" } })
        for _, other in ipairs({ plain, footer.prompts[1].icon }) do
          UI.SetIconLook(other, true)
          assert.equal(other, other.icon.allPoints)
          assert.same({}, other.icon.points)
        end
      end)
    end)
  end)

  describe("NewKeyIcon size", function()
    it("defaults to 26 and takes an explicit size", function()
      assert.same({ 26, 26 }, { UI.NewKeyIcon(nil, _G.UIParent, "PAD1", "A"):GetSize() })
      assert.same({ 24, 24 }, { UI.NewKeyIcon(nil, _G.UIParent, "PAD1", "A", 24):GetSize() })
    end)
  end)

  describe("HasAtlas", function()
    it("is true for a known atlas and false for an unknown one", function()
      assert.is_true(UI.HasAtlas("gamepad-footer-slot-bg"))
      assert.is_false(UI.HasAtlas("no-such-atlas"))
    end)

    it("is false when C_Texture or GetAtlasInfo is missing, or when it raises", function()
      _G.C_Texture.GetAtlasInfo = function() error("boom") end
      assert.is_false(UI.HasAtlas("gamepad-footer-slot-bg"))
      _G.C_Texture.GetAtlasInfo = nil
      assert.is_false(UI.HasAtlas("gamepad-footer-slot-bg"))
      _G.C_Texture = nil
      assert.is_false(UI.HasAtlas("gamepad-footer-slot-bg"))
    end)
  end)

  describe("footers", function()
    local KEYS = {
      { bindingKey = "PAD1", fallbackText = "A" },
      { bindingKey = "PAD2", fallbackText = "B" },
    }
    local parent

    local function NewFooter()
      return UI.NewFooter("SofaboundTestFooter", parent, KEYS)
    end

    before_each(function()
      parent = _G.CreateFrame("Frame", nil, _G.UIParent)
      parent:SetFrameLevel(1000)
    end)

    describe("NewFooter", function()
      it("is a plain, hidden, mouse-off, clamped 44 high frame one level above its parent", function()
        local footer = NewFooter()
        assert.equal(footer, _G.SofaboundTestFooter)
        assert.equal(parent, footer:GetParent())
        assert.equal("SmartNavigationIgnoredTemplate", footer.template)
        assert.is_nil(footer.protected)
        assert.is_false(footer:IsMouseEnabled())
        assert.is_true(footer:IsClampedToScreen())
        assert.equal(44, footer:GetHeight())
        assert.is_false(footer:IsShown())
        assert.equal(1001, footer:GetFrameLevel())
        assert.is_nil(footer:GetScript("OnClick"))
        assert.is_nil(footer:GetScript("PreClick"))
        assert.is_nil(footer:GetScript("PostClick"))
      end)

      it("leaves the level alone when the parent has none, and works without the template", function()
        local realCreateFrame = _G.CreateFrame
        _G.CreateFrame = function(frameType, name, p, template)
          if template then error("Couldn't find inherited node") end
          return realCreateFrame(frameType, name, p)
        end
        parent.frameLevel = nil -- GetFrameLevel returns nothing
        local footer = UI.NewFooter(nil, parent, KEYS)
        assert.is_nil(footer.template)
        assert.equal(0, footer:GetFrameLevel())
      end)

      it("builds one hidden 24 px icon and an anchored label per key", function()
        local footer = NewFooter()
        assert.equal(2, #footer.prompts)
        for i, prompt in ipairs(footer.prompts) do
          assert.same({ 24, 24 }, { prompt.icon:GetSize() })
          assert.equal(KEYS[i].bindingKey, prompt.icon.bindingKey)
          assert.equal(KEYS[i].fallbackText, prompt.icon.label:GetText())
          assert.equal(footer, prompt.icon:GetParent())
          assert.is_false(prompt.icon:IsShown())
          assert.is_false(prompt.text:IsShown())
          assert.equal("GameFontNormal", prompt.text.template)
          assert.equal("LEFT", prompt.text:GetJustifyH())
          assert.same({ "LEFT", prompt.icon, "RIGHT", 4, 0 }, prompt.text.points[1])
        end
      end)

      it("uses the footer atlases for background and border when both exist", function()
        local footer = NewFooter()
        assert.is_true(footer.usesAtlas)
        assert.equal("gamepad-footer-slot-bg", footer.bg:GetAtlas())
        assert.equal("gamepad-footer-slot-frameneutral", footer.border:GetAtlas())
        assert.equal(footer, footer.bg.allPoints)
        assert.equal(footer, footer.border.allPoints)
        assert.equal("BACKGROUND", footer.bg.layer)
        assert.equal("BORDER", footer.border.layer)
        assert.is_true(footer.border:IsShown())
      end)

      it("uses a dark colour and hides the border when an atlas is missing", function()
        wow.knownAtlases["gamepad-footer-slot-frameneutral"] = nil
        local footer = NewFooter()
        assert.is_false(footer.usesAtlas)
        assert.same({ 0, 0, 0, 0.6 }, footer.bg.colorTexture)
        assert.is_nil(footer.bg:GetAtlas())
        assert.is_false(footer.border:IsShown())
      end)

      it("falls back to the colour without C_Texture and raises nothing", function()
        _G.C_Texture = nil
        local footer = NewFooter()
        assert.is_false(footer.usesAtlas)
        assert.same({ 0, 0, 0, 0.6 }, footer.bg.colorTexture)
        _G.C_Texture = { GetAtlasInfo = function() error("boom") end }
        assert.is_false(NewFooter().usesAtlas)
      end)
    end)

    describe("SetFooterPrompts", function()
      local function Items(aLabel, aEnabled, bLabel, bEnabled)
        return { { label = aLabel, enabled = aEnabled }, { label = bLabel, enabled = bEnabled } }
      end

      it("lays out two prompts: 10 padding, 24 + 4 + text, 15 between", function()
        local footer = NewFooter()
        assert.is_true(UI.SetFooterPrompts(footer, Items("Buy Now", true, "Cancel", true)))
        local a, b = footer.prompts[1], footer.prompts[2]
        local widthA, widthB = 24 + 4 + 42, 24 + 4 + 36
        assert.is_true(footer:IsShown())
        assert.same({ "TOPLEFT", footer, "TOPLEFT", 10, -10 }, a.icon.points[1])
        assert.same({ "TOPLEFT", footer, "TOPLEFT", 10 + widthA + 15, -10 }, b.icon.points[1])
        assert.equal(10 + widthA + 15 + widthB + 10, footer:GetWidth())
        assert.equal(44, footer:GetHeight())
        assert.equal("Buy Now", a.text:GetText())
        assert.equal("Cancel", b.text:GetText())
        assert.is_true(a.icon:IsShown() and a.text:IsShown() and b.icon:IsShown() and b.text:IsShown())
      end)

      it("fits one prompt", function()
        local footer = NewFooter()
        UI.SetFooterPrompts(footer, { { label = "Okay", enabled = true } })
        assert.equal(10 + 24 + 4 + 24 + 10, footer:GetWidth())
        assert.is_false(footer.prompts[2].icon:IsShown())
        assert.is_false(footer.prompts[2].text:IsShown())
      end)

      it("shows a prompt with no label as the icon only (24 wide)", function()
        local footer = NewFooter()
        UI.SetFooterPrompts(footer, Items(nil, true, "", true))
        assert.is_false(footer.prompts[1].text:IsShown())
        assert.is_false(footer.prompts[2].text:IsShown())
        assert.is_true(footer.prompts[1].icon:IsShown())
        assert.same({ "TOPLEFT", footer, "TOPLEFT", 10 + 24 + 15, -10 }, footer.prompts[2].icon.points[1])
        assert.equal(10 + 24 + 15 + 24 + 10, footer:GetWidth())
      end)

      it("moves the second prompt to x = 10 when the first is absent", function()
        local footer = NewFooter()
        UI.SetFooterPrompts(footer, Items("A", true, "Cancel", true))
        UI.SetFooterPrompts(footer, { nil, { label = "Cancel", enabled = true } })
        assert.is_false(footer.prompts[1].icon:IsShown())
        assert.is_false(footer.prompts[1].text:IsShown())
        assert.equal(1, footer.prompts[2].icon:GetNumPoints())
        assert.same({ "TOPLEFT", footer, "TOPLEFT", 10, -10 }, footer.prompts[2].icon.points[1])
        assert.equal(10 + 24 + 4 + 36 + 10, footer:GetWidth())
      end)

      it("draws enabled prompts normal and disabled ones greyed with half-opacity gold text", function()
        local footer = NewFooter()
        UI.SetFooterPrompts(footer, Items("Buy Now", false, "Cancel", true))
        local a, b = footer.prompts[1], footer.prompts[2]
        assert.is_false(a.icon.lookEnabled)
        assert.is_true(b.icon.lookEnabled)
        assert.same({ 1, 0.82, 0, 1 }, { a.text:GetTextColor() })
        assert.equal(0.5, a.text:GetAlpha())
        assert.same({ 1, 0.82, 0, 1 }, { b.text:GetTextColor() })
        assert.equal(1, b.text:GetAlpha())
        UI.SetFooterPrompts(footer, Items("Buy Now", true, "Cancel", true))
        assert.is_true(a.icon.lookEnabled)
        assert.equal(1, a.text:GetAlpha())
      end)

      it("uses the key atlases for the icons when available", function()
        wow.InstallInputIcons()
        local footer = NewFooter()
        UI.SetFooterPrompts(footer, Items("Buy Now", false, "Cancel", true))
        assert.equal("test-PAD1-disabled", footer.prompts[1].icon.icon:GetAtlas())
        assert.equal("test-PAD2-normal", footer.prompts[2].icon.icon:GetAtlas())
      end)

      it("changes nothing for the same items without refreshLook", function()
        local footer = NewFooter()
        assert.is_true(UI.SetFooterPrompts(footer, Items("Buy Now", true, "Cancel", true)))
        local width = footer:GetWidth()
        local calls, real = 0, UI.SetIconLook
        UI.SetIconLook = function(...) calls = calls + 1 return real(...) end
        footer:SetWidth(999) -- would be overwritten by a redraw
        assert.is_false(UI.SetFooterPrompts(footer, Items("Buy Now", true, "Cancel", true)))
        assert.equal(0, calls)
        assert.equal(999, footer:GetWidth())
        footer:SetWidth(width)
        UI.SetIconLook = real
      end)

      it("redraws when a label or enabled flag changes, or with refreshLook", function()
        local footer = NewFooter()
        UI.SetFooterPrompts(footer, Items("Buy Now", true, "Cancel", true))
        assert.is_true(UI.SetFooterPrompts(footer, Items("Acheter", true, "Cancel", true)))
        assert.equal(10 + (24 + 4 + 42) + 15 + (24 + 4 + 36) + 10, footer:GetWidth())
        assert.is_true(UI.SetFooterPrompts(footer, Items("Acheter", false, "Cancel", true)))
        assert.is_true(UI.SetFooterPrompts(footer, { nil, { label = "Cancel", enabled = true } }))
        assert.is_true(UI.SetFooterPrompts(footer, { nil, { label = "Cancel", enabled = true } }, true))
      end)

      it("hides the footer when no prompt applies, and shows it again later", function()
        local footer = NewFooter()
        UI.SetFooterPrompts(footer, Items("Buy Now", true, "Cancel", true))
        assert.is_true(UI.SetFooterPrompts(footer, {}))
        assert.is_false(footer:IsShown())
        assert.is_false(footer.prompts[1].icon:IsShown())
        UI.SetFooterPrompts(footer, Items("Buy Now", true, "Cancel", true))
        assert.is_true(footer:IsShown())
      end)
    end)

    it("draws the prompts left to right in table order, whichever are shown (AC15)", function()
      local keys = {}
      for i, key in ipairs(UI.KEY_ORDER) do keys[i] = { bindingKey = key, fallbackText = key } end
      local footer = UI.NewFooter(nil, parent, keys)
      for mask = 1, 2 ^ #keys - 1 do
        local items = {}
        for i = 1, #keys do
          if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then items[i] = { label = "L" .. i, enabled = true } end
        end
        UI.SetFooterPrompts(footer, items)
        local lastX = 0
        for i, prompt in ipairs(footer.prompts) do
          assert.equal(items[i] ~= nil, prompt.icon:IsShown())
          if items[i] then
            local x = prompt.icon.points[1][4]
            assert.is_true(x > lastX, "mask " .. mask .. ", prompt " .. i)
            lastX = x
          end
        end
      end
    end)

    describe("a second icon per prompt (spec 020 T7)", function()
      local PAIR_KEYS = {
        { bindingKey = "PADLSHOULDER", fallbackText = "LB", bindingKey2 = "PADRSHOULDER", fallbackText2 = "RB" },
        { bindingKey = "PAD1", fallbackText = "A" },
      }

      local function NewPairFooter()
        return UI.NewFooter("SofaboundTestPairFooter", parent, PAIR_KEYS)
      end

      it("builds a hidden 16x24 slash divider and a 24 px second icon after the first; the label follows it", function()
        local footer = NewPairFooter()
        local pair, single = footer.prompts[1], footer.prompts[2]
        assert.same({ 16, 24 }, { pair.divider:GetSize() })
        assert.equal("SLASH", pair.divider.bindingKey)
        assert.equal("/", pair.divider.label:GetText())
        assert.same({ "LEFT", pair.icon, "RIGHT", 2, -2 }, pair.divider.points[1])
        assert.same({ 24, 24 }, { pair.icon2:GetSize() })
        assert.equal("PADRSHOULDER", pair.icon2.bindingKey)
        assert.equal("RB", pair.icon2.label:GetText())
        assert.same({ "LEFT", pair.divider, "RIGHT", 2, 2 }, pair.icon2.points[1])
        assert.same({ "LEFT", pair.icon2, "RIGHT", 4, 0 }, pair.text.points[1])
        assert.equal(footer, pair.divider:GetParent())
        assert.equal(footer, pair.icon2:GetParent())
        assert.is_false(pair.divider:IsShown())
        assert.is_false(pair.icon2:IsShown())
        assert.is_nil(single.divider)
        assert.is_nil(single.icon2)
        assert.same({ "LEFT", single.icon, "RIGHT", 4, 0 }, single.text.points[1])
      end)

      it("lays out the pair as 24 + 2 + 16 + 2 + 24 wide, then the label", function()
        local footer = NewPairFooter()
        UI.SetFooterPrompts(footer, { { label = "+-10", enabled = true }, { label = "Okay", enabled = true } })
        local pair, single = footer.prompts[1], footer.prompts[2]
        local widthPair = 24 + 2 + 16 + 2 + 24 + 4 + 24
        assert.is_true(pair.icon:IsShown() and pair.divider:IsShown() and pair.icon2:IsShown())
        assert.same({ "TOPLEFT", footer, "TOPLEFT", 10 + widthPair + 15, -10 }, single.icon.points[1])
        assert.equal(10 + widthPair + 15 + (24 + 4 + 24) + 10, footer:GetWidth())
      end)

      it("is 68 wide without a label", function()
        local footer = NewPairFooter()
        UI.SetFooterPrompts(footer, { { label = nil, enabled = true } })
        assert.equal(10 + 68 + 10, footer:GetWidth())
      end)

      it("greys all three parts with the prompt; text fallbacks without the icon lookup", function()
        local footer = NewPairFooter()
        UI.SetFooterPrompts(footer, { { label = "+-10", enabled = false } })
        local pair = footer.prompts[1]
        for _, part in ipairs({ pair.icon, pair.divider, pair.icon2 }) do
          assert.is_false(part.lookEnabled)
          assert.is_true(part.label:IsShown())
          assert.same({ 0.5, 0.5, 0.5, 1 }, { part.label:GetTextColor() })
        end
        assert.equal(0.5, pair.text:GetAlpha())
        UI.SetFooterPrompts(footer, { { label = "+-10", enabled = true } })
        for _, part in ipairs({ pair.icon, pair.divider, pair.icon2 }) do assert.is_true(part.lookEnabled) end
      end)

      it("uses the key atlases and the SLASH symbol atlas when the lookup has them", function()
        wow.InstallInputIcons()
        local footer = NewPairFooter()
        UI.SetFooterPrompts(footer, { { label = "+-10", enabled = true } })
        local pair = footer.prompts[1]
        assert.equal("test-PADLSHOULDER-normal", pair.icon.icon:GetAtlas())
        assert.equal("test-SLASH-normal", pair.divider.icon:GetAtlas())
        assert.equal("test-PADRSHOULDER-normal", pair.icon2.icon:GetAtlas())
      end)

      it("hides the divider and second icon with the prompt", function()
        local footer = NewPairFooter()
        UI.SetFooterPrompts(footer, { { label = "+-10", enabled = true }, { label = "Okay", enabled = true } })
        UI.SetFooterPrompts(footer, { nil, { label = "Okay", enabled = true } })
        local pair = footer.prompts[1]
        assert.is_false(pair.icon:IsShown() or pair.divider:IsShown() or pair.icon2:IsShown() or pair.text:IsShown())
        assert.same({ "TOPLEFT", footer, "TOPLEFT", 10, -10 }, footer.prompts[2].icon.points[1])
      end)
    end)

    describe("the hold prompt and its ring (spec 034 T3)", function()
      local HOLD_KEYS = {
        { bindingKey = "PAD3", fallbackText = "X" },
        { bindingKey = "PAD3", fallbackText = "X", hold = true },
      }
      local ATLAS = {
        idleBG = "gamepad-press&hold-indicator-BG", idle = "gamepad-press&hold-indicator",
        barBG = "gamepad-press&hold-loadBar-BG", glow = "gamepad-press&hold-loadBar-glw-BG",
        bar = "gamepad-press&hold-loadBar", tip = "gamepad-press&hold-spinnerTip",
      }
      local PIECES = { "idleBG", "idle", "barBG", "glow", "bar", "tip" }

      local function AllowRing()
        for _, atlas in pairs(ATLAS) do wow.knownAtlases[atlas] = true end
      end
      local function HoldFooter(keys)
        return UI.NewFooter("SofaboundHoldFooter", parent, keys or HOLD_KEYS)
      end
      local function Hold(enabled, armed)
        return {
          { label = "Quantity", enabled = true },
          { label = "Hold: Buy", armedLabel = "Release: Buy", enabled = enabled, armed = armed },
        }
      end
      local function Shown(ring)
        local shown = {}
        for _, name in ipairs(PIECES) do
          if ring[name]:IsShown() then shown[#shown + 1] = name end
        end
        return shown
      end

      before_each(AllowRing)

      it("builds the six pieces on the hold prompt's icon, at the icon texture's bounds", function()
        local footer = HoldFooter()
        local ring, icon = footer.prompts[2].ring, footer.prompts[2].icon
        local expected = {
          idleBG = { "BACKGROUND", 0 }, idle = { "ARTWORK", 2 }, barBG = { "BACKGROUND", 0 },
          glow = { "BACKGROUND", 1 }, bar = { "ARTWORK", 1 }, tip = { "ARTWORK", 2 },
        }
        for _, name in ipairs(PIECES) do
          local t = ring[name]
          assert.equal(ATLAS[name], t:GetAtlas())
          assert.same(expected[name], { t.layer, t.sublevel })
          assert.equal(icon, t.parent)
          assert.same({ "TOPLEFT", icon.icon, "TOPLEFT" }, { t.points[1][1], t.points[1][2], t.points[1][3] })
          assert.same({ "BOTTOMRIGHT", icon.icon, "BOTTOMRIGHT" },
            { t.points[2][1], t.points[2][2], t.points[2][3] })
          assert.is_false(t:IsShown())
        end
        assert.equal(math.pi, ring.bar:GetRotation())
      end)

      it("gives no ring to a prompt without hold, and the second ring leaves the first prompt alone", function()
        local footer = HoldFooter()
        assert.is_nil(footer.prompts[1].ring)
        assert.is_nil(footer.prompts[1].icon.textures[2])
        UI.SetFooterPrompts(footer, Hold(true, false))
        UI.SetHoldProgress(footer, 1, 0.5) -- no ring: nothing happens, no error
        assert.equal(1, #footer.prompts[1].icon.textures)
      end)

      it("shows the idle ring, then the filling ring at 0 and 0.5", function()
        local footer = HoldFooter()
        UI.SetFooterPrompts(footer, Hold(true, false))
        local ring = footer.prompts[2].ring
        assert.same({ "idleBG", "idle" }, Shown(ring))
        UI.SetHoldProgress(footer, 2, 0)
        assert.same({ "barBG", "glow", "bar", "tip" }, Shown(ring))
        assert.equal(0, ring.bar.radialPercent)
        assert.equal(0, ring.glow:GetAlpha())
        assert.equal(0, ring.tip:GetRotation())
        UI.SetHoldProgress(footer, 2, 0.5)
        assert.equal(0.5, ring.bar.radialPercent)
        assert.equal(0.5, ring.glow:GetAlpha())
        assert.equal(-math.pi, ring.tip:GetRotation())
        UI.SetHoldProgress(footer, 2, nil)
        assert.same({ "idleBG", "idle" }, Shown(ring))
      end)

      it("clamps progress below 0 and above 1, and shows the full ring only for armed", function()
        local footer = HoldFooter()
        UI.SetFooterPrompts(footer, Hold(true, false))
        local ring = footer.prompts[2].ring
        UI.SetHoldProgress(footer, 2, -3)
        assert.same({ 0, 0 }, { ring.bar.radialPercent, ring.glow:GetAlpha() })
        UI.SetHoldProgress(footer, 2, 7)
        assert.same({ 1, 1, -2 * math.pi }, { ring.bar.radialPercent, ring.glow:GetAlpha(), ring.tip:GetRotation() })
        assert.same({ "barBG", "glow", "bar", "tip" }, Shown(ring)) -- a progress of 1 keeps the tip
        UI.SetFooterPrompts(footer, Hold(true, true))
        assert.same({ "barBG", "glow", "bar" }, Shown(ring))
        assert.equal(1, ring.bar.radialPercent)
        assert.equal(1, ring.glow:GetAlpha())
        UI.SetHoldProgress(footer, 2, nil)
        UI.SetFooterPrompts(footer, Hold(true, false))
        assert.same({ "idleBG", "idle" }, Shown(ring))
      end)

      it("draws no ring while disabled, with or without progress, and the idle ring when enabled again", function()
        local footer = HoldFooter()
        UI.SetFooterPrompts(footer, Hold(false, false))
        local ring = footer.prompts[2].ring
        assert.same({}, Shown(ring))
        UI.SetHoldProgress(footer, 2, 0.5)
        assert.same({}, Shown(ring))
        UI.SetFooterPrompts(footer, Hold(true, false))
        assert.same({ "idleBG", "idle" }, Shown(ring))
        UI.SetHoldProgress(footer, 2, 0.5)
        UI.SetFooterPrompts(footer, Hold(false, true)) -- disabled wins over armed
        assert.same({}, Shown(ring))
        UI.SetFooterPrompts(footer, Hold(true, false))
        assert.same({ "idleBG", "idle" }, Shown(ring))
      end)

      it("starts again from the idle ring after the prompt or footer was hidden", function()
        local footer = HoldFooter()
        UI.SetFooterPrompts(footer, Hold(true, false))
        local ring = footer.prompts[2].ring
        UI.SetHoldProgress(footer, 2, 0.5)
        UI.SetFooterPrompts(footer, { Hold(true, false)[1] })
        assert.same({}, Shown(ring))
        UI.SetHoldProgress(footer, 2, 0.5) -- not showing: ignored
        assert.same({}, Shown(ring))
        UI.SetFooterPrompts(footer, Hold(true, false))
        assert.same({ "idleBG", "idle" }, Shown(ring))
        UI.SetHoldProgress(footer, 2, 0.5)
        UI.HideFooter(footer)
        UI.SetFooterPrompts(footer, Hold(true, false))
        assert.same({ "idleBG", "idle" }, Shown(ring))
      end)

      it("keeps the width and the text position for Hold and Release, and colours the armed label", function()
        local footer = HoldFooter()
        local items = Hold(true, false)
        items[2].armedLabel = "Release: Buyout now" -- the wider one
        UI.SetFooterPrompts(footer, items)
        local width, point = footer:GetWidth(), footer.prompts[2].icon.points[1]
        local text = footer.prompts[2].text
        assert.equal("Hold: Buy", text:GetText())
        assert.same({ 1, 0.82, 0, 1 }, { text:GetTextColor() })
        assert.equal(10 + (24 + 4 + 48) + 15 + (24 + 4 + 6 * #"Release: Buyout now") + 10, width)
        items[2].armed = true
        assert.is_true(UI.SetFooterPrompts(footer, items))
        assert.equal("Release: Buyout now", text:GetText())
        assert.same({ 1, 1, 1, 1 }, { text:GetTextColor() }) -- white without the colour object
        assert.equal(width, footer:GetWidth())
        assert.same(point, footer.prompts[2].icon.points[1])
        _G.HIGHLIGHT_FONT_COLOR = { GetRGB = function() return 0.4, 0.5, 0.6 end }
        UI.SetFooterPrompts(footer, items, true)
        assert.same({ 0.4, 0.5, 0.6, 1 }, { text:GetTextColor() })
        items[2].armed = false
        UI.SetFooterPrompts(footer, items)
        assert.same({ 1, 0.82, 0, 1 }, { text:GetTextColor() })
        -- the shorter armed label still reserves the wider hold label
        items[2].armedLabel, items[2].armed = "Go", true
        UI.SetFooterPrompts(footer, items)
        assert.equal(10 + (24 + 4 + 48) + 15 + (24 + 4 + 54) + 10, footer:GetWidth())
      end)

      it("draws no ring, and raises nothing, for each missing atlas", function()
        for _, name in ipairs(PIECES) do
          wow.knownAtlases[ATLAS[name]] = nil
          local footer
          assert.has_no.errors(function()
            footer = HoldFooter()
            UI.SetFooterPrompts(footer, Hold(true, true))
            UI.SetHoldProgress(footer, 2, 0.5)
          end)
          assert.is_nil(footer.prompts[2].ring, name)
          assert.equal("Release: Buy", footer.prompts[2].text:GetText())
          assert.is_true(footer.prompts[2].text:IsShown())
          wow.knownAtlases[ATLAS[name]] = true
        end
      end)

      it("draws no ring, and raises nothing, without the radial call", function()
        wow.radialMissing = true
        local footer
        assert.has_no.errors(function()
          footer = HoldFooter()
          UI.SetFooterPrompts(footer, Hold(true, false))
          UI.SetHoldProgress(footer, 2, 0.5)
        end)
        assert.is_nil(footer.prompts[2].ring)
        assert.equal("Hold: Buy", footer.prompts[2].text:GetText())
      end)

      it("redraws nothing for the same items, and redraws when only armed or armedLabel changes", function()
        local footer = HoldFooter()
        local items = Hold(true, false)
        assert.is_true(UI.SetFooterPrompts(footer, items))
        assert.is_false(UI.SetFooterPrompts(footer, Hold(true, false)))
        assert.is_true(UI.SetFooterPrompts(footer, Hold(true, true)))
        assert.is_false(UI.SetFooterPrompts(footer, Hold(true, true)))
        local changed = Hold(true, true)
        changed[2].armedLabel = "Release: Buy!"
        assert.is_true(UI.SetFooterPrompts(footer, changed))
      end)

      it("draws a prompt without hold or the new fields exactly as before", function()
        local footer = HoldFooter()
        UI.SetFooterPrompts(footer, { { label = "Quantity", enabled = true } })
        assert.equal(10 + 24 + 4 + 48 + 10, footer:GetWidth())
        assert.same({ 1, 0.82, 0, 1 }, { footer.prompts[1].text:GetTextColor() })
      end)
    end)

    describe("HideFooter", function()
      it("hides the footer and makes the same items redraw", function()
        local footer = NewFooter()
        local items = { { label = "Okay", enabled = true } }
        UI.SetFooterPrompts(footer, items)
        UI.HideFooter(footer)
        assert.is_false(footer:IsShown())
        assert.is_true(UI.SetFooterPrompts(footer, items))
        assert.is_true(footer:IsShown())
      end)
    end)
  end)

  describe("IsGamepadStyle", function()
    it("is false without C_InputInterfaceStyle", function()
      assert.is_false(UI.IsGamepadStyle())
    end)

    it("follows the client's input style", function()
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      assert.is_true(UI.IsGamepadStyle())
      wow.SetInputStyle("Mkb")
      assert.is_false(UI.IsGamepadStyle())
    end)

    it("is false when Enum has no Gamepad type", function()
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      _G.Enum = {}
      assert.is_false(UI.IsGamepadStyle())
    end)
  end)
end)
