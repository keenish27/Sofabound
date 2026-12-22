-- The editor's docked popup (Add), the centred dialog (Rename, Delete, Clear) and the dim (spec 033 T7, F4).
-- The expected numbers are the spec's Design "Docked popup", "Centred dialog", "Focus glow" and "Sounds".
local wow = require("tests.wow_stubs")

local OPEN, BUTTON = 839, 798 -- IG_CHARACTER_INFO_OPEN, GS_TITLE_OPTION_OK (SoundKitConstants.lua:7, :36)
local MENU_OPEN, MENU_CLOSE = 850, 851 -- IG_MAINMENU_OPEN, _CLOSE (SoundKitConstants.lua:42-43)
local DIALOG_BORDER = {
  topLeft = "UI-Frame-DiamondMetal-CornerTopLeft", topRight = "UI-Frame-DiamondMetal-CornerTopRight",
  bottomLeft = "UI-Frame-DiamondMetal-CornerBottomLeft", bottomRight = "UI-Frame-DiamondMetal-CornerBottomRight",
  top = "_UI-Frame-DiamondMetal-EdgeTop", bottom = "_UI-Frame-DiamondMetal-EdgeBottom",
  left = "!UI-Frame-DiamondMetal-EdgeLeft", right = "!UI-Frame-DiamondMetal-EdgeRight",
}
local DARK = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
local DIALOG_GLOW = "gamepad-uiframediamondmetal-focus-small"
local BORDER = {
  topLeft = "macropopup-topleft", topRight = "macropopup-topright", bottomLeft = "macropopup-bottomleft",
  bottomRight = "macropopup-bottomright", top = "_macropopup-top", bottom = "_macropopup-bottom",
  left = "!macropopup-left", right = "!macropopup-right",
}
local BARE_CORNER = "macropopup-bottomright-nobuttons"
local EDITOR_GLOW, POPUP_GLOW = "gamepad-uiframemetal-largeportrait-focus", "gamepad-uiframemetal-focus"

