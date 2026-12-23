-- The ring editor's window, header, bottom strip, sounds and focus glow (spec 033 T5).
local wow = require("tests.wow_stubs")

local OPEN, CLOSE = 839, 840 -- SOUNDKIT.IG_CHARACTER_INFO_OPEN / _CLOSE (SoundKitConstants.lua:36-37)
local GLOW_ATLAS = "gamepad-uiframemetal-largeportrait-focus"
local COLOR_CVAR = "GamepadFocusStateColor"

describe("RingEditor window (spec 033 T5)", function()
  local ns, Editor

  local function Item(id) return { kind = "item", id = id } end

  local function Slices(count)
    local slices = {}
    for i = 1, count do slices[i] = Item(100 + i) end
    return slices
  end

  -- `counts`: the slice count of each ring ("1", "2", ...).
  local function Init(counts)
    local list = {}
    for i, count in ipairs(counts or {}) do list[i] = { id = tostring(i), slices = Slices(count) } end
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    Editor = ns.RingEditor
    wow.sounds = {}
  end

  local function W() return Editor.GetWidgets() end
  local function Frame() return Editor.GetFrame() end
  local function Sounds()
    local out = {}
    for n, sound in ipairs(wow.sounds) do out[n] = sound.id end
    return out
  end
  local function Gamepad()
    wow.knownAtlases[GLOW_ATLAS] = true
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
  end

  describe("size and place (AC1)", function()
    local function Anchor(offset) return { "TOPLEFT", _G.UIParent, "CENTER", offset, 228 } end

    local function AssertPlace(offset)
      assert.same({ 640, 456 }, { Frame():GetSize() })
      assert.same(Anchor(offset), { Frame():GetPoint(1) })
      assert.equal(1, Frame():GetNumPoints())
      assert.equal("Sofabound Rings", Frame().TitleContainer.TitleText:GetText())
    end

    it("is 640 by 456 at one left-edge anchor in browse, rename, confirm and move", function()
      Init({ 2, 0 })
      assert.is_true(Editor.Open())
      AssertPlace(-525)
      W().buttons[3]:Click() -- Change Name
      assert.is_true(Editor.IsRenaming())
      AssertPlace(-525)
      Editor.Open()
      W().buttons[1]:Click() -- Delete
      assert.equal("confirm", Editor.GetState().mode)
      AssertPlace(-525)
      Editor.Open()
      wow.PressKey("PADDRIGHT")
      wow.PressKey("PAD1") -- pick up
      assert.equal("move", Editor.GetState().mode)
      AssertPlace(-525)
    end)

    it("is also 640 by 456 with no ring", function()
      Init({})
      assert.is_true(Editor.Open())
      AssertPlace(-525)
    end)

    it("on a parent under 1050 wide, its left edge is the parent's left edge", function()
      Init({ 2 })
      _G.UIParent:SetSize(800, 600)
      assert.is_true(Editor.Open())
      AssertPlace(-400)
      Editor.Close()
      _G.UIParent:SetSize(1050, 600)
      Editor.Open()
      AssertPlace(-525)
      Editor.Close()
      _G.UIParent:SetSize(1920, 1080) -- read again at each open
      Editor.Open()
      AssertPlace(-525)
    end)

    it("a parent with no width known gives the wide place", function()
      Init({ 2 })
      _G.UIParent:SetSize(nil, nil)
      assert.is_true(Editor.Open())
      AssertPlace(-525)
    end)

    it("the ring list's inset is at (8, -58), 200 by 358, and the old rows sit inside it", function()
      Init({ 2, 1 })
      Editor.Open()
      local inset = Frame().tabInset
      assert.same({ "TOPLEFT", Frame(), "TOPLEFT", 8, -58 }, { inset:GetPoint(1) })
      assert.same({ 200, 358 }, { inset:GetSize() })
      for _, tab in ipairs(W().tabs) do
        local _, _, _, x, y = tab:GetPoint(1)
        assert.is_true(x >= 8 and x + tab:GetWidth() <= 8 + 200)
        assert.is_true(y <= -58 and y - tab:GetHeight() >= -58 - 358)
      end
    end)

    it("the Add picker leaves the size and anchor alone (spec 033 T8)", function()
      Init({ 1 })
      Editor.Open()
      W().slots[2]:Click()
      assert.equal("picker", Editor.GetState().mode)
      assert.same({ 640, 456 }, { Frame():GetSize() })
      assert.same(Anchor(-525), { Frame():GetPoint(1) })
    end)
  end)

  describe("header", function()
    local function Header() return Frame().header end

    it("shows the ring's icon in slot art, its name and the slot count, at 0, 5 and 8 slices", function()
      Init({ 0, 5, 8 })
      wow.knownAtlases["UI-HUD-ActionBar-IconFrame-Background"] = true
      wow.knownAtlases["UI-HUD-ActionBar-IconFrame"] = true
      Editor.Open()
      for i, count in ipairs({ 0, 5, 8 }) do
        W().tabs[i]:Click()
        local header = Header()
        assert.is_true(header:IsShown())
        assert.equal(count .. "/8 Slots Used", header.count:GetText())
        assert.equal(ns.Rings.All()[i].names.display, header.name:GetText())
      end
    end)

    it("is placed and styled as the design says", function()
      Init({ 3 })
      wow.knownAtlases["UI-HUD-ActionBar-IconFrame-Background"] = true
      wow.knownAtlases["UI-HUD-ActionBar-IconFrame"] = true
      Editor.Open()
      local header = Header()
      assert.same({ "TOPLEFT", Frame(), "TOPLEFT", 216, -64 }, { header:GetPoint(1) })
      assert.same({ 44, 44 }, { header.icon:GetSize() })
      assert.equal(ns.Rings.All()[1].record and ns.Rings.WantedIcon(ns.Rings.All()[1].record), header.icon:GetTexture())
      assert.same({ "TOPLEFT", header.icon, "TOPLEFT", -2, 2 }, { header.background:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", header.icon, "BOTTOMRIGHT", 2, -2 }, { header.border:GetPoint(2) })
      assert.equal("UI-HUD-ActionBar-IconFrame-Background", header.background:GetAtlas())
      assert.equal("UI-HUD-ActionBar-IconFrame", header.border:GetAtlas())
      assert.equal("BACKGROUND", header.background.layer)
      assert.equal("OVERLAY", header.border.layer)
      assert.same({ "GameFontNormalLarge", 1, 340, "LEFT" },
        { header.name.template, header.name:GetMaxLines(), header.name:GetWidth(), header.name:GetJustifyH() })
      assert.same({ "TOPLEFT", Frame(), "TOPLEFT", 274, -68 }, { header.name:GetPoint(1) })
      assert.equal("GameFontHighlightSmall", header.count.template)
      local point, rel, relPoint, x, y = header.count:GetPoint(1)
      assert.same({ "TOPLEFT", header.name, "BOTTOMLEFT", 0, -4 }, { point, rel, relPoint, x, y })
    end)

    it("takes no mouse and no focus", function()
      Init({ 3 })
      Editor.Open()
      assert.is_false(Header():IsMouseEnabled())
      for _, button in ipairs(W().buttons) do assert.not_equal(Header(), button) end
    end)

    it("is hidden with no ring, and with the last ring deleted", function()
      Init({})
      Editor.Open()
      assert.is_false(Header():IsShown())
      Init({ 1 })
      Editor.Open()
      assert.is_true(Header():IsShown())
      assert.is_true(ns.Rings.Delete("1"))
      assert.is_false(Header():IsShown())
    end)

    it("stays while the picker or a confirm is open", function()
      Init({ 1 })
      Editor.Open()
      W().slots[2]:Click()
      assert.is_true(Header():IsShown())
      W().picker.cancel:Click()
      W().buttons[1]:Click()
      assert.equal("confirm", Editor.GetState().mode)
      assert.is_true(Header():IsShown())
    end)
  end)

  describe("bottom strip", function()
    it("is Delete, Clear, Change Name with the template's fonts and a 22 px height", function()
      Init({ 2 })
      Editor.Open()
      local buttons, frame = W().buttons, Frame()
      assert.same({ "delete", "clear", "rename" },
        { buttons[1].buttonName, buttons[2].buttonName, buttons[3].buttonName })
      assert.same({ "Delete", "Clear", "Change Name" },
        { buttons[1]:GetText(), buttons[2]:GetText(), buttons[3]:GetText() })
      assert.same({ "BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 10 }, { buttons[1]:GetPoint(1) })
      assert.same({ "BOTTOMLEFT", buttons[1], "BOTTOMRIGHT", 2, 0 }, { buttons[2]:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -11, 10 }, { buttons[3]:GetPoint(1) })
      for _, button in ipairs(buttons) do
        assert.equal(22, button:GetHeight())
        assert.same({ "GameFontNormal", "GameFontHighlight", "GameFontDisable" },
          { button.normalFont, button.highlightFont, button.disabledFont })
      end
    end)

    it("is text width plus 40, at least 80", function()
      Init({ 2 })
      Editor.Open()
      -- The stub measures 6 px a character: "Delete" 36 and "Clear" 30 are under the minimum.
      assert.equal(80, W().buttons[1]:GetWidth())
      assert.equal(80, W().buttons[2]:GetWidth())
      assert.equal(math.max(80, 6 * #"Change Name" + 40), W().buttons[3]:GetWidth())
      assert.equal(106, W().buttons[3]:GetWidth())
    end)

    it("grows with a long label and keeps it inside the button", function()
      _G.DELETE = "Supprimer definitivement"
      Init({ 2 })
      Editor.Open()
      local delete = W().buttons[1]
      assert.equal("Supprimer definitivement", delete:GetText())
      assert.equal(6 * #"Supprimer definitivement" + 40, delete:GetWidth())
      assert.equal(delete:GetWidth() - 8, delete.label:GetWidth())
      -- Clear follows the longer Delete.
      assert.same({ "BOTTOMLEFT", delete, "BOTTOMRIGHT", 2, 0 }, { W().buttons[2]:GetPoint(1) })
      _G.DELETE = nil
    end)

    it("Clear's cover still follows Clear", function()
      Init({ 0 })
      Editor.Open()
      assert.equal(W().buttons[2], W().buttons[2].cover.allPoints)
    end)

    it("the flat buttons (no template) fit their text too", function()
      Init({ 2 })
      wow.missingTemplates.UIPanelButtonTemplate = true
      Editor.Open()
      for _, button in ipairs(W().buttons) do
        assert.is_false(button.templated)
        assert.equal(math.max(80, 6 * #button.label:GetText() + 40), button:GetWidth())
        assert.equal(22, button:GetHeight())
        assert.equal("GameFontNormal", button.label.template)
      end
    end)
  end)

  describe("Settings button (spec 038)", function()
    local function Settings() return W().settings end

    -- The control the focus arrow points at, or nil.
    local function ArrowOn()
      local arrow = W().arrow
      return arrow:IsVisible() and select(2, arrow:GetPoint(1)) or nil
    end

    it("is 80 by 22 at the top right, with the client's word, with and without rings", function()
      for _, counts in ipairs({ { 2 }, {} }) do
        Init(counts)
        Editor.Open()
        assert.is_true(Settings():IsVisible())
        assert.is_true(Settings().templated)
        assert.equal("Settings", Settings():GetText())
        assert.same({ 80, 22 }, { Settings():GetSize() })
        assert.same({ "TOPRIGHT", Frame(), "TOPRIGHT", -11, -30 }, { Settings():GetPoint(1) })
      end
      _G.SETTINGS = "Optionen"
      finally(function() _G.SETTINGS = nil end)
      Init({})
      Editor.Open()
      assert.equal("Optionen", Settings():GetText())
    end)

    it("the flat button works and shows its band on focus", function()
      Init({ 1 })
      Gamepad()
      wow.missingTemplates.UIPanelButtonTemplate = true
      Editor.Open()
      wow.PressKey("PADDRIGHT")
      assert.is_false(Settings().band:IsShown())
      wow.PressKey("PADDUP")
      assert.is_true(Settings().band:IsShown())
      Settings():Click()
      assert.is_true(ns.SettingsWindow.IsShown())
    end)

    it("shows the arrow and its own highlight on focus, in the gamepad style only", function()
      for _, counts in ipairs({ { 2 }, {} }) do
        Init(counts)
        Gamepad()
        Editor.Open()
        wow.PressKey("PADDRIGHT")
        if counts[1] then
          assert.are_not.equal(Settings(), ArrowOn())
          wow.PressKey("PADDUP")
        end
        assert.equal(Settings(), ArrowOn())
        assert.is_true(Settings().highlightLocked)
        wow.SetInputStyle("Mkb")
        Editor.Refresh(true)
        assert.is_nil(ArrowOn())
        assert.is_false(Settings().highlightLocked)
        wow.SetInputStyle("Gamepad")
        Editor.Refresh(true)
        assert.equal(Settings(), ArrowOn())
        wow.PressKey(counts[1] and "PADDDOWN" or "PADDLEFT")
        assert.equal(counts[1] and W().slots[1].icon or W().newRing, ArrowOn())
        assert.is_false(Settings().highlightLocked)
        wow.PressKey(counts[1] and "PADDUP" or "PADDRIGHT")
        Editor.Close()
        assert.is_false(Settings().highlightLocked)
      end
    end)

    it("a click opens Settings; not with a popup, the Style list or a move open", function()
      local modes = {
        picker = function() W().slots[3]:Click() end,
        confirm = function() W().buttons[1]:Click() end,
        rename = function() W().buttons[3]:Click() end,
        styleList = function() W().style.box:Click() end,
        move = function() W().slots[1]:Click() end,
      }
      for mode, enter in pairs(modes) do
        Init({ 2 })
        Editor.Open()
        enter()
        assert.is_true(Editor.IsRenaming() or Editor.GetState().mode == mode, mode)
        Settings():Click()
        assert.is_false(ns.SettingsWindow.IsShown(), mode)
        assert.is_true(Editor.IsShown(), mode)
        -- As a click on any other control: it closes the list and ends the move, and leaves a popup.
        assert.equal(mode == "styleList" or mode == "move" or mode == "rename",
          Editor.GetState().mode == "browse", mode)
        assert.equal(mode == "rename", Editor.IsRenaming(), mode)
      end
      Init({ 2 })
      Editor.Open()
      Settings():Click()
      assert.is_true(ns.SettingsWindow.IsShown())
      assert.is_false(Editor.IsShown())
    end)

    it("does nothing in lockdown, and a refusal shows red and keeps the editor open", function()
      Init({ 2 })
      Editor.Open()
      wow.inCombat = true
      Settings():Click()
      assert.is_true(Editor.IsShown())
      wow.inCombat = false
      ns.SettingsWindow.Refusal = function() return "No." end
      local chat = #wow.chat
      Settings():Click()
      assert.is_true(Editor.IsShown())
      assert.is_false(ns.SettingsWindow.IsShown())
      assert.equal("No.", wow.uiErrors[#wow.uiErrors].text)
      assert.equal(1, #wow.uiErrors)
      assert.equal(chat, #wow.chat)
      assert.same({}, wow.blocked)
    end)
  end)

  describe("hint and style row", function()
    it("the hint is the new text, centred in the right pane", function()
      Init({})
      Editor.Open()
      local hint = W().hint
      assert.is_true(hint:IsVisible())
      assert.equal("You have no rings. Choose New Ring to make one.", hint:GetText())
      assert.same({ "CENTER", Frame(), "TOPLEFT", 424, -237 }, { hint:GetPoint(1) })
    end)

    it("the Style row is at (216, -312), 416 wide", function()
      Init({ 1 })
      Editor.Open()
      assert.same({ "TOPLEFT", Frame(), "TOPLEFT", 216, -312 }, { W().style:GetPoint(1) })
      assert.equal(416, W().style:GetWidth())
    end)

    it("the cells and the drop area start at (224, -128)", function()
      Init({ 1 })
      Editor.Open()
      assert.same({ "TOPLEFT", Frame(), "TOPLEFT", 224, -128 }, { W().slots[1]:GetPoint(1) })
      assert.same({ "TOPLEFT", Frame(), "TOPLEFT", 220, -124 }, { ns.RingEditorDrag.DropArea():GetPoint(1) })
    end)
  end)

  describe("sounds (AC18)", function()
    it("play the open sound once on open and the close sound once on close", function()
      Init({ 1 })
      Editor.Open()
      assert.same({ OPEN }, Sounds())
      Editor.Close()
      assert.same({ OPEN, CLOSE }, Sounds())
    end)

    it("play nothing for a close of a window that isn't open or an open that is refused", function()
      Init({ 1 })
      Editor.Close()
      assert.same({}, Sounds())
      wow.inCombat = true
      assert.is_false(Editor.Open())
      assert.same({}, Sounds())
    end)

    it("play nothing more for a second Open while it's shown", function()
      Init({ 1 })
      Editor.Open()
      Editor.Open()
      assert.same({ OPEN }, Sounds())
    end)

    it("play the close sound once on Escape, the close button, B and combat", function()
      for label, Close in pairs({
        Escape = function()
          for _, name in ipairs(UISpecialFrames) do
            if _G[name] and _G[name]:IsShown() then _G[name]:Hide() end
          end
        end,
        ["the close button"] = function() Frame().CloseButton:Click() end,
        B = function() wow.PressKey("PAD2") end,
        combat = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
      }) do
        Init({ 1 })
        Editor.Open()
        wow.sounds = {}
        Close()
        assert.is_false(Editor.IsShown(), label)
        assert.same({ CLOSE }, Sounds(), label)
        wow.inCombat = false
      end
    end)

    it("play both when placing hides the editor and brings it back", function()
      Init({ 1 })
      Editor.Open()
      wow.sounds = {}
      ns.RingEditorInternal.HideForPlacing()
      assert.same({ CLOSE }, Sounds())
      ns.RingEditorInternal.ShowAfterPlacing()
      assert.same({ CLOSE, OPEN }, Sounds())
    end)

    it("raise no error without PlaySound or SOUNDKIT", function()
      Init({ 1 })
      local play, kit = _G.PlaySound, _G.SOUNDKIT
      _G.PlaySound = nil
      assert.has_no.errors(function() Editor.Open() Editor.Close() end)
      _G.PlaySound, _G.SOUNDKIT = play, nil
      assert.has_no.errors(function() Editor.Open() Editor.Close() end)
      _G.SOUNDKIT = { IG_CHARACTER_INFO_OPEN = 839 } -- one name missing
      assert.has_no.errors(function() Editor.Open() Editor.Close() end)
      assert.same({ OPEN }, Sounds())
      _G.SOUNDKIT = kit
    end)
  end)

  describe("focus glow (AC19)", function()
    local function Glow() return Frame().glow end

    it("is the design's atlas, scale and offsets from the NineSlice, at level 505", function()
      Init({ 1 })
      Gamepad()
      Editor.Open()
      local glow, border = Glow(), Frame().NineSlice
      assert.same({ Frame(), 505, false }, { glow:GetParent(), glow:GetFrameLevel(), glow:IsMouseEnabled() })
      assert.same({ "TOPLEFT", border, "TOPLEFT", -20, 24 }, { glow:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", border, "BOTTOMRIGHT", 14, -14 }, { glow:GetPoint(2) })
      assert.same({ GLOW_ATLAS, 0.5 }, { glow.texture:GetAtlas(), glow.texture:GetScale() })
      assert.equal(500, border:GetFrameLevel())
      assert.is_true(glow:IsShown())
    end)

    it("takes the player's focus colour at every show", function()
      Init({ 1 })
      Gamepad()
      for value, color in pairs({ ["1"] = { 1, 0.9, 0.4, 1 }, ["2"] = { 0, 0, 0, 1 }, ["3"] = { 0.3, 0.5, 1, 1 } }) do
        wow.cvars[COLOR_CVAR] = value
        Editor.Open()
        assert.same(color, { Glow().texture:GetVertexColor() }, value)
        Editor.Close()
      end
    end)

    it("is hidden outside the gamepad style, and follows a style change", function()
      Init({ 1 })
      wow.knownAtlases[GLOW_ATLAS] = true
      wow.InstallGamepadUI()
      wow.SetInputStyle("Mkb")
      Editor.Open()
      assert.is_false(Glow():IsShown())
      wow.SetInputStyle("Gamepad")
      Editor.Refresh(true)
      assert.is_true(Glow():IsShown())
      wow.SetInputStyle("Mkb")
      Editor.Refresh(true)
      assert.is_false(Glow():IsShown())
    end)

    it("is hidden when the window closes and while it is hidden for placing", function()
      Init({ 1 })
      Gamepad()
      Editor.Open()
      ns.RingEditorInternal.HideForPlacing()
      assert.is_false(Glow():IsVisible())
      ns.RingEditorInternal.ShowAfterPlacing()
      assert.is_true(Glow():IsShown())
      Editor.Close()
      assert.is_false(Glow():IsShown())
    end)

    it("never shows with the atlas missing", function()
      Init({ 1 })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.knownAtlases[GLOW_ATLAS] = nil
      assert.has_no.errors(function() Editor.Open() end)
      assert.is_false(Glow():IsShown())
      assert.is_nil(Glow().texture)
    end)

    it("is not made on the flat window (no border to anchor to), which still opens and works", function()
      Init({ 2 })
      wow.missingTemplates.ButtonFrameTemplate = true
      Gamepad()
      assert.is_true(Editor.Open())
      assert.is_false(Frame().templated)
      assert.is_nil(Frame().glow)
      assert.same({ 640, 456 }, { Frame():GetSize() })
      assert.is_true(Frame().header:IsShown())
      wow.PressKey("PADDRIGHT")
      assert.equal("slots", Editor.GetState().area)
      wow.PressKey("PAD2")
      wow.PressKey("PAD2")
      assert.is_false(Editor.IsShown())
      assert.same({ OPEN, CLOSE }, Sounds())
    end)
  end)
end)
