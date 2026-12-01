-- Spec 023 T4: the Style row in the ring editor (RingEditorStyle.lua). The pure focus rules are in
-- ring_editor_state_spec.lua; this file drives the real editor with the real bound keys and mouse.
-- No assertion runs inside a pcall: what a call did is recorded and checked outside it.
local wow = require("tests.wow_stubs")

local SPELL = 5
local STEP_SOUND = 856

local ATLASES = {
  "common-dropdown-icon-back", "common-dropdown-icon-back-disabled",
  "common-dropdown-icon-next", "common-dropdown-icon-next-disabled",
  "common-dropdown-c-button", "common-dropdown-c-button-disabled",
  "common-dropdown-c-button-hover-2", "common-dropdown-c-button-pressed-2",
  "common-dropdown-c-button-pressedhover-2",
}
local FOCUS_ATLAS = "search-highlight"

local function Copy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = Copy(v) end
  return copy
end

describe("RingEditorStyle (spec 023 T4)", function()
  local ns, Editor, calls

  -- Rings "1" (two slices) and "2" (empty) unless opts.list; opts.main is the saved main style;
  -- opts.missing lists atlases to leave unknown (true: all nine); opts.noOpen skips Editor.Open;
  -- opts.focusMissing leaves the focus atlas unknown; opts.bar installs the macro and action bar fakes
  -- (the slot picker).
  local function Init(opts)
    opts = opts or {}
    local list = opts.list or {
      { id = "1", slices = { { kind = "item", id = 111 }, { kind = "item", id = 222 } } },
      { id = "2", slices = {} },
    }
    local saved = { SofaboundCharDB = { rings = { list = Copy(list) } } }
    if opts.main then saved.SofaboundDB = { rings = { style = opts.main } } end
    ns = wow.LoadAndInit({ savedVariables = saved })
    wow.items[111] = { name = "Conjured Bread", icon = 1001, count = 5 }
    wow.items[222] = { name = "Healing Potion", icon = 1002, count = 3 }
    wow.items[333] = { name = "Linen Bandage", icon = 1003, count = 3 }
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    if opts.bar then
      wow.InstallMacros()
      wow.InstallActionBar()
      wow.spells[SPELL] = { name = "Fireball", icon = 999, known = true, usable = true }
    end
    local missing = {}
    if opts.missing == true then
      for _, atlas in ipairs(ATLASES) do missing[atlas] = true end
    elseif opts.missing then
      for _, atlas in ipairs(opts.missing) do missing[atlas] = true end
    end
    for _, atlas in ipairs(ATLASES) do wow.knownAtlases[atlas] = (not missing[atlas]) or nil end
    wow.knownAtlases[FOCUS_ATLAS] = (not opts.focusMissing) or nil
    Editor = ns.RingEditor
    -- Count and pass through every Rings.SetStyle call: its arguments, how many, and the combat flag.
    calls = {}
    local real = ns.Rings.SetStyle
    ns.Rings.SetStyle = function(...)
      calls[#calls + 1] = { id = (...) and (...).id, style = select(2, ...), n = select("#", ...),
        inCombat = wow.inCombat }
      return real(...)
    end
    if not opts.noOpen then assert.is_true(Editor.Open()) end
    wow.chat = {}
    wow.sounds = {}
  end

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Row() return W().style end
  local function Saved(i) return SofaboundCharDB.rings.list[i or 1] end
  local function Press(...)
    for _, key in ipairs({ ... }) do wow.PressKey(key) end
  end
  local function Text() return Row().box.text:GetText() end
  local function Shown(region) return region:IsVisible() and true or false end
  local function Chat()
    local out = {}
    for n, line in ipairs(wow.chat) do out[n] = (line:gsub("^.-|r: ", "")) end
    return out
  end
  local function SoundIDs()
    local out = {}
    for n, sound in ipairs(wow.sounds) do out[n] = sound.id end
    return out
  end
  local function Styles()
    local out = {}
    for n, call in ipairs(calls) do out[n] = call.style == nil and "default" or call.style end
    return out
  end

  -- Focus the Style row of ring 1 by the real keys: right to the grid, down to the bottom row, down.
  local function ToRow()
    Press("PADDRIGHT", "PADDDOWN", "PADDDOWN")
    assert.equal("style", State().area)
  end

  -- Everything a "does nothing" case must leave alone.
  local function Snap()
    local st = State()
    return {
      saved = Copy(SofaboundCharDB), calls = #calls, sounds = Copy(wow.sounds), chat = Copy(wow.chat),
      cursor = Copy(wow.cursor), focus = { st.area, st.tab, st.slot, st.button, st.styleColumn },
      mode = st.mode, held = st.held, selected = st.selected, text = Row() and Text() or nil,
    }
  end

  after_each(function()
    -- Checked here, outside any pcall: nothing raised to the error handler or was blocked.
    local errors, blocked = wow.errors, wow.blocked
    _G.DEFAULT = nil
    assert.same({}, errors)
    assert.same({}, blocked)
  end)

  describe("the frames and the layout", function()
    it("makes the row once, with the window, from unnamed plain frames", function()
      Init({ noOpen = true })
      assert.is_nil(Editor.GetFrame())
      local before = #wow.frames
      assert.is_true(Editor.Open())
      assert.is_true(#wow.frames > before)
      local row = Row()
      assert.is_table(row)
      for _, part in ipairs({ row, row.back, row.next, row.box, row.glow }) do
        assert.is_nil(part.name)
        assert.is_false(part.protected == true)
      end
      assert.equal(Editor.GetFrame(), row:GetParent())
      for _, part in ipairs({ row.back, row.next }) do
        assert.is_nil(part.secureAttributes)
        assert.equal("Button", part.frameType)
      end
      Editor.Close()
      assert.is_true(Editor.Open())
      assert.equal(row, Row()) -- not made again
    end)

    it("sits at y -260 where the buttons were, and the buttons are 36 lower, inside the window", function()
      Init()
      local _, rel, relPoint, x, y = Row():GetPoint(1)
      assert.equal(Editor.GetFrame(), rel)
      assert.equal("TOPLEFT", relPoint)
      assert.same({ 200, -260 }, { x, y })
      assert.equal(26, Row():GetHeight())
      assert.equal(376, Row():GetWidth()) -- as wide as the slot grid
      for i, button in ipairs(W().buttons) do
        local _, _, _, bx, by = button:GetPoint(1)
        assert.equal(-296, by, i)
        assert.is_true(bx >= 200, i)
      end
      -- Above the bottom of the tab inset (-336), and the window keeps its height.
      assert.is_true(-296 - W().buttons[1]:GetHeight() >= -336)
      assert.equal(352, Editor.GetFrame():GetHeight())
    end)

    it("doesn't overlap the drop area, the slots or the panel buttons", function()
      Init()
      local drop = ns.RingEditorDrag.DropArea()
      local _, _, _, _, dropTop = drop:GetPoint(1)
      local dropBottom = dropTop - drop:GetHeight()
      local rowTop = select(5, Row():GetPoint(1))
      assert.is_true(rowTop < dropBottom, "the row starts below the drop area")
      assert.is_true(rowTop - Row():GetHeight() > select(5, W().buttons[1]:GetPoint(1)),
        "the buttons start below the row")
    end)

    it("has the label, a mouse-less value box wide enough for the longest text, and two arrows", function()
      Init()
      local row = Row()
      assert.equal("Style", row.label:GetText())
      assert.is_false(row.box:IsMouseEnabled())
      assert.is_false(row.glow:IsMouseEnabled())
      assert.is_nil(row.box.scripts.OnClick)
      assert.is_nil(row.box.scripts.OnMouseUp)
      -- A conservative 8 pixels per character for "Default (Flyout)" in the gold font.
      assert.is_true(ns.ChoiceBox.TEXT_WIDTH >= 8 * #"Default (Flyout)")
      assert.equal(220, ns.ChoiceBox.BOX_W) -- Blizzard's settings dropdown width
      assert.equal(220, row.box:GetWidth())
      assert.equal(194, ns.ChoiceBox.TEXT_WIDTH)
      assert.equal(ns.ChoiceBox.TEXT_WIDTH, row.box.text:GetWidth())
      assert.equal(1, row.box.text.maxLines)
      -- Left to right: back arrow, box, next arrow. The next arrow is at the row's right edge, then a
      -- gap of 4, the box, a gap of 5 and the back arrow (Blizzard's stepper offsets), so none overlap.
      assert.same({ "RIGHT", row, "RIGHT", 0, 0 }, { row.next:GetPoint(1) })
      assert.same({ "RIGHT", row.next, "LEFT", -4, 0 }, { row.box:GetPoint(1) })
      assert.same({ "RIGHT", row.box, "LEFT", -5, 0 }, { row.back:GetPoint(1) })
      -- The controls take 26 + 4 + 220 + 5 + 26 = 281 of the 376 px; the label has the rest.
      local used = row.back:GetWidth() + 5 + row.box:GetWidth() + 4 + row.next:GetWidth()
      assert.equal(281, used)
      assert.is_true(row:GetWidth() - used >= 8 + 60, "room for the pad and the label")
      assert.is_function(row.back.scripts.OnClick)
      assert.is_function(row.next.scripts.OnClick)
    end)

    it("adds no bindings and no ns.RingEditor keys", function()
      Init()
      local keys = wow.overrideBindings[Editor.GetOwner()]
      local count = 0
      for _ in pairs(keys) do count = count + 1 end
      assert.equal(#Editor.BINDINGS, count)
      for _, key in ipairs({ "Style", "StyleRow", "NewStyle", "SetStyle", "Step" }) do
        assert.is_nil(Editor[key], key)
      end
    end)

    it("inherits no template: no row frame was made from one", function()
      Init()
      for _, part in ipairs({ Row(), Row().back, Row().next, Row().box, Row().glow }) do
        assert.is_nil(part.template)
        assert.is_nil(part.templates)
      end
    end)
  end)

  describe("the shared control (F1)", function()
    local function Control() return Row().control end
    local function Values()
      local out = {}
      for i, choice in ipairs(Control().choices) do out[i] = { choice.value, choice.text } end
      return out
    end

    it("has the three styles in stepping order, with Default under a made-up value", function()
      Init({ main = "flyout" })
      assert.same({ { "default", "Default (Flyout)" }, { "ring", "Ring" }, { "flyout", "Flyout" } }, Values())
      assert.is_false(ns.RingData.IsValidStyle("default"))
      ToRow()
      Press("PADDRIGHT")
      assert.equal("ring", Control().value)
      Press("PADDLEFT")
      assert.equal("default", Control().value)
      assert.is_nil(Saved(1).style) -- the made-up value isn't saved
      assert.same({ "ring", "default" }, Styles()) -- Styles() shows a nil style as "default"
      assert.is_nil(calls[2].style)
    end)

    it("follows the main setting and a saved style that's bad", function()
      Init()
      SofaboundDB.rings.style = "flyout"
      ns.Rings.StyleChanged()
      assert.same({ "default", "Default (Flyout)" }, Values()[1])
      Saved(1).style = "bogus"
      Editor.Refresh()
      assert.equal("default", Control().value)
      assert.equal("Default (Flyout)", Text())
      assert.is_false(Row().back:IsEnabled())
    end)

    it("a refused click leaves the shown value and the arrows as they were", function()
      Init({ list = { { id = "1", slices = {}, style = "ring" } } })
      ns.Rings.SetStyle = function() return false, "Refused for the test." end
      Row().next:Click()
      assert.same({ "Refused for the test." }, Chat())
      assert.equal("Ring", Text())
      assert.equal("ring", Control().value)
      assert.is_true(Row().next:IsEnabled())
      assert.same({}, wow.sounds)
    end)

    it("has a mouse-less box, no arrow covers, and a list that keys and clicks never open", function()
      Init()
      assert.equal("Frame", Row().box.frameType)
      assert.is_nil(Row().back.cover)
      assert.is_nil(Row().next.cover)
      local function Closed() return not Control():IsOpen() and not Control().list:IsShown() end
      assert.is_true(Closed())
      assert.is_false(wow.MouseDown(Row().box))
      Row().next:Click()
      assert.is_true(Closed())
      assert.equal("style", State().area)
      for _, key in ipairs({ "PAD1", "PAD3", "PADDRIGHT", "PADDLEFT" }) do
        Press(key)
        assert.is_true(Closed(), key)
      end
    end)

    it("its list is above the slots, panel buttons, focus glow and everything on them", function()
      Init()
      local level = Control().list:GetFrameLevel()
      local function Below(frame, label)
        assert.is_true(frame:GetFrameLevel() < level, label)
        for _, child in ipairs({ frame:GetChildren() }) do Below(child, label) end
      end
      for i, slot in ipairs(W().slots) do Below(slot, "slot " .. i) end
      for i, button in ipairs(W().buttons) do Below(button, "button " .. i) end
      for _, part in ipairs({ Row().glow, Row().box, Row().back, Row().next }) do Below(part, "row") end
    end)
  end)

  describe("when it is shown (AC5)", function()
    it("shows in the normal ring view and hides with no rings; shows again with the first ring", function()
      Init({ list = {} })
      assert.is_false(Shown(Row()))
      Press("PAD1") -- Add ring on the empty tab list
      assert.is_true(Shown(Row()))
    end)

    it("is hidden, with no effect from a click, under every picker, confirm and the rename box", function()
      Init({ bar = true })
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "spell", id = SPELL, texture = 999 }
      local function Covered(open, close, label)
        open()
        assert.is_false(Shown(Row()), label .. ": hidden")
        local before = Snap()
        Row().next:Click()
        Row().back:Click()
        local after = Snap()
        before.focus, after.focus = nil, nil
        assert.same(before, after, label .. ": clicks do nothing")
        assert.equal(0, #calls, label)
        close()
        assert.is_true(Shown(Row()), label .. ": shown again")
      end
      -- Add slice picker: A on the first empty slot.
      Covered(function() Press("PADDRIGHT", "PADDRIGHT") ; State().slot = 3; Press("PAD1") end,
        function() Press("PAD2") end, "add picker")
      assert.equal("browse", State().mode)
      -- Slot picker, then its replace confirm.
      Covered(function() Press("PADDLEFT", "PADDLEFT", "PAD4") end, function() Press("PAD2") end, "slot picker")
      assert.equal("browse", State().mode)
      Covered(function() Press("PAD4", "PAD1") end, function() Press("PAD2", "PAD2") end, "replace confirm")
      assert.equal("browse", State().mode)
      -- Clear and Delete confirms, the rename box.
      local function ToButton(n)
        State().area, State().button = "buttons", n
        Editor.Handle("A")
      end
      Covered(function() ToButton(1) end, function() Press("PAD2") end, "clear confirm")
      Covered(function() ToButton(2) end, function() Press("PAD2") end, "delete confirm")
      Covered(function() ToButton(3) end, function() Press("PAD2") end, "rename box")
      assert.is_false(Editor.IsRenaming())
    end)

    it("is hidden when the editor closes", function()
      Init()
      Editor.Close()
      assert.is_false(Shown(Row()))
    end)
  end)

  describe("its text", function()
    it("ValueText is Ring, Flyout, or Default with what it resolves to", function()
      local V = wow.LoadAddon().RingEditorStyle.ValueText
      assert.equal("Ring", V("ring", "flyout", "Default"))
      assert.equal("Flyout", V("flyout", "ring", "Default"))
      assert.equal("Default (Ring)", V(nil, "ring", "Default"))
      assert.equal("Default (Flyout)", V(nil, "flyout", "Default"))
      assert.equal("Default (Ring)", V(nil, nil, "Default"))
      assert.equal("Default (Ring)", V(nil, "bogus", "Default"))
      assert.equal("Default (Flyout)", V("bogus", "flyout", "Default"))
      assert.equal("Default (Ring)", V(5, {}, nil))
      assert.equal("Standard (Flyout)", V(nil, "flyout", "Standard"))
    end)

    it("shows Default (Ring) for a new ring, Ring and Flyout for the own styles", function()
      Init({ list = { { id = "1", slices = {} }, { id = "2", slices = {}, style = "flyout" },
        { id = "3", slices = {}, style = "ring" } } })
      assert.equal("Default (Ring)", Text())
      Press("PADRSHOULDER")
      assert.equal("Flyout", Text())
      Press("PADRSHOULDER")
      assert.equal("Ring", Text())
      Press("PADLSHOULDER", "PADLSHOULDER")
      assert.equal("Default (Ring)", Text())
    end)

    it("Default follows the main setting while the editor is open, including after switching rings", function()
      Init({ list = { { id = "1", slices = {} }, { id = "2", slices = {}, style = "ring" } } })
      assert.equal("Default (Ring)", Text())
      SofaboundDB.rings.style = "flyout"
      Editor.Refresh()
      assert.equal("Default (Ring)", Text(), "the text reads Rings.MainStyle(), not the saved value")
      ns.Rings.StyleChanged()
      assert.equal("Default (Flyout)", Text())
      Press("PADRSHOULDER")
      assert.equal("Ring", Text()) -- its own style wins over the main one
      Press("PADLSHOULDER")
      assert.equal("Default (Flyout)", Text())
      SofaboundDB.rings.style = "ring"
      ns.Rings.StyleChanged()
      assert.equal("Default (Ring)", Text())
    end)

    it("shows Default (Flyout) from the start when the main style is Flyout", function()
      Init({ main = "flyout" })
      assert.equal("Default (Flyout)", Text())
    end)

    it("uses Blizzard's DEFAULT string when it is a real string, else 'Default'", function()
      _G.DEFAULT = "Standard"
      Init()
      assert.equal("Standard (Ring)", Text())
      for _, bad in ipairs({ "", 5, true }) do
        _G.DEFAULT = bad
        Editor.Refresh()
        assert.equal("Default (Ring)", Text(), tostring(bad))
      end
    end)
  end)

  describe("stepping with the keys (AC6)", function()
    it("Right steps Default -> Ring -> Flyout, one Rings.SetStyle and one sound each, then stops", function()
      Init()
      ToRow()
      Press("PADDRIGHT")
      assert.same({ "ring" }, Styles())
      assert.equal("ring", Saved(1).style)
      assert.same({ STEP_SOUND }, SoundIDs())
      assert.equal("Ring", Text())
      Press("PADDRIGHT")
      assert.same({ "ring", "flyout" }, Styles())
      assert.equal("flyout", Saved(1).style)
      assert.same({ STEP_SOUND, STEP_SOUND }, SoundIDs())
      assert.equal("Flyout", Text())
      local before = Snap()
      Press("PADDRIGHT", "PADDRIGHT") -- past the end
      assert.same(before, Snap())
      assert.equal("style", State().area) -- never leaves the row
      for _, call in ipairs(calls) do
        assert.equal("1", call.id)
        assert.equal(2, call.n)
        assert.is_false(call.inCombat)
      end
    end)

    it("Left steps back down to Default, which saves no value, and stops there", function()
      Init({ list = { { id = "1", slices = {}, style = "flyout" } } })
      ToRow()
      Press("PADDLEFT")
      assert.equal("ring", Saved(1).style)
      Press("PADDLEFT")
      assert.is_nil(Saved(1).style)
      assert.is_false(next(Saved(1)) == "style")
      assert.same({ "ring", "default" }, Styles())
      assert.equal(2, #wow.sounds)
      assert.equal("Default (Ring)", Text())
      local before = Snap()
      Press("PADDLEFT", "PADDLEFT")
      assert.same(before, Snap())
      assert.equal("style", State().area)
    end)

    it("the call for Default passes nil as its second argument, with two arguments", function()
      Init({ list = { { id = "1", slices = {}, style = "ring" } } })
      ToRow()
      Press("PADDLEFT")
      assert.equal(1, #calls)
      assert.is_nil(calls[1].style)
      assert.equal(2, calls[1].n)
    end)

    it("steps the selected ring only, and follows LB/RB without leaving the row", function()
      Init()
      ToRow()
      Press("PADRSHOULDER")
      assert.equal("style", State().area)
      assert.equal(2, State().selected)
      assert.same({}, calls)
      Press("PADDRIGHT")
      assert.equal("2", calls[1].id)
      assert.equal("ring", Saved(2).style)
      assert.is_nil(Saved(1).style)
    end)

    it("a refused step prints the message, plays no sound and saves nothing", function()
      Init()
      ToRow()
      ns.Rings.SetStyle = function(...)
        calls[#calls + 1] = { style = select(2, ...) }
        return false, "Refused for the test."
      end
      local before = Snap()
      Press("PADDRIGHT")
      local after = Snap()
      assert.same({ "Refused for the test." }, Chat())
      assert.same({}, wow.sounds)
      assert.is_nil(Saved(1).style)
      assert.equal(1, #calls)
      before.calls, after.calls, before.chat, after.chat = nil, nil, nil, nil
      assert.same(before, after)
    end)

    it("the real Rings.SetStyle's refusal text reaches the chat and nothing is saved or played", function()
      Init()
      ToRow()
      local real = ns.Rings.SetStyle
      ns.Rings.SetStyle = function(ring, style)
        -- The editor only runs out of combat; this is the API's own refusal for a ring it no longer has.
        return real({ key = "gone", record = ring.record, names = ring.names }, style)
      end
      Press("PADDRIGHT")
      assert.same({ ns.Rings.NO_SUCH_RING_TEXT }, Chat())
      assert.same({}, wow.sounds)
      assert.is_nil(Saved(1).style)
      assert.equal(1, #calls)
    end)

    it("does nothing in combat: no call, no sound, no save, same focus", function()
      Init()
      ToRow()
      wow.inCombat = true
      local before = Snap()
      Press("PADDRIGHT", "PADDLEFT")
      assert.same(before, Snap())
      Row().next:Click()
      assert.same(before, Snap())
      assert.is_nil(Saved(1).style)
    end)

    it("a missing, partial or raising sound API raises nothing and the step is still saved", function()
      local variants = {
        function() _G.PlaySound = nil end,
        function() _G.SOUNDKIT = nil end,
        function() _G.SOUNDKIT = {} end,
        function() _G.SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = false } end,
        function() _G.PlaySound = function() error("no sound") end end,
        function() _G.PlaySound = "not a function" end,
      }
      for i, variant in ipairs(variants) do
        Init()
        ToRow()
        variant()
        local ok, err = pcall(wow.PressKey, "PADDRIGHT")
        assert.is_true(ok, tostring(err))
        assert.equal("ring", Saved(1).style, i)
        assert.same({}, wow.sounds, i)
        assert.equal("Ring", Text(), i)
        assert.same({}, wow.errors, i) -- nothing raised, checked outside any pcall
      end
    end)

    it("A and X on the row do nothing at all", function()
      Init()
      ToRow()
      local before = Snap()
      Press("PAD1", "PAD3")
      assert.same(before, Snap())
    end)
  end)

  describe("focus and the real keys (AC4)", function()
    it("Down from every bottom-row slot reaches the row, then the button Down would have reached", function()
      for slot = 5, 8 do
        Init()
        State().area, State().slot = "slots", slot
        Editor.Refresh()
        Press("PADDDOWN")
        assert.equal("style", State().area, slot)
        assert.equal(slot - 4, State().styleColumn, slot)
        assert.is_true(Row().glow.focus:IsShown(), slot)
        for _, button in ipairs(W().buttons) do assert.is_false(button.focus:IsShown(), slot) end
        Press("PADDDOWN")
        assert.equal("buttons", State().area, slot)
        assert.equal(slot - 4, State().button, slot)
        assert.is_false(Row().glow.focus:IsShown(), slot)
        assert.is_true(W().buttons[slot - 4].focus:IsShown(), slot)
      end
    end)

    it("Up from every panel button reaches the row, then the slot Up would have reached", function()
      for button = 1, 4 do
        Init()
        State().area, State().button = "buttons", button
        Editor.Refresh()
        Press("PADDUP")
        assert.equal("style", State().area, button)
        assert.equal(button, State().styleColumn, button)
        assert.is_true(Row().glow.focus:IsShown(), button)
        Press("PADDUP")
        assert.equal("slots", State().area, button)
        assert.equal(4 + button, State().slot, button)
        assert.is_true(W().slots[4 + button].focus:IsShown(), button)
      end
    end)

    it("turning back on the row returns to where the player came from", function()
      Init()
      State().area, State().slot = "slots", 7
      Press("PADDDOWN", "PADDUP")
      assert.same({ "slots", 7 }, { State().area, State().slot })
      State().area, State().button = "buttons", 3
      Press("PADDUP", "PADDDOWN")
      assert.same({ "buttons", 3 }, { State().area, State().button })
    end)

    it("Left and Right at both ends and in the middle never leave the row", function()
      Init()
      ToRow()
      for _, key in ipairs({ "PADDLEFT", "PADDLEFT", "PADDRIGHT", "PADDRIGHT", "PADDRIGHT", "PADDRIGHT",
          "PADDLEFT" }) do
        Press(key)
        assert.equal("style", State().area, key)
        assert.equal(1, State().styleColumn, key)
      end
    end)

    it("B returns to the selected ring's tab", function()
      Init()
      Press("PADRSHOULDER")
      ToRow()
      Press("PAD2")
      assert.equal("tabs", State().area)
      assert.equal(2, State().tab)
      assert.is_true(Editor.IsShown())
      assert.same({}, calls)
    end)

    it("Y opens the slot picker and B returns to the row; LB and RB keep the focus on it", function()
      Init({ bar = true })
      ToRow()
      Press("PADDDOWN", "PADDUP", "PADRSHOULDER")
      assert.equal("style", State().area)
      assert.equal(2, State().selected)
      local column = State().styleColumn
      Press("PAD4")
      assert.equal("place", State().mode)
      assert.is_false(Shown(Row()))
      Press("PAD2")
      assert.equal("browse", State().mode)
      assert.equal("style", State().area)
      assert.equal(column, State().styleColumn)
      assert.is_true(Shown(Row()))
      assert.is_true(Row().glow.focus:IsShown())
      Press("PADLSHOULDER")
      assert.equal("style", State().area)
      assert.equal(1, State().selected)
    end)

    it("with a deleted ring the focus stays valid; with no ring it goes to the tabs and the row hides", function()
      Init({ list = { { id = "1", slices = {} }, { id = "2", slices = {} } } })
      ToRow()
      assert.is_true(ns.Rings.Delete("1"))
      assert.equal("style", State().area)
      assert.equal(1, State().selected)
      assert.is_true(Shown(Row()))
      assert.is_true(ns.Rings.Delete("2"))
      assert.equal("tabs", State().area)
      assert.is_false(Shown(Row()))
      assert.same({}, calls)
    end)

    it("move mode keeps its two-row grid and can't reach the row", function()
      Init()
      Press("PADDRIGHT", "PAD1") -- pick up slot 1
      assert.equal("move", State().mode)
      Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
      assert.equal("move", State().mode)
      assert.equal(5, State().slot)
      assert.equal("slots", State().area)
      Press("PADDLEFT", "PADDRIGHT", "PADDRIGHT")
      assert.equal("slots", State().area)
      assert.is_false(Row().glow.focus:IsShown())
      assert.same({}, calls)
    end)

    it("the footer on the row shows B Back, Y, LB and RB, and no A or X", function()
      Init()
      ToRow()
      local shown = {}
      for i, prompt in ipairs(W().footer.prompts) do
        if prompt.icon:IsShown() then shown[i] = prompt.text:GetText() end
      end
      assert.same({ [2] = "Back", [4] = "Place", [5] = "Previous", [6] = "Next" }, shown)
    end)
  end)

  describe("the mouse (AC5)", function()
    it("a click on the next arrow focuses the row and steps; the back arrow steps back", function()
      Init()
      Row().next:Click()
      assert.equal("style", State().area)
      assert.same({ "ring" }, Styles())
      assert.equal("Ring", Text())
      assert.same({ STEP_SOUND }, SoundIDs())
      Row().next:Click()
      Row().back:Click()
      assert.same({ "ring", "flyout", "ring" }, Styles())
      assert.equal("ring", Saved(1).style)
      assert.equal(3, #wow.sounds)
      Row().back:Click()
      assert.is_nil(Saved(1).style)
      assert.equal("Default (Ring)", Text())
    end)

    it("takes the column from the focus: the slot's column, the button's number, else the stored one", function()
      Init()
      State().area, State().slot = "slots", 7
      Row().next:Click()
      assert.same({ "style", 3 }, { State().area, State().styleColumn })
      State().area, State().button = "buttons", 2
      Row().next:Click()
      assert.same({ "style", 2 }, { State().area, State().styleColumn })
      State().area, State().tab = "tabs", 1
      State().styleColumn = 4
      Row().back:Click()
      assert.same({ "style", 4 }, { State().area, State().styleColumn })
      State().area, State().slot = "slots", 2
      Row().next:Click()
      assert.equal(2, State().styleColumn)
    end)

    it("the arrow at an end looks disabled and a click does nothing, focus included", function()
      Init()
      assert.is_false(Row().back:IsEnabled())
      assert.is_true(Row().next:IsEnabled())
      State().area, State().slot = "slots", 3
      local before = Snap()
      Row().back:Click()
      assert.same(before, Snap())
      Press("PADDRIGHT") -- slots stays focused; nothing to do with the click
      State().area, State().slot = "slots", 3
      Row().next:Click()
      Row().next:Click()
      assert.equal("flyout", Saved(1).style)
      assert.is_false(Row().next:IsEnabled())
      assert.is_true(Row().back:IsEnabled())
      State().area, State().slot = "slots", 3
      before = Snap()
      -- A disabled arrow gets no click from the client; a direct script call is also refused.
      Row().next:Click()
      Row().next.scripts.OnClick(Row().next)
      assert.same(before, Snap())
    end)

    it("a click in move mode cancels the move first, then steps", function()
      Init()
      Press("PADDRIGHT", "PAD1")
      assert.equal("move", State().mode)
      local slices = Copy(Saved(1).slices)
      Row().next:Click()
      assert.equal("browse", State().mode)
      assert.is_nil(State().held)
      assert.same(slices, Saved(1).slices)
      assert.equal("ring", Saved(1).style)
      assert.equal("style", State().area)
      assert.same({ STEP_SOUND }, SoundIDs())
    end)

    it("with something on the cursor it is a normal click: it steps and leaves the cursor and slices alone", function()
      Init()
      wow.SetCursor("item", 333)
      local cursor, slices = Copy(wow.cursor), Copy(Saved(1).slices)
      Row().next:Click()
      assert.equal("ring", Saved(1).style)
      assert.same(cursor, wow.cursor)
      assert.same(slices, Saved(1).slices)
      assert.same({}, wow.actionCalls)
    end)

    it("does nothing while hidden, in combat or while renaming", function()
      Init()
      State().area, State().button = "buttons", 3
      Editor.Handle("A") -- the rename box
      assert.is_true(Editor.IsRenaming())
      local before = Snap()
      Row().next:Click()
      assert.same(before, Snap())
      Press("PAD2")
      assert.is_false(Editor.IsRenaming())
      wow.inCombat = true
      before = Snap()
      Row().next:Click()
      Row().back:Click()
      assert.same(before, Snap())
      wow.inCombat = false
      Editor.Close()
      before = Snap()
      Row().next:Click()
      assert.same(before, Snap())
    end)

    it("is never a drop target: nothing happens to a slice dropped on it or a cursor item dropped on it", function()
      Init()
      for _, part in ipairs({ Row(), Row().box, Row().glow, Row().back, Row().next }) do
        assert.is_nil(part.scripts.OnReceiveDrag)
        assert.is_nil(part.scripts.OnDragStart)
      end
      local slices = Copy(Saved(1).slices)
      wow.SetMouseButtonDown("LeftButton", true)
      assert.is_true(wow.DragStart(W().slots[1]))
      wow.SetMouseOver(Row(), Editor.GetFrame())
      wow.DragStop(W().slots[1])
      assert.same(slices, Saved(1).slices)
      assert.is_nil(Saved(1).style)
      wow.SetMouseButtonDown("LeftButton", false)
      wow.SetCursor("item", 333)
      local cursor = Copy(wow.cursor)
      assert.is_false(wow.ReceiveDrag(Row()))
      assert.is_false(wow.ReceiveDrag(Row().box))
      assert.same(cursor, wow.cursor)
      assert.same(slices, Saved(1).slices)
      assert.same({}, wow.chat)
    end)
  end)

  describe("drawing", function()
    it("uses Blizzard's atlases and their disabled versions when all nine are known", function()
      Init()
      local row = Row()
      assert.is_false(row.flat)
      assert.equal("common-dropdown-c-button", row.box.bg:GetAtlas())
      -- Default: back is disabled, next is enabled.
      assert.equal("common-dropdown-icon-back-disabled", row.back.icon:GetAtlas())
      assert.equal("common-dropdown-c-button-disabled", row.back.bg:GetAtlas())
      assert.equal("common-dropdown-icon-next", row.next.icon:GetAtlas())
      assert.equal("common-dropdown-c-button", row.next.bg:GetAtlas())
      Row().next:Click()
      assert.equal("common-dropdown-icon-back", row.back.icon:GetAtlas())
      assert.equal("common-dropdown-c-button", row.back.bg:GetAtlas())
      Row().next:Click()
      assert.equal("common-dropdown-icon-next-disabled", row.next.icon:GetAtlas())
      assert.equal("common-dropdown-c-button-disabled", row.next.bg:GetAtlas())
      assert.equal(FOCUS_ATLAS, row.glow.focus:GetAtlas())
    end)

    describe("arrow hover and press states", function()
      local C = "common-dropdown-c-button"
      local function Fire(button, script) button.scripts[script](button) end
      local function Look(button)
        local _, _, _, x, y = button.icon:GetPoint(1)
        return button.bg:GetAtlas(), { x, y }
      end

      it("ArrowBackground picks disabled, pressed+hover, hover, pressed, normal in Blizzard's order", function()
        local B = wow.LoadAddon().ChoiceBox
        assert.equal(C .. "-disabled", B.ArrowBackground(false, true, true))
        assert.equal(C .. "-pressedhover-2", B.ArrowBackground(true, true, true))
        assert.equal(C .. "-hover-2", B.ArrowBackground(true, true, nil))
        assert.equal(C .. "-pressed-2", B.ArrowBackground(true, nil, true))
        assert.equal(C, B.ArrowBackground(true, nil, nil))
      end)

      it("hover, press, press and hover, release and leave each change the background and the icon offset", function()
        Init()
        local next = Row().next
        assert.same({ C, { 0, 0 } }, { Look(next) })
        Fire(next, "OnEnter")
        assert.same({ C .. "-hover-2", { 0, 0 } }, { Look(next) })
        Fire(next, "OnMouseDown")
        assert.same({ C .. "-pressedhover-2", { 2, -1 } }, { Look(next) })
        Fire(next, "OnLeave")
        assert.same({ C .. "-pressed-2", { 2, -1 } }, { Look(next) })
        Fire(next, "OnEnter")
        Fire(next, "OnMouseUp")
        assert.same({ C .. "-hover-2", { 0, 0 } }, { Look(next) })
        Fire(next, "OnLeave")
        assert.same({ C, { 0, 0 } }, { Look(next) })
        assert.equal("common-dropdown-icon-next", next.icon:GetAtlas())
      end)

      it("the offset is set outright: repeated presses don't drift", function()
        Init()
        local next = Row().next
        for _ = 1, 3 do
          Fire(next, "OnMouseDown")
          Fire(next, "OnMouseDown")
        end
        assert.same({ 2, -1 }, select(2, Look(next)))
        assert.equal(1, next.icon:GetNumPoints())
        Fire(next, "OnMouseUp")
        assert.same({ 0, 0 }, select(2, Look(next)))
      end)

      it("a redraw while hovered or held keeps that look", function()
        Init()
        local next = Row().next
        Fire(next, "OnEnter")
        Editor.Refresh()
        assert.equal(C .. "-hover-2", next.bg:GetAtlas())
        Fire(next, "OnMouseDown")
        Editor.Refresh()
        assert.same({ C .. "-pressedhover-2", { 2, -1 } }, { Look(next) })
      end)

      it("a disabled arrow gets no hover or press, and the disabled look stays", function()
        Init()
        local back = Row().back
        for _, script in ipairs({ "OnEnter", "OnMouseDown" }) do Fire(back, script) end
        assert.same({ C .. "-disabled", { 0, 0 } }, { Look(back) })
        assert.is_nil(back.over)
        assert.is_nil(back.down)
        assert.equal("common-dropdown-icon-back-disabled", back.icon:GetAtlas())
      end)

      it("a step that reaches the end mid-press clears hover and press and the offset", function()
        Init({ list = { { id = "1", slices = {}, style = "ring" } } })
        local next = Row().next
        Fire(next, "OnEnter")
        Fire(next, "OnMouseDown")
        assert.same({ C .. "-pressedhover-2", { 2, -1 } }, { Look(next) })
        next:Click() -- the release's click: ring -> flyout, the end
        assert.is_false(next:IsEnabled())
        assert.same({ C .. "-disabled", { 0, 0 } }, { Look(next) })
        assert.is_nil(next.over)
        assert.is_nil(next.down)
        Fire(next, "OnMouseUp") -- the release arrives after: nothing
        Fire(next, "OnLeave")
        assert.same({ C .. "-disabled", { 0, 0 } }, { Look(next) })
        -- Going back up from the end, the arrow is plain again, not held.
        Press("PADDRIGHT")
        State().area = "style"
        Row().back:Click()
        assert.same({ C, { 0, 0 } }, { Look(Row().next) })
      end)

      it("hiding the row mid-press (the editor closing or a picker opening) clears both arrows", function()
        Init()
        for _, how in ipairs({ "close", "picker" }) do
          local next = Row().next
          Fire(next, "OnEnter")
          Fire(next, "OnMouseDown")
          if how == "close" then
            Editor.Close()
          else
            Press("PADDRIGHT", "PADDRIGHT")
            State().slot = 3
            Press("PAD1")
            assert.equal("picker", State().mode)
          end
          assert.is_false(Shown(Row()))
          assert.is_nil(next.over, how)
          assert.is_nil(next.down, how)
          assert.same({ 0, 0 }, select(2, Look(next)), how)
          assert.equal(C, next.bg:GetAtlas(), how)
          if how == "close" then assert.is_true(Editor.Open()) else Press("PAD2") end
          assert.equal(C, Row().next.bg:GetAtlas(), how)
        end
      end)

      it("hiding the row clears the state even if the client never runs the arrows' OnHide", function()
        Init()
        for _, arrow in ipairs({ Row().back, Row().next }) do arrow.scripts.OnHide = nil end
        Row().next.over, Row().next.down = true, true
        Press("PADDRIGHT", "PADDRIGHT")
        State().slot = 3
        Press("PAD1") -- the Add picker hides the row through HideRightPanel
        assert.equal("picker", State().mode)
        assert.is_false(Shown(Row()))
        assert.is_nil(Row().next.over)
        assert.is_nil(Row().next.down)
        assert.same({ C, { 0, 0 } }, { Look(Row().next) })
      end)

      it("the arrow's own OnHide clears the state too", function()
        Init()
        local next = Row().next
        Fire(next, "OnEnter")
        Fire(next, "OnMouseDown")
        Fire(next, "OnHide")
        assert.same({ C, { 0, 0 } }, { Look(next) })
      end)

      it("the value box never shows a hover or press look", function()
        Init()
        assert.equal(C, Row().box.bg:GetAtlas())
        assert.is_nil(Row().box.scripts.OnEnter)
        assert.is_nil(Row().box.scripts.OnMouseDown)
      end)

      it("the flat arrows keep working through hover and press scripts", function()
        Init({ missing = true })
        local next = Row().next
        Fire(next, "OnEnter")
        Fire(next, "OnMouseDown")
        Fire(next, "OnMouseUp")
        Fire(next, "OnHide")
        assert.equal(1, next.label:GetAlpha())
        next:Click()
        assert.equal("ring", Saved(1).style)
      end)
    end)

    it("the focus glow shows only on the row while it is focused in browse mode, and sits above the arrows", function()
      Init()
      assert.is_false(Row().glow.focus:IsShown())
      ToRow()
      assert.is_true(Row().glow.focus:IsShown())
      assert.is_true(Row().glow:GetFrameLevel() > Row().back:GetFrameLevel())
      assert.is_true(Row().glow:GetFrameLevel() > Row().box:GetFrameLevel())
      Press("PADDDOWN")
      assert.is_false(Row().glow.focus:IsShown())
      Press("PADDUP", "PADDUP")
      assert.is_false(Row().glow.focus:IsShown())
    end)

    for index = 1, #ATLASES + 1 do
      local label = ATLASES[index] or "all nine"
      it("with " .. label .. " missing the whole row is flat, works, and shows its states", function()
        Init({ missing = index <= #ATLASES and { ATLASES[index] } or true })
        local row = Row()
        assert.is_true(row.flat)
        assert.equal("<", row.back.label:GetText())
        assert.equal(">", row.next.label:GetText())
        assert.is_nil(row.box.bg:GetAtlas())
        assert.is_nil(row.back.bg:GetAtlas())
        assert.is_nil(row.back.icon)
        assert.same({ 0, 0, 0, 0.5 }, row.box.bg.colorTexture)
        assert.same({ 0, 0, 0, 0.5 }, row.back.bg.colorTexture)
        -- Disabled look: Default disables back; the label is dimmed.
        assert.is_false(row.back:IsEnabled())
        assert.equal(0.4, row.back.label:GetAlpha())
        assert.equal(1, row.next.label:GetAlpha())
        ToRow()
        assert.is_true(row.glow.focus:IsShown())
        Press("PADDRIGHT")
        assert.equal("Ring", Text())
        assert.equal(1, row.back.label:GetAlpha())
        Press("PADDRIGHT")
        assert.equal("Flyout", Text())
        assert.equal(0.4, row.next.label:GetAlpha())
        assert.is_false(row.next:IsEnabled())
        assert.equal("flyout", Saved(1).style)
        row.back:Click()
        assert.equal("ring", Saved(1).style)
        assert.equal(3, #wow.sounds)
      end)
    end

    it("with the focus atlas unknown the glow is the flat gold", function()
      Init({ focusMissing = true })
      assert.is_nil(Row().glow.focus:GetAtlas())
      assert.same({ 1, 0.82, 0, 0.35 }, Row().glow.focus.colorTexture)
      ToRow()
      assert.is_true(Row().glow.focus:IsShown())
    end)

    it("with C_Texture missing the row is flat and nothing raises", function()
      Init({ noOpen = true })
      _G.C_Texture = nil
      assert.is_true(Editor.Open())
      assert.is_true(Row().flat)
      ToRow()
      Press("PADDRIGHT")
      assert.equal("ring", Saved(1).style)
    end)
  end)

  describe("the export (stub and art fidelity)", function()
    local B = "Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml"
    local function Read(path)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n"))
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end

    it("the arrow atlases, the box atlases, the arrow size and the DEFAULT label are Blizzard's", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local steppers = Read(B)
      has(steppers, '<KeyValue key="normalAtlas" type="string" value="common-dropdown-icon-next"/>')
      has(steppers, '<KeyValue key="disabledAtlas" type="string" value="common-dropdown-icon-next-disabled"/>')
      has(steppers, '<KeyValue key="normalAtlas" type="string" value="common-dropdown-icon-back"/>')
      has(steppers, '<KeyValue key="disabledAtlas" type="string" value="common-dropdown-icon-back-disabled"/>')
      local menu = Read("Blizzard_Menu/MenuTemplates.lua")
      -- The arrow button's background: the box art when enabled, its disabled version otherwise.
      has(menu, 'return "common-dropdown-c-button";\n\t\tend\n\tend\n\n\treturn "common-dropdown-c-button-disabled";')
      has(menu, "local icon = self:IsEnabled() and self.normalAtlas or self.disabledAtlas;")
      local xml = Read("Blizzard_Menu/MenuTemplates.xml")
      has(xml, '<Texture parentKey="Background" atlas="common-dropdown-c-button" useAtlasSize="true">')
      for _, hover in ipairs({ "hover-2", "pressed-2", "pressedhover-2" }) do
        has(menu, 'return "common-dropdown-c-button-' .. hover .. '";')
      end
      has(menu, "if self:IsDownOver() then\n\t\t\treturn \"common-dropdown-c-button-pressedhover-2\";\n"
        .. "\t\telseif self:IsOver() then\n\t\t\treturn \"common-dropdown-c-button-hover-2\";\n"
        .. "\t\telseif self:IsDown() then\n\t\t\treturn \"common-dropdown-c-button-pressed-2\";")
      has(menu, "local x, y = 2, -1;\n\tself:SetDisplacedRegions(x, y, self.Icon);")
      local state = Read("Blizzard_SharedXMLBase/ButtonStateBehavior.lua")
      has(state, "function ButtonStateBehaviorMixin:OnEnter()\n\tif self:IsEnabled() then\n\t\tself.over = true;")
      has(state, "function ButtonStateBehaviorMixin:OnMouseDown()\n\tif self:IsEnabled() then\n\t\tself.down = true;")
      has(state, "function ButtonStateBehaviorMixin:OnShow()\n\tself.down = nil;\n\tself.over = nil;")
      has(Read("Blizzard_Settings_Shared/Blizzard_SettingControls.lua"), "self.Control.Dropdown:SetWidth(220);")
      local stepperLua = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua")
      has(stepperLua, 'self.IncrementButton:SetPoint("LEFT", self.Dropdown, "RIGHT", '
        .. "(self.incrementOffsetX or 4), 0);")
      has(stepperLua, 'self.DecrementButton:SetPoint("RIGHT", self.Dropdown, "LEFT", '
        .. "(self.decrementOffsetX or -5), 0);")
      has(xml, '<Anchor point="TOPLEFT" x="-7" y="7"/>')
      has(xml, '<Button name="WowStyle2IconButtonTemplate" mixin="WowStyle2IconButtonMixin" virtual="true">\n'
        .. '\t\t<Size x="26" y="25"/>')
      has(xml, '<FontString parentKey="Text" inherits="GameFontNormal" wordwrap="false" justifyH="CENTER">')
      has(Read("Blizzard_SettingsDefinitions_Frame/Mounts.lua"), "container:Add(4, DEFAULT);")
      -- The stepper plays the sound on a click and its arrows come from the same templates.
      has(Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua"),
        "PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON);")
      -- Camelot doesn't override the stepper's mixin or the arrow template.
      local camelot = Read("Blizzard_SharedXML/Camelot/SharedUIPanelTemplates.lua")
      assert.is_nil(camelot:find("DropdownWithSteppersMixin", 1, true))
      assert.is_nil(Read("Blizzard_Menu/Camelot/Menu.xml"):find("WowStyle2IconButton", 1, true))
    end)
  end)
end)
