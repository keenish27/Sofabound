-- Static checks over every addon file in the TOC (spec 008 T8: AC7, AC15, AC18, AC20).
local wow = require("tests.wow_stubs")

local function Read(file)
  local handle = assert(io.open("Sofabound/" .. file, "r"))
  local text = handle:read("*a")
  handle:close()
  return text
end

local function IsRingFile(file)
  return file:find("^Ring") ~= nil
end

-- Blizzard atlas names ("gamepad-radial-...") are the one allowed use of those words.
local ATLAS_LITERAL = "\"gamepad%-radial[^\"]*\""

local function StripAtlasNames(text)
  return (text:gsub(ATLAS_LITERAL, "\"\""))
end

-- Lua long strings ([[...]]): Ring.lua's restricted snippets.
local function StripLongStrings(text)
  return (text:gsub("%[%[.-%]%]", ""))
end

-- Blizzard's gamepad action bar edit frame (spec 011 T10). Calling it from addon code tainted its
-- exit path (AC15 failed in game), so no Sofabound file may name it at all.
local EDIT_FRAME = "GamepadActionBarEditFrame"
-- Spec 016 AC11.
local BINDING_UTIL = "GamepadActionBarBindingUtil"
local GAMEPAD_MODE_READER = "TabSwitch.lua"
local BAR_ACTIONS = "RingBarActions.lua"
-- Spec 018 Behavior 3.4: the ring tab drag's one PickupMacro.
local DRAG_FILE = "RingEditorDrag.lua"

-- The text of a top-level function from its header line to its closing "end" at column 0, or nil.
local function FunctionBody(text, header)
  local start = text:find(header, 1, true)
  if not start then return nil end
  local stop = text:find("\nend\n", start, true)
  if not stop then return nil end
  return text:sub(start, stop + 4)
end

-- Spec 015 AC5: collections are read only. No file may call a collections setter (directly or
-- through a "C_...", "Set..." name pair such as CallAPI("C_ToyBox", "SetFilterString")), refilter
-- the Toy Box, summon by mount ID, load Blizzard_Collections, or name its frames. The one state-
-- changing call allowed is C_PetJournal.SummonPetByGUID, and only in Ring.lua (spec 015 T6).
local COLLECTION_WRITES = {
  "C_ToyBox%.Set", "C_ToyBoxInfo%.Set", "C_PetJournal%.Set", "C_MountJournal%.Set",
  "\"C_ToyBox\"%s*,%s*\"Set", "\"C_ToyBoxInfo\"%s*,%s*\"Set", "\"C_PetJournal\"%s*,%s*\"Set",
  "\"C_MountJournal\"%s*,%s*\"Set", "ForceToyRefilter", "SummonByID", "SummonRandomPet",
  "PickupPet", "PickupToyBoxItem", "ClearFanfare", "C_PetJournal%.Dismiss", "C_MountJournal%.Dismiss",
}
local PET_SUMMON = "SummonPetByGUID"
local PET_SUMMON_FILE = "Ring.lua"
-- Frame globals, not the C_ namespaces: the frontier rejects a "_" or letter before the name, so
-- "C_ToyBox" doesn't match while "ToyBox:Show()" or "_G.ToyBox" does.
local COLLECTION_FRAMES = {
  "%f[%w_]CollectionsJournal%f[^%w_]", "%f[%w_]ToyBox%f[^%w_]", "%f[%w_]PetJournal%f[^%w_]",
  "%f[%w_]MountJournal%f[^%w_]",
}
local function NamesCollectionFrame(text)
  for _, pattern in ipairs(COLLECTION_FRAMES) do
    local found = text:match(pattern)
    if found then return found end
  end
  return nil
end

-- Spec 020 AC15, narrowed by spec 021 (T2, user decision; rev 2 T5): Blizzard's smart-navigation
-- object and stack split popup. Every identifier that starts with SmartNavigation is a use unless it
-- is in SMART_NAV_ALLOWED, or it is the bare object name in SMART_NAV_FILE used as one of the four
-- allowed uses (SmartNavigationUse): the reads GetCurrentButton(), GetActiveFrame() and
-- rightStickScrolling, and the SecureHelper-wrapped setter SetScrollFrameForFrame(...).
-- StackSplitFrame, OpenStackSplitFrame and any identifier ending in SelectButton (SelectButton,
-- TrySelectButton: the cursor setters) are whole identifiers banned in every file, comments included.
-- SetScrollFrameForFrame is banned the same way, except inside an allowed setter use in
-- SMART_NAV_FILE. SetRightStickScrollingEnabled is banned in every file, comments included, except
-- that SMART_NAV_FILE's comments may name it (its header names the rules; spec 021 T6 checks that
-- file's code). The frontiers keep these names from matching inside longer names. Blizzard file
-- paths (a word ending .lua or .xml) are removed from comments first.
local SMART_NAV_ALLOWED = { SmartNavigationScrollSpeed = true, SmartNavigationIgnoredTemplate = true }
local SMART_NAV_FILE = "StickScroll.lua"
local STACK_SPLIT_NAMES = {
  "%f[%w_]StackSplitFrame%f[^%w_]", "%f[%w_]OpenStackSplitFrame%f[^%w_]", "%f[%w_][%w_]*SelectButton%f[^%w_]",
}
local SCROLL_SETTER = "SetScrollFrameForFrame"
local SCROLL_SETTER_NAME = "%f[%w_]SetScrollFrameForFrame%f[^%w_]"
local STICK_TOGGLE_NAME = "%f[%w_]SetRightStickScrollingEnabled%f[^%w_]"

-- True when `text` (the rest of a line after an allowed use) is neither chained (`.`, `:`, `[`, `(`)
-- nor holds an assignment `=` (comparisons `==`, `~=`, `<=`, `>=` are fine).
local function PlainTail(text)
  if text:match("^%s*[%.:%[%(]") then return false end
  return text:gsub("[=~<>]=", ""):find("=", 1, true) == nil
end

-- The position of the ")" that closes the "(" at `open` in `line` (balanced on the line), or nil when
-- the call doesn't close on this line. Parentheses inside quoted strings aren't special-cased; the
-- setter's arguments are a frame and a field read, so they hold none.
local function ClosingParen(line, open)
  local depth = 0
  for i = open, #line do
    local c = line:sub(i, i)
    if c == "(" then
      depth = depth + 1
    elseif c == ")" then
      depth = depth - 1
      if depth == 0 then return i end
    end
  end
  return nil
end

