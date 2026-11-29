-- The ring slot picker's frames and drawing (spec 016 T4).
local wow = require("tests.wow_stubs")

local DOT, DASH = "\194\183", "\226\128\148"

describe("RingBarPicker (spec 016 T4)", function()
  local ns, P, Layout, A, widget, clicks, tabClicks, names, ringIndex, parent

  local FIRST = 157
  local function Slot(page, id)
    local slot = FIRST + 32 * (page - 1) + (id - 1) - 4 * (page - 1)
    if id >= 5 then slot = slot - 4 end
    return slot
  end

  -- Every atlas name the picker can apply (the ART table, pages expanded).
  local function AllAtlases()
    local list = {}
    local function Add(value)
      if type(value) == "string" then list[#list + 1] = value
      elseif type(value) == "table" then
        for key, inner in pairs(value) do
          if key ~= "PAGE_STATES" and key ~= "PAGE_PREFIX" then Add(inner) end
        end
      end
    end
    for key, value in pairs(P.ART) do
      if key ~= "PAGE_PREFIX" and key ~= "PAGE_STATES" then
        if type(value) == "table" and value.file == nil and value.atlas == nil then Add(value)
        elseif type(value) == "table" then Add(value.atlas)
        else Add(value) end
      end
    end
    for page = 1, 3 do
      for _, state in ipairs(P.ART.PAGE_STATES) do list[#list + 1] = P.ART.PAGE_PREFIX .. page .. "-" .. state end
    end
    return list
  end

  local function KnowAll()
    for _, atlas in ipairs(AllAtlases()) do wow.knownAtlases[atlas] = true end
  end

  local function Build()
    widget = P.New(parent, {
      onSlotClick = function(page, id) clicks[#clicks + 1] = { page, id } end,
      onTabClick = function(page) tabClicks[#tabClicks + 1] = page end,
    })
    return widget
  end

  local function View(extra)
    local view = { ringID = "Food", page = 1, focus = 9, slots = {}, gamepad = true }
    for k, v in pairs(extra or {}) do view[k] = v end
    return view
  end

  before_each(function()
    ns = wow.LoadAndInit()
    wow.InstallMacros()
    wow.InstallActionBar()
    P, Layout, A = ns.RingBarPicker, ns.RingBarLayout, ns.RingBarActions
    clicks, tabClicks = {}, {}
    parent = CreateFrame("Frame", nil, UIParent)
    names = ns.RingData.Names("Food")
    CreateMacro(names.macro, 11, "/click " .. names.button, true)
    ringIndex = GetMacroIndexByName(names.macro)
  end)

  describe("structure (AC2)", function()
    before_each(function() Build() end)

    it("is a hidden plain frame of the documented size with a title and info line", function()
      assert.is_false(widget:IsShown())
      assert.equal(P.WIDTH, widget:GetWidth())
      assert.equal(P.HEIGHT, widget:GetHeight())
      assert.equal(parent, widget:GetParent())
      assert.equal("GameFontNormal", widget.title.template)
      assert.equal("GameFontHighlight", widget.info.template)
    end)

    it("has page tabs 1 to 3", function()
      assert.equal(3, #widget.tabs)
      for page = 1, 3 do
        assert.equal(page, widget.tabs[page].page)
        assert.equal(tostring(page), widget.tabs[page].text.text)
      end
    end)

    it("has four rows with a D-pad and a face diamond of four slots each", function()
      assert.equal(4, #widget.rows)
      for bar, row in ipairs(widget.rows) do
        local count = 0
        for id = Layout.BARS[bar].first, Layout.BARS[bar].first + 7 do
          local button = row.slots[id]
          assert.truthy(button, "slot " .. id)
          assert.equal(button, widget.slots[id])
          assert.equal(id < Layout.BARS[bar].first + 4 and "square" or "circle", button.shape)
          count = count + 1
        end
        assert.equal(8, count)
      end
      local n = 0
      for _ in pairs(widget.slots) do n = n + 1 end
      assert.equal(32, n)
    end)

    it("lays each diamond out as left, up, right, down", function()
      local row = widget.rows[1]
      local function Pos(id)
        local _, _, _, x, y = row.slots[id]:GetPoint(1)
        return x, y
      end
      local lx, ly = Pos(1)
      local ux, uy = Pos(2)
      local rx, ry = Pos(3)
      local dx, dy = Pos(4)
      assert.is_true(lx < ux and ux < rx)
      assert.equal(ly, ry)
      assert.is_true(uy > ly and ly > dy) -- y is negative downwards
      assert.equal(ux, dx)
    end)

    it("slot buttons are plain mouse buttons, created with no template", function()
      for _, button in pairs(widget.slots) do
        assert.equal("Button", button.frameType)
        assert.is_nil(button.template)
        assert.is_nil(button.attributes.type)
      end
    end)

    it("has modifier glyph icons next to LT, RT and LT+RT only", function()
      assert.equal(0, #widget.rows[1].glyphs)
      assert.equal("PADLTRIGGER", widget.rows[2].glyphs[1].bindingKey)
      assert.equal("PADRTRIGGER", widget.rows[3].glyphs[1].bindingKey)
      assert.equal("PADLTRIGGER", widget.rows[4].glyphs[1].bindingKey)
      assert.equal("PADRTRIGGER", widget.rows[4].glyphs[2].bindingKey)
    end)
  end)

  describe("Draw", function()
    before_each(function()
      KnowAll()
      Build()
    end)

    it("sets the title, selects the shown page tab and has no row labels", function()
      _G.GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME = "Left"
      P.Draw(widget, View({ page = 2 }))
      assert.equal("Place Ring Food", widget.title:GetText())
      assert.equal("gamepad-actionbar-numericalpage-1-normal", widget.tabs[1].art:GetAtlas())
      assert.equal("gamepad-actionbar-numericalpage-2-selected", widget.tabs[2].art:GetAtlas())
      assert.equal("gamepad-actionbar-numericalpage-3-normal", widget.tabs[3].art:GetAtlas())
      for page = 1, 3 do assert.is_false(widget.tabs[page].text:IsShown()) end
      for bar = 1, 4 do assert.is_nil(widget.rows[bar].name) end
      _G.GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME = nil
    end)

    it("puts the Blizzard bar name in the info line", function()
      _G.GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME = "Left"
      P.Draw(widget, View({ focus = Layout.BARS[2].first }))
      assert.is_truthy(widget.info:GetText():find("Left", 1, true))
      _G.GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME = nil
    end)

    it("draws an empty slot with the empty background and no icon", function()
      P.Draw(widget, View())
      local button = widget.slots[10]
      assert.is_true(button.bg:IsShown())
      assert.equal("gamepad-actionbar-slot-bg-empty", button.bg:GetAtlas())
      assert.is_false(button.icon:IsShown())
      assert.is_false(button.glow:IsShown())
      assert.is_false(button.lock:IsShown())
    end)

    it("draws a held action's icon and hides the empty background", function()
      wow.actions[Slot(1, 10)] = { type = "spell", id = 100, texture = 4242 }
      P.Draw(widget, View({ slots = { [10] = A.SlotInfo(1, 10, ringIndex) } }))
      local button = widget.slots[10]
      assert.is_true(button.icon:IsShown())
      assert.equal(4242, button.icon:GetTexture())
      assert.is_false(button.bg:IsShown())
      assert.is_false(button.glow:IsShown())
    end)

    it("falls back to the question mark icon when the slot has no texture", function()
      P.Draw(widget, View({ slots = { [10] = { empty = false, name = "Thing" } } }))
      assert.equal(134400, widget.slots[10].icon:GetTexture())
    end)

    it("masks the icon with a circle or square mask by slot shape", function()
      assert.equal("SquareMask", widget.slots[1].mask:GetAtlas())
      assert.equal("CircleMask", widget.slots[13].mask:GetAtlas())
      assert.equal(widget.slots[1].mask, widget.slots[1].icon.masks[1])
      assert.equal("MaskTexture", widget.slots[1].mask:GetObjectType())
    end)

    it("uses the shape's drop shadow, focus and glow art", function()
      assert.equal("gamepad-actionbar-squareslot-dropshadow", widget.slots[1].shadow:GetAtlas())
      assert.equal("gamepad-actionbar-circleslot-dropshadow", widget.slots[13].shadow:GetAtlas())
      assert.equal("gamepad-actionbar-focus-bg-square", widget.slots[1].halo:GetAtlas())
      assert.equal("gamepad-actionbar-focus-bg-circ", widget.slots[13].halo:GetAtlas())
      assert.equal("gamepad-actionbar-fx-squareglw", widget.slots[1].glow:GetAtlas())
      assert.equal("gamepad-actionbar-fx-circglw", widget.slots[13].glow:GetAtlas())
    end)

    it("marks slots holding this ring's macro with the glow, distinct from focus", function()
      wow.actions[Slot(1, 10)] = { type = "macro", id = ringIndex }
      wow.actions[Slot(1, 11)] = { type = "macro", id = ringIndex }
      P.Draw(widget, View({ focus = 11, slots = { [10] = A.SlotInfo(1, 10, ringIndex),
        [11] = A.SlotInfo(1, 11, ringIndex) } }))
      assert.is_true(widget.slots[10].glow:IsShown())
      assert.is_false(widget.slots[10].halo:IsShown())
      assert.is_true(widget.slots[11].glow:IsShown())
      assert.is_true(widget.slots[11].halo:IsShown())
    end)

    it("does not glow another ring's macro", function()
      local other = ns.RingData.Names("2")
      CreateMacro(other.macro, 22, "/click " .. other.button, true)
      wow.actions[Slot(1, 10)] = { type = "macro", id = GetMacroIndexByName(other.macro) }
      ringIndex = GetMacroIndexByName(names.macro) -- creating a macro can shift the indexes
      local info = A.SlotInfo(1, 10, ringIndex)
      P.Draw(widget, View({ slots = { [10] = info } }))
      assert.is_false(widget.slots[10].glow:IsShown())
    end)

    it("shows the focus art on the focused slot and the section focus on its row, in gamepad style only", function()
      P.Draw(widget, View({ focus = 13 }))
      assert.is_true(widget.slots[13].halo:IsShown())
      assert.is_true(widget.slots[13].select:IsShown())
      assert.is_false(widget.slots[12].halo:IsShown())
      assert.is_true(widget.rows[2].focusBg:IsShown())
      assert.equal("gamepad-actionbar-focus-bg-section", widget.rows[2].focusBg:GetAtlas())
      assert.is_false(widget.rows[1].focusBg:IsShown())
      P.Draw(widget, View({ focus = 13, gamepad = false }))
      assert.is_false(widget.slots[13].halo:IsShown())
      assert.is_false(widget.rows[2].focusBg:IsShown())
      assert.truthy(widget.info:GetText():find("Page 1", 1, true)) -- the info line still follows focus
    end)

    it("moves the focus art when the focus changes", function()
      P.Draw(widget, View({ focus = 13 }))
      P.Draw(widget, View({ focus = 1 }))
      assert.is_false(widget.slots[13].halo:IsShown())
      assert.is_true(widget.slots[1].halo:IsShown())
      assert.is_false(widget.rows[2].focusBg:IsShown())
      assert.is_true(widget.rows[1].focusBg:IsShown())
    end)

    describe("locked slots (AC2a)", function()
      it("draws IDs 5 to 8 desaturated with the lock overlay and their special icon", function()
        P.Draw(widget, View({ focus = 1, slots = { [5] = A.SlotInfo(1, 5), [6] = A.SlotInfo(1, 6),
          [7] = A.SlotInfo(1, 7), [8] = A.SlotInfo(1, 8) } }))
        local expected = { [5] = "Interface\\Cursor\\Interact", [6] = "crosshair_inspect_32",
          [7] = "128-redbutton-exit", [8] = "gamepad-ability-icon-jump" }
        for id = 5, 8 do
          local button = widget.slots[id]
          assert.is_true(button.lock:IsShown())
          assert.equal("gamepad-actionbar-circleslot-permabound", button.lock:GetAtlas())
          assert.is_true(button.special:IsShown())
          assert.is_true(button.special:IsDesaturated())
          assert.equal(expected[id], button.special:GetAtlas() or button.special:GetTexture())
          assert.is_false(button.icon:IsShown())
          assert.is_false(button.glow:IsShown())
        end
      end)

      it("shows Interact as a file and the rest as atlases", function()
        assert.equal("Interface\\Cursor\\Interact", widget.slots[5].special:GetTexture())
        assert.is_nil(widget.slots[5].special:GetAtlas())
        assert.equal("crosshair_inspect_32", widget.slots[6].special:GetAtlas())
      end)

      it("shows the locked action name and button in the info line", function()
        P.Draw(widget, View({ focus = 8, slots = { [8] = A.SlotInfo(1, 8) } }))
        assert.equal("Page 1 " .. DOT .. " Top " .. DOT .. " A " .. DASH .. " Jump", widget.info:GetText())
      end)

      it("shows Locked for a slot the client rejects, drawn desaturated with the overlay", function()
        wow.invalidActionSlots[Slot(1, 10)] = true
        P.Draw(widget, View({ focus = 10, slots = { [10] = A.SlotInfo(1, 10) } }))
        local button = widget.slots[10]
        assert.is_true(button.lock:IsShown())
        assert.is_true(button.bg:IsShown())
        assert.is_true(button.bg:IsDesaturated())
        assert.is_nil(button.special)
        assert.truthy(widget.info:GetText():find("Locked", 1, true))
      end)

      it("treats a missing view entry for a reserved ID as locked and for a bindable ID as empty", function()
        P.Draw(widget, View({ focus = 6 }))
        assert.is_true(widget.slots[6].lock:IsShown())
        assert.is_false(widget.slots[9].lock:IsShown())
        assert.is_true(widget.slots[9].bg:IsShown())
      end)

      it("undoes the locked look when the slot is drawn as held again", function()
        P.Draw(widget, View({ slots = { [8] = A.SlotInfo(1, 8) } }))
        P.Draw(widget, View({ slots = { [8] = { empty = false, name = "X", icon = 7 } } }))
        assert.is_false(widget.slots[8].lock:IsShown())
        assert.is_false(widget.slots[8].special:IsShown())
        assert.is_false(widget.slots[8].bg:IsDesaturated())
      end)
    end)

    describe("info line (AC3)", function()
      it("reads Page N, bar, button, name for a held action", function()
        wow.actions[Slot(2, 11)] = { type = "spell", id = 100, texture = 1 }
        local info = A.SlotInfo(2, 11, ringIndex)
        P.Draw(widget, View({ page = 2, focus = 11, slots = { [11] = info } }))
        assert.equal("Page 2 " .. DOT .. " LT " .. DOT .. " D-pad Right " .. DASH .. " " .. info.name,
          widget.info:GetText())
      end)

      it("says Empty for an empty slot and is blank without focus", function()
        P.Draw(widget, View({ focus = 9 }))
        assert.equal("Page 1 " .. DOT .. " LT " .. DOT .. " D-pad Left " .. DASH .. " Empty", widget.info:GetText())
        P.Draw(widget, View({ focus = false }))
        assert.equal("", widget.info:GetText())
      end)

      it("doubles | codes in a player's action name", function()
        P.Draw(widget, View({ focus = 9, slots = { [9] = { empty = false, name = "|cffff0000Red|r" } } }))
        assert.truthy(widget.info:GetText():find("||cffff0000Red||r", 1, true))
        assert.is_nil(widget.info:GetText():find("[^|]|c"))
      end)

      it("EscapeName doubles pipes and refuses non-strings", function()
        assert.equal("a||b", P.EscapeName("a|b"))
        assert.is_nil(P.EscapeName(nil))
        assert.is_nil(P.EscapeName(5))
      end)
    end)

    it("ignores a bad page, a bad focus and a bad view without error", function()
      P.Draw(widget, View({ page = 9, focus = 99 }))
      assert.equal(1, widget.page)
      assert.equal("", widget.info:GetText())
      P.Draw(widget, View({ page = "x", slots = "no" }))
      P.Draw(widget, nil)
      P.Draw(nil, View())
    end)
  end)

  describe("fallbacks when no atlas exists (AC15)", function()
    before_each(function()
      wow.knownAtlases = {}
      Build()
    end)

    it("builds and draws with plain colours and no error", function()
      wow.InstallInputIcons()
      wow.actions[Slot(1, 10)] = { type = "macro", id = ringIndex }
      assert.has_no.errors(function()
        P.Draw(widget, View({ focus = 10, slots = { [5] = A.SlotInfo(1, 5), [6] = A.SlotInfo(1, 6),
          [10] = A.SlotInfo(1, 10, ringIndex) } }))
      end)
      local button = widget.slots[10]
      assert.is_nil(button.bg:GetAtlas())
      assert.truthy(button.bg.colorTexture)
      assert.is_true(button.halo:IsShown())
      assert.truthy(button.halo.colorTexture)
      assert.is_true(button.glow:IsShown())
      assert.truthy(button.glow.colorTexture)
      assert.is_true(widget.rows[2].focusBg:IsShown())
    end)

    it("shows the page number as text on a plain tab", function()
      P.Draw(widget, View({ page = 2 }))
      for page = 1, 3 do assert.is_true(widget.tabs[page].text:IsShown()) end
      assert.same(widget.tabs[2].art.colorTexture, { 0.6, 0.48, 0, 0.9 })
      assert.same(widget.tabs[1].art.colorTexture, { 0.15, 0.15, 0.15, 0.9 })
    end)

    it("leaves pure decoration off and has no mask", function()
      P.Draw(widget, View({ focus = 5, slots = { [5] = A.SlotInfo(1, 5), [6] = A.SlotInfo(1, 6) } }))
      assert.is_true(widget.slots[1].shadow.unavailable)
      assert.is_false(widget.slots[1].shadow:IsShown())
      assert.is_nil(widget.slots[1].mask)
      assert.is_true(widget.slots[5].select.unavailable)
      assert.is_false(widget.slots[5].select:IsShown())
      -- Interact is a file so it still draws; Inspect's atlas is missing so only the lock shows.
      assert.is_true(widget.slots[5].special:IsShown())
      assert.is_true(widget.slots[6].special.unavailable)
      assert.is_false(widget.slots[6].special:IsShown())
      assert.is_true(widget.slots[6].lock:IsShown())
      assert.is_true(widget.slots[6].bg:IsShown())
    end)

    it("still reports clicks", function()
      widget.slots[10]:Click()
      assert.same({ { 1, 10 } }, clicks)
    end)

    it("works when C_Texture is missing and when CreateMaskTexture is missing", function()
      _G.C_Texture = nil
      local frameProto = getmetatable(parent).__index
      local saved = frameProto.CreateMaskTexture
      frameProto.CreateMaskTexture = nil
      local ok, err = pcall(function()
        Build()
        P.Draw(widget, View())
      end)
      frameProto.CreateMaskTexture = saved
      assert.is_true(ok, err)
    end)
  end)

  describe("glyphs", function()
    it("shows the active controller's atlas, re-read on each draw", function()
      KnowAll()
      wow.InstallInputIcons()
      Build()
      P.Draw(widget, View())
      local glyph = widget.rows[2].glyphs[1]
      assert.equal("test-PADLTRIGGER-normal", glyph.icon:GetAtlas())
      assert.is_false(glyph.label:IsShown())
      wow.InstallInputIcons()
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function(key)
        return { [1] = "other-" .. key }
      end
      P.Draw(widget, View())
      assert.equal("other-PADLTRIGGER", glyph.icon:GetAtlas())
    end)

    it("falls back to LT / RT text without an icon lookup", function()
      KnowAll()
      Build()
      P.Draw(widget, View())
      local glyph = widget.rows[2].glyphs[1]
      assert.is_true(glyph.label:IsShown())
      assert.equal("LT", glyph.label.text)
      assert.equal("RT", widget.rows[4].glyphs[2].label.text)
    end)
  end)

  describe("clicks", function()
    before_each(function()
      KnowAll()
      Build()
      P.Draw(widget, View({ page = 2 }))
    end)

    it("calls onSlotClick with the drawn page and the slot's ID, locked slots too", function()
      widget.slots[17]:Click()
      widget.slots[6]:Click()
      assert.same({ { 2, 17 }, { 2, 6 } }, clicks)
    end)

    it("follows the page of the last draw", function()
      P.Draw(widget, View({ page = 3 }))
      widget.slots[1]:Click()
      assert.same({ { 3, 1 } }, clicks)
    end)

    it("calls onTabClick with the page", function()
      widget.tabs[3]:Click()
      widget.tabs[1]:Click()
      assert.same({ 3, 1 }, tabClicks)
    end)

    it("only reacts to the left button", function()
      assert.same({ "LeftButtonUp" }, widget.slots[1].registeredClicks)
      assert.same({ "LeftButtonUp" }, widget.tabs[1].registeredClicks)
    end)

    it("does nothing without callbacks", function()
      widget.callbacks = nil
      widget.slots[1]:Click()
      widget.tabs[1]:Click()
      assert.same({}, clicks)
    end)
  end)

  describe("art and Blizzard frames (AC15)", function()
    local function ReadSelf()
      local file = assert(io.open("Couchcraft/RingBarPicker.lua", "r"))
      local text = file:read("*a")
      file:close()
      return text
    end

    it("every SetAtlas call in the file uses a variable, never a string literal", function()
      local text = ReadSelf()
      assert.is_nil(text:find("SetAtlas%(%s*\""))
      assert.is_nil(text:find("SetAtlas%(%s*'"))
    end)

    it("every atlas-like literal sits inside the ART table", function()
      local text = ReadSelf()
      local art = text:match("local ART = (%b{})")
      assert.truthy(art)
      local outside = text:gsub("local ART = %b{}", "")
      assert.is_nil(outside:find("gamepad%-"))
      assert.is_nil(outside:find("CircleMask", 1, true))
      assert.is_nil(outside:find("SquareMask", 1, true))
      assert.is_nil(outside:find("crosshair_", 1, true))
      assert.is_nil(outside:find("redbutton", 1, true))
    end)

    it("names, hooks or inherits no Blizzard gamepad bar frame, mixin or template", function()
      -- The export folder and file names appear in comments; they are not frames or templates.
      local text = ReadSelf():gsub("Blizzard_GamepadActionBars", ""):gsub("[%w_]+%.xml", ""):gsub("[%w_]+%.lua", "")
      for _, word in ipairs({ "GamepadActionBar", "GamepadMode", "ActionBarButton", "SecureActionButtonTemplate",
          "CreateFromMixins", "hooksecurefunc", "Mixin(" }) do
        assert.is_nil(text:find(word, 1, true), word)
      end
      assert.is_nil(text:find("PickupMacro", 1, true))
      assert.is_nil(text:find("PlaceAction", 1, true))
      assert.is_nil(text:find("PickupAction", 1, true))
    end)

    it("creates every frame without a template of its own (key icons only use the ignore template)", function()
      local seen = {}
      local create = _G.CreateFrame
      _G.CreateFrame = function(frameType, name, frameParent, template, ...)
        seen[#seen + 1] = template
        return create(frameType, name, frameParent, template, ...)
      end
      KnowAll()
      Build()
      P.Draw(widget, View())
      _G.CreateFrame = create
      assert.is_true(#seen > 0)
      for _, template in ipairs(seen) do
        assert.is_true(template == nil or template == "SmartNavigationIgnoredTemplate", tostring(template))
      end
    end)

    it("uses atlases that all exist in Blizzard's export", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) return end
      local dir = wow.BlizzardUIPath() .. "/Blizzard_GamepadActionBars"
      local function InExport(name)
        local handle = io.popen("grep -rqF -- '" .. name .. "' '" .. dir .. "' 2>/dev/null && echo yes")
        local out = handle:read("*a")
        handle:close()
        return out:find("yes", 1, true) ~= nil
      end
      local atlasNames = AllAtlases()
      -- The page atlases are built from a prefix in the export (page 1 spelled out in the XML).
      local checked = {}
      for _, name in ipairs(atlasNames) do
        local lookup = name:match("^(gamepad%-actionbar%-numericalpage%-)%d%-%a+$") and
          name:gsub("numericalpage%-%d", "numericalpage-1") or name
        if not checked[lookup] then
          checked[lookup] = true
          assert.is_true(InExport(lookup), name .. " not found in the export")
        end
      end
      assert.is_true(InExport("Interface\\Cursor\\Interact"))
    end)

    it("the ART table lists every atlas the file applies", function()
      assert.truthy(#AllAtlases() > 20)
      assert.equal("gamepad-actionbar-numericalpage-", P.ART.PAGE_PREFIX)
    end)
  end)
end)
