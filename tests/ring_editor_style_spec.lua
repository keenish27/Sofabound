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
-- The clickable box's states, and the list. Always known here.
local OTHER_ATLASES = {
  "common-dropdown-c-button-hover-1", "common-dropdown-c-button-pressed-1",
  "common-dropdown-c-button-pressedhover-1", "common-dropdown-c-button-open",
  "common-dropdown-c-bg", "common-dropdown-customize-mouseover", "gamepad-menuproxy-focus-prototype",
  "gamepad-largecursor-white", "gamepad-largecursor",
}
local FOCUS_ATLAS = "search-highlight" -- the old blue focus art: known here, so a use would show

-- The stubs have no geometry, so this works out a region's place the way the client does, from its real
-- size and its one anchor, up to a 1024 x 768 screen. Nothing about the answer is set in a test.
local POINTS = {
  TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
  RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
}
local function Rect(frame)
  if frame == UIParent then return 0, 0, 1024, 768 end
  assert.equal(1, frame:GetNumPoints())
  assert.is_nil(frame.allPoints)
  assert.equal(1, frame:GetEffectiveScale())
  local point, relative, relativePoint, x, y = frame:GetPoint(1)
  local left, bottom, width, height = Rect(relative)
  local from, to = POINTS[relativePoint], POINTS[point]
  local w, h = frame:GetSize()
  return left + from[1] * width + x - to[1] * w, bottom + from[2] * height + y - to[2] * h, w, h