--- Whether the bare name SmartNavigation, spanning `line` from `first` to `last`, is one of spec 021's
--  four allowed uses, and if so the position where scanning resumes plus whether it was the setter.
--  * `SmartNavigation:GetCurrentButton()` / `SmartNavigation:GetActiveFrame()`: no arguments; or the
--    field read `SmartNavigation.rightStickScrolling`. Each with a PlainTail (so a write such as
--    `SmartNavigation.rightStickScrolling = x` or `..., a = x, 1` is not a read). An assignment before
--    is fine (`local b = SmartNavigation:GetActiveFrame()`).
--  * `SmartNavigation:SetScrollFrameForFrame(args)`: a method call whose closing parenthesis is found
--    balanced on the same line (multi-line calls are flagged). The args may not name SmartNavigation,
--    hold a function literal or a table constructor. The text after the ")" has a PlainTail, and the
--    text before the name holds no assignment (its result isn't assigned).
--  No alias of the object is allowed (`local nav = SmartNavigation`, `_G.SmartNavigation`).
local function SmartNavigationUse(line, first, last)
  local rest = line:sub(last + 1)
  local tail = rest:match("^:GetCurrentButton%(%)(.*)$") or rest:match("^:GetActiveFrame%(%)(.*)$")
    or rest:match("^%.rightStickScrolling%f[^%w_](.*)$")
  if tail then
    if PlainTail(tail) then return last + 1, false end
    return nil
  end
  if not rest:match("^:SetScrollFrameForFrame%(") then return nil end
  local open = last + #":SetScrollFrameForFrame" + 1
  local close = ClosingParen(line, open)
  if not close then return nil end
  local args = line:sub(open + 1, close - 1)
  if args:find("SmartNavigation", 1, true) or args:find("%f[%w_]function%f[^%w_]") or args:find("{", 1, true) then
    return nil
  end
  if not PlainTail(line:sub(close + 1)) then return nil end
  if line:sub(1, first - 1):gsub("[=~<>]=", ""):find("=", 1, true) then return nil end
  return close + 1, true
end

local function StripCommentPaths(line)
  local start = line:find("--", 1, true)
  if not start then return line end
  local comment = line:sub(start):gsub("[%w_/%.%-]+%.lua%f[^%w_]", ""):gsub("[%w_/%.%-]+%.xml%f[^%w_]", "")
  return line:sub(1, start - 1) .. comment
end

-- The code part of `line`: everything before the first "--" (strings holding "--" aren't special-cased).
local function CodeOf(line)
  local start = line:find("--", 1, true)
  return start and line:sub(1, start - 1) or line
end

--- The first banned identifier `text` (the contents of `file`, optional) uses, or nil.
local function BlizzardIdentifierUse(text, file)
  local isNavFile = file == SMART_NAV_FILE
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    line = StripCommentPaths(line)
    local pos, setterUses = 1, 0
    while true do
      local first, stop, name = line:find("%f[%w_](SmartNavigation[%w_]*)", pos)
      if not stop then break end
      if not SMART_NAV_ALLOWED[name] then
        local resume, isSetter
        if isNavFile and name == "SmartNavigation" then resume, isSetter = SmartNavigationUse(line, first, stop) end
        if not resume then return name end
        if isSetter then setterUses = setterUses + 1 end
        stop = resume - 1
      end
      pos = stop + 1
    end
    for _, pattern in ipairs(STACK_SPLIT_NAMES) do
      local found = line:match(pattern)
      if found then return found end
    end
    local _, setterNames = line:gsub(SCROLL_SETTER_NAME, "")
    if setterNames > setterUses then return SCROLL_SETTER end
    local toggleText = isNavFile and CodeOf(line) or line
    local toggle = toggleText:match(STICK_TOGGLE_NAME)
    if toggle then return toggle end
  end
  return nil
end

-- Spec 020 AC15 (Part B, T6): the purchase functions are banned in every file, comments included
-- (whole identifiers); the Auction House API is named only in AHQuantityPicker.lua, and there only
-- as C_AuctionHouse.<one of the three allowed reads>.
local PURCHASE_NAMES = { "%f[%w_]StartCommoditiesPurchase%f[^%w_]", "%f[%w_]ConfirmCommoditiesPurchase%f[^%w_]" }
local AH_API = "C_AuctionHouse"
local AH_API_FILE = "AHQuantityPicker.lua"
local AH_API_READS = { GetCommoditySearchResultsQuantity = true, HasSearchResults = true, MakeItemKey = true }

--- The first purchase function or disallowed Auction House API use in `file`'s `text`, or nil.
local function AuctionHouseUse(file, text)
  for _, pattern in ipairs(PURCHASE_NAMES) do
    local found = text:match(pattern)
    if found then return found end
  end
  local start = text:find(AH_API, 1, true)
  while start do
    local key = text:match("^" .. AH_API .. "%.([%w_]+)", start)
    if file ~= AH_API_FILE or not AH_API_READS[key] then return AH_API .. (key and "." .. key or "") end
    start = text:find(AH_API, start + #AH_API, true)
  end
  return nil
end

describe("static checks (spec 008)", function()
  local files

  before_each(function()
    files = wow.TocFiles()
  end)

  it("there are Ring files to check", function()
    local count = 0
    for _, file in ipairs(files) do
      if IsRingFile(file) then count = count + 1 end
    end
    -- RingMath, RingBarLayout, RingData, RingCommands, RingEditorState, RingDisplay, Ring, Rings,
    -- RingBarActions, RingPicker, RingBarPicker, RingEditor, RingEditorAddPicker, RingEditorPlace, RingEditorDrag
    assert.equal(15, count)
  end)

  it("AC15: no file touches Blizzard's controller menu or binding groups", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      for _, word in ipairs({ "GamepadRadial", "CreateBindingGroup", "AddAxisBinding", "ActivateBindingGroup" }) do
        assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
      end
      if IsRingFile(file) then
        assert.is_nil(text:find("GamepadMode", 1, true), file .. " contains GamepadMode")
      end
    end
  end)

  it("AC20: no wheel/radial wording in Ring files outside the atlas-name literals", function()
    for _, file in ipairs(files) do
      if IsRingFile(file) then
        local text = StripAtlasNames(Read(file))
        assert.is_nil(text:find("[Ww]heel"), file .. " says wheel")
        assert.is_nil(text:find("[Rr]adial"), file .. " says radial")
      end
    end
  end)

  it("AC20: the atlas-name literals live only in RingDisplay.lua's ART table", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == "RingDisplay.lua" then
        local art = text:match("local ART = (%b{})")
        assert.is_truthy(art, "RingDisplay.lua has no ART table")
        local outside = text:gsub("local ART = %b{}", "")
        assert.is_nil(outside:find("gamepad-radial", 1, true), "atlas name outside the ART table")
        assert.is_truthy(art:find("gamepad-radial", 1, true))
      elseif IsRingFile(file) then
        assert.is_nil(text:find("gamepad-radial", 1, true), file .. " names a Blizzard atlas")
      end
    end
  end)

  it("AC20: player text, frame names and saved keys say ring", function()
    local ns = wow.LoadAndInit()
    local names = ns.RingData.Names("1")
    for _, key in ipairs({ "button", "frame", "close", "macro", "display" }) do
      assert.truthy(names[key]:find("Ring", 1, true), key)
    end
    for _, text in ipairs({ ns.Rings.UNAVAILABLE_TEXT, ns.Rings.COMBAT_TEXT, ns.Rings.NO_RINGS_TEXT,
      ns.RingData.ID_RULES_TEXT, ns.RingCommands.SPACES_NOTE }) do
      assert.truthy(text:lower():find("ring", 1, true), text)
    end
    assert.is_table(SofaboundCharDB.rings)
    assert.is_table(SofaboundDB.rings)
    for _, line in ipairs(ns.RingCommands.UsageLines()) do
      assert.is_nil(line:find("[Ww]heel"))
      assert.is_nil(line:find("[Rr]adial"))
    end
  end)

  it("AC7: Ring.lua builds its snippet from RingMath.SnippetFragment() and never retypes the math", function()
    local text = Read("Ring.lua")
    assert.truthy(text:find("RingMath.SnippetFragment()", 1, true))
    assert.is_nil(text:find("atan2", 1, true))
  end)

  it("AC18: no hard-coded ring 1 names; they come from RingData.Names", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      assert.is_nil(text:find("SofaboundRing1", 1, true), file .. " hard-codes SofaboundRing1")
      assert.is_nil(text:find("SB Ring 1", 1, true), file .. " hard-codes SB Ring 1")
    end
  end)

  -- Spec 011 T10, AC21. Ring.lua's restricted snippets (long strings) may bind PAD2/LB/RB with the
  -- handle method SetBindingClick; nothing else in Sofabound may set, click-bind or save bindings.
  it("AC21: no file saves or sets bindings outside Ring.lua's snippets", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == "Ring.lua" then text = StripLongStrings(text) end
      for _, word in ipairs({ "SaveBindings", "SetBinding(", "SetBindingClick(" }) do
        assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
      end
    end
  end)

  it("AC21: Ring.lua's snippets are where its SetBindingClick calls are", function()
    local text = Read("Ring.lua")
    assert.truthy(text:find("SetBindingClick(", 1, true))
    assert.is_nil(StripLongStrings(text):find("SetBindingClick(", 1, true))
  end)

  it("AC21: no file names Blizzard's gamepad action bar edit frame", function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      assert.is_nil(Read(file):find(EDIT_FRAME, 1, true), file .. " names " .. EDIT_FRAME)
    end
  end)

  it("the Options window and UI panel calls appear only in Settings.lua", function()
    for _, file in ipairs(files) do
      if file ~= "Settings.lua" then
        local text = Read(file)
        for _, word in ipairs({ "SettingsPanel", "HideUIPanel", "ShowUIPanel" }) do
          assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
        end
      end
    end
    assert.is_nil(Read("Settings.lua"):find("ShowUIPanel", 1, true))
  end)

  it("RingEditor.lua never names the UI panel manager's window table (spec 013)", function()
    assert.is_nil(Read("RingEditor.lua"):find("UIPanelWindows", 1, true))
  end)

  it("AC5 (spec 015): no collections setter, refilter, mount summon or Blizzard_Collections load", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      for _, pattern in ipairs(COLLECTION_WRITES) do
        assert.is_nil(text:find(pattern), file .. " matches " .. pattern)
      end
      local loads = text:find("LoadAddOn", 1, true) and text:find("Blizzard_Collections", 1, true)
      assert.is_falsy(loads, file .. " loads Blizzard_Collections")
    end
  end)

  it("T6 (spec 015): SummonPetByGUID appears only in Ring.lua, once, as a C_PetJournal field", function()
    local seen = false
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == PET_SUMMON_FILE then
        local _, count = text:gsub(PET_SUMMON, "")
        local _, uses = text:gsub("journal%.SummonPetByGUID", "")
        assert.equal(1, uses, file .. ": one lookup of SummonPetByGUID on the journal table")
        assert.is_true(count >= 1)
        seen = true
      else
        assert.is_nil(text:find(PET_SUMMON, 1, true), file .. " names " .. PET_SUMMON)
      end
    end
    assert.is_true(seen, "Ring.lua is in the TOC")
  end)

  it("AC5 (spec 015): no file names a Blizzard_Collections frame", function()
    for _, file in ipairs(files) do
      local found = NamesCollectionFrame(Read(file))
      assert.is_nil(found, file .. " names " .. tostring(found))
    end
  end)

  it("the collections patterns catch what they should and skip the C_ namespaces", function()
    assert.is_nil(NamesCollectionFrame("C_ToyBox.GetToyInfo(1) C_PetJournal.X C_MountJournal.Y C_ToyBoxInfo.Z"))
    assert.is_nil(NamesCollectionFrame("PET_JOURNAL_LIST_UPDATE Toy Box"))
    for _, bad in ipairs({ "ToyBox:Show()", "_G.ToyBox", "PetJournal.x", "MountJournal ", "CollectionsJournal" }) do
      assert.is_truthy(NamesCollectionFrame(bad), bad)
    end
    local function Writes(text)
      for _, pattern in ipairs(COLLECTION_WRITES) do
        if text:find(pattern) then return true end
      end
      return false
    end
    assert.is_true(Writes("C_ToyBox.SetFilterString('')"))
    assert.is_true(Writes('CallAPI("C_ToyBox", "SetCollectedShown", true)'))
    assert.is_true(Writes("C_ToyBoxInfo.SetDefaultFilters()"))
    assert.is_true(Writes("C_MountJournal.SummonByID(0)"))
    assert.is_true(Writes("C_PetJournal.SummonRandomPet(true)"))
    assert.is_true(Writes("C_PetJournal.PickupPet(guid)"))
    assert.is_false(Writes("C_PetJournal.SummonPetByGUID(guid)")) -- checked by its own test
    assert.is_false(Writes('CallAPI("C_ToyBox", "GetToyInfo", 1) C_PetJournal.GetOwnedPetIDs()'))
  end)

  -- Spec 016 AC11: Blizzard's gamepad bar binding utility and the gamepad mode manager stay out of
  -- every file and the TOC. TabSwitch.lua is the one exception for GamepadMode: it only reads the
  -- frame controls manager to see whether a window has focus (spec 004, read-only, no writes).
  it("AC11 (spec 016): no file names the gamepad bar binding utility; GamepadMode only in TabSwitch.lua", function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      local text = Read(file)
      assert.is_nil(text:find(BINDING_UTIL, 1, true), file .. " names " .. BINDING_UTIL)
      assert.is_nil(text:find(EDIT_FRAME, 1, true), file .. " names " .. EDIT_FRAME)
      if file ~= GAMEPAD_MODE_READER then
        assert.is_nil(text:find("GamepadMode", 1, true), file .. " names GamepadMode")
      end
    end
  end)

  -- Spec 016 AC15: the picker reuses Blizzard's gamepad bar art by atlas name only, in one table.
  it("AC15 (spec 016): gamepad bar atlas names live only in RingBarPicker.lua's ART table", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == "RingBarPicker.lua" then
        local art = text:match("local ART = (%b{})")
        assert.is_truthy(art, "RingBarPicker.lua has no ART table")
        local outside = text:gsub("local ART = %b{}", "")
        assert.is_nil(outside:find("gamepad-actionbar", 1, true), "atlas name outside the ART table")
        assert.is_nil(text:find("SetAtlas%(%s*[\"']"), "SetAtlas with a string literal")
      else
        assert.is_nil(text:find("gamepad-actionbar", 1, true), file .. " names a gamepad bar atlas")
      end
    end
  end)

  it("AC11 (spec 016): PlaceAction and PickupAction are named only in RingBarActions.lua", function()
    for _, file in ipairs(files) do
      if file ~= BAR_ACTIONS then
        local text = Read(file)
        for _, word in ipairs({ "PlaceAction", "PickupAction" }) do
          -- Bare names (frontier), so an alias like `local place = PlaceAction` is caught too.
          assert.is_nil(text:find("%f[%w_]" .. word .. "%f[^%w_]"), file .. " names " .. word)
        end
      end
    end
    local text = Read(BAR_ACTIONS)
    assert.truthy(text:find("PlaceAction(", 1, true))
    assert.truthy(text:find("PickupAction(", 1, true))
  end)

  -- Spec 016 closed the editor's cursor path; spec 018 Behavior 3.4 brings it back for mouse drags
  -- of a ring tab only: exactly one PickupMacro( call, inside RingEditorDrag.lua's PickUpRingMacro,
  -- and the name nowhere else in that file.
  it("AC1/AC11 (spec 016), Behavior 3.4 (spec 018): PickupMacro only in RingBarActions.Place, "
      .. "/sofa ring macro and the ring tab drag", function()
    local sawDrag = false
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == DRAG_FILE then
        sawDrag = true
        local pick = FunctionBody(text, "local function PickUpRingMacro(ring)")
        assert.truthy(pick, "RingEditorDrag.lua PickUpRingMacro not found")
        local _, inside = pick:gsub("PickupMacro%(", "")
        local _, total = text:gsub("PickupMacro%(", "")
        assert.equal(1, inside, "PickUpRingMacro calls PickupMacro once")
        assert.equal(1, total, "RingEditorDrag.lua calls PickupMacro only in PickUpRingMacro")
        local at = text:find(pick, 1, true)
        local outside = text:sub(1, at - 1) .. text:sub(at + #pick)
        assert.is_nil(outside:find("PickupMacro", 1, true),
          "RingEditorDrag.lua names PickupMacro outside PickUpRingMacro")
      elseif file == BAR_ACTIONS then
        local place = FunctionBody(text, "function RingBarActions.Place(")
        assert.truthy(place, "RingBarActions.Place not found")
        assert.truthy(place:find("PickupMacro(", 1, true), "Place doesn't pick up the macro")
        local at = text:find(place, 1, true)
        local outside = text:sub(1, at - 1) .. text:sub(at + #place)
        assert.is_nil(outside:find("PickupMacro", 1, true), "RingBarActions.lua names PickupMacro outside Place")
      elseif file == "Rings.lua" then
        local macro = FunctionBody(text, "local function Macro(ring)")
        assert.truthy(macro, "Rings.lua Macro() not found")
        local _, inside = macro:gsub("PickupMacro%(", "")
        local _, total = text:gsub("PickupMacro%(", "")
        assert.equal(1, inside, "Rings.lua Macro() calls PickupMacro once")
        assert.equal(1, total, "Rings.lua calls PickupMacro only in Macro()")
      else
        assert.is_nil(text:find("PickupMacro", 1, true), file .. " names PickupMacro")
      end
    end
    assert.is_true(sawDrag, DRAG_FILE .. " is not in the TOC")
  end)

  -- Spec 020 AC15 (Part A, T4), narrowed by spec 021 T2 and rev 2 T5 (AC10): no file uses Blizzard's
  -- smart-navigation object (the global frame `SmartNavigation`, SmartNavigation.xml), its mixin or
  -- its SmartNavigation_* functions, nor the stack split popup (`StackSplitFrame`,
  -- `OpenStackSplitFrame`), nor SetScrollFrameForFrame, SetRightStickScrollingEnabled or a
  -- *SelectButton name, as an identifier. The one exception: StickScroll.lua may name the object for
  -- the four allowed uses (GetCurrentButton(), GetActiveFrame(), the rightStickScrolling field, and
  -- the SecureHelper-wrapped SetScrollFrameForFrame(...) call), and its comments may name
  -- SetRightStickScrollingEnabled. Also allowed: the CVar name, the ignore template ControllerUI uses,
  -- prose such as "smart navigation", and Blizzard file paths ending .lua / .xml in comments. Part B
  -- (T6) has its own check below.
  it("AC15 (spec 020/021): only StickScroll.lua names the smart-navigation object, for the four allowed uses",
    function()
    local all = { "Sofabound.toc" }
    local sawReader = false
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      if file == SMART_NAV_FILE then sawReader = true end
      local found = BlizzardIdentifierUse(Read(file), file)
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
    assert.is_true(sawReader, SMART_NAV_FILE .. " is not in the TOC")
    local reader = Read(SMART_NAV_FILE)
    assert.truthy(reader:find("SmartNavigation:GetCurrentButton()", 1, true))
    assert.truthy(reader:find("SmartNavigation.rightStickScrolling", 1, true))
    -- Spec 021 rev 2 (T6): the setter and the active-frame read are really there.
    assert.truthy(reader:find("SmartNavigation:SetScrollFrameForFrame(", 1, true))
    assert.truthy(reader:find("SmartNavigation:GetActiveFrame()", 1, true))
  end)

  it("the narrowed AC15 check (spec 021) allows the four uses in StickScroll.lua only", function()
    local S = SMART_NAV_FILE
    assert.is_nil(BlizzardIdentifierUse("  return SmartNavigation:GetCurrentButton()", S))
    assert.is_nil(BlizzardIdentifierUse("  return SmartNavigation.rightStickScrolling == true", S))
    assert.is_nil(BlizzardIdentifierUse("if SmartNavigation.rightStickScrolling ~= false then", S))
    assert.is_nil(BlizzardIdentifierUse("local b = SmartNavigation:GetCurrentButton() -- a == b", S))
    assert.is_nil(BlizzardIdentifierUse("  SmartNavigation:SetScrollFrameForFrame(window, box)", S))
    assert.is_nil(BlizzardIdentifierUse(
      "    SmartNavigation:SetScrollFrameForFrame(_G[entry.frameName], list and list.ScrollBox)", S))
    assert.is_nil(BlizzardIdentifierUse("if box then SmartNavigation:SetScrollFrameForFrame(window, box) end", S))
    assert.is_nil(BlizzardIdentifierUse("  if SmartNavigation:GetActiveFrame() == window then", S))
    assert.is_nil(BlizzardIdentifierUse("local active = SmartNavigation:GetActiveFrame()", S))
    assert.is_nil(BlizzardIdentifierUse("-- never SetRightStickScrollingEnabled (code check: spec 021 T6)", S))
    -- Rev 1 forms of the setter and the reads, and other methods, stay banned in StickScroll.lua.
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.SetScrollFrameForFrame(w, b)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("x = SmartNavigation:SetScrollFrameForFrame(w, b)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("local x=SmartNavigation:SetScrollFrameForFrame(w, b)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(w, b):Show()", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(w, b).x = 1", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(w, b) y = 1", S))
    assert.equal("SmartNavigation",
      BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(SmartNavigation, b)", S))
    assert.equal("SmartNavigation",
      BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(w, function() end)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(w, {})", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(w,", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:GetActiveFrame(1)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:GetActiveFrame().x = 1", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:GetActiveFrame():Hide()", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.GetActiveFrame()", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:GetActiveFrame() y = 1", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetRightStickScrollingEnabled(true)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetTargetButtonForFrame(f, b)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("local f = SmartNavigation.SetScrollFrameForFrame", S))
    assert.equal("SetScrollFrameForFrame", BlizzardIdentifierUse("SetScrollFrameForFrame(w, b)", S))
    assert.equal("SetScrollFrameForFrame", BlizzardIdentifierUse("nav:SetScrollFrameForFrame(f, box)", S))
    assert.equal("SetScrollFrameForFrame", BlizzardIdentifierUse("-- calls SetScrollFrameForFrame", S))
    assert.equal("SetScrollFrameForFrame", BlizzardIdentifierUse('local m = "SetScrollFrameForFrame"', S))
    assert.equal("SetScrollFrameForFrame",
      BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(w, b) nav:SetScrollFrameForFrame(w, b)", S))
    assert.equal("SetRightStickScrollingEnabled", BlizzardIdentifierUse("nav:SetRightStickScrollingEnabled(true)", S))
    assert.equal("SetRightStickScrollingEnabled",
      BlizzardIdentifierUse('local m = "SetRightStickScrollingEnabled" -- x', S))
    -- Calls, writes, aliases and other names stay banned, in StickScroll.lua too.
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SelectButton(b)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.x = 1", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.rightStickScrolling = true", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.rightStickScrolling=true", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.rightStickScrolling, a = 1, 2", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.rightStickScrolling.x = 1", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.rightStickScrollingX", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:GetCurrentButton(1)", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:GetCurrentButton():Click()", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:GetCurrentButton().x = 1", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation.GetCurrentButton()", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("local nav = SmartNavigation", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("local nav = _G.SmartNavigation", S))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation[\"currentButton\"]", S))
    assert.equal("SmartNavigation",
      BlizzardIdentifierUse("x = SmartNavigation:GetCurrentButton() y = SmartNavigation", S))
    assert.equal("SmartNavigationMixin", BlizzardIdentifierUse("SmartNavigationMixin.GetCurrentButton(x)", S))
    assert.equal("SmartNavigationMixin",
      BlizzardIdentifierUse("SmartNavigationMixin.SetScrollFrameForFrame(SmartNavigation, w, b)", S))
    assert.equal("SmartNavigation_MarkFrameIgnored", BlizzardIdentifierUse("SmartNavigation_MarkFrameIgnored(f)", S))
    assert.equal("SelectButton", BlizzardIdentifierUse("nav:SelectButton(b)", S))
    assert.equal("TrySelectButton", BlizzardIdentifierUse("nav:TrySelectButton(b)", S))
    -- Any other file: all four uses are banned, and so are the cursor and scroll setters.
    for _, other in ipairs({ "StickScrollWindows.lua", "Core.lua", false }) do
      local f = other or nil
      assert.equal("SmartNavigation", BlizzardIdentifierUse("return SmartNavigation:GetCurrentButton()", f))
      assert.equal("SmartNavigation", BlizzardIdentifierUse("return SmartNavigation.rightStickScrolling == true", f))
      assert.equal("SmartNavigation", BlizzardIdentifierUse("if SmartNavigation:GetActiveFrame() == window then", f))
      assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SetScrollFrameForFrame(window, box)", f))
      assert.equal("SetScrollFrameForFrame", BlizzardIdentifierUse("x:SetScrollFrameForFrame(f, b)", f))
      assert.equal("SetScrollFrameForFrame", BlizzardIdentifierUse("-- SetScrollFrameForFrame", f))
      assert.equal("SetRightStickScrollingEnabled", BlizzardIdentifierUse("x:SetRightStickScrollingEnabled(true)", f))
      assert.equal("SetRightStickScrollingEnabled",
        BlizzardIdentifierUse("-- never SetRightStickScrollingEnabled", f))
      assert.equal("SelectButton", BlizzardIdentifierUse("x:SelectButton(b)", f))
    end
    assert.is_nil(BlizzardIdentifierUse("local SelectButtonCount = 1", "Core.lua"))
    assert.is_nil(BlizzardIdentifierUse("local SetScrollFrameForFrameCount = 1", "Core.lua"))
    assert.is_nil(BlizzardIdentifierUse("local MySetRightStickScrollingEnabledX = 1", "Core.lua"))
    assert.is_nil(BlizzardIdentifierUse("-- see Blizzard_GamepadSmartNavigation/SmartNavigation.lua", S))
  end)

  it("the AC15 (spec 020) identifier check flags uses and allows the listed exceptions", function()
    assert.equal("SmartNavigation", BlizzardIdentifierUse("SmartNavigation:SelectFirstButton()"))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("local x = _G.SmartNavigation"))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("f(SmartNavigation, 1)"))
    assert.equal("SmartNavigation", BlizzardIdentifierUse("-- calls SmartNavigation here"))
    assert.equal("SmartNavigationMixin", BlizzardIdentifierUse("SmartNavigationMixin.ShowCursor()"))
    assert.equal("SmartNavigation_MarkFrameIgnored", BlizzardIdentifierUse("SmartNavigation_MarkFrameIgnored(f)"))
    assert.equal("StackSplitFrame", BlizzardIdentifierUse("StackSplitFrame:Hide()"))
    assert.equal("StackSplitFrame", BlizzardIdentifierUse("x[StackSplitFrame]"))
    assert.equal("StackSplitFrame", BlizzardIdentifierUse("f(StackSplitFrame)"))
    assert.equal("StackSplitFrame", BlizzardIdentifierUse("StackSplitFrame"))
    assert.equal("StackSplitFrame", BlizzardIdentifierUse("local a = StackSplitFrame.xml -- not a comment"))
    assert.equal("OpenStackSplitFrame", BlizzardIdentifierUse("OpenStackSplitFrame(5, b)"))
    assert.is_nil(BlizzardIdentifierUse('local CVAR = "SmartNavigationScrollSpeed"'))
    assert.is_nil(BlizzardIdentifierUse('local T = "SmartNavigationIgnoredTemplate"'))
    assert.is_nil(BlizzardIdentifierUse("-- Blizzard_GamepadSmartNavigation/SmartNavigation.lua: the rule"))
    assert.is_nil(BlizzardIdentifierUse("-- see Blizzard_FrameXML/Camelot/StackSplitFrame.xml and .lua"))
    assert.is_nil(BlizzardIdentifierUse("-- Blizzard's smart navigation and the stack split popup"))
  end)

  -- Spec 020 AC15 (Part B, T6): no purchase call anywhere; the Auction House API only in the quantity
  -- picker, only its three reads. The smart-navigation, stack split and GamepadMode checks above
  -- still apply to every file.
  it("AC15 (spec 020 Part B): no purchase function; the AH API only as the picker's three reads", function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    local sawApiFile = false
    for _, file in ipairs(all) do
      if file == AH_API_FILE then sawApiFile = true end
      local found = AuctionHouseUse(file, Read(file))
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
    assert.is_true(sawApiFile, AH_API_FILE .. " is not in the TOC")
    assert.truthy(Read(AH_API_FILE):find(AH_API .. ".GetCommoditySearchResultsQuantity(", 1, true))
  end)

  it("the AC15 (spec 020 Part B) check flags uses and allows the three reads in the picker only", function()
    local P = AH_API_FILE
    assert.equal("StartCommoditiesPurchase", AuctionHouseUse(P, "ah:StartCommoditiesPurchase(1)"))
    assert.equal("ConfirmCommoditiesPurchase", AuctionHouseUse(P, "-- never ConfirmCommoditiesPurchase"))
    assert.equal("StartCommoditiesPurchase", AuctionHouseUse("Core.lua", 'local n = "StartCommoditiesPurchase"'))
    assert.equal("C_AuctionHouse.PlaceBid", AuctionHouseUse(P, "C_AuctionHouse.PlaceBid(1, 2)"))
    assert.equal("C_AuctionHouse", AuctionHouseUse(P, "local api = C_AuctionHouse"))
    assert.equal("C_AuctionHouse", AuctionHouseUse(P, 'local api = _G["C_AuctionHouse"]'))
    assert.equal("C_AuctionHouse.MakeItemKey", AuctionHouseUse("Core.lua", "C_AuctionHouse.MakeItemKey(5)"))
    assert.equal("C_AuctionHouse.SendSearchQuery",
      AuctionHouseUse(P, "C_AuctionHouse.HasSearchResults(k)\nC_AuctionHouse.SendSearchQuery(k)"))
    assert.is_nil(AuctionHouseUse(P, "local k = C_AuctionHouse.MakeItemKey(5)"))
    assert.is_nil(AuctionHouseUse(P, "C_AuctionHouse.HasSearchResults(k)"))
    assert.is_nil(AuctionHouseUse(P, "C_AuctionHouse.GetCommoditySearchResultsQuantity(5)"))
    assert.is_nil(AuctionHouseUse(P, "x:StartCommoditiesPurchaseLater()"))
    assert.is_nil(AuctionHouseUse("Core.lua", "-- the Auction House API"))
  end)

  it("FunctionBody finds a whole function and nothing past its end", function()
    local text = "local x\nfunction A.Place(a)\n  if a then\n    y()\n  end\nend\nfunction B() z() end\n"
    local body = FunctionBody(text, "function A.Place(")
    assert.truthy(body:find("y()", 1, true))
    assert.is_nil(body:find("z()", 1, true))
    assert.is_nil(FunctionBody(text, "function C("))
  end)

  it("the atlas stripping keeps everything else", function()
    assert.equal('x = "" -- wheel', StripAtlasNames('x = "gamepad-radial-menu-wheelbg" -- wheel'))
  end)
end)

-- Spec 021 T3, revised in rev 2 T6 (AC7, AC9, AC10): what the stick-scrolling files may touch. Each
-- check names what it matches.
local STICK_FILES = { "StickScroll.lua", "StickScrollWindows.lua" }
-- Whole text, comments included: bindings, hooks, Blizzard's shared scroll bar hint, the gamepad mode
-- manager, the Auction House API, and the cursor setters (any name ending SelectButton,
-- SetCurrentButton, or a currentButton field).
local STICK_BANNED = {
  "%f[%w_]SetOverrideBinding[%w_]*", "%f[%w_]SetBinding[%w_]*", "%f[%w_]ClearOverrideBindings%f[^%w_]",
  "%f[%w_]hooksecurefunc%f[^%w_]", "%f[%w_]HookScript%f[^%w_]", "%f[%w_]GamepadScrollBarHint[%w_]*",
  "%f[%w_]GamepadMode%f[^%w_]", "%f[%w_]C_AuctionHouse%f[^%w_]", "%f[%w_][%w_]*SelectButton%f[^%w_]",
  "%f[%w_]SetCurrentButton%f[^%w_]", "[%.:]currentButton%f[^%w_]",
}
-- Code only (comments stripped, so a header may name the rules): whole identifiers for taking stick
-- input (EnableGamePadStick, the OnGamePadStick script), ScrollList's stick driver (NewStickDriver),
-- scrolling a ScrollBox (SetScrollPercentage, GetDerivedScrollOffset), Blizzard's stick toggle
-- (SetRightStickScrollingEnabled), and (spec 022 T2) scrolling a ScrollFrame (SetVerticalScroll) or a
-- ScrollingMessageFrame (ScrollByAmount, ScrollUp, ScrollDown, SetScrollOffset). Each pattern matches
-- the whole identifier anywhere in the code (a call, a field read or a string), so "ScrollUp" doesn't
-- match inside "ScrollUpButton" and "SetScrollOffset" doesn't match "GetScrollOffset". Spec 021 rev 2:
-- Blizzard scrolls; Sofabound only registers.
-- Spec 022 T3 adds: the message frame's paging (PageUp, PageDown); rawset, which would write a field
-- past the scroll-piece write check below; and for Communities the Club, Club Finder and guild APIs
-- (C_Club, C_ClubFinder, C_GuildInfo, GuildRoster; whole identifiers, so C_Club doesn't match inside
-- C_ClubFinder) and the window's display-mode setter (SetDisplayMode).
local STICK_CODE_BANNED = {
  "%f[%w_]EnableGamePadStick%f[^%w_]", "%f[%w_]OnGamePadStick%f[^%w_]", "%f[%w_]NewStickDriver%f[^%w_]",
  "%f[%w_]SetScrollPercentage%f[^%w_]", "%f[%w_]GetDerivedScrollOffset%f[^%w_]",
  "%f[%w_]SetRightStickScrollingEnabled%f[^%w_]",
  "%f[%w_]SetVerticalScroll%f[^%w_]", "%f[%w_]ScrollByAmount%f[^%w_]", "%f[%w_]ScrollUp%f[^%w_]",
  "%f[%w_]ScrollDown%f[^%w_]", "%f[%w_]SetScrollOffset%f[^%w_]",
  "%f[%w_]PageUp%f[^%w_]", "%f[%w_]PageDown%f[^%w_]", "%f[%w_]rawset%f[^%w_]",
  "%f[%w_]C_Club%f[^%w_]", "%f[%w_]C_ClubFinder%f[^%w_]", "%f[%w_]C_GuildInfo%f[^%w_]",
  "%f[%w_]GuildRoster%f[^%w_]", "%f[%w_]SetDisplayMode%f[^%w_]",
}
-- Spec 022 T3 (code only): Blizzard's Communities window is never named in code except as the plain
-- string "CommunitiesFrame" (the entry's frameName; StickScroll reads the global through
-- _G[entry.frameName]). Matched: the string used as an index (`["CommunitiesFrame"]`, so no
-- `_G["CommunitiesFrame"]` read, call or write), then, with every "CommunitiesFrame" string blanked,
-- the whole identifier anywhere (a global read, `_G.CommunitiesFrame`, a call or a field write).
local function CommunitiesFrameUse(code)
  local indexed = code:match('"CommunitiesFrame"%s*%]')
  if indexed then return indexed end
  local bare = code:gsub('"CommunitiesFrame"', '""')
  return bare:match("%f[%w_]CommunitiesFrame%f[^%w_]")
end
-- Names allowed after a variable holding a Blizzard scroll piece (code only; the variable name is
-- all lower-case letters, followed by ".", ":" or "["; "[" is never allowed): the ScrollBox `box`
-- only for GetDerivedScrollRange, the target's scroll object `scroll` (spec 022 T2) only for the
-- three kinds' range reads and the two dispatch reads (IsObjectType, isScrollingMessageFrame), the
-- bar `bar` only for .Track, the track `track` only for .Thumb, and the thumb `thumb` only for its
-- three read-only methods.
local SCROLL_PIECE_FIELDS = {
  box = { GetDerivedScrollRange = true },
  scroll = { GetDerivedScrollRange = true, GetVerticalScrollRange = true, GetMaxScrollRange = true,
    IsObjectType = true, isScrollingMessageFrame = true },
  bar = { Track = true },
  track = { Thumb = true },
  thumb = { IsVisible = true, GetFrameStrata = true, GetFrameLevel = true },
}
-- Any capitalised field or method containing "Scroll" (code only) must be one of these: the three
-- range reads (one per kind), the smart-navigation setter (its use is limited by the AC15 check
-- above), the two scroll fields of a list, and Sofabound's own module and function names.
local SCROLL_NAMES_ALLOWED = {
  GetDerivedScrollRange = true, GetVerticalScrollRange = true, GetMaxScrollRange = true,
  SetScrollFrameForFrame = true,
  ScrollBox = true, ScrollBar = true, ScrollList = true, StickScroll = true, CanScroll = true,
  BlizzardScrolling = true,
}

--- `text` without its line comments (these files have no "--" inside strings).
local function StripComments(text)
  return (text:gsub("%-%-[^\n]*", ""))
end

--- The first thing `text` (one of STICK_FILES) does that spec 021 doesn't allow, or nil.
local function StickScrollUse(text)
  for _, pattern in ipairs(STICK_BANNED) do
    local found = text:match(pattern)
    if found then return found end
  end
  local code = StripComments(text)
  for _, pattern in ipairs(STICK_CODE_BANNED) do
    local found = code:match(pattern)
    if found then return found end
  end
  local communities = CommunitiesFrameUse(code)
  if communities then return communities end
  -- A list's ScrollBox / ScrollBar is reached only as list.ScrollBox / list.ScrollBar, never chained,
  -- indexed or called.
  for owner, field in code:gmatch("([%w_]+)%s*%.%s*(Scroll[BL][%w_]*)") do
    if (field == "ScrollBox" or field == "ScrollBar") and owner ~= "list" then return owner .. "." .. field end
  end
  local chained = code:match("Scroll[BoxBar]+%s*[%.:%[]")
  if chained then return chained end
  for name, sep, field in code:gmatch("%f[%w_]([%l]+)%s*([%.:%[])%s*([%w_]*)") do
    local allowed = SCROLL_PIECE_FIELDS[name]
    if allowed and (sep == "[" or not allowed[field]) then return name .. sep .. field end
  end
  -- Spec 022 T2: no field of a scroll piece is written, not even an allowed one (`scroll.x = v`;
  -- `==`, `~=`, `<=` and `>=` are comparisons and don't match).
  for name, field in code:gmatch("%f[%w_]([%l]+)%s*%.%s*([%w_]+)%s*=%f[^=]") do
    if SCROLL_PIECE_FIELDS[name] then return name .. "." .. field .. " =" end
  end
  for name in code:gmatch("[%.:]%s*(%u[%w_]*Scroll[%w_]*)") do
    if not SCROLL_NAMES_ALLOWED[name] then return name end
  end
  for name in code:gmatch("[%.:]%s*(Scroll[%w_]*)") do
    if not SCROLL_NAMES_ALLOWED[name] then return name end
  end
  return nil
end

describe("stick scrolling static checks (spec 021 T3, rev 2 T6: AC7, AC9, AC10)", function()
  local function ReadStick(file)
    local handle = assert(io.open("Sofabound/" .. file, "r"))
    local text = handle:read("*a")
    handle:close()
    return text
  end

  it("both files are in the TOC", function()
    local seen = {}
    for _, file in ipairs(wow.TocFiles()) do seen[file] = true end
    for _, file in ipairs(STICK_FILES) do assert.is_true(seen[file], file) end
  end)

  it("no bindings, hooks, shared scroll bar hint, GamepadMode, AH API, cursor setter, stick input or scroll call",
    function()
    for _, file in ipairs(STICK_FILES) do
      local found = StickScrollUse(ReadStick(file))
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
  end)

  it("the checks look at the code that really registers, reads and anchors (not vacuous)", function()
    local code = StripComments(ReadStick("StickScroll.lua"))
    assert.truthy(code:find("SmartNavigation:SetScrollFrameForFrame(", 1, true))
    assert.truthy(code:find("SmartNavigation:GetActiveFrame()", 1, true))
    -- Spec 022 T2: the kind check and the three range reads on the target's scroll object, the
    -- scroll field passed to the setter, and the AH resolver's ScrollBox target.
    assert.truthy(code:find("scroll:IsObjectType(\"ScrollFrame\")", 1, true))
    assert.truthy(code:find("scroll.isScrollingMessageFrame", 1, true))
    assert.truthy(code:find("read = scroll.GetDerivedScrollRange", 1, true))
    assert.truthy(code:find("read = scroll.GetVerticalScrollRange", 1, true))
    assert.truthy(code:find("read = scroll.GetMaxScrollRange", 1, true))
    assert.truthy(code:find("local scroll = target and target.scroll", 1, true))
    assert.truthy(code:find("pcall(Register, window, scroll)", 1, true))
    local windows = StripComments(ReadStick("StickScrollWindows.lua"))
    assert.truthy(windows:find("scroll = list.ScrollBox, bar = list.ScrollBar, kind = \"ScrollBox\"", 1, true))
    -- Spec 022 T3: the Communities entry (its window only as the frameName string, its other two
    -- target kinds) and the visibility watch for windows without events.
    assert.truthy(windows:find("frameName = \"CommunitiesFrame\",", 1, true))
    assert.truthy(windows:find("addon = \"Blizzard_Communities\",", 1, true))
    assert.truthy(windows:find("scroll = list, bar = list.ScrollBar, kind = \"ScrollFrame\"", 1, true))
    assert.truthy(windows:find("scroll = list.MessageFrame, bar = list.ScrollBar, kind = \"ScrollingMessageFrame\"",
      1, true))
    local _, communitiesNames = windows:gsub("CommunitiesFrame", "")
    assert.equal(1, communitiesNames)
    assert.truthy(code:find("if rec.entry.openEvent then return end", 1, true))
    assert.truthy(code:find("local visible = IsWindowVisible(rec)", 1, true))
    assert.truthy(code:find("local window = _G[entry.frameName]", 1, true))
    assert.truthy(code:find("hint:SetPoint(\"CENTER\", thumb, \"CENTER\")", 1, true))
    -- The one SetPoint in the file is that one.
    local _, points = code:gsub(":SetPoint%(", "")
    assert.equal(1, points)
  end)

  it("flags what it should", function()
    for _, bad in ipairs({
      "SetOverrideBindingClick(o, true, k, n)", "SetBindingClick(k, n)", "ClearOverrideBindings(o)",
      "hooksecurefunc(f, 'X', g)", "f:HookScript('OnShow', g)", "-- uses GamepadScrollBarHint",
      "GamepadMode.FrameControlsManager", "C_AuctionHouse.PlaceBid(1)", "nav:SelectButton(b)",
      "x:TrySelectButton(b)", "nav:SetCurrentButton(b)", "nav.currentButton = b",
      "box:ScrollToOffset(1)", "box.ScrollToEnd(box)", "box.SetScrollPercentage(box, 1, true) box:FullUpdate()",
      "box[name](box)", "local b = frame.ScrollBox", "list.ScrollBox:ScrollToBegin()", "list.ScrollBar:SetValue(1)",
      "list.ScrollBox.ScrollTarget", "bar:SetScrollPercentage(0)", "bar.Back", "track:GetHeight()",
      "thumb:SetAlpha(0)", "thumb[method](thumb)", "self.box:ScrollIncrease()", "x:ScrollByAmount(5)",
      -- Rev 2 (T6): no scrolling, no stick input, no driver, no stick toggle.
      "box:SetScrollPercentage(0.5)", "pcall(box.SetScrollPercentage, box, 0.5)", "box:GetDerivedScrollOffset()",
      "pcall(box.GetDerivedScrollOffset, box)", "frame:EnableGamePadStick(true)",
      "frame:SetScript(\"OnGamePadStick\", f)", "ScrollList.NewStickDriver({})", "local d = ScrollList.NewStickDriver",
      "nav:SetRightStickScrollingEnabled(true)", "local m = \"SetScrollPercentage\"",
      -- Spec 022 T2: no ScrollFrame or ScrollingMessageFrame scrolling, and only the allowed reads on
      -- the scroll object.
      "scroll:SetVerticalScroll(1)", "scroll:ScrollByAmount(1)", "frame:SetVerticalScroll(0)",
      "pcall(smf.ScrollByAmount, smf, 1)", "x:ScrollUp()", "x:ScrollDown()", "smf:SetScrollOffset(0)",
      "local m = \"ScrollByAmount\"", "local f = target.scroll.SetVerticalScroll",
      "scroll:GetVerticalScroll()", "scroll:GetScrollOffset()", "scroll:SetScrollPercentage(0)",
      "scroll.allowScroll", "scroll[name](scroll)", "scroll:Hide()", "scroll.isScrollingMessageFrame = true",
      "thumb.IsVisible = nil", "bar.Track = {}",
      -- Spec 022 T3: paging, rawset, the Club and guild APIs, the display-mode setter, and any use of
      -- the Communities window other than the frameName string.
      "smf:PageUp()", "smf:PageDown()", "local m = \"PageUp\"", "rawset(scroll, \"x\", 1)",
      "local set = rawset",
      "C_Club.GetClubInfo(1)", "C_ClubFinder.IsEnabled()", "local api = C_GuildInfo", "C_GuildInfo.GuildRoster()",
      "GuildRoster()", "window:SetDisplayMode(mode)", "pcall(window.SetDisplayMode, window, m)",
      "CommunitiesFrame:Hide()", "CommunitiesFrame.Chat = nil", "local w = _G.CommunitiesFrame",
      "local w = CommunitiesFrame", "_G[\"CommunitiesFrame\"].MemberList = nil", "local w = _G[\"CommunitiesFrame\"]",
      "_G[ \"CommunitiesFrame\" ]:Show()", "local n = \"CommunitiesFrame\" CommunitiesFrame.x = 1",
    }) do
      assert.is_truthy(StickScrollUse(bad), bad)
    end
  end)

  it("allows the permitted reads, the setter call, the one ScrollBox read and the thumb anchor", function()
    for _, good in ipairs({
      "local box = list.ScrollBox",
      "local box = list and list.ScrollBox",
      "pcall(box.GetDerivedScrollRange, box)",
      "SmartNavigation:SetScrollFrameForFrame(window, box)",
      "pcall(Register, window, box)",
      "local bar = list.ScrollBar local track = bar.Track local thumb = track.Thumb",
      "ReadThumb(thumb, thumb.IsVisible) ReadThumb(thumb, thumb.GetFrameStrata) ReadThumb(thumb, thumb.GetFrameLevel)",
      "hint:SetPoint(\"CENTER\", thumb, \"CENTER\")",
      "local ScrollList = ns.ScrollList ns.StickScroll = StickScroll StickScroll.CanScroll(list)",
      "-- calls ScrollToOffset in a comment is fine (prose)",
      "-- no SetScrollPercentage, EnableGamePadStick, OnGamePadStick or NewStickDriver (header prose)",
      "-- never SetRightStickScrollingEnabled or GetDerivedScrollOffset",
      -- Spec 022 T2: the target reads.
      "local scroll = target and target.scroll",
      "local isFrame = scroll:IsObjectType(\"ScrollFrame\")",
      "local flag = scroll.isScrollingMessageFrame",
      "if scroll.isScrollingMessageFrame == true then end", "if flag ~= scroll.isScrollingMessageFrame then end",
      "read = scroll.GetDerivedScrollRange read = scroll.GetVerticalScrollRange read = scroll.GetMaxScrollRange",
      "pcall(read, scroll)", "pcall(Register, window, scroll)",
      "{ container = list, scroll = list.ScrollBox, bar = list.ScrollBar, kind = \"ScrollBox\" }",
      "if kind == \"ScrollFrame\" then end", "local bar = target.bar",
      "-- never SetVerticalScroll, ScrollByAmount, ScrollUp, ScrollDown or SetScrollOffset (header prose)",
      -- Spec 022 T3: the Communities entry and resolver.
      "frameName = \"CommunitiesFrame\",", "local window = _G[entry.frameName]",
      "{ container = list, scroll = list, bar = list.ScrollBar, kind = \"ScrollFrame\" }",
      "{ container = list, scroll = list.MessageFrame, bar = list.ScrollBar, kind = \"ScrollingMessageFrame\" }",
      "{ \"GuildDetailsFrame\", \"Info\", \"MOTDScrollFrame\", kind = \"ScrollFrame\" }",
      "{ \"Chat\", kind = \"ScrollingMessageFrame\" }", "local x = C_ClubFinderX",
      "-- no C_Club, C_ClubFinder, C_GuildInfo, GuildRoster, SetDisplayMode, PageUp or rawset (prose)",
      "-- reads CommunitiesFrame through _G (prose)", "local name = \"ScrollUpButton\"",
    }) do
      assert.is_nil(StickScrollUse(good), good)
    end
  end)
end)

-- Spec 019 AC2/AC3/AC1: the rename is complete. Needles are built by concatenation so this file
-- doesn't contain the old name itself. tests/ is listed with io.popen (as core_spec does for
-- Sofabound/), so a new test file is covered without editing a list.
describe("rename to Sofabound (spec 019)", function()
  local OLD = "Couch" .. "craft"

  local function ReadPath(path)
    local handle = assert(io.open(path, "r"))
    local text = handle:read("*a")
    handle:close()
    return text
  end

  local function Scanned()
    local paths = { "Sofabound/Sofabound.toc", ".luacheckrc" }
    for _, file in ipairs(wow.TocFiles()) do paths[#paths + 1] = "Sofabound/" .. file end
    local handle = io.popen('ls tests')
    for file in handle:lines() do
      if file:find("%.lua$") then paths[#paths + 1] = "tests/" .. file end
    end
    handle:close()
    return paths
  end

  it("lists the files to scan, tests/ included", function()
    local seen = {}
    for _, path in ipairs(Scanned()) do seen[path] = true end
    assert.is_true(seen["Sofabound/Sofabound.toc"])
    assert.is_true(seen["Sofabound/Core.lua"])
    assert.is_true(seen["tests/static_spec.lua"])
    assert.is_true(seen["tests/wow_stubs.lua"])
  end)

  it("AC2: no file has the old addon name in any case", function()
    local needle = OLD:lower()
    for _, path in ipairs(Scanned()) do
      assert.is_nil(ReadPath(path):lower():find(needle, 1, true), path .. " names the old addon")
    end
  end)

  it("AC3: no old slash alias and no old ring macro prefix", function()
    local alias, macro = "/" .. "cc", "\"C" .. "C Ring"
    for _, path in ipairs(Scanned()) do
      local text = ReadPath(path)
      assert.is_nil(text:find(macro, 1, true), path .. " has the old macro prefix")
      local at = 1
      while true do
        local first, last = text:find(alias, at, true)
        if not first then break end
        local after = text:sub(last + 1, last + 1)
        assert.is_truthy(after:find("^%a$"), path .. " has the old slash alias")
        at = last + 1
      end
    end
  end)

  it("AC1: the TOC has the new title, SavedVariables and release metadata", function()
    assert.equal("Sofabound", wow.TocMetadata("Title"))
    assert.equal("SofaboundDB", wow.TocMetadata("SavedVariables"))
    assert.equal("SofaboundCharDB", wow.TocMetadata("SavedVariablesPerCharacter"))
    assert.equal("MIT", wow.TocMetadata("X-License"))
    assert.equal("1838909", wow.TocMetadata("X-Curse-Project-ID"))
    assert.equal("Controller", wow.TocMetadata("Category"))
  end)
end)

describe("chunk size guard (spec 017)", function()
  -- Lua 5.1 refuses a chunk with more than 200 locals. A file that is within 20 of the limit fails
  -- here, before the client refuses to load it.
  local EXTRA = 20

  local function Compile(file)
    local text = Read(file)
    local extra = {}
    for n = 1, EXTRA do extra[n] = "local cc_guard_" .. n end
    local chunk, err = loadstring(text .. "\n" .. table.concat(extra, "\n") .. "\n", "@" .. file)
    return chunk, err
  end

  it("every TOC file still compiles with 20 more top-level locals", function()
    for _, file in ipairs(wow.TocFiles()) do
      local chunk, err = Compile(file)
      assert.is_function(chunk, file .. " is too close to the 200-local limit: " .. tostring(err))
    end
  end)

  it("names the file and the compiler error when one doesn't", function()
    local many = {}
    for n = 1, 190 do many[n] = "local fat_" .. n end
    local chunk = loadstring(table.concat(many, "\n") .. "\n", "@Fake.lua")
    assert.is_function(chunk) -- 190 fit
    local extra = {}
    for n = 1, EXTRA do extra[n] = "local cc_guard_" .. n end
    local err
    chunk, err = loadstring(table.concat(many, "\n") .. "\n" .. table.concat(extra, "\n"), "@Fake.lua")
    assert.is_nil(chunk)
    assert.is_truthy(err:find("Fake.lua", 1, true))
    assert.is_truthy(err:find("local", 1, true))
  end)
end)

describe("addon icon (spec 019 AC19)", function()
  local function ReadBinary(path)
    local handle = assert(io.open(path, "rb"))
    local data = handle:read("*a")
    handle:close()
    return data
  end

  local function IconValue()
    return Read("Sofabound.toc"):match("\n## IconTexture:[ \t]*([^\r\n]-)[ \t]*\r?\n")
  end

  it("points the TOC IconTexture at Media/Icon", function()
    assert.are.equal("Interface\\AddOns\\Sofabound\\Media\\Icon", IconValue())
  end)

  it("has an uncompressed 64x64 32-bit TGA with 8 alpha bits at that path", function()
    local relative = IconValue():gsub("\\", "/"):gsub("^Interface/AddOns/", "") .. ".tga"
    local data = ReadBinary(relative)
    assert.is_true(#data >= 18 + 64 * 64 * 4)
    local b = { data:byte(1, 18) }
    assert.are.equal(2, b[3])                  -- uncompressed true-color
    assert.are.equal(64, b[13] + b[14] * 256)  -- width
    assert.are.equal(64, b[15] + b[16] * 256)  -- height
    assert.are.equal(32, b[17])                -- bits per pixel
    assert.are.equal(8, b[18] % 16)            -- alpha bits
  end)
end)
