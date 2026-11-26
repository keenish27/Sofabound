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

  it("exposes only functions (holds no state)", function()
    assert.is_table(UI)
    for key, value in pairs(UI) do
      assert.is_function(value, "ControllerUI." .. tostring(key))
    end
  end)

  describe("TryCreateFrame", function()
    it("uses the template when it exists", function()
      local frame = UI.TryCreateFrame("Frame", "CouchcraftTestFrame", _G.UIParent, "SmartNavigationIgnoredTemplate")
      assert.equal("SmartNavigationIgnoredTemplate", frame.template)
      assert.equal(frame, _G.CouchcraftTestFrame)
    end)

    it("falls back when the template raises", function()
      local before = #wow.frames
      local frame = UI.TryCreateFrame("Button", "CouchcraftTestButton", _G.UIParent, "NoSuchTemplate",
        "SecureActionButtonTemplate")
      assert.equal("SecureActionButtonTemplate", frame.template)
      assert.equal(before + 1, #wow.frames) -- the failed try created nothing
    end)
  end)

  describe("NewSecureClickButton", function()
    it("is a 1x1, transparent, mouse-off, shown, protected button on UIParent with no points", function()
      local button = UI.NewSecureClickButton("CouchcraftTestSecure")
      assert.equal(button, _G.CouchcraftTestSecure)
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
      local button = UI.NewSecureClickButton("CouchcraftTestSecure")
      assert.equal("click", button:GetAttribute("type"))
      assert.is_true(button:GetAttribute("useOnKeyDown"))
      assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
      assert.is_nil(button:GetAttribute("clickbutton"))
    end)

    it("runs PostClick after the delegated click, and never sets a PreClick", function()
      local log = {}
      local target = _G.CreateFrame("Button", nil, _G.UIParent)
      target:SetScript("OnClick", function() log[#log + 1] = wow.inSecureClick and "target(secure)" or "target" end)
      local button = UI.NewSecureClickButton("CouchcraftTestSecure", function() log[#log + 1] = "post" end)
      assert.is_nil(button:GetScript("PreClick"))
      UI.SetClickTarget(button, target)
      button:Click("LeftButton", true)
      assert.same({ "target(secure)", "post" }, log)
      assert.equal(1, #wow.secureClicks)
    end)

    it("sets no PostClick when postClick isn't a function", function()
      local button = UI.NewSecureClickButton("CouchcraftTestSecure", "not a function")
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
      local button = UI.NewSecureClickButton("CouchcraftTestSecure")
      assert.equal("SecureActionButtonTemplate", button.template)
      assert.is_true(button.protected)
      assert.equal(_G.UIParent, button:GetParent())
      assert.equal("click", button:GetAttribute("type"))
    end)
  end)

  describe("SetClickTarget", function()
    it("writes the clickbutton attribute only when it changes", function()
      local button = UI.NewSecureClickButton("CouchcraftTestSecure")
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
      return UI.NewKeyIcon("CouchcraftTestIcon", _G.UIParent, "PAD1", "A")
    end

    it("builds a plain 26x26 frame with an icon texture, a label and the binding key", function()
      local icon = NewIcon()
      assert.equal(icon, _G.CouchcraftTestIcon)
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