end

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
  -- opts.noOtherArt leaves the box's states, the list's art and the pointer's art unknown; opts.bar
  -- installs the macro and action bar fakes (placing).
  local function Init(opts)
    opts = opts or {}
    local list = opts.list or {
      { id = "1", slices = { { kind = "item", id = 111 }, { kind = "item", id = 222 } } },
      { id = "2", slices = {} },
    }
    local saved = { SofaboundCharDB = { rings = { list = Copy(list) } } }
    if opts.main then saved.SofaboundDB = { rings = { style = opts.main } } end
    ns = wow.LoadAndInit({ savedVariables = saved })
    wow.items[111] = { spell = true, name = "Conjured Bread", icon = 1001, count = 5 }
    wow.items[222] = { spell = true, name = "Healing Potion", icon = 1002, count = 3 }
    wow.items[333] = { spell = true, name = "Linen Bandage", icon = 1003, count = 3 }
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
    for _, atlas in ipairs(OTHER_ATLASES) do wow.knownAtlases[atlas] = (not opts.noOtherArt) or nil end
    wow.knownAtlases[FOCUS_ATLAS] = true
    _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = { GetRGB = function() return 0.2, 0.4, 0.6 end } -- made up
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
  -- Whether the row's pointer is visible. It must be moving exactly when it is.
  local function Pointing()
    local pointer = Row().pointer
    local visible = Shown(pointer)
    assert.equal(visible, pointer.move:IsPlaying())
    return visible
  end
  local function Chat()
    local out = {}
    for n, line in ipairs(wow.chat) do out[n] = (line:gsub("^.-|r: ", "")) end
    return out
  end
  -- Spec 032: the red lines (AddExternalErrorMessage only) by text.
  local function Red()
    local out = {}
    for n, entry in ipairs(wow.uiErrors) do
      assert.is_true(entry.external)
      out[n] = entry.text
    end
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
      local clearCover = W().buttons[2].cover
      local parts = { row, row.back, row.next, row.box, row.pointer, row.back.cover, row.next.cover,
        row.control.list, row.control.list.outline, row.control.list.pointer, clearCover }
      for _, listRow in ipairs(row.control.list.rows) do parts[#parts + 1] = listRow end
      assert.equal(14, #parts)
      for _, part in ipairs(parts) do
        assert.is_nil(part:GetName())
        assert.is_false(part:IsProtected())
        assert.is_nil(part.template)
        assert.same({}, part.attributes)
        assert.same({}, part.events)
      end
      local made = #wow.frames
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PAD1", "PADDDOWN", "PAD1")
      assert.equal("ring", Saved(1).style)
      assert.equal(Editor.GetFrame(), row:GetParent())
      for _, part in ipairs({ row.back, row.next }) do
        assert.is_nil(part.secureAttributes)
        assert.equal("Button", part.frameType)
      end
      Editor.Close()
      assert.is_true(Editor.Open())
      assert.equal(row, Row()) -- not made again
      assert.equal(made, #wow.frames) -- nor does using the list make any
    end)

    it("sits at (216, -312), 416 wide, above the bottom strip, inside the window (spec 033)", function()
      Init()
      local _, rel, relPoint, x, y = Row():GetPoint(1)
      assert.equal(Editor.GetFrame(), rel)
      assert.equal("TOPLEFT", relPoint)
      assert.same({ 216, -312 }, { x, y })
      assert.equal(26, Row():GetHeight())
      assert.equal(416, Row():GetWidth()) -- as wide as the slot grid's inset
      -- Above the strip's top edge (the window's height less 10 and the button's 22).
      assert.is_true(-312 - Row():GetHeight() >= -(456 - 10 - 22))
      assert.equal(456, Editor.GetFrame():GetHeight())
    end)

    it("doesn't overlap the drop area or the bottom strip", function()
      Init()
      local drop = ns.RingEditorDrag.DropArea()
      local _, _, _, _, dropTop = drop:GetPoint(1)
      local dropBottom = dropTop - drop:GetHeight()
      local rowTop = select(5, Row():GetPoint(1))
      assert.is_true(rowTop < dropBottom, "the row starts below the drop area")
      local frameHeight = Editor.GetFrame():GetHeight()
      for _, button in ipairs(W().buttons) do
        assert.is_true(rowTop - Row():GetHeight() >= -(frameHeight - 10 - button:GetHeight()),
          "the strip starts below the row")
      end
    end)

    it("has the label, a clickable value box wide enough for the longest text, and two arrows", function()
      Init()
      local row = Row()
      assert.equal("Style", row.label:GetText())
      assert.is_true(row.box:IsMouseEnabled())
      assert.equal("Button", row.box.frameType)
      assert.is_false(row.pointer:IsMouseEnabled())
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
      for _, part in ipairs({ Row(), Row().back, Row().next, Row().box, Row().pointer }) do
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
      assert.same({ "Refused for the test." }, Red()) -- spec 032 AC5: red, not chat
      assert.same({}, Chat())
      assert.equal("Ring", Text())
      assert.equal("ring", Control().value)
      assert.is_true(Row().next:IsEnabled())
      assert.same({}, wow.sounds)
    end)

    it("its list is above the slots, panel buttons, the row's pointer and everything on them", function()
      Init()
      local level = Control().list:GetFrameLevel()
      local function Below(frame, label)
        assert.is_true(frame:GetFrameLevel() < level, label)
        for _, child in ipairs({ frame:GetChildren() }) do Below(child, label) end
      end
      for i, slot in ipairs(W().slots) do Below(slot, "slot " .. i) end
      for i, button in ipairs(W().buttons) do Below(button, "button " .. i) end
      for _, part in ipairs({ Row().pointer, Row().box, Row().back, Row().next }) do Below(part, "row") end
      -- The window's arrow on a slot, also after it was on a ring row or button (above the border and glow,
      -- and hidden while the list is open).
      for _, area in ipairs({ "slots", "tabs", "buttons", "tabs", "slots" }) do
        State().area = area
        Editor.Refresh()
        assert.is_true(W().arrow:IsVisible(), area)
        if area == "slots" then Below(W().arrow, "arrow on " .. area) end
      end
    end)
  end)

  describe("when it is shown (AC5)", function()
    it("shows in the normal ring view and hides with no rings; shows again with the first ring", function()
      Init({ list = {} })
      assert.is_false(Shown(Row()))
      Press("PAD1") -- Add ring on the empty tab list
      assert.is_true(Shown(Row()))
    end)

    it("is hidden under the picker, and no click has an effect under a confirm or the rename box", function()
      Init({ bar = true })
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "spell", id = SPELL, texture = 999 }
      -- The Add picker hides the row; a confirm or the rename box leaves it behind the dim (spec 033 T7).
      local function Covered(open, close, label, behindDim)
        open()
        assert.equal(behindDim == true, Shown(Row()), label .. ": hidden")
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
      -- Clear and Delete confirms, the rename box.
      local function ToButton(n)
        State().area, State().button = "buttons", n
        Editor.Handle("A")
      end
      Covered(function() ToButton(2) end, function() Press("PAD2") end, "clear confirm", true)
      Covered(function() ToButton(1) end, function() Press("PAD2") end, "delete confirm", true)
      Covered(function() ToButton(3) end, function() Press("PAD2") end, "rename box", true)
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
      assert.same({}, Red()) -- spec 032: a saved step shows nothing red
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

    it("a refused step shows the message red, plays no sound and saves nothing", function()
      Init()
      ToRow()
      ns.Rings.SetStyle = function(...)
        calls[#calls + 1] = { style = select(2, ...) }
        return false, "Refused for the test."
      end
      local before = Snap()
      Press("PADDRIGHT")
      local after = Snap()
      assert.same({ "Refused for the test." }, Red()) -- spec 032 AC5: red, not chat
      assert.same({}, Chat())
      assert.same({}, wow.sounds)
      assert.is_nil(Saved(1).style)
      assert.equal(1, #calls)
      before.calls, after.calls, before.chat, after.chat = nil, nil, nil, nil
      assert.same(before, after)
    end)

    it("the real Rings.SetStyle's refusal text shows red and nothing is saved or played", function()
      Init()
      ToRow()
      local real = ns.Rings.SetStyle
      ns.Rings.SetStyle = function(ring, style)
        -- The editor only runs out of combat; this is the API's own refusal for a ring it no longer has.
        return real({ key = "gone", record = ring.record, names = ring.names }, style)
      end
      Press("PADDRIGHT")
      assert.same({ ns.Rings.NO_SUCH_RING_TEXT }, Red()) -- spec 032 AC5: red, not chat
      assert.same({}, Chat())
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

    it("X on the row does nothing at all", function()
      Init()
      ToRow()
      local before = Snap()
      Press("PAD3")
      assert.same(before, Snap())
    end)
  end)

  describe("focus and the real keys (AC4)", function()
    it("Down from every bottom-row slot reaches the row, then Change Name", function()
      for slot = 5, 8 do
        Init()
        State().area, State().slot = "slots", slot
        Editor.Refresh()
        Press("PADDDOWN")
        assert.equal("style", State().area, slot)
        assert.equal(slot - 4, State().styleColumn, slot)
        assert.is_true(Pointing(), slot)
        for _, button in ipairs(W().buttons) do assert.is_falsy(button.highlightLocked, slot) end
        assert.is_false(W().arrow:IsVisible(), slot) -- one arrow: the row's
        Press("PADDDOWN")
        assert.equal("buttons", State().area, slot)
        assert.equal(3, State().button, slot)
        assert.equal(slot - 4, State().styleColumn, slot)
        assert.is_false(Pointing(), slot)
        assert.is_true(W().buttons[3].highlightLocked, slot)
        assert.equal(W().buttons[3], select(2, W().arrow:GetPoint(1)), slot)
      end
    end)

    it("Up from Change Name reaches the row at the kept column, then the slot Up would have reached", function()
      for column = 1, 4 do
        Init()
        State().area, State().button, State().styleColumn = "buttons", 3, column
        Editor.Refresh()
        Press("PADDUP")
        assert.equal("style", State().area, column)
        assert.equal(column, State().styleColumn, column)
        assert.is_true(Pointing(), column)
        Press("PADDUP")
        assert.equal("slots", State().area, column)
        assert.equal(4 + column, State().slot, column)
        assert.is_true(W().slots[4 + column].focus:IsShown(), column)
        assert.equal(W().slots[4 + column].icon, select(2, W().arrow:GetPoint(1)), column)
        assert.is_false(Pointing(), column)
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

    it("Y starts placing and B returns to the row; LB and RB keep the focus on it", function()
      Init({ bar = true })
      ToRow()
      Press("PADDDOWN", "PADDUP", "PADRSHOULDER")
      assert.equal("style", State().area)
      assert.equal(2, State().selected)
      local column = State().styleColumn
      Press("PAD4")
      assert.is_false(Editor.GetFrame():IsShown())
      assert.is_false(Shown(Row()))
      Press("PAD2")
      assert.is_true(Editor.GetFrame():IsShown())
      assert.equal("style", State().area)
      assert.equal(column, State().styleColumn)
      assert.is_true(Shown(Row()))
      assert.is_true(Pointing())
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
      assert.is_false(Pointing())
      assert.same({}, calls)
    end)

    it("the footer shows A Select on the row (no X), only A Select and B Cancel in the list, then the row's again",
      function()
        Init()
        ToRow()
        local function Footer()
          local shown = {}
          for i, prompt in ipairs(W().footer.prompts) do
            if prompt.icon:IsShown() then shown[i] = prompt.text:GetText() end
          end
          return shown
        end
        local onRow = { [1] = "Select", [2] = "Back", [4] = "Place on Action Bar", [5] = "Ring" }
        assert.same(onRow, Footer())
        Press("PAD1")
        assert.same({ "Select", "Cancel" }, Footer())
        Press("PAD2")
        assert.same(onRow, Footer())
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

    it("takes the column from the focus: the slot's column, else the stored one (never a button's)", function()
      Init()
      State().area, State().slot = "slots", 7
      Row().next:Click()
      assert.same({ "style", 3 }, { State().area, State().styleColumn })
      State().area, State().button, State().styleColumn = "buttons", 2, 4
      Row().next:Click()
      assert.same({ "style", 4 }, { State().area, State().styleColumn })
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
      for _, part in ipairs({ Row(), Row().box, Row().pointer, Row().back, Row().next }) do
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
    end)

    it("the row has a pointer and no highlight, and the editor's other controls keep theirs", function()
      Init()
      local row = Row()
      assert.equal("gamepad-largecursor-white", row.pointer.art:GetAtlas())
      assert.same({ 0.2, 0.4, 0.6, 1 }, { row.pointer.art:GetVertexColor() })
      assert.is_nil(row.focus)
      for _, frame in ipairs({ row, row:GetChildren() }) do
        assert.is_nil(frame.focus)
        for _, texture in ipairs(frame.textures or {}) do assert.is_not.equal(FOCUS_ATLAS, texture:GetAtlas()) end
      end
      -- Spec 024: the ring rows have the arrow and the gray band instead, the slots the arrow and their
      -- gold glow, and the panel buttons the arrow and their own mouse-over art (locked).
      assert.is_nil(W().tabs[1].focus)
      assert.is_true(W().tabs[1].band:IsShown())
      assert.equal(W().tabs[1], select(2, W().arrow:GetPoint(1)))
      assert.is_true(W().arrow:IsVisible())
      for _, slot in ipairs(W().slots) do assert.is_table(slot.focus) end
      for _, button in ipairs(W().buttons) do
        assert.is_nil(button.focus)
        assert.is_falsy(button.highlightLocked)
      end
      State().area, State().slot = "slots", 2
      Editor.Refresh()
      assert.is_true(W().slots[2].focus:IsShown())
      assert.equal(W().slots[2].icon, select(2, W().arrow:GetPoint(1)))
      State().area, State().button = "buttons", 3
      Editor.Refresh()
      assert.is_true(W().buttons[3].highlightLocked)
      assert.equal(W().buttons[3], select(2, W().arrow:GetPoint(1)))
      assert.is_false(W().slots[2].focus:IsShown())
    end)

    it("the pointer is between the label and the back arrow, and never reaches the back arrow", function()
      Init()
      local row, pointer = Row(), Row().pointer
      -- Its art's right edge is the frame's, whatever the art's size. That size isn't in the export, so
      -- this doesn't show that the art fits. It's checked in game.
      assert.same({ "RIGHT", pointer, "RIGHT", 0, 0 }, { pointer.art:GetPoint(1) })
      local left, bottom, width, height = Rect(pointer)
      local right = left + width
      local farthest, x = 0, 0
      for _, step in ipairs({ pointer.move:GetAnimations() }) do
        local dx, dy = step:GetOffset()
        x, farthest = x + dx, math.max(farthest, x + dx)
        assert.equal(0, dy)
      end
      assert.equal(0, x) -- back where it started
      assert.equal(4, farthest)
      local backLeft = Rect(row.back)
      assert.equal(5, backLeft - right)
      assert.is_true(right + farthest < backLeft)
      assert.equal(row.back, row.back.cover.allPoints) -- so it doesn't reach the cover either
      local _, rowBottom, _, rowHeight = Rect(row)
      assert.equal(rowBottom + rowHeight / 2, bottom + height / 2)
      -- With the label as wide as the stubs' 6 pixels per character makes it, there are 92 pixels left.
      local _, labelRow, _, labelX = row.label:GetPoint(1)
      assert.equal(row, labelRow)
      assert.equal(92, right - (Rect(row) + labelX + row.label:GetStringWidth()))
    end)

    it("without the pointer's art, it's gold text at the same place, and it still moves", function()
      Init({ noOtherArt = true })
      local pointer = Row().pointer
      assert.equal(">", pointer.art:GetText())
      assert.same({ 1, 0.82, 0 }, { pointer.art:GetTextColor() })
      assert.same({ "RIGHT", pointer, "RIGHT", 0, 0 }, { pointer.art:GetPoint(1) })
      assert.same({ "RIGHT", Row().back, "LEFT", -5, 0 }, { pointer:GetPoint(1) })
      ToRow()
      assert.is_true(Pointing())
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

      it("the value box has its own hover, press and open looks, which closing the editor clears", function()
        Init()
        local box = Row().box
        assert.equal(C, box.bg:GetAtlas())
        Fire(box, "OnEnter")
        Fire(box, "OnMouseDown")
        assert.equal(C .. "-pressedhover-1", box.bg:GetAtlas())
        Fire(box, "OnMouseUp")
        box:Click()
        assert.equal(C .. "-hover-1", box.bg:GetAtlas())
        Fire(box, "OnLeave")
        assert.equal(C .. "-open", box.bg:GetAtlas())
        Fire(box, "OnEnter")
        Editor.Close()
        assert.equal(C, box.bg:GetAtlas())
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

    it("the pointer shows only on the row in browse mode, above the box, arrows and covers", function()
      Init()
      assert.is_false(Pointing())
      ToRow()
      assert.is_true(Pointing())
      local row = Row()
      for _, part in ipairs({ row.box, row.back, row.next, row.back.cover, row.next.cover }) do
        assert.is_true(row.pointer:GetFrameLevel() > part:GetFrameLevel())
      end
      assert.is_true(row.pointer:GetFrameLevel() < row.control.list:GetFrameLevel())
      Press("PADDDOWN")
      assert.is_false(Pointing())
      Press("PADDUP")
      assert.is_true(Pointing())
      Press("PADDUP")
      assert.is_false(Pointing())
    end)

    it("a redraw doesn't restart the pointer's movement", function()
      Init()
      ToRow()
      local plays, stops = 0, 0
      Row().pointer.move:SetScript("OnPlay", function() plays = plays + 1 end)
      Row().pointer.move:SetScript("OnStop", function() stops = stops + 1 end)
      Editor.Refresh()
      Press("PADDRIGHT")
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0.1)
      assert.is_true(Pointing())
      assert.same({ 0, 0 }, { plays, stops })
    end)

    it("the pointer hides when the list opens, at once, and is back when it closes", function()
      Init()
      ToRow()
      local Internal = ns.RingEditorInternal
      for _ = 1, 2 do
        Internal.RunAction({ name = "openStyleList" }, Internal.LiveRings()) -- with no redraw
        assert.is_true(Row().control:IsOpen())
        assert.is_false(Pointing())
        Editor.Refresh()
        assert.is_false(Pointing())
        Internal.ToBrowse()
        assert.is_false(Row().control:IsOpen())
        assert.is_true(Pointing())
      end
      -- Also if only the mode says it's closed.
      Press("PAD1")
      ns.RingEditorState.SetMode(State(), "browse")
      local ring = Internal.SelectedRing(Internal.LiveRings())
      ns.RingEditorStyle.Draw(ring)
      assert.is_true(Row().control:IsOpen())
      assert.is_false(Pointing())
    end)

    it("the pointer stops when the row or the editor is hidden, even if the client never runs its OnHide",
      function()
        local HIDES = {
          ["the row"] = function() ns.RingEditorStyle.Hide() end,
          ["placing"] = function() Press("PAD4") end,
          ["the editor"] = function() Editor.Close() end,
          ["the whole UI"] = function() UIParent:Hide() end,
          combat = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
        }
        for label, Hide in pairs(HIDES) do
          for _, runs in ipairs({ true, false }) do
            Init({ bar = true })
            ToRow()
            assert.is_true(Pointing())
            if not runs then Row().pointer.scripts.OnHide = nil end
            Hide()
            assert.is_false(Shown(Row().pointer), label)
            assert.is_false(Row().pointer.move:IsPlaying(), label)
            -- Spec 024 T2: nor is the window's arrow (the focus wasn't on a ring row).
            assert.is_false(Shown(W().arrow), label)
            assert.is_false(W().arrow.move:IsPlaying(), label)
          end
        end
      end)

    it("the pointer is back, and moving, when the whole UI is shown again, with the list open or not", function()
      for _, open in ipairs({ false, true }) do
        Init()
        ToRow()
        if open then Press("PAD1") end
        UIParent:Hide()
        assert.is_false(Pointing())
        UIParent:Show() -- with no redraw
        assert.equal("style", State().area)
        assert.is_true(Pointing())
        assert.is_false(Row().control:IsOpen())
        -- Spec 024 T2: the window's arrow comes back only on a focused ring row, so not here.
        assert.is_false(Shown(W().arrow))
        assert.is_false(W().arrow.move:IsPlaying())
      end
    end)

    it("reopening the editor starts with no pointer, and the row gets it again", function()
      Init()
      ToRow()
      Editor.Close()
      assert.is_true(Editor.Open())
      assert.is_false(Pointing())
      ToRow()
      assert.is_true(Pointing())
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
        assert.is_true(Pointing())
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

  -- The list in the editor (F2). "Closed" always means the mode and the control are both closed.
  describe("the list (F2)", function()
    local function Control() return Row().control end
    local function List() return Control().list end
    local function Highlight() return Control():GetHighlighted() end
    local function NextFrame() wow.AdvanceTime(0.02) end -- a later mouse release

    local function CheckOpen(label)
      assert.equal("styleList", State().mode, label)
      assert.is_true(Control():IsOpen(), label)
      assert.is_true(List():IsVisible(), label)
      assert.equal("style", State().area, label)
      assert.is_false(Row().pointer:IsShown(), label)
      assert.is_false(Pointing(), label)
      assert.is_true(List().pointer:IsVisible(), label)
      assert.is_true(List().pointer.move:IsPlaying(), label)
    end

    local function CheckClosed(label)
      assert.equal("browse", State().mode, label)
      assert.is_false(Control():IsOpen(), label)
      assert.is_false(List():IsShown(), label)
      assert.is_false(List().pointer:IsShown(), label)
      assert.is_false(List().pointer.move:IsPlaying(), label)
      assert.is_nil((ns.RingEditorInternal.ModeTarget()), label)
    end

    -- Closed, with the focus on the row and the keys back to normal: Right steps (and back).
    local function CheckBackOnRow(label)
      CheckClosed(label)
      assert.equal("style", State().area, label)
      assert.is_true(Pointing(), label)
      local value = Control().value
      local there, back = "PADDRIGHT", "PADDLEFT"
      if value == "flyout" then there, back = back, there end
      Press(there)
      assert.is_not.equal(value, Control().value, label)
      Press(back)
      assert.equal(value, Control().value, label)
    end

    -- Opens the list on ring 1 with A, then clears what was recorded. The next click is a new one.
    local function Open(opts)
      Init(opts)
      ToRow()
      Press("PAD1")
      CheckOpen()
      NextFrame()
    end

    local function Own(style, slices)
      return { list = { { id = "1", slices = slices or {}, style = style }, { id = "2", slices = {} } } }
    end

    describe("keys", function()
      it("A opens it on the current value, gold and highlighted, with all three texts", function()
        for _, case in ipairs({ { nil, "default" }, { "ring", "ring" }, { "flyout", "flyout" } }) do
          Open(Own(case[1]))
          assert.equal(case[2], Highlight())
          local texts = {}
          for i, row in ipairs(List().rows) do
            texts[i] = row.text:GetText()
            local current = Control().choices[i].value == case[2]
            local expected = current and { 1, 0.82, 0 } or { 0.9, 0.9, 0.9 }
            assert.same(expected, { row.text:GetTextColor() })
            assert.equal(current, row.band:IsShown())
            if current then assert.equal(row, (select(2, List().pointer:GetPoint(1)))) end
          end
          assert.same({ "Default (Ring)", "Ring", "Flyout" }, texts)
          assert.same({}, calls)
        end
      end)

      it("shows the saved style, even if it changed with no redraw", function()
        Init()
        ToRow()
        Saved(1).style = "flyout"
        Press("PAD1")
        assert.equal("flyout", Highlight())
      end)

      it("Up and Down move the highlight with no wrap, and nothing else changes", function()
        Open(Own("ring"))
        local before = Snap()
        for _, step in ipairs({ { "PADDUP", "default" }, { "PADDUP", "default" }, { "PADDDOWN", "ring" },
          { "PADDDOWN", "flyout" }, { "PADDDOWN", "flyout" } }) do
          Press(step[1])
          assert.equal(step[2], Highlight())
          assert.same(before, Snap())
          CheckOpen()
        end
      end)

      it("Left, Right, X, Y, LB and RB do nothing", function()
        Open({ bar = true })
        Press("PADDDOWN")
        local before = Snap()
        for _, key in ipairs({ "PADDLEFT", "PADDRIGHT", "PAD3", "PAD4", "PADLSHOULDER", "PADRSHOULDER" }) do
          Press(key)
          assert.same(before, Snap(), key)
          assert.equal("ring", Highlight(), key)
          CheckOpen(key)
        end
      end)

      it("B closes it with no change, and B again goes to the tabs", function()
        Open()
        Press("PADDDOWN")
        local before = Snap()
        Press("PAD2")
        before.mode = "browse"
        assert.same(before, Snap())
        CheckBackOnRow()
        Press("PAD2")
        assert.equal("tabs", State().area)
        assert.is_true(Editor.IsShown())
      end)

      it("A B or Y pressed before the list opened acts on the list when released", function()
        for key, open in pairs({ PAD2 = false, PAD4 = true }) do
          Init()
          ToRow()
          local button = _G["SofaboundRing_Editor_" .. (key == "PAD2" and "B" or "Y")]
          button:Click("LeftButton", true)
          Press("PAD1")
          CheckOpen()
          button:Click("LeftButton", false)
          if open then CheckOpen() else CheckBackOnRow() end
        end
      end)
    end)

    describe("choosing", function()
      -- Picks `value` with A or with a click on its row.
      local HOW = {
        key = function(value)
          for _ = 1, 3 do Press("PADDUP") end
          while Highlight() ~= value do Press("PADDDOWN") end
          Press("PAD1")
        end,
        click = function(value) List().rows[ns.ChoiceBox.IndexOf(Control().choices, value)]:Click() end,
      }

      for name, Pick in pairs(HOW) do
        it("with a " .. name .. ": a new value is saved once, with one sound, and closes it", function()
          for _, case in ipairs({ { nil, "flyout" }, { "flyout", "ring" }, { "ring", "default" } }) do
            Open(Own(case[1]))
            local told = {}
            ns.Rings.OnChange(function() told[#told + 1] = { State().mode, Control():IsOpen() } end)
            Pick(case[2])
            local style = case[2]
            if style == "default" then style = nil end
            assert.equal(style, Saved(1).style)
            assert.equal(1, #calls)
            assert.equal(style, calls[1].style)
            assert.same({ "1", 2 }, { calls[1].id, calls[1].n })
            assert.same({ STEP_SOUND }, SoundIDs())
            assert.same({ { "browse", false } }, told) -- it had closed before the save
            assert.same({}, Chat())
            assert.equal(case[2], Control().value)
            CheckBackOnRow()
          end
        end)

        it("with a " .. name .. ": the current value only closes it", function()
          for _, style in ipairs({ "ring", "flyout", "default", "bogus" }) do
            local own = style ~= "default" and style or nil
            Open(Own(own))
            if style == "bogus" then -- a bad value that got in after loading: it counts as Default
              Saved(1).style = own
            end
            Pick((style == "bogus" or not own) and "default" or own)
            assert.equal(own, Saved(1).style)
            assert.same({}, calls)
            assert.same({}, wow.sounds)
            assert.same({}, Chat())
            CheckBackOnRow()
          end
        end)

        it("with a " .. name .. ": a refused save shows its message red, plays nothing and closes it", function()
          Open(Own("ring"))
          local real = ns.Rings.SetStyle
          ns.Rings.SetStyle = function() return false, "Refused for the test." end
          Pick("flyout")
          ns.Rings.SetStyle = real
          assert.same({ "Refused for the test." }, Red()) -- spec 032 AC5: red, not chat
          assert.same({}, Chat())
          assert.same({}, wow.sounds)
          assert.equal("ring", Saved(1).style)
          assert.equal("Ring", Text())
          CheckBackOnRow()
        end)
      end

      it("a row click chooses that row, not the highlighted one", function()
        Open()
        Press("PADDDOWN")
        List().rows[3]:Click()
        assert.equal("flyout", Saved(1).style)
        assert.same({ "flyout" }, Styles())
      end)

      it("with something on the cursor, a row click does nothing at all, and A still chooses", function()
        Open()
        wow.SetCursor("item", 333)
        Press("PADDDOWN")
        local before = Snap()
        for _, row in ipairs(List().rows) do
          row:Click()
          assert.is_false(wow.ReceiveDrag(row))
          assert.same(before, Snap())
          assert.equal("ring", Highlight())
          CheckOpen()
        end
        assert.same({}, wow.actionCalls)
        Press("PAD1")
        assert.equal("ring", Saved(1).style)
        assert.same(before.cursor, wow.cursor)
        CheckBackOnRow()
      end)
    end)

    describe("mouse", function()
      it("a click on the box opens it and focuses the row; another click closes it", function()
        Init()
        State().area, State().slot = "slots", 7
        Row().box:Click()
        CheckOpen()
        assert.equal(3, State().styleColumn)
        local before = Snap()
        NextFrame()
        Row().box:Click()
        before.mode = "browse"
        assert.same(before, Snap())
        CheckBackOnRow()
      end)

      it("a box click cancels a move first", function()
        Init()
        Press("PADDRIGHT", "PAD1")
        assert.equal("move", State().mode)
        local slices = Copy(Saved(1).slices)
        Row().box:Click()
        CheckOpen()
        assert.is_nil(State().held)
        assert.is_false(W().slots[1].down:IsShown())
        assert.same(slices, Saved(1).slices)
      end)

      it("a box click opens it with something on the cursor, which stays there", function()
        Init()
        wow.SetCursor("item", 333)
        local cursor = Copy(wow.cursor)
        Row().box:Click()
        CheckOpen()
        NextFrame()
        Row().box:Click()
        CheckBackOnRow()
        assert.same(cursor, wow.cursor)
        assert.same({}, wow.actionCalls)
      end)

      it("a box click does nothing while renaming, in combat, in a picker or with the editor closed", function()
        Init()
        local function Nothing(label)
          local before = Snap()
          Row().box:Click()
          assert.same(before, Snap(), label)
          assert.is_false(Control():IsOpen(), label)
        end
        State().area, State().button = "buttons", 3
        Editor.Handle("A")
        assert.is_true(Editor.IsRenaming())
        Nothing("renaming")
        Press("PAD2")
        State().area, State().slot = "slots", 3
        Press("PAD1")
        assert.equal("picker", State().mode)
        Nothing("picker")
        Press("PAD2")
        wow.inCombat = true
        Nothing("combat")
        wow.inCombat = false
        Editor.Close()
        Nothing("closed")
      end)

      it("an arrow that can step closes it and steps once, whatever is highlighted", function()
        for arrow, want in pairs({ next = "flyout", back = "default" }) do
          Open(Own("ring"))
          Press("PADDUP")
          Row()[arrow]:Click()
          assert.same({ want }, Styles())
          assert.same({ STEP_SOUND }, SoundIDs())
          CheckBackOnRow(arrow)
        end
      end)

      it("a disabled arrow only closes it, and does nothing with the list closed", function()
        for arrow, style in pairs({ back = "default", next = "flyout" }) do
          Open(Own(style ~= "default" and style or nil))
          local button = Row()[arrow]
          assert.is_false(button:IsEnabled())
          button:Click() -- the client sends it nothing
          CheckOpen(arrow)
          assert.is_true(button.cover:IsVisible())
          button.cover:Click()
          assert.same({}, calls)
          assert.same({}, wow.sounds)
          assert.is_false(button.cover:IsShown())
          local before = Snap()
          button.cover.scripts.OnClick(button.cover) -- a late click
          assert.same(before, Snap())
          CheckBackOnRow(arrow)
        end
      end)

      it("a click on any tab, slot or panel button only closes it", function()
        local targets = {}
        for i = 1, 2 do targets["tab " .. i] = function() return W().tabs[i] end end
        targets["New Ring"] = function() return W().newRing end
        for n = 1, 8 do targets["slot " .. n] = function() return W().slots[n] end end
        for i = 1, 3 do targets["button " .. i] = function() return W().buttons[i] end end
        for label, Target in pairs(targets) do
          for _, item in ipairs({ false, true }) do
            Open({ bar = true })
            if item then wow.SetCursor("item", 333) end
            local before = Snap()
            assert.is_true(Target():IsVisible(), label)
            Target():Click()
            before.mode = "browse"
            assert.same(before, Snap(), label)
            assert.is_false(Editor.IsRenaming(), label)
            assert.equal(2, #SofaboundCharDB.rings.list, label)
            CheckBackOnRow(label)
          end
        end
      end)

      it("a click on the last tab closes it with one ring and with the most rings", function()
        for _, count in ipairs({ 1, 8 }) do
          local list = {}
          for i = 1, count do list[i] = { id = tostring(i), slices = {} } end
          Open({ list = list })
          local last = count < 8 and W().newRing or W().tabs[count]
          assert.is_true(last:IsVisible())
          local after = count < 8 and W().tabs[count + 1] or W().newRing
          assert.is_false(after:IsVisible())
          last:Click()
          assert.equal(count, #SofaboundCharDB.rings.list)
          assert.equal(1, State().selected)
          CheckBackOnRow(count)
        end
      end)

      it("the disabled Clear button closes it too, through a cover that's only there with the list open", function()
        Open(Own(nil)) -- ring 1 is empty
        local clear = W().buttons[2]
        assert.is_false(clear:IsEnabled())
        clear:Click() -- the client sends it nothing
        CheckOpen()
        assert.equal(clear, clear.cover.allPoints)
        assert.is_true(clear.cover:GetFrameLevel() > clear:GetFrameLevel())
        assert.is_true(clear.cover:GetFrameLevel() < List():GetFrameLevel())
        assert.is_true(clear.cover:IsVisible())
        -- Spec 024 T3: the window's arrow sits above the cover (+4 against +2) when it's on a button, but
        -- it's hidden with the list open, and has the mouse off.
        assert.is_false(W().arrow:IsVisible())
        assert.is_false(W().arrow:IsMouseEnabled())
        assert.is_true(Editor.GetFrame():GetFrameLevel() + 4 > clear.cover:GetFrameLevel())
        clear.cover:Click()
        assert.is_false(clear.cover:IsShown())
        CheckBackOnRow()
        -- Closing the editor doesn't redraw it, so a click on the cover itself does nothing then.
        Press("PAD1")
        Editor.Close()
        assert.is_true(Editor.Open())
        assert.is_false(clear.cover:IsShown())
        local before = Snap()
        clear.cover.scripts.OnClick(clear.cover)
        assert.same(before, Snap())
        -- It's enabled with a slice in the ring, so there's no cover.
        Open()
        assert.is_true(W().buttons[2]:IsEnabled())
        assert.is_false(W().buttons[2].cover:IsShown())
      end)

      it("a click on the drop area or the list's own background leaves it open", function()
        Open()
        local before = Snap()
        wow.MouseDown(ns.RingEditorDrag.DropArea())
        assert.is_true(wow.MouseUp(ns.RingEditorDrag.DropArea()))
        assert.is_nil(List().scripts.OnClick)
        assert.is_false(wow.MouseUp(List()))
        assert.same(before, Snap())
        CheckOpen()
      end)

      it("a row's or a cover's click means nothing to the editor with the list closed", function()
        Init()
        local before = Snap()
        ns.RingEditorInternal.OnMouseClick("styleChoice", "flyout")
        ns.RingEditorInternal.OnMouseClick("styleBlocked", 1)
        assert.same(before, Snap())
        Press("PADDRIGHT", "PAD1")
        before = Snap()
        ns.RingEditorInternal.OnMouseClick("styleChoice", "flyout")
        ns.RingEditorInternal.OnMouseClick("styleBlocked", 1)
        assert.same(before, Snap()) -- the move goes on
      end)

      it("no click does anything in combat before the editor closes", function()
        Open()
        wow.inCombat = true
        local before = Snap()
        for _, target in ipairs({ List().rows[3], Row().box, Row().next, Row().back.cover, W().tabs[2],
          W().slots[1], W().buttons[2] }) do
          target:Click()
          assert.same(before, Snap())
        end
        Press("PAD1", "PAD2", "PADDDOWN")
        assert.same(before, Snap())
        assert.equal("default", Highlight())
      end)
    end)

    -- What the row and the list look like in each mode (spec 024).
    describe("with Gamepad UI on or off (spec 024)", function()
      local MODES = { Gamepad = true, Mkb = false }

      -- "row", "list" or nil: whose pointer is visible. The other can't be visible or moving.
      local function Pointer()
        local onList = Shown(List().pointer)
        assert.equal(onList, List().pointer.move:IsPlaying())
        local onRow = Pointing()
        assert.is_false(onRow and onList)
        -- Spec 024: with the window's and the Add slice arrows, still at most one in the editor.
        local count = (onRow and 1 or 0) + (onList and 1 or 0)
        for _, arrow in ipairs({ W().arrow, W().pickerArrow }) do
          assert.equal(Shown(arrow), arrow.move:IsPlaying())
          if Shown(arrow) then count = count + 1 end
        end
        assert.is_true(count <= 1)
        return onRow and "row" or onList and "list" or nil
      end
      local function Bands()
        local out = {}
        for i, row in ipairs(List().rows) do
          if row.band:IsShown() then out[#out + 1] = i end
        end
        return out
      end
      local function Fire(i, script)
        local row = List().rows[i]
        row.scripts[script](row)
      end
      local function CheckHidden(label)
        assert.is_nil(Pointer(), label)
        assert.is_false(Row().pointer.move:IsPlaying(), label)
        assert.is_false(List():IsShown(), label)
        assert.same({}, Bands(), label)
        assert.is_false(List().outline:IsShown(), label)
        for _, row in ipairs(List().rows) do assert.is_false(row.hover:IsShown(), label) end
      end

      for style, on in pairs(MODES) do
        it("focus, opening, closing, hiding and reopening: " .. style, function()
          Init()
          wow.SetInputStyle(style)
          assert.is_nil(Pointer())
          ToRow()
          for _ = 1, 2 do
            assert.equal(on and "row" or nil, Pointer())
            assert.is_true(Shown(Row().back) and Shown(Row().next))
            Press("PAD1")
            assert.equal("styleList", State().mode)
            assert.equal(on and "list" or nil, Pointer())
            assert.same(on and { 1 } or {}, Bands())
            assert.equal(on, Shown(List().outline))
            for _, row in ipairs(List().rows) do assert.equal(on, row.hover:IsShown()) end
            assert.is_true(Shown(Row().back) and Shown(Row().next))
            Fire(3, "OnEnter")
            assert.same({ on and 1 or 3 }, Bands())
            Press("PADDDOWN")
            assert.same({ on and 2 or 3 }, Bands())
            Press("PAD2")
            assert.equal("style", State().area)
            assert.equal(on and "row" or nil, Pointer())
            assert.same({}, Bands())
          end
          Press("PADDDOWN")
          assert.is_nil(Pointer())
          Press("PADDUP")
          assert.equal(on and "row" or nil, Pointer())
          ns.RingEditorStyle.Hide()
          CheckHidden()
          Editor.Refresh()
          assert.equal(on and "row" or nil, Pointer())
          UIParent:Hide()
          assert.is_nil(Pointer())
          UIParent:Show() -- with no redraw
          assert.equal(on and "row" or nil, Pointer())
          Editor.Close()
          CheckHidden()
          assert.is_true(Editor.Open())
          CheckHidden()
          ToRow()
          assert.equal(on and "row" or nil, Pointer())
          assert.same({}, calls)
        end)

        it("a redraw follows the mode, and doesn't restart the movement: " .. style, function()
          for _, open in ipairs({ false, true }) do
            Init()
            wow.SetInputStyle(on and "Mkb" or "Gamepad")
            ToRow()
            if open then Press("PAD1") end
            wow.SetInputStyle(style)
            Editor.Refresh()
            local want = on and (open and "list" or "row") or nil
            assert.equal(want, Pointer())
            local moves = 0
            for _, pointer in ipairs({ Row().pointer, List().pointer }) do
              pointer.move:SetScript("OnPlay", function() moves = moves + 1 end)
              pointer.move:SetScript("OnStop", function() moves = moves + 1 end)
            end
            Editor.Refresh()
            wow.FireEvent("BAG_UPDATE_DELAYED")
            wow.AdvanceTime(0.1)
            assert.equal(want, Pointer())
            assert.equal(0, moves)
          end
        end)

        it("A chooses the highlighted row, not the hovered one, and a click the hovered one: " .. style, function()
          Init()
          wow.SetInputStyle(style)
          ToRow()
          Press("PAD1")
          Fire(3, "OnEnter")
          Press("PADDDOWN", "PAD1")
          assert.same({ "ring" }, Styles())
          assert.equal("browse", State().mode)
          assert.same({}, Bands())
          NextFrame()
          Row().box:Click()
          assert.equal("styleList", State().mode)
          Fire(3, "OnEnter")
          List().rows[3]:Click()
          assert.same({ "ring", "flyout" }, Styles())
          assert.same({ STEP_SOUND, STEP_SOUND }, SoundIDs())
          assert.equal("browse", State().mode)
          assert.same({}, Bands())
        end)

        it("every way the editor closes clears the hover and the rest, with or without the scripts: " .. style,
          function()
            for label, Close in pairs({
              B = function() Press("PAD2", "PAD2", "PAD2") end,
              Escape = function() -- as in "closing without choosing"
                for _, name in ipairs(UISpecialFrames) do
                  if _G[name] and _G[name]:IsShown() then _G[name]:Hide() end
                end
              end,
              ["the close button"] = function() Editor.GetFrame().closeButton:Click() end,
              combat = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
              ["a loading screen"] = function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
              ["Alt-Z"] = function() UIParent:Hide() end,
            }) do
              for _, runs in ipairs({ true, false }) do
                Init()
                wow.SetInputStyle(style)
                ToRow()
                Press("PAD1")
                Fire(3, "OnEnter")
                assert.same({ on and 1 or 3 }, Bands())
                if not runs then
                  List().scripts.OnHide, List().pointer.scripts.OnHide, Row().pointer.scripts.OnHide = nil, nil, nil
                end
                Close()
                assert.is_false(Shown(Editor.GetFrame()), label)
                CheckHidden(label)
                assert.is_false(Control():IsOpen(), label)
                if runs then Fire(3, "OnLeave") end
                CheckHidden(label)
                UIParent:Show() -- after Alt-Z, the window is back with no redraw
                assert.equal(on and label == "Alt-Z" and "row" or nil, Pointer(), label)
                assert.same({}, Bands(), label)
                Editor.Close()
                assert.is_true(Editor.Open())
                CheckHidden(label)
                ToRow()
                Press("PAD1")
                assert.same(on and { 1 } or {}, Bands(), label)
                assert.same({}, calls, label)
              end
            end
          end)
      end

      it("with Gamepad UI off, an update keeps the hovered row, and the mouse can be there as it opens", function()
        Init()
        wow.SetInputStyle("Mkb")
        List().rows[2]:SetScript("OnShow", function(self) self.scripts.OnEnter(self) end)
        Row().box:Click()
        assert.same({ 2 }, Bands())
        wow.FireEvent("BAG_UPDATE_DELAYED")
        wow.AdvanceTime(0.1)
        SofaboundDB.rings.style = "flyout"
        ns.Rings.StyleChanged()
        assert.equal("Default (Flyout)", List().rows[1].text:GetText())
        assert.same({ 2 }, Bands())
        assert.same({ 1, 1, 1 }, { List().rows[2].text:GetTextColor() })
        Fire(2, "OnLeave")
        assert.same({}, Bands())
      end)
    end)

    describe("drags and drops", function()
      it("nothing can be dragged or dropped, and the cursor stays as it is", function()
        Open({ bar = true })
        local before, macros = Snap(), Copy(wow.macros)
        wow.SetMouseButtonDown("LeftButton", true)
        wow.DragStart(W().slots[1])
        wow.DragStart(W().tabs[1])
        wow.DragStop(W().slots[1])
        wow.DragStop(W().tabs[1])
        wow.SetMouseButtonDown("LeftButton", false)
        assert.is_false(ns.RingEditorDrag.IsDraggingSlice())
        assert.same(before, Snap())
        assert.same(macros, wow.macros)
        wow.SetCursor("item", 333)
        before = Snap()
        for _, target in ipairs({ W().slots[1], W().slots[8], W().tabs[1], W().tabs[2], W().newRing,
          ns.RingEditorDrag.DropArea() }) do
          assert.is_true(wow.ReceiveDrag(target))
          assert.same(before, Snap())
        end
        wow.MouseUp(ns.RingEditorDrag.DropArea())
        assert.same(before, Snap())
        CheckOpen()
      end)

      -- One release can send a click and a drop, in either order, and the drop area can get one too.
      local TARGETS = {
        ["a filled slot"] = function() return W().slots[1] end,
        ["an empty slot"] = function() return W().slots[5] end,
        ["the ring's tab"] = function() return W().tabs[1] end,
        ["another tab"] = function() return W().tabs[2] end,
        ["New Ring"] = function() return W().newRing end,
      }
      for label, Target in pairs(TARGETS) do
        for _, order in ipairs({ "click first", "drop first" }) do
          it(label .. ", " .. order .. ": the release closes the list and drops nothing", function()
            Open()
            wow.SetCursor("item", 333)
            local before = Snap()
            before.mode = "browse"
            if order == "click first" then
              Target():Click()
              wow.ReceiveDrag(Target())
            else
              wow.ReceiveDrag(Target())
              CheckOpen()
              Target():Click()
            end
            wow.ReceiveDrag(ns.RingEditorDrag.DropArea())
            wow.MouseUp(ns.RingEditorDrag.DropArea())
            assert.same(before, Snap())
            CheckClosed()
            -- The next release is a normal drop.
            NextFrame()
            wow.ReceiveDrag(W().slots[5])
            assert.equal(333, Saved(1).slices[3].id)
            assert.is_nil(wow.cursor)
          end)
        end
      end

      it("the drop area, in both orders: the list stays open and nothing is dropped", function()
        Open()
        wow.SetCursor("item", 333)
        local area, before = ns.RingEditorDrag.DropArea(), Snap()
        wow.MouseUp(area)
        wow.ReceiveDrag(area)
        NextFrame()
        wow.ReceiveDrag(area)
        wow.MouseUp(area)
        assert.same(before, Snap())
        CheckOpen()
      end)

      it("a click that closes it doesn't let its release drop from the box, an arrow or a panel button", function()
        for _, part in ipairs({ "box", "cover", "button" }) do
          Open()
          wow.SetCursor("item", 333)
          local before = Snap()
          before.mode = "browse"
          local target = ({ box = Row().box, cover = Row().back.cover, button = W().buttons[2] })[part]
          target:Click()
          wow.ReceiveDrag(W().slots[5])
          wow.ReceiveDrag(ns.RingEditorDrag.DropArea())
          assert.same(before, Snap(), part)
          CheckClosed(part)
        end
      end)

      -- Drags slice 1 with the focus on the row, and presses A, which cancels the drag and opens the list.
      local function OpenMidDrag()
        Init()
        ToRow()
        wow.SetMouseButtonDown("LeftButton", true)
        assert.is_true(wow.DragStart(W().slots[1]))
        assert.is_true(ns.RingEditorDrag.IsDraggingSlice())
        Press("PAD1")
        assert.is_false(ns.RingEditorDrag.IsDraggingSlice())
        CheckOpen()
        assert.is_false(W().slots[1].down:IsShown())
        wow.AdvanceTime(1)
      end

      for _, order in ipairs({ "click first", "OnDragStop first" }) do
        it("a slice drag that A canceled, " .. order .. ": its release leaves the list open", function()
          for _, over in ipairs({ 1, 2, 5 }) do
            OpenMidDrag()
            local before = Snap()
            wow.SetMouseButtonDown("LeftButton", false)
            wow.SetMouseOver(W().slots[over], Editor.GetFrame())
            if order == "click first" then
              W().slots[over]:Click()
              CheckOpen(over)
              wow.DragStop(W().slots[1])
            else
              wow.DragStop(W().slots[1])
              W().slots[over]:Click()
            end
            assert.same(before, Snap(), over)
            CheckOpen(over)
            -- The next click closes it.
            NextFrame()
            W().slots[over]:Click()
            before.mode = "browse"
            assert.same(before, Snap(), over)
            CheckBackOnRow(over)
          end
        end)
      end

      it("that release drops nothing outside the window, and the next click closes the list", function()
        OpenMidDrag()
        local before = Snap()
        wow.SetMouseButtonDown("LeftButton", false)
        wow.SetMouseOver()
        wow.DragStop(W().slots[1]) -- with no click
        assert.same(before, Snap())
        CheckOpen()
        NextFrame()
        W().slots[1]:Click()
        CheckBackOnRow()
      end)

      it("a lost OnDragStop costs no click if the button was up when the list opened, else at most one", function()
        Init()
        ToRow()
        wow.SetMouseButtonDown("LeftButton", true)
        assert.is_true(wow.DragStart(W().slots[1]))
        Editor.Close() -- cancels the drag, and no OnDragStop comes
        wow.SetMouseButtonDown("LeftButton", false)
        assert.is_true(Editor.Open())
        ToRow()
        Press("PAD1")
        NextFrame()
        W().slots[1]:Click()
        CheckBackOnRow()

        OpenMidDrag()
        wow.SetMouseButtonDown("LeftButton", false)
        W().tabs[2]:Click()
        CheckOpen()
        NextFrame()
        W().tabs[2]:Click()
        CheckBackOnRow()
      end)

      it("without GetTime, the canceled drag's click still leaves it open", function()
        OpenMidDrag()
        local realTime = GetTime
        _G.GetTime = nil
        W().slots[1]:Click()
        CheckOpen()
        W().slots[1]:Click()
        _G.GetTime = realTime
        CheckClosed()
      end)
    end)

    describe("closing without choosing", function()
      -- Each closes the editor.
      local CLOSES = {
        Close = function() Editor.Close() end,
        ["the close button"] = function() Editor.GetFrame().closeButton:Click() end,
        Escape = function()
          -- Blizzard's Escape hides each shown frame named in UISpecialFrames.
          for _, name in ipairs(UISpecialFrames) do
            if _G[name] and _G[name]:IsShown() then _G[name]:Hide() end
          end
        end,
        combat = function()
          wow.FireEvent("PLAYER_REGEN_DISABLED")
          wow.inCombat = true
        end,
        ["combat, already locked"] = function()
          wow.inCombat = true
          wow.FireEvent("PLAYER_REGEN_DISABLED")
        end,
        ["a loading screen"] = function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
      }
      for label, Close in pairs(CLOSES) do
        for _, hides in ipairs({ true, false }) do
          it(label .. (hides and "" or ", with no OnHide for the list"), function()
            Open()
            Press("PADDDOWN")
            if not hides then List().scripts.OnHide = nil end
            local saved = Copy(SofaboundCharDB)
            Close()
            assert.is_false(Editor.IsShown())
            CheckClosed()
            if wow.inCombat then
              wow.inCombat = false
              wow.FireEvent("PLAYER_REGEN_ENABLED")
            end
            assert.is_true(Editor.Open())
            CheckClosed()
            assert.equal("tabs", State().area)
            assert.is_false(List():IsVisible())
            Press("PADDRIGHT")
            assert.equal("slots", State().area)
            assert.same(saved, SofaboundCharDB)
            assert.same({}, calls)
            -- No style sound: only the editor's own close (840) and open (839) sounds.
            assert.same({ 840, 839 }, SoundIDs())
          end)
        end
      end

      it("hiding the whole UI closes it, and the keys are normal when it's back", function()
        Open()
        UIParent:Hide()
        CheckClosed()
        UIParent:Show()
        Editor.Refresh()
        CheckBackOnRow()
      end)

      it("RingEditor.Open while it's open closes it and starts on the ring's tab", function()
        for _, id in ipairs({ "1", "2", "none" }) do
          Open()
          assert.is_true(Editor.Open(id))
          CheckClosed(id)
          assert.equal("tabs", State().area)
          assert.equal(id == "2" and 2 or 1, State().selected)
          Press("PADDRIGHT")
          assert.equal("slots", State().area)
          assert.same({}, calls)
        end
      end)

      it("a change to its ring elsewhere closes it and keeps the focus on the row", function()
        local CHANGES = {
          style = function(ring) return ns.Rings.SetStyle(ring, "flyout") end,
          slice = function(ring) return ns.Rings.AddEntry(ring, "item", 333) end,
          remove = function(ring) return ns.Rings.RemoveSlot(ring, 1) end,
          clear = function(ring) return ns.Rings.ClearRing(ring) end,
          rename = function() return ns.Rings.Rename("1", "Renamed") end,
        }
        for label, Change in pairs(CHANGES) do
          Open()
          assert.is_true((Change(ns.Rings.Get("1"))), label)
          assert.same({}, wow.sounds, label)
          CheckBackOnRow(label)
        end
      end)

      it("deleting its ring closes it and selects the next, or none", function()
        Open()
        assert.is_true((ns.Rings.Delete("1")))
        assert.equal("2", SofaboundCharDB.rings.list[1].id)
        CheckBackOnRow()
        Press("PAD1")
        CheckOpen()
        assert.is_true((ns.Rings.Delete("2")))
        CheckClosed()
        assert.equal("tabs", State().area)
        assert.is_false(Shown(Row()))
        Press("PAD1") -- the only tab is Add ring
        assert.equal(1, #SofaboundCharDB.rings.list)
      end)

      it("a retired, renamed or deleted ring found only by a redraw, a key or a click closes it too", function()
        local CHANGES = {
          retired = function()
            local isRetired, ring = ns.Ring.IsRetired, ns.Rings.Get("1")
            ns.Ring.IsRetired = function(other) return other == ring or isRetired(other) end
          end,
          key = function() ns.Rings.Get("1").key = "other" end,
        }
        local FINDS = {
          redraw = function() Editor.Refresh() end,
          key = function() Press("PADDLEFT") end,
          row = function() List().rows[3]:Click() end,
          arrow = function() Row().next:Click() end,
          tab = function() W().tabs[2]:Click() end,
        }
        for change, Change in pairs(CHANGES) do
          for find, Find in pairs(FINDS) do
            Open()
            Change()
            Find()
            assert.same({}, calls, change .. " " .. find)
            assert.same({}, wow.sounds, change .. " " .. find)
            CheckClosed(change .. " " .. find)
            assert.equal("style", State().area)
          end
        end
      end)

      it("another ring's change leaves it open, also when its own ring moves up", function()
        Init()
        Press("PADRSHOULDER")
        ToRow()
        Press("PAD1", "PADDDOWN")
        assert.is_true((ns.Rings.SetStyle(ns.Rings.Get("1"), "flyout")))
        CheckOpen()
        assert.equal("ring", Highlight())
        calls = {}
        Press("PAD1")
        assert.equal("2", calls[1].id)
        assert.equal("ring", Saved(2).style)
      end)

      it("if only one of the mode and the list closes, the next redraw or key closes the other", function()
        for _, find in ipairs({ "redraw", "key" }) do
          local function Find()
            if find == "redraw" then Editor.Refresh() end
          end
          Open()
          Control():Close()
          assert.equal("styleList", State().mode)
          Find()
          Press("PADDRIGHT") -- works as usual at once
          assert.equal("ring", Saved(1).style, find)
          CheckBackOnRow(find)

          Open()
          ns.RingEditorState.SetMode(State(), "browse")
          assert.is_true(Control():IsOpen())
          Find()
          Press("PADDRIGHT")
          assert.equal("ring", Saved(1).style, find)
          CheckBackOnRow(find)
        end
      end)

      it("a refused open never enters the list's mode, even before the next redraw", function()
        Init()
        ToRow()
        Control().Open = function() return false end
        local Internal = ns.RingEditorInternal
        Internal.RunAction({ name = "openStyleList" }, Internal.LiveRings())
        CheckClosed()
      end)

      it("if the list can't open, the mode stays browse and the keys work", function()
        for _, how in ipairs({ "key", "click" }) do
          for _, raises in ipairs({ false, true }) do
            Init()
            ToRow()
            if raises then
              Row().box.GetRect = function() error("no position") end
            else
              Control().Open = function() return false end
            end
            local function Ask()
              if how == "key" then Press("PAD1") else Row().box:Click() end
            end
            assert.equal(not raises, (pcall(Ask)))
            CheckClosed(how)
            CheckBackOnRow(how)
            Control().Open, Row().box.GetRect = nil, nil
            Press("PAD1")
            CheckOpen(how)
          end
        end
      end)
    end)

    it("the main setting changing while it's open updates Default's text and keeps the highlight", function()
      Open()
      Press("PADDDOWN")
      SofaboundDB.rings.style = "flyout"
      ns.Rings.StyleChanged()
      CheckOpen()
      assert.equal("Default (Flyout)", List().rows[1].text:GetText())
      assert.equal("Default (Flyout)", Text())
      assert.equal("ring", Highlight())
      assert.is_true(List().rows[2].band:IsShown())
      assert.same({}, calls)
      Press("PAD1")
      assert.equal("ring", Saved(1).style)
      CheckBackOnRow()
    end)

    it("an item or spell update redraws it and leaves it open", function()
      Open()
      Press("PADDDOWN")
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0.1)
      CheckOpen()
      assert.equal("ring", Highlight())
    end)

    it("opens below the box in the editor's real layout, inside the window", function()
      Init()
      local window, box, list = Editor.GetFrame(), Row().box, List()
      box.GetRect, window.GetRect = Rect, Rect
      ToRow()
      Press("PAD1")
      CheckOpen()
      local windowLeft, windowBottom, windowWidth = Rect(window)
      local boxLeft, boxBottom = Rect(box)
      local left, bottom, width, height = Rect(list)
      assert.is_true(boxBottom - height >= windowBottom, "below the box, it fits inside the window")
      assert.same({ boxLeft, boxBottom - height }, { left, bottom }) -- below, touching the box
      assert.is_true(left >= windowLeft and left + width <= windowLeft + windowWidth)
    end)

    it("opens above the box when the window is too short for it below", function()
      Init()
      local window, box, list = Editor.GetFrame(), Row().box, List()
      box.GetRect, window.GetRect = Rect, Rect
      window:SetHeight(350) -- the box's bottom edge is then 12 px above the window's
      ToRow()
      Press("PAD1")
      CheckOpen()
      local _, windowBottom = Rect(window)
      local boxLeft, boxBottom, _, boxHeight = Rect(box)
      local left, bottom, _, height = Rect(list)
      assert.is_true(boxBottom - height < windowBottom, "below the box, it would go past the window")
      assert.same({ boxLeft, boxBottom + boxHeight }, { left, bottom }) -- above, touching the box
    end)

    it("works with all its art missing", function()
      Init({ missing = true, noOtherArt = true })
      ToRow()
      Press("PAD1", "PADDDOWN")
      CheckOpen()
      assert.is_nil(List().bg:GetAtlas())
      assert.equal(4, #List().outline.edges)
      assert.equal(">", List().pointer.art:GetText())
      Press("PAD1")
      assert.equal("ring", Saved(1).style)
      Row().box:Click()
      List().rows[3]:Click()
      assert.equal("flyout", Saved(1).style)
      assert.equal(2, #wow.sounds)
      CheckBackOnRow()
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
