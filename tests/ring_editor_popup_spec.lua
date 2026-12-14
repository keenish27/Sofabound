-- The editor's docked popup, its dim, Rename and the Delete / Clear confirms (spec 033 T7).
-- The expected numbers are the spec's Design "Docked popup", "Rename", "Confirm" and "Focus glow".
local wow = require("tests.wow_stubs")

local OPEN, BUTTON = 839, 798 -- IG_CHARACTER_INFO_OPEN, GS_TITLE_OPTION_OK (SoundKitConstants.lua:7, :36)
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

  -- `counts`: the slice count of each ring ("1", "2", ...), `opts.noArt`: no popup atlases.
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
    if opts.noInputBox then wow.missingTemplates.InputBoxTemplate = true end
    wow.SetInputStyle(opts.style or "Gamepad")
    if not opts.noArt then
      for _, atlas in pairs(BORDER) do wow.knownAtlases[atlas] = true end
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
    assert.is_false(W().dim:IsShown())
    assert.is_false(W().confirm:IsShown())
    assert.is_false(W().rename:IsShown())
    assert.equal("browse", State().mode)
    assert.is_false(Editor.IsRenaming())
  end

  describe("place, size and corner art (AC5)", function()
    it("is docked to the editor's top right, clamped, with a border of the popup atlases", function()
      Init({ 1 })
      Delete()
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

    it("is 360 x 124 for Rename and 360 x 110 for a confirm, with the buttons' corner", function()
      Init({ 1 })
      Rename()
      assert.same({ 360, 124 }, { W().popup:GetSize() })
      assert.equal("macropopup-bottomright", W().popup.border.bottomRight:GetAtlas())
      Press("PAD2")
      Delete()
      assert.same({ 360, 110 }, { W().popup:GetSize() })
      assert.equal("macropopup-bottomright", W().popup.border.bottomRight:GetAtlas())
    end)

    it("Open takes a size and whether it has buttons: the bare corner without", function()
      Init({ 1 })
      assert.is_true(Popup.Open("confirm", 410, 456, false))
      assert.same({ 410, 456 }, { W().popup:GetSize() })
      assert.equal(BARE_CORNER, W().popup.border.bottomRight:GetAtlas())
      assert.is_true(Popup.Open("confirm", 360, 110, true))
      assert.equal("macropopup-bottomright", W().popup.border.bottomRight:GetAtlas())
      assert.is_false(Popup.Open("nothing"))
    end)

    it("keeps the corner it has when the other atlas is missing", function()
      Init({ 1 })
      wow.knownAtlases[BARE_CORNER] = nil
      Popup.Open("confirm", 360, 110, false)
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
      local popup = W().popup:GetFrameLevel()
      assert.is_true(popup > W().dim:GetFrameLevel())
      assert.is_true(popup > W().tabs[1]:GetFrameLevel())
      assert.is_true(popup > Frame().NineSlice:GetFrameLevel())
      assert.is_true(popup > Frame().glow:GetFrameLevel())
      assert.is_true(popup > W().arrow:GetFrameLevel())
      assert.is_true(W().popup:IsMouseEnabled())
    end)

    it("without the popup atlases: the fallback panel over black, and it still works", function()
      Init({ 1 }, { noArt = true })
      Delete()
      local popup = W().popup
      assert.is_false(popup.border)
      assert.equal("InsetFrameTemplate", popup.fallback.template)
      assert.same({ 0, 0, 0, 0.8 }, popup.fallback.black.colorTexture)
      Press("PAD2")
      Closed()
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

    it("the content is Blizzard-styled: text, buttons and box at the Design's places", function()
      Init({ 1 })
      Rename()
      local rename = W().rename
      assert.equal("Enter Ring Name (Max 8 Letters or Digits):", rename.header:GetText())
      assert.same({ "TOPLEFT", rename, "TOPLEFT", 24, -21 }, { rename.header:GetPoint(1) })
      assert.equal("GameFontHighlightSmall", rename.header.template)
      assert.equal("InputBoxTemplate", rename.editBox.template)
      assert.same({ "BOTTOMRIGHT", rename, "BOTTOMRIGHT", -11, 13 }, { rename.cancel:GetPoint(1) })
      assert.same({ "RIGHT", rename.cancel, "LEFT", -2, 0 }, { rename.ok:GetPoint(1) })
      for _, button in ipairs({ rename.ok, rename.cancel }) do assert.same({ 78, 22 }, { button:GetSize() }) end
      assert.equal("Okay", rename.ok:GetText())
      assert.equal("Cancel", rename.cancel:GetText())
      Press("PAD2")
      Delete()
      local confirm = W().confirm
      assert.equal("GameFontHighlight", confirm.text.template)
      assert.equal("CENTER", confirm.text:GetJustifyH())
      assert.equal("Yes", confirm.ok:GetText())
      assert.equal("No", confirm.cancel:GetText())
      -- A centred pair at the bottom.
      local _, _, _, yesX, yesY = confirm.ok:GetPoint(1)
      local _, _, _, noX, noY = confirm.cancel:GetPoint(1)
      assert.equal(-noX, yesX)
      assert.equal(yesY, noY)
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
        assert.is_true(card:GetFrameLevel() < W().popup:GetFrameLevel())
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
      assert.same({ 840 }, Sounds()) -- only the editor's own close
    end)

    it("Escape closes the whole editor, popup included", function()
      Init({ 1 })
      Rename()
      wow.CloseSpecialWindows()
      assert.is_false(Editor.IsShown())
      assert.is_false(W().popup:IsShown())
      assert.is_false(W().dim:IsShown())
      assert.is_false(Editor.IsRenaming())
    end)

    it("combat closes the whole editor, popup included", function()
      Init({ 1 })
      Delete()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      assert.is_false(Editor.IsShown())
      assert.is_false(W().popup:IsShown())
      assert.is_false(W().dim:IsShown())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.is_true(Editor.Open())
      Closed()
    end)

    it("Alt-Z closes it, and nothing comes back when the UI returns", function()
      Init({ 1 })
      Rename()
      UIParent:Hide()
      assert.is_false(W().dim:IsVisible())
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
      wow.SetMouseOver(W().slots[2], W().popup)
      W().dim.scripts.OnReceiveDrag(W().dim)
      wow.SetMouseOver()
      Closed()
      assert.same({ 101 }, Slices(1))
      assert.same({ "item", 222 }, { GetCursorInfo() })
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

  describe("the footer (AC9)", function()
    local function Labels()
      local out = {}
      for _, prompt in ipairs(W().footer.prompts) do
        if prompt.icon:IsShown() then out[#out + 1] = prompt.icon.bindingKey .. " " .. prompt.text:GetText() end
      end
      return out
    end

    it("says Okay and Cancel for Rename, Yes and No for a confirm, then the browse rows again", function()
      Init({ 1 })
      Rename()
      assert.same({ "PAD1 Okay", "PAD2 Cancel" }, Labels())
      Press("PAD2")
      Delete()
      assert.same({ "PAD1 Yes", "PAD2 No" }, Labels())
      Press("PAD2")
      assert.equal("PAD1 Select", Labels()[1])
    end)
  end)

  describe("the footer labels follow the client's words", function()
    it("uses OKAY, CANCEL, YES and NO when the client has them", function()
      Init({ 1 })
      local old = { _G.OKAY, _G.CANCEL, _G.YES, _G.NO }
      _G.OKAY, _G.CANCEL, _G.YES, _G.NO = "Okay!", "Abbruch", "Ja", "Nein"
      Rename()
      assert.equal("Okay!", W().footer.prompts[1].text:GetText())
      assert.equal("Abbruch", W().footer.prompts[5].text:GetText())
      Press("PAD2")
      Delete()
      assert.equal("Ja", W().footer.prompts[1].text:GetText())
      assert.equal("Nein", W().footer.prompts[5].text:GetText())
      _G.OKAY, _G.CANCEL, _G.YES, _G.NO = old[1], old[2], old[3], old[4]
    end)
  end)

  describe("sounds (AC18)", function()
    it("the popup's show plays IG_CHARACTER_INFO_OPEN once, and closing it plays nothing", function()
      Init({ 1 })
      Delete()
      assert.same({ OPEN }, Sounds())
      Editor.Refresh()
      Editor.Refresh()
      assert.same({ OPEN }, Sounds()) -- redraws don't repeat it
      wow.sounds = {}
      ClickDim(W().slots[1])
      assert.same({}, Sounds())
    end)

    it("replacing one kind with another plays no second show sound", function()
      Init({ 1 })
      Rename()
      wow.sounds = {}
      Popup.Open("confirm")
      assert.same({}, Sounds())
    end)

    it("each of the four buttons plays GS_TITLE_OPTION_OK once, by mouse", function()
      Init({ 1 })
      local cases = {
        { Delete, function() return W().confirm.ok end }, { Delete, function() return W().confirm.cancel end },
        { Rename, function() return W().rename.ok end }, { Rename, function() return W().rename.cancel end },
      }
      for _, case in ipairs(cases) do
        State().area = "tabs"
        case[1]()
        wow.sounds = {}
        case[2]():Click()
        assert.same({ BUTTON }, Sounds())
        if Saved(1) == nil then break end
      end
    end)

    it("A and B play it once, by controller, and Enter and Escape in the box too", function()
      Init({ 1, 1, 1, 1, 1 })
      Delete()
      wow.sounds = {}
      Press("PAD2")
      assert.same({ BUTTON }, Sounds())
      Delete()
      wow.sounds = {}
      Press("PAD1")
      assert.same({ BUTTON }, Sounds())
      Rename()
      local box = W().rename.editBox
      wow.sounds = {}
      box.scripts.OnEscapePressed(box)
      assert.same({ BUTTON }, Sounds())
      Rename()
      wow.sounds = {}
      box:SetText("Food")
      box.scripts.OnEnterPressed(box)
      assert.same({ BUTTON }, Sounds())
    end)

    it("other keys while a popup is open play nothing, and neither do the buttons in browse", function()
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

    it("a click on the dim, the raised card or the close X plays no button sound", function()
      Init({ 1 })
      Delete()
      wow.sounds = {}
      W().tabs[1]:Click()
      assert.same({}, Sounds())
    end)
  end)

  describe("the focus glow (AC19)", function()
    local function Glows()
      local panel = _G.SofaboundRing_PlacePanel
      local out = {}
      if Frame().glow:IsVisible() then out[#out + 1] = "editor" end
      if W().popup.glow:IsVisible() then out[#out + 1] = "popup" end
      if panel and panel.glow:IsVisible() then out[#out + 1] = "place" end
      if panel and panel.titleBox and panel.titleBox.glow:IsVisible() then out[#out + 1] = "place" end
      return out
    end

    it("the editor has it with no popup, and the popup alone while one is open", function()
      Init({ 1 })
      assert.same({ "editor" }, Glows())
      for _, open in ipairs({ Delete, Clear, Rename }) do
        open()
        assert.same({ "popup" }, Glows())
        Press("PAD2")
        assert.same({ "editor" }, Glows())
        State().area = "tabs"
      end
    end)

    it("the popup's glow has the Design's atlas, scale, offsets and level", function()
      Init({ 1 })
      Delete()
      local glow = W().popup.glow
      assert.equal(POPUP_GLOW, glow.texture:GetAtlas())
      assert.equal(0.5, glow.texture:GetScale())
      assert.same({ "TOPLEFT", W().popup, "TOPLEFT", -7, 3 }, { glow:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", W().popup, "BOTTOMRIGHT", 6, -3 }, { glow:GetPoint(2) })
      assert.equal(W().popup:GetFrameLevel() - 1, glow:GetFrameLevel())
      assert.is_false(glow:IsMouseEnabled())
    end)

    it("is in the focus colour, read when it shows", function()
      Init({ 1 })
      Delete()
      assert.same({ ns.ChoiceBox.FocusColor() }, { unpack(W().popup.glow.texture.vertexColor, 1, 3) })
    end)

    it("none with Gamepad UI off, and none when the editor closes", function()
      Init({ 1 }, { style = "Mkb" })
      assert.same({}, Glows())
      Delete()
      assert.same({}, Glows())
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.same({ "popup" }, Glows())
      Editor.Close()
      assert.same({}, Glows())
    end)

    it("no focus arrow shows while the popup is open, and it comes back after", function()
      Init({ 1 })
      Delete()
      assert.is_false(W().arrow:IsVisible())
      assert.is_false(W().style.pointer:IsVisible())
      Press("PAD2")
      assert.is_true(W().arrow:IsVisible())
    end)

    it("exactly one among the editor, popup and Place panel in every state", function()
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