describe("RingEditorPopup (spec 033 T7)", function()
  local ns, Editor, Popup

  local function Item(id) return { kind = "item", id = id } end

  -- `counts`: the slice count of each ring ("1", "2", ...), `opts.noArt`: no popup atlases,
  -- `opts.words`: client strings set before the window (and its button labels) is made.
  local function Init(counts, opts)
    opts = opts or {}
    local list = {}
    for i, count in ipairs(counts or {}) do
      local slices = {}
      for n = 1, count do slices[n] = Item(100 + n) end
      list[i] = { id = tostring(i), slices = slices }
    end
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    Editor, Popup = ns.RingEditor, ns.RingEditorPopup
    for id = 101, 110 do wow.items[id] = { spell = true, name = "Item " .. id, icon = 1000 + id, count = 1 } end
    wow.items[222] = { spell = true, name = "Healing Potion", icon = 1002, count = 3 }
    wow.InstallGamepadUI()
    if opts.missingDark then wow.missingTextures = { [DARK] = true } end
    if opts.noInputBox then wow.missingTemplates.InputBoxTemplate = true end
    if opts.noButtonTemplate then wow.missingTemplates.UIPanelButtonTemplate = true end
    wow.SetInputStyle(opts.style or "Gamepad")
    for name, value in pairs(opts.words or {}) do _G[name] = value end
    if not opts.noArt then
      for _, atlas in pairs(BORDER) do wow.knownAtlases[atlas] = true end
      for _, atlas in pairs(DIALOG_BORDER) do wow.knownAtlases[atlas] = true end
      wow.knownAtlases[BARE_CORNER] = true
      wow.knownAtlases[EDITOR_GLOW], wow.knownAtlases[POPUP_GLOW] = true, true
      wow.knownAtlases["gamepad-uiframediamondmetal-focus-small"] = true
    end
    assert.is_true(Editor.Open())
    wow.sounds = {}
  end

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Frame() return Editor.GetFrame() end
  local function Press(...) for _, key in ipairs({ ... }) do wow.PressKey(key) end end
  local function Saved(i) return SofaboundCharDB.rings.list[i] end
  local function Count(i) return #Saved(i).slices end
  local function Sounds()
    local out = {}
    for n, sound in ipairs(wow.sounds) do out[n] = sound.id end
    return out
  end

  -- Buttons in focus order: 1 Delete, 2 Clear, 3 Change Name.
  local function ToButton(n)
    State().area, State().button = "buttons", n
    Press("PAD1")
  end
  local function Delete() ToButton(1) end
  local function Clear() ToButton(2) end
  local function Rename() ToButton(3) end
  -- The Add picker, on the empty slot after ring 1's slices (ring 1 selected).
  local function ToAdd()
    State().area, State().tab = "tabs", 1
    Press("PAD1")
    State().area, State().slot = "slots", Count(1) + 1
    Press("PAD1")
    assert.equal("add", Popup.Kind())
  end

  -- `count` rings of one slice, with ring `pick` selected.
  local function InitOn(count, pick)
    local counts = {}
    for i = 1, count do counts[i] = 1 end
    Init(counts)
    for _ = 2, pick do Press("PADDDOWN") end
    Press("PAD1")
    assert.equal(pick, State().selected)
  end

  -- A release on the dimmed editor with the pointer over `target`.
  local function ClickDim(target, button)
    wow.SetMouseOver(target)
    W().dim.scripts.OnMouseUp(W().dim, button or "LeftButton")
    wow.SetMouseOver()
  end

  local function Closed()
    assert.is_false(Popup.IsOpen())
    assert.is_false(W().popup:IsShown())
    assert.is_false(W().dialog:IsShown())
    assert.is_false(W().dim:IsShown())
    assert.is_false(W().confirm:IsShown())
    assert.is_false(W().rename:IsShown())
    assert.equal("browse", State().mode)
    assert.is_false(Editor.IsRenaming())
  end

  describe("place, size and corner art (AC5)", function()
    it("is docked to the editor's top right, clamped, with a border of the popup atlases", function()
      Init({ 1 })
      ToAdd()
      local popup = W().popup
      assert.same({ "TOPLEFT", Frame(), "TOPRIGHT", 0, 0 }, { popup:GetPoint(1) })
      assert.equal(1, popup:GetNumPoints())
      assert.is_true(popup:IsClampedToScreen())
      assert.equal(Frame(), popup:GetParent())
      for key, atlas in pairs(BORDER) do assert.equal(atlas, popup.border[key]:GetAtlas(), key) end
      assert.same({ 0, 0, 0, 0.8 }, popup.background.colorTexture)
      assert.same({ "TOPLEFT", popup, "TOPLEFT", 7, -7 }, { popup.background:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", popup, "BOTTOMRIGHT", -7, 7 }, { popup.background:GetPoint(2) })
    end)

    it("the dialog is 320 x 136 for Rename and 320 x 110 for Delete and Clear, centred on the screen", function()
      Init({ 1 })
      local dialog = W().dialog
      for _, case in ipairs({ { Rename, 136 }, { Delete, 110 }, { Clear, 110 } }) do
        State().area = "tabs"
        case[1]()
        assert.same({ 320, case[2] }, { dialog:GetSize() })
        assert.same({ "CENTER", UIParent, "CENTER", 0, 0 }, { dialog:GetPoint(1) })
        assert.equal(1, dialog:GetNumPoints())
        assert.is_true(dialog:IsShown())
        assert.is_false(W().popup:IsShown())
        Press("PAD2")
      end
    end)

    it("the dialog is a plain child of the editor: DIALOG, level 520 above the dim, clamped, mouse on", function()
      Init({ 1 })
      Delete()
      local dialog = W().dialog
      assert.equal(Frame(), dialog:GetParent())
      assert.equal("DIALOG", dialog:GetFrameStrata())
      assert.equal(520, dialog:GetFrameLevel())
      assert.equal(510, W().dim:GetFrameLevel())
      assert.is_true(dialog:IsClampedToScreen())
      assert.is_true(dialog:IsMouseEnabled())
      assert.is_nil(dialog.template) -- no Blizzard template
      -- Its children are made above it.
      assert.is_true(W().confirm:GetFrameLevel() >= 520)
      assert.is_true(W().rename.ok:GetFrameLevel() >= 520)
    end)

    it("the dialog's border is the dialog atlases over the dark background, shared with the Place panel", function()
      Init({ 1 })
      Delete()
      local dialog = W().dialog
      for key, atlas in pairs(DIALOG_BORDER) do assert.equal(atlas, dialog.border[key]:GetAtlas(), key) end
      assert.equal(DARK, dialog.background.texture)
      assert.same({ "TOPLEFT", dialog, "TOPLEFT", 7, -7 }, { dialog.background:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -7, 7 }, { dialog.background:GetPoint(2) })
    end)

    it("Open takes a size and whether it has buttons: the bare corner without", function()
      Init({ 1 })
      assert.is_true(Popup.Open("add", 410, 456, false))
      assert.same({ 410, 456 }, { W().popup:GetSize() })
      assert.equal(BARE_CORNER, W().popup.border.bottomRight:GetAtlas())
      assert.is_true(Popup.Open("add", 360, 110, true))
      assert.equal("macropopup-bottomright", W().popup.border.bottomRight:GetAtlas())
      assert.is_false(Popup.Open("nothing"))
    end)

    it("keeps the corner it has when the other atlas is missing", function()
      Init({ 1 })
      wow.knownAtlases[BARE_CORNER] = nil
      Popup.Open("add", 360, 110, false)
      assert.equal("macropopup-bottomright", W().popup.border.bottomRight:GetAtlas())
    end)

    it("opening one kind replaces another: one content at a time", function()
      Init({ 1 })
      Rename()
      assert.is_true(W().rename:IsShown())
      assert.is_false(W().confirm:IsShown())
      Popup.Open("confirm")
      assert.is_false(W().rename:IsShown())
      assert.is_true(W().confirm:IsShown())
      assert.equal("confirm", Popup.Kind())
    end)

    it("switching between the dialog and Add never leaves two frames shown", function()
      Init({ 1 })
      Delete()
      assert.is_true(W().dialog:IsShown())
      assert.is_false(W().popup:IsShown())
      Popup.Open("add") -- not reachable by keys without a close; the frames must still swap
      assert.is_false(W().dialog:IsShown())
      assert.is_true(W().popup:IsShown())
      assert.is_false(W().confirm:IsShown())
      assert.same({ "popup" }, (function()
        local out = {}
        if W().popup:IsShown() then out[#out + 1] = "popup" end
        if W().dialog:IsShown() then out[#out + 1] = "dialog" end
        return out
      end)())
      Popup.Open("rename")
      assert.is_true(W().dialog:IsShown())
      assert.is_false(W().popup:IsShown())
      Press("PAD2")
      Closed()
      ToAdd()
      assert.is_true(W().popup:IsShown())
      assert.is_false(W().dialog:IsShown())
      Press("PAD2")
      Closed()
      Delete()
      assert.is_true(W().dialog:IsShown())
      assert.is_false(W().popup:IsShown())
    end)

    it("never changes the editor's size or anchor, and the slots stay shown", function()
      Init({ 2 })
      local size, point = { Frame():GetSize() }, { Frame():GetPoint(1) }
      for _, open in ipairs({ Rename, Delete, Clear }) do
        open()
        assert.same(size, { Frame():GetSize() })
        assert.same(point, { Frame():GetPoint(1) })
        assert.equal(1, Frame():GetNumPoints())
        for _, slot in ipairs(W().slots) do assert.is_true(slot:IsVisible()) end
        assert.is_true(W().style:IsVisible())
        for _, button in ipairs(W().buttons) do assert.is_true(button:IsVisible()) end
        Press("PAD2")
        State().area = "tabs"
      end
    end)

    it("is above the dim, the raised card, the editor's border, glow and arrow", function()
      Init({ 1 })
      Delete()
      local popup = W().dialog:GetFrameLevel()
      assert.is_true(popup > W().dim:GetFrameLevel())
      assert.is_true(popup > W().tabs[1]:GetFrameLevel())
      assert.is_true(popup > Frame().NineSlice:GetFrameLevel())
      assert.is_true(popup > Frame().glow:GetFrameLevel())
      assert.is_true(popup > W().arrow:GetFrameLevel())
      assert.is_true(W().dialog:IsMouseEnabled())
    end)

    it("without the popup atlases: the fallback panel over black, and it still works", function()
      Init({ 1 }, { noArt = true })
      Delete()
      local dialog = W().dialog
      assert.is_false(dialog.border)
      assert.equal("InsetFrameTemplate", dialog.fallback.template)
      assert.same({ 0, 0, 0, 0.8 }, dialog.fallback.black.colorTexture)
      Press("PAD2")
      Closed()
      ToAdd()
      local popup = W().popup
      assert.is_false(popup.border)
      assert.equal("InsetFrameTemplate", popup.fallback.template)
      assert.same({ 0, 0, 0, 0.8 }, popup.fallback.black.colorTexture)
      Press("PAD2")
      Closed()
    end)

    it("the dialog's background falls back to black when the texture file is missing", function()
      Init({ 1 }, { missingDark = true })
      Delete()
      assert.same({ 0, 0, 0, 0.8 }, W().dialog.background.colorTexture)
    end)

    it("the edit box ends above the refusal line, with or without the input template", function()
      for _, missing in ipairs({ false, true }) do
        Init({ 1 }, { noInputBox = missing })
        assert.equal(not missing, W().rename.editBox.templated and true or false)
        local rename = W().rename
        local _, _, _, _, boxY = rename.editBox:GetPoint(1)
        local _, _, _, _, messageY = rename.message:GetPoint(1)
        assert.is_true(boxY - rename.editBox:GetHeight() >= messageY, tostring(missing))
      end
    end)

    it("Rename's content is at the Design's places: prompt, box, refusal line, Accept and Cancel", function()
      Init({ 1 })
      Rename()
      local rename = W().rename
      assert.equal(W().dialog, rename:GetParent())
      assert.equal("Enter Ring Name (Max 8 Letters or Digits):", rename.header:GetText())
      assert.same({ "TOP", rename, "TOP", 0, -16 }, { rename.header:GetPoint(1) })
      assert.equal(290, rename.header:GetWidth())
      assert.equal("CENTER", rename.header:GetJustifyH())
      assert.equal("GameFontHighlight", rename.header.template)
      assert.equal("InputBoxTemplate", rename.editBox.template)
      assert.same({ 131, 20 }, { rename.editBox:GetSize() })
      assert.same({ "TOPLEFT", rename, "TOPLEFT", 97, -38 }, { rename.editBox:GetPoint(1) })
      assert.same({ "TOP", rename, "TOP", 0, -64 }, { rename.message:GetPoint(1) })
      assert.same({ 290, 26 }, { rename.message:GetSize() })
      assert.equal("CENTER", rename.message:GetJustifyH())
      assert.equal("GameFontRedSmall", rename.message.template)
      assert.same({ "BOTTOM", rename, "BOTTOM", -65, 16 }, { rename.ok:GetPoint(1) })
      assert.same({ "BOTTOM", rename, "BOTTOM", 65, 16 }, { rename.cancel:GetPoint(1) })
      for _, button in ipairs({ rename.ok, rename.cancel }) do assert.same({ 120, 22 }, { button:GetSize() }) end
      assert.equal("Accept", rename.ok:GetText())
      assert.equal("Cancel", rename.cancel:GetText())
      assert.equal(W().dialog, rename:GetParent())
    end)

    it("Rename's flat box (no input template) is centred and 131 wide", function()
      Init({ 1 }, { noInputBox = true })
      Rename()
      local box = W().rename.editBox
      assert.is_falsy(box.templated)
      assert.equal(131, box:GetWidth())
      local _, _, _, x = box:GetPoint(1)
      assert.equal(320, 2 * x + 131 + 1) -- centred within a pixel
    end)

    it("the confirm's question and Yes / No are at the Design's places", function()
      Init({ 1 })
      Delete()
      local confirm = W().confirm
      assert.equal(W().dialog, confirm:GetParent())
      assert.equal("GameFontHighlight", confirm.text.template)
      assert.equal("CENTER", confirm.text:GetJustifyH())
      assert.equal("MIDDLE", confirm.text:GetJustifyV())
      assert.same({ 290, 48 }, { confirm.text:GetSize() })
      assert.same({ "TOP", confirm, "TOP", 0, -16 }, { confirm.text:GetPoint(1) })
      assert.equal("Yes", confirm.ok:GetText())
      assert.equal("No", confirm.cancel:GetText())
      assert.same({ "BOTTOM", confirm, "BOTTOM", -65, 16 }, { confirm.ok:GetPoint(1) })
      assert.same({ "BOTTOM", confirm, "BOTTOM", 65, 16 }, { confirm.cancel:GetPoint(1) })
      for _, button in ipairs({ confirm.ok, confirm.cancel }) do assert.same({ 120, 22 }, { button:GetSize() }) end
    end)

    it("the Add popup keeps its own Cancel (78 x 22) in the docked frame", function()
      Init({ 1 })
      ToAdd()
      local add = W().picker
      assert.equal(W().popup, add:GetParent())
      assert.same({ 78, 22 }, { add.cancel:GetSize() })
      assert.equal("Cancel", add.cancel:GetText())
    end)
  end)

  describe("the dim (AC5)", function()
    it("is shown only with a popup, over the contents and under the title bar", function()
      Init({ 1 })
      assert.is_false(W().dim:IsShown())
      assert.is_true(W().dim:IsMouseEnabled())
      assert.same({ "TOPLEFT", Frame(), "TOPLEFT", 5, -58 }, { W().dim:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", Frame(), "BOTTOMRIGHT", -5, 5 }, { W().dim:GetPoint(2) })
      assert.same({ 0, 0, 0, 0.45 }, W().dim.shade.colorTexture)
      Delete()
      assert.is_true(W().dim:IsShown())
      assert.is_true(W().dim:GetFrameLevel() > W().style:GetFrameLevel())
      Press("PAD2")
      assert.is_false(W().dim:IsShown())
      Rename()
      assert.is_true(W().dim:IsShown())
    end)

    it("draws the selected ring's card above it, and puts the level back afterwards", function()
      Init({ 1, 1, 1 })
      Press("PADDDOWN", "PAD1") -- select ring 2
      local card, other = W().tabs[2], W().tabs[1]
      local before, otherBefore = card:GetFrameLevel(), other:GetFrameLevel()
      assert.equal(2, State().selected)
      for _, open in ipairs({ Delete, Clear, Rename }) do
        open()
        assert.is_true(card:GetFrameLevel() > W().dim:GetFrameLevel())
        assert.is_true(card:GetFrameLevel() < W().dialog:GetFrameLevel())
        assert.equal(otherBefore, other:GetFrameLevel())
        assert.is_true(card.selected:IsShown())
        Press("PAD2")
        assert.equal(before, card:GetFrameLevel())
        State().area = "tabs"
      end
    end)

    it("restores the level when the editor closes with the popup open", function()
      Init({ 1 })
      local before = W().tabs[1]:GetFrameLevel()
      Delete()
      Editor.Close()
      assert.equal(before, W().tabs[1]:GetFrameLevel())
      assert.is_false(W().dim:IsShown())
    end)
  end)

  describe("closing (AC5)", function()
    it("B, No and Cancel close it and the focus stays where it was opened", function()
      Init({ 1 })
      Delete()
      Press("PAD2")
      Closed()
      assert.same({ "buttons", 1 }, { State().area, State().button })
      Clear()
      W().confirm.cancel:Click()
      Closed()
      assert.same({ "buttons", 2 }, { State().area, State().button })
      Rename()
      W().rename.cancel:Click()
      Closed()
      assert.same({ "buttons", 3 }, { State().area, State().button })
      assert.equal(1, Count(1))
    end)

    it("a click on a slot, a card, a button, Style or the background closes it and does nothing else", function()
      Init({ 2, 2 })
      local targets = { W().slots[1], W().slots[5], W().tabs[1], W().tabs[2], W().newRing, W().buttons[1],
        W().buttons[2], W().buttons[3], W().style.box, W().style.next, W().hint, Frame().tabInset }
      for _, open in ipairs({ Delete, Clear, Rename }) do
        for _, target in ipairs(targets) do
          open()
          assert.is_true(Popup.IsOpen())
          local area, button, selected = State().area, State().button, State().selected
          ClickDim(target)
          Closed()
          assert.equal(selected, State().selected)
          assert.same({ area, button }, { State().area, State().button })
          assert.equal(2, Count(1))
          assert.equal(2, #SofaboundCharDB.rings.list)
          assert.same({}, wow.uiErrors)
          State().area = "tabs"
        end
      end
    end)

    it("any mouse button on the dim closes it, and a click on the raised card does the same", function()
      Init({ 1, 1 })
      Delete()
      ClickDim(W().tabs[2], "RightButton")
      Closed()
      Delete()
      W().tabs[1]:Click()
      Closed()
      assert.equal(1, State().selected)
      assert.equal(2, #SofaboundCharDB.rings.list)
    end)

    it("the dim ignores a click when no popup is open", function()
      Init({ 1 })
      assert.is_false(Popup.Absorb("slots", 1))
      Closed()
    end)

    it("the close X closes everything, with no close sound from the popup", function()
      Init({ 1 })
      Delete()
      wow.sounds = {}
      Frame().CloseButton:Click()
      assert.is_false(Editor.IsShown())
      Closed()
      assert.same({ 840 }, Sounds()) -- only the editor's own close, no dialog close sound
    end)

    it("Escape closes the whole editor, popup included", function()
      Init({ 1 })
      Rename()
      wow.sounds = {}
      wow.CloseSpecialWindows()
      assert.is_false(Editor.IsShown())
      assert.same({ 840 }, Sounds())
      assert.is_false(W().popup:IsShown())
      assert.is_false(W().dialog:IsShown())
      assert.is_false(W().dim:IsShown())
      assert.is_false(Editor.IsRenaming())
    end)

    it("combat closes the whole editor, popup included", function()
      Init({ 1 })
      Delete()
      wow.sounds = {}
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      assert.is_false(Editor.IsShown())
      assert.same({ 840 }, Sounds())
      assert.is_false(W().popup:IsShown())
      assert.is_false(W().dialog:IsShown())
      assert.is_false(W().dim:IsShown())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.is_true(Editor.Open())
      Closed()
    end)

    it("Alt-Z closes it, and nothing comes back when the UI returns", function()
      Init({ 1 })
      Rename()
      wow.sounds = {}
      UIParent:Hide()
      assert.is_false(W().dim:IsVisible())
      assert.is_false(W().dialog:IsVisible())
      assert.is_false(W().rename.ok.keyIcon:IsVisible())
      assert.is_false(W().dialog.glow:IsVisible())
      for _, sound in ipairs(wow.sounds) do assert.not_equal(MENU_CLOSE, sound.id) end
      UIParent:Show()
      Closed()
    end)

    it("the ring changed from outside closes it", function()
      Init({ 2, 1 })
      Delete()
      SlashCmdList.SOFABOUND("ring 1 remove 2")
      Closed()
      Clear()
      SlashCmdList.SOFABOUND("ring 2 add 222")
      assert.is_true(Popup.IsOpen()) -- another ring: it stays
      SlashCmdList.SOFABOUND("ring 1 add 222")
      Closed()
      Rename()
      SlashCmdList.SOFABOUND("ring 1 rename One")
      Closed()
      assert.same({ "tabs", 1 }, { State().area, State().tab })
    end)

    it("an outside change closes each popup and puts the focus on the ring's card", function()
      for _, change in ipairs({ "ring 1 add 222", "ring 1 rename One" }) do
        for _, open in ipairs({ Delete, Clear, Rename }) do
          Init({ 1, 1 })
          open()
          SlashCmdList.SOFABOUND(change)
          Closed()
          assert.same({ "tabs", 1 }, { State().area, State().tab }, change)
        end
      end
    end)

    it("an outside change to the ring a Rename is for (its icon too) closes it", function()
      Init({ 1, 1 })
      Rename()
      SlashCmdList.SOFABOUND("ring 2 add 222")
      assert.is_true(Editor.IsRenaming()) -- another ring: it stays
      SlashCmdList.SOFABOUND("ring 1 add 222")
      Closed()
      assert.same({ "tabs", 1 }, { State().area, State().tab })
    end)

    it("the editor's own Rename, Clear, Delete and cancels keep their focus", function()
      Init({ 1, 1 })
      Rename()
      W().rename.editBox:SetText("Food")
      Press("PAD1")
      assert.same({ "buttons", 3 }, { State().area, State().button })
      Clear()
      Press("PAD1")
      assert.same({ "buttons", 2 }, { State().area, State().button })
      Rename()
      Press("PAD2")
      assert.equal("buttons", State().area)
      Delete()
      Press("PAD2")
      assert.same({ "buttons", 1 }, { State().area, State().button })
    end)

    it("the ring deleted from outside closes it too, with the focus on a card", function()
      Init({ 1, 1 })
      Delete()
      SlashCmdList.SOFABOUND("ring 1 delete")
      Closed()
      assert.equal(1, #SofaboundCharDB.rings.list)
      assert.same({ "tabs", 1 }, { State().area, State().tab })
      Press("PAD1") -- A now selects, it can't delete the next ring
      assert.equal(1, #SofaboundCharDB.rings.list)
    end)

    -- `pick`: the popup's ring, deleted from outside. `want`: the card selected and focused after it.
    for _, case in ipairs({
      { rings = 2, pick = 2, want = 1 }, { rings = 3, pick = 3, want = 2 }, { rings = 8, pick = 8, want = 7 },
      { rings = 3, pick = 1, want = 1 }, { rings = 3, pick = 2, want = 2 },
    }) do
      it("ring " .. case.pick .. " of " .. case.rings .. " deleted from outside: the focus is on the card now"
        .. " selected, and A makes no ring", function()
        for name, open in pairs({ delete = Delete, clear = Clear, rename = Rename }) do
          InitOn(case.rings, case.pick)
          open()
          assert.is_true(Popup.IsOpen(), name)
          SlashCmdList.SOFABOUND("ring " .. case.pick .. " delete")
          Closed()
          assert.equal(case.want, State().selected, name)
          assert.same({ "tabs", State().selected }, { State().area, State().tab }, name)
          assert.equal(W().tabs[case.want], select(2, W().arrow:GetPoint(1)), name)
          Press("PAD1")
          assert.equal(case.rings - 1, #SofaboundCharDB.rings.list, name)
          assert.equal(case.want, State().selected, name)
        end
      end)
    end

    it("the only ring deleted from outside closes each popup, with the focus on New Ring", function()
      for name, open in pairs({ delete = Delete, clear = Clear, rename = Rename }) do
        InitOn(1, 1)
        open()
        SlashCmdList.SOFABOUND("ring 1 delete")
        Closed()
        assert.is_nil(State().selected, name)
        assert.same({ "tabs", 1 }, { State().area, State().tab }, name)
        assert.equal(W().newRing, select(2, W().arrow:GetPoint(1)), name)
      end
    end)

    it("another ring deleted from outside leaves Rename open, with its text, and Okay renames the right ring",
      function()
        for _, other in ipairs({ 1, 3 }) do
          InitOn(3, 2)
          Rename()
          W().rename.editBox:SetText("Food")
          SlashCmdList.SOFABOUND("ring " .. other .. " delete")
          assert.is_true(Editor.IsRenaming())
          assert.equal("rename", Popup.Kind())
          assert.is_true(W().rename.editBox:IsVisible())
          assert.is_true(W().rename.editBox:HasFocus())
          assert.equal("Food", W().rename.editBox:GetText())
          local at = other == 1 and 1 or 2 -- ring 2 moves up when ring 1 goes
          assert.equal(at, State().selected)
          assert.is_true(W().tabs[at]:GetFrameLevel() > W().dim:GetFrameLevel())
          Press("PAD1")
          Closed()
          assert.equal("Food", Saved(at).id)
          assert.equal(other == 1 and "3" or "1", Saved(3 - at).id)
          assert.same({ "buttons", 3 }, { State().area, State().button })
        end
      end)
  end)

  describe("drops while a popup is open (AC5)", function()
    local function Slices(i)
      local out = {}
      for n, slice in ipairs(Saved(i).slices) do out[n] = slice.id end
      return out
    end

    it("an item released on a slot closes it, then adds one slice", function()
      for _, open in ipairs({ Delete, Clear, Rename }) do
        Init({ 1 })
        open()
        wow.SetCursor("item", 222)
        ClickDim(W().slots[1])
        Closed()
        assert.same({ 101, 222 }, Slices(1))
        assert.same({ 2 }, { State().slot })
        assert.is_nil(GetCursorInfo())
      end
    end)

    it("one release adds one slice, whichever events the client sends", function()
      Init({ 1 })
      Delete()
      wow.SetCursor("item", 222)
      wow.SetMouseOver(W().slots[2])
      W().dim.scripts.OnReceiveDrag(W().dim)
      W().dim.scripts.OnMouseUp(W().dim, "LeftButton")
      W().slots[2].scripts.OnReceiveDrag(W().slots[2])
      W().slots[2]:Click()
      wow.SetMouseOver()
      assert.same({ 101, 222 }, Slices(1))
    end)

    it("an item released on another card selects that ring, then adds to it", function()
      Init({ 1, 1 })
      Delete()
      wow.SetCursor("item", 222)
      ClickDim(W().tabs[2])
      Closed()
      assert.equal(2, State().selected)
      assert.same({ 101 }, Slices(1))
      assert.same({ 101, 222 }, Slices(2))
    end)

    it("a drop on the raised card itself closes it and adds to that ring", function()
      Init({ 1, 1 })
      Delete()
      wow.SetCursor("item", 222)
      W().tabs[1].scripts.OnReceiveDrag(W().tabs[1])
      W().tabs[1]:Click()
      Closed()
      assert.same({ 101, 222 }, Slices(1))
      assert.same({ 101 }, Slices(2))
    end)

    it("an item released on New Ring closes it and adds nothing", function()
      Init({ 1 })
      Delete()
      wow.SetCursor("item", 222)
      ClickDim(W().newRing)
      Closed()
      assert.same({ 101 }, Slices(1))
      assert.same({ "item", 222 }, { GetCursorInfo() })
      assert.same({}, wow.uiErrors)
    end)

    it("a drop on the background or a button closes it and adds nothing", function()
      Init({ 1 })
      Clear()
      wow.SetCursor("item", 222)
      ClickDim(W().buttons[1])
      Closed()
      assert.same({ 101 }, Slices(1))
      assert.same({ "item", 222 }, { GetCursorInfo() })
    end)

    it("a refused drop closes it and shows the refusal red", function()
      Init({ 1 })
      Delete()
      wow.SetCursor("item", 101) -- already in the ring
      ClickDim(W().slots[1])
      Closed()
      assert.same({ 101 }, Slices(1))
      assert.equal(1, #wow.uiErrors)
      assert.is_true(wow.uiErrors[1].external)
    end)

    it("a release over a gap closes it and the same release adds nothing, in both event orders", function()
      for _, order in ipairs({ "dim first", "area first" }) do
        for _, open in ipairs({ Delete, Clear, Rename }) do
          Init({ 1 })
          open()
          wow.SetCursor("item", 222)
          local area = ns.RingEditorDrag.DropArea()
          local function DimEvent() W().dim.scripts.OnReceiveDrag(W().dim) end
          local function AreaEvent()
            area.scripts.OnReceiveDrag(area)
            area.scripts.OnMouseUp(area, "LeftButton")
          end
          if order == "dim first" then
            DimEvent()
            AreaEvent()
          else
            area.scripts.OnReceiveDrag(area) -- the dim still covers it in the client; the order is the stub's
            DimEvent()
            AreaEvent()
          end
          Closed()
          assert.same({ 101 }, Slices(1), order)
          assert.same({ "item", 222 }, { GetCursorInfo() }, order)
        end
      end
    end)

    it("a later release at another time still drops", function()
      Init({ 1 })
      Delete()
      wow.SetCursor("item", 222)
      W().dim.scripts.OnReceiveDrag(W().dim)
      wow.AdvanceTime(1)
      local area = ns.RingEditorDrag.DropArea()
      area.scripts.OnReceiveDrag(area)
      assert.same({ 101, 222 }, Slices(1))
    end)

    it("a release over the popup where it overlaps a slot adds nothing", function()
      Init({ 1 })
      Delete()
      wow.SetCursor("item", 222)
      wow.SetMouseOver(W().slots[2], W().dialog)
      W().dim.scripts.OnReceiveDrag(W().dim)
      wow.SetMouseOver()
      Closed()
      assert.same({ 101 }, Slices(1))
      assert.same({ "item", 222 }, { GetCursorInfo() })
    end)

    it("the hidden frame's old place never blocks a drop: the docked popup's with the dialog open", function()
      Init({ 1 })
      Delete()
      wow.SetCursor("item", 222)
      W().popup.IsMouseOver = function() return true end -- hidden, yet still "under" the pointer
      wow.SetMouseOver(W().slots[2])
      W().dim.scripts.OnReceiveDrag(W().dim)
      wow.SetMouseOver()
      assert.same({ 101, 222 }, Slices(1))
    end)

    it("the dialog's old place never blocks a drop with Add open", function()
      Init({ 1 })
      ToAdd()
      wow.SetCursor("item", 222)
      W().dialog.IsMouseOver = function() return true end -- hidden, yet still "under" the pointer
      wow.SetMouseOver(W().slots[1])
      W().dim.scripts.OnReceiveDrag(W().dim)
      wow.SetMouseOver()
      Closed()
      assert.same({ 101, 222 }, Slices(1))
    end)

    it("a click or drop on the dialog itself does nothing", function()
      Init({ 1 })
      Delete()
      wow.SetCursor("item", 222)
      local dialog = W().dialog
      assert.is_nil(dialog.scripts.OnMouseUp)
      assert.is_nil(dialog.scripts.OnReceiveDrag)
      assert.is_true(Popup.IsOpen())
      assert.same({ 101 }, Slices(1))
    end)

    it("nothing on the cursor: the click only closes it", function()
      Init({ 1 })
      Delete()
      ClickDim(W().slots[1])
      Closed()
      assert.same({ 101 }, Slices(1))
    end)

    it("a drop in combat or with the editor hidden does nothing", function()
      Init({ 1 })
      Delete()
      wow.inCombat = true
      assert.is_false(Popup.Absorb("slots", 1))
      wow.inCombat = false
    end)
  end)

  describe("focus after each action (AC17, behavior 9)", function()
    it("Rename Okay returns to Change Name, by A, Enter and the button", function()
      for _, how in ipairs({ "A", "Enter", "button" }) do
        Init({ 1 })
        Rename()
        State().area, State().button = "tabs", 1 -- the focus moved off: Okay still returns to the button
        local box = W().rename.editBox
        box:SetText("Food")
        if how == "A" then
          Press("PAD1")
        elseif how == "Enter" then
          box.scripts.OnEnterPressed(box)
        else
          W().rename.ok:Click()
        end
        assert.equal("Food", Saved(1).id, how)
        assert.same({ "buttons", 3 }, { State().area, State().button }, how)
        assert.equal(W().buttons[3], W().arrow and select(2, W().arrow:GetPoint(1)), how)
      end
    end)

    it("a refused Rename keeps the box and the focus", function()
      Init({ 1 })
      Rename()
      W().rename.editBox:SetText("bad id")
      Press("PAD1")
      assert.is_true(Editor.IsRenaming())
      assert.is_true(Popup.IsOpen())
      assert.is_truthy(W().rename.message:GetText():find("letters or digits", 1, true))
      assert.equal("GameFontRedSmall", W().rename.message.template)
    end)

    it("Clear Yes stays on Clear, now disabled, with A dimmed in the footer", function()
      Init({ 2 })
      Clear()
      Press("PAD1")
      Closed()
      assert.same({ "buttons", 2 }, { State().area, State().button })
      assert.equal(0, Count(1))
      assert.is_false(W().buttons[2]:IsEnabled())
      assert.equal(W().buttons[2], select(2, W().arrow:GetPoint(1)))
      local a = W().footer.prompts[1]
      assert.equal("Select", a.text:GetText())
      assert.is_false(a.icon.lookEnabled)
    end)

    for _, case in ipairs({
      { name = "1 ring", rings = 1, pick = 1, wantSelected = nil, wantArea = "tabs", wantTab = 1 },
      { name = "2 rings, the first", rings = 2, pick = 1, wantSelected = 1, wantArea = "tabs", wantTab = 1 },
      { name = "2 rings, the last", rings = 2, pick = 2, wantSelected = 1, wantArea = "tabs", wantTab = 1 },
      { name = "8 rings, the middle", rings = 8, pick = 4, wantSelected = 4, wantArea = "tabs", wantTab = 4 },
      { name = "8 rings, the last", rings = 8, pick = 8, wantSelected = 7, wantArea = "tabs", wantTab = 7 },
    }) do
      it("Delete Yes with " .. case.name .. " goes to the card now selected, or New Ring", function()
        local counts = {}
        for i = 1, case.rings do counts[i] = 1 end
        Init(counts)
        for _ = 2, case.pick do Press("PADDDOWN") end
        Press("PAD1") -- select it
        assert.equal(case.pick, State().selected)
        Delete()
        Press("PAD1")
        Closed()
        assert.equal(case.rings - 1, #SofaboundCharDB.rings.list)
        assert.equal(case.wantSelected, State().selected)
        assert.same({ case.wantArea, case.wantTab }, { State().area, State().tab })
        if case.rings > 1 then
          assert.equal(W().tabs[case.wantTab], select(2, W().arrow:GetPoint(1)))
        end
      end)
    end

    it("Delete Yes on the last ring focuses New Ring, and the arrow is on it", function()
      Init({ 1 })
      Delete()
      Press("PAD1")
      assert.is_nil(State().selected)
      assert.is_true(W().newRing:IsVisible())
      assert.equal(W().newRing, select(2, W().arrow:GetPoint(1)))
      assert.is_true(W().hint:IsShown())
    end)
  end)

  describe("button icons and the editor footer (spec 036)", function()
    local function Labels()
      local out = {}
      for _, prompt in ipairs(W().footer.prompts) do
        if prompt.icon:IsShown() then out[#out + 1] = prompt.icon.bindingKey .. " " .. prompt.text:GetText() end
      end
      return out
    end

    local function Buttons()
      local content = Popup.Kind() == "rename" and W().rename or W().confirm
      return content.ok, content.cancel
    end

    -- A 120 px button: a 17 px icon, 3 px left of the text, and the text 10 px right of centre.
    local function AssertIcon(button, key, fallback)
      local icon, label = button.keyIcon, button.label
      assert.is_true(icon:IsVisible())
      assert.equal(button, icon:GetParent())
      assert.is_nil(icon:GetName())
      assert.is_false(icon:IsMouseEnabled())
      assert.equal(key, icon.bindingKey)
      assert.equal(fallback, icon.label:GetText())
      assert.same({ 17, 17 }, { icon:GetSize() })
      assert.same({ "CENTER", button, "CENTER", 10, 0 }, { label:GetPoint(1) })
      assert.equal(1, label:GetNumPoints())
      assert.equal(button.labelWidth - 20, label:GetWidth())
      local half = math.min(label:GetStringWidth(), label:GetWidth()) / 2
      assert.same({ "RIGHT", label, "CENTER", -(half + 3), 0 }, { icon:GetPoint(1) })
      assert.equal(1, icon:GetNumPoints())
      -- Icon and text stay inside the button.
      assert.is_true(button:GetWidth() / 2 + 10 - half - 3 - 17 >= 0)
      assert.is_true(button:GetWidth() / 2 + 10 + label:GetWidth() / 2 <= button:GetWidth())
    end

    local function AssertIcons()
      local ok, cancel = Buttons()
      AssertIcon(ok, "PAD1", "A")
      AssertIcon(cancel, "PAD2", "B")
    end

    local function AssertNoIcons()
      local ok, cancel = Buttons()
      for _, button in ipairs({ ok, cancel }) do
        assert.is_false(button.keyIcon:IsShown())
        assert.same({ "CENTER", button, "CENTER", 0, 0 }, { button.label:GetPoint(1) })
        assert.equal(button.labelWidth, button.label:GetWidth())
      end
    end

    local function Switch(style)
      wow.SetInputStyle(style)
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", style == "Gamepad")
    end

    it("A and B are on the buttons of Rename, Delete and Clear, with no footer (spec 036 AC1)", function()
      Init({ 1 })
      for _, open in ipairs({ Rename, Delete, Clear }) do
        State().area = "tabs"
        open()
        AssertIcons()
        assert.is_false(W().footer:IsShown())
        Press("PAD2")
      end
      assert.is_nil(_G.SofaboundRing_DialogFooter)
    end)

    it("the editor's footer is hidden while the dialog is open and back when it closes", function()
      Init({ 1 })
      assert.is_true(W().footer:IsShown())
      Delete()
      assert.is_false(W().footer:IsShown())
      Press("PAD2")
      assert.is_true(W().footer:IsShown())
      assert.equal("PAD1 Select", Labels()[1])
    end)

    it("dialog -> Add -> dialog: icons or the editor's footer, and the Add picker's Cancel has no icon", function()
      Init({ 1 })
      Delete()
      Press("PAD2")
      ToAdd()
      assert.is_true(W().footer:IsShown())
      assert.equal("PAD1 Add", Labels()[1])
      assert.is_nil(Popup.Add().cancel.keyIcon)
      Press("PAD2")
      Rename()
      assert.is_false(W().footer:IsShown())
      AssertIcons()
    end)

    it("the editor closing takes the icons with it, and its footer is back on reopening", function()
      Init({ 1 })
      Rename()
      local ok = Buttons()
      Editor.Close()
      assert.is_false(ok.keyIcon:IsVisible())
      assert.is_true(Editor.Open())
      assert.is_false(ok.keyIcon:IsVisible())
      assert.is_true(W().footer:IsShown())
    end)

    it("Gamepad UI off, on and off again while the dialog is open (spec 036 AC2)", function()
      Init({ 1 }, { style = "Mkb" })
      Delete()
      AssertNoIcons()
      assert.is_false(W().footer:IsShown())
      Switch("Gamepad")
      AssertIcons()
      assert.is_false(W().footer:IsShown())
      Switch("Mkb")
      AssertNoIcons()
      assert.is_false(W().footer:IsShown())
    end)

    it("a label longer than the button stays inside it, icon included (spec 036 AC3)", function()
      Init({ 1 }, { words = { ACCEPT = string.rep("W", 40) } })
      Rename()
      local ok = Buttons()
      assert.is_true(ok.label:GetStringWidth() > ok:GetWidth())
      AssertIcons()
      _G.ACCEPT = nil
    end)

    it("the flat button without the template gets the icon too (spec 036 AC3)", function()
      Init({ 1 }, { noButtonTemplate = true })
      Delete()
      assert.is_false(Buttons().templated)
      AssertIcons()
      Switch("Mkb")
      AssertNoIcons()
    end)

    it("shows the key art, picked up again after a controller change, else A and B (spec 036 AC7)", function()
      Init({ 1 })
      wow.InstallInputIcons()
      Delete()
      local ok, cancel = Buttons()
      Switch("Gamepad")
      assert.same({ "test-PAD1-normal", "test-PAD2-normal" },
        { ok.keyIcon.icon:GetAtlas(), cancel.keyIcon.icon:GetAtlas() })
      assert.is_true(ok.keyIcon.icon:IsShown())
      assert.is_false(ok.keyIcon.label:IsShown())
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function() return { [1] = "other" } end
      Switch("Gamepad")
      assert.equal("other", ok.keyIcon.icon:GetAtlas())
      _G.InputIconTextureSetUtility = nil
      Switch("Gamepad")
      for _, button in ipairs({ ok, cancel }) do
        assert.is_false(button.keyIcon.icon:IsShown())
        assert.is_true(button.keyIcon.label:IsShown())
      end
      assert.same({ "A", "B" }, { ok.keyIcon.label:GetText(), cancel.keyIcon.label:GetText() })
    end)

    it("padded controller art is drawn 5 px past the icon, which stays in place (spec 036 F1)", function()
      Init({ 1 })
      wow.InstallInputIcons()
      for _, key in ipairs({ "PAD1", "PAD2" }) do
        wow.knownAtlases["test-" .. key .. "-normal"] = { width = 76, height = 75 }
      end
      for _, open in ipairs({ Rename, Delete }) do
        State().area = "tabs"
        open()
        AssertIcons()
        for _, button in ipairs({ Buttons() }) do
          local icon = button.keyIcon
          assert.same({ { "TOPLEFT", icon, "TOPLEFT", -5, 5 }, { "BOTTOMRIGHT", icon, "BOTTOMRIGHT", 5, -5 } },
            icon.icon.points)
        end
        Press("PAD2")
      end
    end)
  end)

  describe("the labels follow the client's words", function()
    it("uses ACCEPT, CANCEL, YES and NO when the client has them, with the icon beside each", function()
      Init({ 1 }, { words = { ACCEPT = "Annehmen", CANCEL = "Abbruch", YES = "Ja", NO = "Nein" } })
      for _, case in ipairs({ { Rename, "rename", "Annehmen", "Abbruch" }, { Delete, "confirm", "Ja", "Nein" } }) do
        State().area = "tabs"
        case[1]()
        local content = W()[case[2]]
        for i, button in ipairs({ content.ok, content.cancel }) do
          assert.equal(case[2 + i], button.label:GetText())
          -- 6 px a character in the stub, so the icon follows the word.
          assert.equal(-(3 * #case[2 + i] + 3), select(4, button.keyIcon:GetPoint(1)))
        end
        Press("PAD2")
      end
      _G.ACCEPT, _G.CANCEL, _G.YES, _G.NO = nil, nil, nil, nil
    end)

    it("falls back to English when the client has no ACCEPT", function()
      Init({ 1 }, { words = { ACCEPT = false } }) -- not a string, as missing
      Rename()
      assert.equal("Accept", W().rename.ok.label:GetText())
      _G.ACCEPT = nil
    end)
  end)

  describe("sounds (AC18)", function()
    it("the dialog's show plays IG_MAINMENU_OPEN once, and redraws don't repeat it", function()
      Init({ 1 })
      Delete()
      assert.same({ MENU_OPEN }, Sounds())
      Editor.Refresh()
      Editor.Refresh()
      assert.same({ MENU_OPEN }, Sounds())
    end)

    it("each way of closing the dialog plays IG_MAINMENU_CLOSE once", function()
      local ways = {
        B = function() Press("PAD2") end,
        A = function() Press("PAD1") end,
        button = function() W().confirm.cancel:Click() end,
        dim = function() ClickDim(W().buttons[1]) end,
        card = function() W().tabs[1]:Click() end,
        drop = function()
          wow.SetCursor("item", 222)
          ClickDim(W().slots[1])
        end,
        slash = function() SlashCmdList.SOFABOUND("ring 1 add 222") end,
        deleted = function() SlashCmdList.SOFABOUND("ring 1 delete") end,
      }
      for name, close in pairs(ways) do
        Init({ 1, 1 })
        Clear()
        wow.sounds = {}
        close()
        assert.is_false(Popup.IsOpen(), name)
        local closes, buttons = 0, 0
        for _, id in ipairs(Sounds()) do
          if id == MENU_CLOSE then closes = closes + 1 end
          if id == BUTTON then buttons = buttons + 1 end
        end
        assert.equal(1, closes, name)
        if name == "dim" or name == "card" or name == "drop" then assert.equal(0, buttons, name) end
      end
    end)

    it("Rename's Accept, Cancel, Enter and Escape play the close sound once and no button sound", function()
      local ways = {
        A = function() Press("PAD1") end,
        B = function() Press("PAD2") end,
        accept = function() W().rename.ok:Click() end,
        cancel = function() W().rename.cancel:Click() end,
        enter = function() W().rename.editBox.scripts.OnEnterPressed(W().rename.editBox) end,
        escape = function() W().rename.editBox.scripts.OnEscapePressed(W().rename.editBox) end,
      }
      for name, close in pairs(ways) do
        Init({ 1 })
        Rename()
        W().rename.editBox:SetText("Food")
        wow.sounds = {}
        close()
        assert.same({ MENU_CLOSE }, Sounds(), name)
      end
    end)

    it("Yes and No by mouse or controller play no button sound", function()
      for _, press in ipairs({ function() Press("PAD1") end, function() Press("PAD2") end,
        function() W().confirm.ok:Click() end, function() W().confirm.cancel:Click() end }) do
        Init({ 1, 1 })
        Clear()
        wow.sounds = {}
        press()
        assert.same({ MENU_CLOSE }, Sounds())
      end
    end)

    it("a redraw with nothing open plays nothing", function()
      Init({ 1 })
      Editor.Refresh()
      Editor.Refresh()
      assert.same({}, Sounds())
      Delete()
      Press("PAD2")
      wow.sounds = {}
      Editor.Refresh()
      assert.same({}, Sounds())
    end)

    it("the whole editor closing plays only its own sound, however the dialog was opened", function()
      for _, open in ipairs({ Delete, Clear, Rename }) do
        Init({ 1 })
        open()
        wow.sounds = {}
        Editor.Close()
        assert.same({ 840 }, Sounds())
      end
    end)

    it("the Add popup plays IG_CHARACTER_INFO_OPEN once, closing it plays nothing, and Cancel still plays OK",
      function()
        Init({ 1 })
        ToAdd()
        assert.same({ OPEN }, Sounds())
        Editor.Refresh()
        assert.same({ OPEN }, Sounds())
        wow.sounds = {}
        W().picker.cancel:Click()
        assert.same({ BUTTON }, Sounds())
        Closed()
        ToAdd()
        wow.sounds = {}
        ClickDim(W().slots[1])
        assert.same({}, Sounds())
      end)

    it("the Add picker's B plays the OK sound too", function()
      Init({ 1 })
      ToAdd()
      wow.sounds = {}
      Press("PAD2")
      assert.same({ BUTTON }, Sounds())
    end)

    it("the dialog's buttons never play GS_TITLE_OPTION_OK", function()
      Init({ 1 })
      for _, open in ipairs({ Delete, Rename }) do
        State().area = "tabs"
        open()
        wow.sounds = {}
        Press("PAD1")
        for _, id in ipairs(Sounds()) do assert.not_equal(BUTTON, id) end
        if Saved(1) == nil then break end
      end
    end)

    it("other keys while the dialog is open play nothing, and neither do the buttons in browse", function()
      Init({ 1 })
      Delete()
      wow.sounds = {}
      Press("PADDDOWN", "PAD3", "PAD4", "PADLSHOULDER")
      assert.same({}, Sounds())
      Press("PAD2")
      State().area = "tabs"
      wow.sounds = {}
      Press("PAD2") -- B on the list closes the editor: its own sound only
      assert.same({ 840 }, Sounds())
    end)
  end)

  describe("the focus glow (AC19)", function()
    local function Glows()
      local panel = _G.SofaboundRing_PlacePanel
      local out = {}
      if Frame().glow:IsVisible() then out[#out + 1] = "editor" end
      if W().popup.glow:IsVisible() then out[#out + 1] = "popup" end
      if W().dialog.glow:IsVisible() then out[#out + 1] = "dialog" end
      if panel and panel.glow:IsVisible() then out[#out + 1] = "place" end
      if panel and panel.titleBox and panel.titleBox.glow:IsVisible() then out[#out + 1] = "place" end
      return out
    end

    it("the editor has it with no popup, and the open window alone while one is open", function()
      Init({ 1 })
      assert.same({ "editor" }, Glows())
      for _, open in ipairs({ Delete, Clear, Rename }) do
        open()
        assert.same({ "dialog" }, Glows())
        Press("PAD2")
        assert.same({ "editor" }, Glows())
        State().area = "tabs"
      end
      ToAdd()
      assert.same({ "popup" }, Glows())
      Press("PAD2")
      assert.same({ "editor" }, Glows())
    end)

    it("the dialog's glow has the Design's atlas, scale, offsets and level", function()
      Init({ 1 })
      Delete()
      local glow = W().dialog.glow
      assert.equal(DIALOG_GLOW, glow.texture:GetAtlas())
      assert.equal(1, glow.texture:GetScale())
      assert.same({ "TOPLEFT", W().dialog, "TOPLEFT", -6, 6 }, { glow:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", W().dialog, "BOTTOMRIGHT", 6, -6 }, { glow:GetPoint(2) })
      assert.equal(W().dialog:GetFrameLevel() - 1, glow:GetFrameLevel())
      assert.is_false(glow:IsMouseEnabled())
    end)

    it("the docked popup's glow keeps its atlas, scale, offsets and level", function()
      Init({ 1 })
      ToAdd()
      local glow = W().popup.glow
      assert.equal(POPUP_GLOW, glow.texture:GetAtlas())
      assert.equal(0.5, glow.texture:GetScale())
      assert.same({ "TOPLEFT", W().popup, "TOPLEFT", -7, 3 }, { glow:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", W().popup, "BOTTOMRIGHT", 6, -3 }, { glow:GetPoint(2) })
      assert.equal(W().popup:GetFrameLevel() - 1, glow:GetFrameLevel())
    end)

    it("is in the focus colour, read when it shows", function()
      Init({ 1 })
      Delete()
      assert.same({ ns.ChoiceBox.FocusColor() }, { unpack(W().dialog.glow.texture.vertexColor, 1, 3) })
    end)

    it("none with Gamepad UI off, and none when the editor closes", function()
      Init({ 1 }, { style = "Mkb" })
      assert.same({}, Glows())
      Delete()
      assert.same({}, Glows())
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.same({ "dialog" }, Glows())
      Editor.Close()
      assert.same({}, Glows())
    end)

    it("no focus arrow shows while the dialog is open, and it comes back after", function()
      Init({ 1 })
      Delete()
      assert.is_false(W().arrow:IsVisible())
      assert.is_false(W().style.pointer:IsVisible())
      Press("PAD2")
      assert.is_true(W().arrow:IsVisible())
    end)

    it("exactly one among the editor, popup, dialog and Place panel in every state", function()
      Init({ 1 })
      local function Check(label) assert.equal(1, #Glows(), label) end
      Check("browse")
      Delete()
      Check("delete")
      Press("PAD2")
      Rename()
      Check("rename")
      Press("PAD2")
      Check("browse again")
      Clear()
      Check("clear")
      Press("PAD2")
      ToAdd()
      Check("add")
      Press("PAD2")
      -- Placing hides the editor and shows the Place panel and its title box.
      ns.RingEditorInternal.HideForPlacing()
      assert.is_true(ns.RingEditorPlacePanel.Draw({ ringID = "1", icon = 11 }))
      assert.is_true(ns.RingEditorPlacePanel.Show())
      assert.same({ "place", "place" }, Glows())
    end)
  end)

  describe("who else depends on it", function()
    it("RingEditor.IsShown stays true with a popup open, and false after Close", function()
      Init({ 1 })
      Delete()
      assert.is_true(Editor.IsShown())
      Editor.Close()
      assert.is_false(Editor.IsShown())
    end)

    it("the editor's keys stay bound and the key buttons take no mouse while a popup is open", function()
      Init({ 1 })
      Rename()
      local owner = Editor.GetOwner()
      assert.is_not_nil(wow.overrideBindings[owner])
      for _, binding in ipairs(Editor.BINDINGS) do
        assert.is_false(_G["SofaboundRing_Editor_" .. binding.suffix]:IsMouseEnabled())
      end
    end)

    it("makes no global frame and calls no protected or binding API", function()
      Init({ 1 })
      Delete()
      Press("PAD2")
      Rename()
      assert.same({}, wow.blocked)
      assert.is_nil(_G.SofaboundRing_EditorPopup)
    end)

    it("a drag from the card does not start while a popup is open", function()
      Init({ 1 })
      Delete()
      assert.is_false(ns.RingEditorDrag.StartTabDrag(1))
      assert.is_false(ns.RingEditorDrag.StartSliceDrag(1))
    end)
  end)
end)
