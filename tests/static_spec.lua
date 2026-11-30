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
    -- RingMath, RingBarLayout, RingFlyoutLayout, RingData, RingCommands, RingEditorState, RingDisplay,
    -- RingFlyoutTooltip, RingFlyout, Ring, Rings, RingBarActions, RingFlyoutButton, RingPicker, RingBarPicker,
    -- RingEditor, RingEditorAddPicker, RingEditorPlace, RingEditorDrag, RingEditorStyle
    assert.equal(20, count)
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

-- Spec 023 T2 (AC17): Blizzard's gamepad action bars and flyouts.
local BAR_FRAME = "GamepadMainActionBarFrame"
local BAR_READER = "RingFlyoutButton.lua"

--- The first name in `text` (the contents of `file`) that reaches Blizzard's gamepad action bar
--  frame, or nil. It matches, comments included, every whole identifier that starts with BAR_FRAME
--  (so its named children and its mixin too). BAR_READER may use the exact name only. Blizzard's file
--  MainActionBarFrame.xml doesn't start with it, so a comment may cite it.
local function BarFrameUse(file, text)
  for name in text:gmatch("%f[%w_]" .. BAR_FRAME .. "[%w_]*") do
    if file ~= BAR_READER or name ~= BAR_FRAME then return name end
  end
  return nil
end

--- The first Blizzard flyout name in `text`, or nil. It matches whole identifiers, comments and
--  strings included: GamepadSpellFlyout, names starting with GamepadFlyout or SpellFlyout, and names
--  ending with FlyoutMixin or FlyoutPopupMixin. Blizzard file paths ending .lua or .xml are removed
--  from comments first (never from code).
local function FlyoutUse(text)
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    for name in StripCommentPaths(line):gmatch("%f[%w_][%a_][%w_]*") do
      if name == "GamepadSpellFlyout" or name:find("^GamepadFlyout") or name:find("^SpellFlyout")
        or name:find("FlyoutMixin$") or name:find("FlyoutPopupMixin$") then
        return name
      end
    end
  end
  return nil
end

--- The first of Blizzard's stepper and dropdown templates named in `text`, or nil (spec 023 T4). The ring
--  editor draws its own Style row, because the stepper template's OnLoad calls smart navigation setters.
--  Plain text: a name in code, a string or a comment all count, so a comment describes the rule
--  without naming them. Only these names: our own "Style" names and the word "stepper" are fine.
local STEPPER_NAMES = { "DropdownWithSteppers", "SteppersIncrement", "SteppersDecrement", "WowStyle1Dropdown",
  "WowStyle2" }
local function StepperTemplateUse(text)
  for _, name in ipairs(STEPPER_NAMES) do
    if text:find(name, 1, true) then return name end
  end
  return nil
end

-- Spec 023 T5: the flyout's art names and what its drawing file may use.
local FLYOUT_FILE = "RingFlyout.lua"
local FLYOUT_ATLASES = { "gamepad-flyout", "gamepad-largecursor" }

--- The first flyout art name in `text` (the contents of `file`) outside FLYOUT_FILE's one ART table,
--  or nil. Plain text, comments and strings included. Only the first `local ART = {...}` counts.
local function FlyoutAtlasUse(file, text)
  if file == FLYOUT_FILE then text = text:gsub("local ART = %b{}", "", 1) end
  for _, name in ipairs(FLYOUT_ATLASES) do
    if text:find(name, 1, true) then return name end
  end
  return nil
end

-- Whole words banned in FLYOUT_FILE's code (comments removed), in strings too: attributes and their
-- snippets, secure handlers and state drivers, bindings, hooks, stick and key input, reparenting, and
-- mixins. A leading or trailing [%w_]* also matches longer names, such as SetAttributeNoHandler,
-- SecureHandlerExecute, SetOverrideBindingClick or any name ending in Mixin.
local FLYOUT_BANNED = {
  "%f[%w_][%w_]*Attribute[%w_]*", "%f[%w_]Secure[%w_]*", "%f[%w_]SetFrameRef%f[^%w_]",
  "%f[%w_]Execute%f[^%w_]", "%f[%w_]WrapScript%f[^%w_]", "%f[%w_][%w_]*StateDriver[%w_]*",
  "%f[%w_][%w_]*Binding[%w_]*", "%f[%w_]hooksecurefunc%f[^%w_]", "%f[%w_]HookScript%f[^%w_]",
  "%f[%w_]EnableGamePad[%w_]*", "%f[%w_]EnableKeyboard%f[^%w_]", "%f[%w_]RegisterForClicks%f[^%w_]",
  "%f[%w_]SetParent%f[^%w_]", "%f[%w_][%w_]*Mixins?%f[^%w_]", "%f[%w_]GamepadMode%f[^%w_]",
}
local FLYOUT_TEMPLATE = "CooldownFrameTemplate"

--- The first thing in `text` (FLYOUT_FILE's contents) that spec 023 doesn't allow, or nil: a
--  FLYOUT_BANNED word, any name containing Template except FLYOUT_TEMPLATE, a CreateFrame call that
--  isn't one of the two allowed kinds, another use of CreateFrame (its local line is allowed), or a
--  CreateTexture or CreateMaskTexture call with a template. It only checks text, so these get past
--  it and need review:
--  * A name that's built at runtime.
--  * Code that StripComments hides: after a "--" inside a string, after a block comment on the same
--    line, or after a carriage return in a comment.
--  * CreateTexture or CreateMaskTexture called in another form: with a space before the parenthesis,
--    as f.CreateTexture(f, ...) or f["CreateTexture"](...), or through pcall(f.CreateTexture, ...).
--  * A template passed to CreateFontString, CreateLine or CreateAnimationGroup, if its name doesn't
--    contain Template.
--  * RegisterUnitWatch, which isn't in FLYOUT_BANNED.
--  * For FlyoutAtlasUse above: an art name with different capitals.
local function FlyoutFileUse(text)
  local code = StripComments(text)
  for _, pattern in ipairs(FLYOUT_BANNED) do
    local found = code:match(pattern)
    if found then return found end
  end
  for name in code:gmatch("%f[%w_][%w_]*Template[%w_]*") do
    if name ~= FLYOUT_TEMPLATE then return name end
  end
  code = code:gsub("local CreateFrame, UIParent = CreateFrame, UIParent\n", "", 1)
  code = code:gsub("CreateFrame(%b())", function(args)
    if args:match('^%("Frame", nil, [%w_%.]+%)$') then return "" end
    if args:match('^%("Cooldown", nil, [%w_%.]+, "' .. FLYOUT_TEMPLATE .. '"%)$') then return "" end
    return nil
  end)
  local use = code:match("%f[%w_]CreateFrame[^\n]*")
  if use then return use end
  for name, args in code:gmatch("(Create%a*Texture)(%b())") do
    local third = args:sub(2, -2):match("^[^,]*,[^,]*,%s*([^,]*)")
    if third and third ~= "nil" then return name .. args end
  end
  return nil
end

-- Spec 023 T6: how FLYOUT_FILE places its root. Its only UIParent lines in code, each used once.
local ROOT_LINES = {
  "local CreateFrame, UIParent = CreateFrame, UIParent",
  '  local left, bottom, width, height = PlainValues(UIParent:GetRect())',
  "  local parentScale = PlainValues(UIParent:GetEffectiveScale())",
  '  root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)',
}
-- Used twice: when the root is built, and to center it.
local ROOT_CENTER = '  root:SetPoint("CENTER", UIParent, "CENTER", 0, 0)'
local ROOT_METHODS = { Hide = true, EnableMouse = true, SetSize = true, SetPoint = true, ClearAllPoints = true,
  CreateTexture = true, SetScript = true, IsVisible = true, GetSize = true, GetEffectiveScale = true }

--- The first thing in `text` (FLYOUT_FILE's contents) that could anchor or move its root in a way spec
--  023 doesn't allow, or nil: a ROOT_LINES line missing or used twice, ROOT_CENTER not used exactly
--  twice, another use of UIParent, a root:SetPoint that isn't one of those lines, a method of `root`
--  that isn't in ROOT_METHODS, or any other . or [ use of it, including a root in parentheses (whatever
--  follows them). Names starting with SetClamp, SetMovable,
--  StartMoving, SetScale, SetFrameStrata, SetToplevel, SetIgnoreParent or SetUserPlaced are banned
--  everywhere. So are the ring frame's methods and anchoring to it. It only checks text, so a root or
--  ring frame under another name, names built at runtime, and code StripComments hides get past it.
local function FlyoutRootUse(text)
  local code = "\n" .. StripComments(text) .. "\n"
  code = code:gsub("[ \t]+\n", "\n")
  local function Remove(line, times)
    for _ = 1, times do
      local at, stop = code:find("\n" .. line .. "\n", 1, true)
      if not at then return line end
      code = code:sub(1, at) .. code:sub(stop)
    end
    return nil
  end
  for _, line in ipairs(ROOT_LINES) do
    if Remove(line, 1) then return "missing: " .. line end
  end
  if Remove(ROOT_CENTER, 2) then return "missing: " .. ROOT_CENTER end
  local use = code:match("[^\n]*%f[%w_]UIParent%f[^%w_][^\n]*")
    or code:match("[^\n]*%f[%w_]root%s*[:%.]%s*SetPoint[^\n]*")
    or code:match("%f[%w_]root%s*%.[^\n]*") or code:match("%f[%w_]root%s*%[[^\n]*")
    or code:match("%f[%w_]root[%s%)]*%)%s*[:%.%[][^\n]*")
  if use then return use end
  for name in code:gmatch("%f[%w_]root%s*:%s*([%w_]+)") do
    if not ROOT_METHODS[name] then return "root:" .. name end
  end
  for _, name in ipairs({ "SetClamp", "SetMovable", "StartMoving", "SetScale", "SetFrameStrata", "SetToplevel",
    "SetIgnoreParent", "SetUserPlaced" }) do
    if code:find("%f[%w_]" .. name) then return name end
  end
  return code:match("ring%.frame%s*[%.:%[][^\n]*") or code:match("SetPoint%([^\n]*ring%.frame[^\n]*")
    or code:match("SetAllPoints%([^\n]*ring%.frame[^\n]*")
end

-- Spec 023 T6: the shared tooltip.
local TOOLTIP = "GameTooltip"
local TOOLTIP_FILE = "RingFlyoutTooltip.lua"
local TOOLTIP_ANCHOR = "GameTooltip_SetDefaultAnchor"
-- Rings.lua's check of a frame's type, which only compares a string.
local TOOLTIP_TYPE_CHECK = 'frame:GetObjectType() == "GameTooltip"'

--- The first name in `file`'s code (comments removed) that reaches the shared tooltip, or nil: any
--  whole identifier that starts with TOOLTIP, in strings too. TOOLTIP_FILE may use TOOLTIP and
--  TOOLTIP_ANCHOR (TooltipFileUse checks how). Rings.lua may use TOOLTIP_TYPE_CHECK, once. It only
--  checks text, so a name built at runtime (_G["Game" .. "Tooltip"]) and code StripComments hides get
--  past it and need review.
local function TooltipUse(file, text)
  local code = StripComments(text)
  if file == "Rings.lua" then
    local at, stop = code:find(TOOLTIP_TYPE_CHECK, 1, true)
    if at then code = code:sub(1, at - 1) .. code:sub(stop + 1) end
  end
  for name in code:gmatch("%f[%w_]" .. TOOLTIP .. "[%w_]*") do
    if file ~= TOOLTIP_FILE or (name ~= TOOLTIP and name ~= TOOLTIP_ANCHOR) then return name end
  end
  return nil
end

-- Every string TOOLTIP_FILE may use, which limits the tooltip methods it can name.
local TOOLTIP_STRINGS = { GetOwner = true, SetText = true, Show = true, Hide = true, SetItemByID = true,
  SetSpellByID = true, SetMountBySpellID = true, SetToyByItemID = true, SetCompanionPet = true,
  table = true, string = true, [""] = true }
-- The only lines that may name the tooltip, each used once.
local TOOLTIP_LINES = { "  return GameTooltip[name](GameTooltip, ...)",
  "  GameTooltip_SetDefaultAnchor(GameTooltip, root)" }
local TOOLTIP_BANNED = { "hooksecurefunc", "HookScript", "SetScript", "GetScript", "rawset", "setmetatable",
  "getmetatable", "CreateFrame", "TooltipDataProcessor", "UberTooltips", "GetCVar", "_G", "getfenv", "setfenv",
  "loadstring", "RunScript", "tinsert", "wipe" }

--- The first thing in `text` (TOOLTIP_FILE's contents) that spec 023 doesn't allow, or nil: a
--  TOOLTIP_BANNED word, a TOOLTIP_LINES line missing or used twice, another use of the tooltip, a
--  string that isn't in TOOLTIP_STRINGS or is joined or written another way, a method call with a
--  colon, or a write to any field except adding the module to ns and defining its functions. Control
--  characters and block comments, which could hide code, are refused. It only checks text, so these
--  get past it and need review: a table changed by a function that isn't in TOOLTIP_BANNED, and a
--  method name built at runtime (string.char(...) passed to CallTooltip).
local function TooltipFileUse(text)
  if text:find("[%z\1-\9\11-\31\127]") then return "control character" end
  if text:find("%-%-%[=*%[") then return "block comment" end
  local code = "\n" .. StripComments(text) .. "\n"
  for _, word in ipairs(TOOLTIP_BANNED) do
    if code:find("%f[%w_]" .. word .. "%f[^%w_]") then return word end
  end
  for _, line in ipairs(TOOLTIP_LINES) do
    local at, stop = code:find("\n" .. line .. "\n", 1, true)
    if not at then return "missing: " .. line end
    code = code:sub(1, at) .. code:sub(stop)
  end
  local use = code:match("%f[%w_]" .. TOOLTIP .. "[^\n]*")
  if use then return use end
  if code:find("'", 1, true) or code:find("\\", 1, true) or code:find("%[=*%[") then return "another kind of string" end
  for value in code:gmatch('"([^"\n]*)"') do
    if not TOOLTIP_STRINGS[value] then return value end
  end
  code = code:gsub("%.%.%.", "args")
  if code:find("..", 1, true) then return "joined strings" end
  code = code:gsub('"[^"\n]*"', '""')
  local call = code:match("[%w_%)%]]%s*:%s*[%a_][^\n]*")
  if call then return call end
  code = code:gsub("\nns%.RingFlyoutTooltip = RingFlyoutTooltip\n", "\n", 1)
  code = code:gsub("\nfunction RingFlyoutTooltip%.%a+%(root,? ?%a*%)\n", "\n")
  -- Assignments to several targets: on one line, or on any number of lines with the spaces and
  -- newlines around each comma removed first.
  local joined = code:gsub("%s*,%s*", ",")
  return code:match("%.%s*[%w_]+%s*=%f[^=][^\n]*") or code:match("%]%s*=%f[^=][^\n]*")
    or code:match("[%.%]][ %w_]*,[^\n{}()]*=%f[^=][^\n]*")
    or joined:match("[%.%]]%s*[%w_]*,[%w_%.%[%],]*%s*=%f[^=][^\n]*") or code:match("function%s+[%w_]+%s*[%.:][^\n]*")
end

-- BAR_READER is checked twice, and it must pass both:
--  * BarReaderChange compares all its code with READER_COPY, the reviewed copy. A line added, removed,
--    moved or changed anywhere is flagged, so no line can become part of a longer statement, and no
--    name it uses (matches, unit, Field, ns and so on) can be redefined.
--  * BarReaderUse looks for what spec 023 doesn't allow, so an edit made to both the file and the copy
--    is still checked. It's a check of words and single statements, and its limits are listed there.
-- To change the code on purpose: review it against spec 023, then change READER_COPY to match.

-- BAR_READER's code as reviewed, without comments or blank lines.
local READER_COPY = [=[
local _, ns = ...
local type, pcall, ipairs = type, pcall, ipairs
local RingFlyoutButton = {}
ns.RingFlyoutButton = RingFlyoutButton
local ANCHORS = { "TopCenteredAnchor", "LeftCenteredAnchor", "RightCenteredAnchor", "BottomCenteredAnchor" }
local SIDES = { "Left", "Right" }
local BUTTONS = { "ActionButton1", "ActionButton2", "ActionButton3", "ActionButton4" }
local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end
local function ReadKey(owner, key) return owner[key] end
local function Field(owner, key)
  if IsSecret(owner) or type(owner) ~= "table" then return nil end
  local ok, value = pcall(ReadKey, owner, key)
  if not ok or IsSecret(value) then return nil end
  return value
end
local function Call(owner, key)
  local method = Field(owner, key)
  if type(method) ~= "function" then return nil end
  local ok, first, second = pcall(method, owner)
  if not ok or IsSecret(first) or IsSecret(second) then return nil end
  return first, second
end
local function Place(button)
  local layout = ns.RingFlyoutLayout
  local x, y = Call(button, "GetCenter")
  local scale = Call(button, "GetEffectiveScale")
  if not (layout.IsNumber(x) and layout.IsNumber(y) and layout.IsPositive(scale)) then return nil end
  local shape = Field(button, "activeButtonShape") == "Square" and "square" or "circular"
  return { x = x, y = y, scale = scale, shape = shape }
end
local function Match(button, ringID, active)
  if Call(button, "IsVisible") ~= true then return nil end
  if not ns.RingBarActions.HoldsRing(Field(button, "action"), ringID) then return nil end
  return { pushed = Call(button, "GetButtonState") == "PUSHED", active = active, place = Place(button) }
end
function RingFlyoutButton.Find(ringID)
  local unit = Field(GamepadMainActionBarFrame, "PageUnit")
  local activeBar = Field(unit, "activeBar")
  local matches = {}
  for _, anchorKey in ipairs(ANCHORS) do
    local bar = Field(Field(unit, anchorKey), "Bar")
    local active = bar ~= nil and bar == activeBar
    for _, sideKey in ipairs(SIDES) do
      local side = Field(bar, sideKey)
      for _, buttonKey in ipairs(BUTTONS) do
        matches[#matches + 1] = Match(Field(side, buttonKey), ringID, active)
      end
    end
  end
  local chosen = ns.RingFlyoutLayout.Choose(matches)
  return chosen and chosen.place or nil
end
]=]

--- `text` (BAR_READER's contents) without its comments, or nil and why its comments can't be removed
--  safely. Lua ends a "--" comment at a carriage return but StripComments doesn't, so code could hide
--  after one: every control character but a newline is refused (tabs too). So are block comments.
local function ReaderCode(text)
  if text:find("[^\n%C]") then return nil, "control character" end
  if text:find("--[", 1, true) then return nil, "block comment" end
  return StripComments(text)
end

--- The first difference between the code in `text` (BAR_READER's contents) and READER_COPY, with the
--  expected and found lines, or nil. Only comments, blank lines and spaces at the end of a line may
--  differ. Indentation and line breaks must match. It looks at this file only, not at what other files
--  do to ns or the modules this one calls.
local function BarReaderChange(text)
  local code, bad = ReaderCode(text)
  if not code then return bad end
  local function Lines(from)
    local lines = {}
    for line in from:gmatch("[^\n]+") do
      line = line:gsub(" +$", "")
      if line ~= "" then lines[#lines + 1] = line end
    end
    return lines
  end
  local expected, found = Lines(READER_COPY), Lines(code)
  for i = 1, math.max(#expected, #found) do
    if expected[i] ~= found[i] then
      return ("expected: %s\nfound: %s"):format(expected[i] or "(end of file)", found[i] or "(end of file)")
    end
  end
  return nil
end

-- What BarReaderUse allows, word by word (comments don't count). Anything not listed is
-- flagged, so every other method, mixin method (such as GetActiveBar), hook, script, anchor, parent,
-- alpha, show, hide, attribute, state, binding or metatable call is banned without being named. A new
-- name in that file has to be added here on purpose.
local function WordSet(text)
  local set = {}
  for word in text:gmatch("%S+") do set[word] = true end
  return set
end
local READER = {
  -- String contents, the only way to name a field or method of a frame: the four allowed methods, the
  -- fields the spec allows, Lua type names, and the shape and state values.
  strings = WordSet([[IsVisible GetButtonState GetCenter GetEffectiveScale
    PageUnit TopCenteredAnchor LeftCenteredAnchor RightCenteredAnchor BottomCenteredAnchor Bar Left Right
    ActionButton1 ActionButton2 ActionButton3 ActionButton4 activeBar action activeButtonShape
    PUSHED Square square circular function table]]),
  -- Identifiers: keywords, the Lua and client functions it uses, Sofabound's modules and functions,
  -- and its own names. RingFlyoutButton isn't here, so only READER_TOP_LINES can use that name.
  -- matches isn't either, so only READER_LINES can: it can't be redefined or kept under another name.
  names = WordSet([[local function return if then end for in do and or not nil true
    type pcall ipairs issecretvalue GamepadMainActionBarFrame
    ns RingFlyoutLayout RingBarActions HoldsRing Choose IsNumber IsPositive Find
    ANCHORS SIDES BUTTONS IsSecret ReadKey Field Call Place Match _ value check owner key ok method first
    second button layout x y scale shape ringID active pushed place unit activeBar anchorKey bar
    sideKey side buttonKey chosen]]),
  -- Names that may come right before a "(".
  calls = WordSet([[type pcall ipairs check IsSecret ReadKey Field Call Place Match HoldsRing Choose
    IsNumber IsPositive Find]]),
  -- Keywords that may come before a "(" or a table without making it a call.
  keywords = WordSet("return if then for in do and or not"),
  -- Keys of the plain tables it makes.
  keys = WordSet("x y scale shape pushed active place"),
  -- Names that can hold a Blizzard frame, and Field, which can return one. Outside a call's
  -- arguments, they can't be in a `return` or a table. This follows names, not values, so it misses a
  -- frame under another name (`local x = button return x`, or `local x = Field(button, "Bar")` and
  -- then `{ x = x }`), what a call returns, a frame passed to any listed function (HoldsRing, say),
  -- and Field's `value`, which has to be returned. The runtime tests check that Find's result, the
  -- module and the file's locals hold no frame.
  frames = WordSet("owner unit bar side button activeBar Field " .. BAR_FRAME),
}
-- The only lines that may use "[...]" (the guarded field read and the write to the list of matches),
-- `matches`, or the bar frame's name. Each must be there exactly once, indentation included.
-- BarReaderUse skips these lines, and it matches only each line's text, not what's around it or what
-- its other names mean. So it misses a line that's moved, one that's part of a longer statement
-- (`unit.x,` above the write makes it write to unit too), and a redefined name the line uses (Field,
-- say). BarReaderChange catches all of those.
local READER_LINES = {
  "local function ReadKey(owner, key) return owner[key] end",
  "  local matches = {}",
  "        matches[#matches + 1] = Match(Field(side, buttonKey), ringID, active)",
  "  local chosen = ns.RingFlyoutLayout.Choose(matches)",
  "  local unit = Field(GamepadMainActionBarFrame, \"PageUnit\")",
}

-- The only lines that may define `ns` or use the name RingFlyoutButton. Each must be there exactly
-- once, unindented and outside every block. As with READER_LINES, BarReaderUse doesn't check that a
-- line is a whole statement (`ns.x,` above the export makes it write to ns.x too), but BarReaderChange
-- does. Together, the two checks leave two writes to an existing table: the export, and the one to
-- the list of matches. Each line becomes "@" (a character the code can't hold) before the other checks,
-- so its position can be checked. Find's line becomes "@function", so its `end` still has an opening.
local READER_TOP_LINES = {
  "local _, ns = ...",
  "local RingFlyoutButton = {}",
  "ns.RingFlyoutButton = RingFlyoutButton",
  "function RingFlyoutButton.Find(ringID)",
}

-- Splits Lua code (no comments) into tokens: { kind = "string"/"name"/"number"/"symbol", text }. nil
-- and the bad text for a string with "'" or an escape, a long string, or anything else unexpected.
local function Tokens(code)
  local list, pos = {}, 1
  local kinds = { { "string", '^"([^"\\\n]*)"()' }, { "name", "^([%a_][%w_]*)()" }, { "number", "^(%d+)()" },
    { "symbol", "^(%.%.%.)()" }, { "symbol", "^([=~<>]=)()" }, { "symbol", "^([@=<>#%+%-%*/%%%(%){}%[%],%.])()" } }
  while true do
    pos = code:find("%S", pos)
    if not pos then return list end
    local after
    for _, kind in ipairs(kinds) do
      local text, stop = code:match(kind[2], pos)
      if text then
        list[#list + 1], after = { kind = kind[1], text = text }, stop
        break
      end
    end
    if not after then return nil, code:sub(pos, pos + 10) end
    pos = after
  end
end

-- Flags a `function` that isn't `local function Name(` or Find's pinned line ("@function"):
-- `function button.Show(` would be a write, and an anonymous function could keep a frame.
local function ReaderFunctionUse(tokens, i)
  local function Text(at) return tokens[at] and tokens[at].text end
  if Text(i - 1) == "local" and Text(i + 1) ~= "(" and Text(i + 2) == "(" then return nil end
  if Text(i - 1) == "@" then return nil end
  return "function " .. tostring(Text(i + 1))
end

-- Flags an "=" that isn't `local a, b = ...` or an allowed key of a new table. That bans every write
-- to a field (by any alias), a global or an existing local whose "=" isn't in a pinned line. Pinned
-- lines are skipped, so it misses a write target added just above one. BarReaderChange catches that.
local function ReaderAssignUse(tokens, i, inTable)
  local function Text(at) return tokens[at] and tokens[at].text end
  if inTable then
    if READER.keys[Text(i - 1)] and (Text(i - 2) == "{" or Text(i - 2) == ",") then return nil end
    return tostring(Text(i - 1)) .. " ="
  end
  local at = i - 1
  while tokens[at] and tokens[at].kind == "name" and Text(at - 1) == "," do at = at - 2 end
  if tokens[at] and tokens[at].kind == "name" and Text(at - 1) == "local" then return nil end
  return tostring(Text(i - 1)) .. " ="
end

-- Flags a call (the token at `i` opens one when it's "(", a table or a string after a value) whose
-- target isn't a listed name, and pcall of anything but ReadKey or method.
local function ReaderCallUse(tokens, i)
  local before, text = tokens[i - 1], tokens[i].text
  if not before or before.kind == "number" then return nil end
  local isValue = before.kind == "string" or before.text == ")" or before.text == "}"
    or (before.kind == "name" and not READER.keywords[before.text])
  if not isValue then return nil end
  if before.kind ~= "name" or tokens[i].kind == "string" or text == "{" then return before.text .. " " .. text end
  if before.text == "function" or READER.calls[before.text] then
    local first = tokens[i + 1] and tokens[i + 1].text
    if before.text == "pcall" and first ~= "ReadKey" and first ~= "method" then return "pcall(" .. tostring(first) end
    return nil
  end
  return before.text .. "("
end

--- The first thing `text` (BAR_READER's contents) does that this check can tell spec 023 doesn't
--  allow, or nil. It doesn't check that a pinned line is a whole statement or what its other names
--  mean (see READER_LINES), so the file must also pass BarReaderChange. Pass `fragment` true for a
--  piece of code, which doesn't need to hold the pinned lines (READER_LINES and READER_TOP_LINES). It
--  flags:
--  * a pinned line that's missing or there twice, and a READER_TOP_LINES line inside a block;
--  * `ns`, unless a field is read from it (`ns.Name`). So it can't be redefined as a local, parameter,
--    loop variable or function, or kept under another name. RingFlyoutButton can't be used at all;
--  * `matches` outside READER_LINES, so it can't be redefined or kept under another name either;
--  * control characters but newlines, block comments, and any string form but a plain "..." (so code
--    can't be hidden, and a name can't be built or hidden);
--  * any string or identifier that isn't listed in READER;
--  * any symbol Tokens doesn't know (":" method calls, ".." joins and ";" included) and any "[" or
--    "]", outside READER_LINES;
--  * the bar frame's name outside READER_LINES, so no alias of it can be kept;
--  * functions, assignments and calls the three helpers above don't allow;
--  * a frame name in a `return` or a table, unless it's an argument of a call.
local function BarReaderUse(text, fragment)
  local code, refused = ReaderCode(text)
  if not code then return refused end
  code = "\n" .. code .. "\n"
  for _, line in ipairs(READER_LINES) do
    local at, stop = code:find("\n" .. line .. "\n", 1, true)
    if at then
      code = code:sub(1, at) .. code:sub(stop)
    elseif not fragment then
      return "missing line: " .. line
    end
  end
  if code:find("@", 1, true) then return "@" end
  for _, line in ipairs(READER_TOP_LINES) do
    local at, stop = code:find("\n" .. line .. "\n", 1, true)
    if at then
      code = code:sub(1, at) .. (line:find("^function") and "@function" or "@") .. code:sub(stop)
    elseif not fragment then
      return "missing line: " .. line
    end
  end
  local tokens, bad = Tokens(code)
  if not tokens then return bad end
  local open, inReturn = {}, false -- open: the "{", "call" and "(" still open
  local depth = 0 -- how many blocks are open; a `for` is counted by its `do`
  for i, token in ipairs(tokens) do
    local kind, word = token.kind, token.text
    if kind == "string" and not READER.strings[word] then return word end
    if kind == "name" and not READER.names[word] then return word end
    if kind == "name" and word == BAR_FRAME then return word end
    if kind == "name" and word == "ns" and not (tokens[i + 1] and tokens[i + 1].text == ".") then return "ns" end
    if word == "@" and (depth > 0 or #open > 0) then return "a top-level line in a block" end
    if kind == "name" and (word == "function" or word == "if" or word == "do") then depth = depth + 1 end
    if kind == "name" and word == "end" then depth = depth - 1 end
    local found
    if kind == "string" or word == "(" or word == "{" then found = ReaderCallUse(tokens, i) end
    if kind == "symbol" and (word == "[" or word == "]") then found = word end
    if kind == "symbol" and word == "=" then found = ReaderAssignUse(tokens, i, open[#open] == "{") end
    if kind == "name" and word == "function" then found = ReaderFunctionUse(tokens, i) end
    if found then return found end
    if kind == "name" and word == "return" then inReturn = true end
    if kind == "name" and word == "end" then inReturn = false end
    if kind == "symbol" and word == "{" then
      open[#open + 1] = "{"
    elseif kind == "symbol" and word == "(" then
      open[#open + 1] = READER.calls[tokens[i - 1] and tokens[i - 1].text] and "call" or "("
    elseif kind == "symbol" and (word == ")" or word == "}") then
      open[#open] = nil
    elseif kind == "name" and READER.frames[word] then
      local exposed = inReturn
      for _, opener in ipairs(open) do
        if opener == "{" then exposed = true elseif opener == "call" then exposed = false end
      end
      if exposed then return "exposes " .. word end
    end
  end
  return nil
end

describe("Blizzard bar and flyout static checks (spec 023 T2: AC17)", function()
  local function AllFiles()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(wow.TocFiles()) do all[#all + 1] = file end
    return all
  end

  it("only RingFlyoutButton.lua names Blizzard's gamepad action bar frame, comments and TOC included", function()
    for _, file in ipairs(AllFiles()) do
      local found = BarFrameUse(file, Read(file))
      assert.is_nil(found, file .. " names " .. tostring(found))
    end
    assert.truthy(Read(BAR_READER):find(BAR_FRAME, 1, true))
  end)

  it("the bar frame check flags the name everywhere else, and longer names there too", function()
    for _, bad in ipairs({ "local f = " .. BAR_FRAME, "_G." .. BAR_FRAME .. ".PageUnit", "-- see " .. BAR_FRAME,
      '_G["' .. BAR_FRAME .. '"]', "UIParent." .. BAR_FRAME .. ":Hide()" }) do
      assert.equal(BAR_FRAME, BarFrameUse("RingFlyout.lua", bad), bad)
      assert.equal(BAR_FRAME, BarFrameUse("Sofabound.toc", bad), bad)
      assert.is_nil(BarFrameUse(BAR_READER, bad), bad) -- what it does there is BarReaderUse's job
    end
    assert.equal(BAR_FRAME .. "PageUnit", BarFrameUse("Core.lua", BAR_FRAME .. "PageUnit:Hide()"))
    assert.equal(BAR_FRAME .. "PageUnit", BarFrameUse(BAR_READER, "Field(" .. BAR_FRAME .. "PageUnit, k)"))
    assert.equal(BAR_FRAME .. "Mixin", BarFrameUse(BAR_READER, BAR_FRAME .. "Mixin"))
    assert.is_nil(BarFrameUse("Core.lua", "-- Blizzard_GamepadActionBars/MainActionBarFrame.xml:3"))
    assert.is_nil(BarFrameUse("Core.lua", "local My" .. BAR_FRAME .. " = 1"))
  end)

  it("no file names Blizzard's flyouts or their mixins", function()
    for _, file in ipairs(AllFiles()) do
      local found = FlyoutUse(Read(file))
      assert.is_nil(found, file .. " names " .. tostring(found))
    end
  end)

  it("the flyout check flags Blizzard's names and allows ours, the API lookups and cited paths", function()
    for _, name in ipairs({ "GamepadSpellFlyout", "SpellFlyout", "SpellFlyoutPopupButtonTemplate",
      "SpellFlyout_EscapePressed", "GamepadFlyoutTemplate", "GamepadFlyoutMixin", "GamepadSpellFlyoutMixin",
      "FlyoutPopupMixin", "GamepadPetSpellFlyoutMixin", "EquipmentFlyoutMixin" }) do
      for _, bad in ipairs({ name .. ":Hide()", "local f = _G." .. name, '_G["' .. name .. '"]', "-- uses " .. name,
        "x = " .. name .. ".lua" }) do
        assert.equal(name, FlyoutUse(bad), bad)
      end
    end
    for _, good in ipairs({ "ns.RingFlyout = {}", "RingFlyoutButton.Find(id)", "ns.RingFlyoutLayout",
      "local getInfo = GetFlyoutInfo", 'Member(C_Flyout, "GetFlyoutInfo")', "local function FlyoutName(flyoutID)",
      "-- Shared/SpellFlyout.lua, Blizzard_ActionBar/Shared/SpellFlyout.xml", "display.flyout.root",
      "MySpellFlyout", "FlyoutMixinX", '"gamepad-flyout-circular-base"', "-- a flyout" }) do
      assert.is_nil(FlyoutUse(good), good)
    end
  end)

  it("the flyout's art names appear only in RingFlyout.lua's ART table (T5)", function()
    for _, file in ipairs(AllFiles()) do
      local found = FlyoutAtlasUse(file, Read(file))
      assert.is_nil(found, file .. " names " .. tostring(found))
    end
    local art = Read(FLYOUT_FILE):match("local ART = (%b{})")
    assert.is_truthy(art, FLYOUT_FILE .. " has no ART table")
    -- Both shapes' five atlases and the two shared ones, and no others.
    local names = {}
    for name in art:gmatch('"([^"]+)"') do names[#names + 1] = name end
    table.sort(names)
    local expected = { "gamepad-flyout-selection-indicator", "gamepad-largecursor" }
    for _, shape in ipairs({ "circular", "square" }) do
      for _, part in ipairs({ "base", "slot-backdrop", "slot-normal", "slot-over-border", "slot-mask" }) do
        expected[#expected + 1] = "gamepad-flyout-" .. shape .. "-" .. part
      end
    end
    table.sort(expected)
    assert.same(expected, names)
  end)

  it("the art name check flags other files, other tables and comments", function()
    local art = 'local ART = {\n  a = "gamepad-flyout-x", b = { "gamepad-largecursor" },\n}\n'
    assert.is_nil(FlyoutAtlasUse(FLYOUT_FILE, art))
    assert.is_nil(FlyoutAtlasUse("Core.lua", "-- the flyout, RingFlyout, gamepad, a large cursor"))
    for _, name in ipairs(FLYOUT_ATLASES) do
      for _, bad in ipairs({ 'x:SetAtlas("' .. name .. '-y")', "-- draws " .. name,
        "local T = { '" .. name .. "' }" }) do
        assert.equal(name, FlyoutAtlasUse(FLYOUT_FILE, art .. bad), bad)
        assert.equal(name, FlyoutAtlasUse("RingDisplay.lua", bad), bad)
        assert.equal(name, FlyoutAtlasUse("Sofabound.toc", bad), bad)
      end
    end
    assert.equal("gamepad-flyout", FlyoutAtlasUse("RingDisplay.lua", art))
    assert.equal("gamepad-flyout", FlyoutAtlasUse(FLYOUT_FILE, art .. art)) -- only one ART table
  end)

  it("RingFlyout.lua uses no templates but the cooldown's, and no attributes, secure code or bindings (T5)",
    function()
    local text = Read(FLYOUT_FILE)
    assert.is_nil(FlyoutFileUse(text))
    local _, frames = StripComments(text):gsub("CreateFrame%(", "")
    assert.equal(5, frames) -- icon, cooldown, count frame, arrow, root
  end)

  it("the RingFlyout.lua check flags what it should and allows what the file needs", function()
    for _, bad in ipairs({ 'f:SetAttribute("a", 1)', 'f:GetAttribute("a")', "f:SetAttributeNoHandler(a)",
      'f["SetAttribute"](f)', "SecureHandlerExecute(f, s)", "SecureHandlerWrapScript(f)", "f:SetFrameRef(a, b)",
      "f:Execute(s)", "f:WrapScript(a)", "RegisterStateDriver(f)", "UnregisterStateDriver(f)",
      "SetOverrideBindingClick(f)", "SetBinding(k)", "ClearOverrideBindings(f)", "hooksecurefunc(a, b)",
      'f:HookScript("OnShow", g)', "f:EnableGamePadStick(true)", "f:EnableGamePadButton(true)",
      "f:EnableKeyboard(true)", 'f:RegisterForClicks("AnyUp")', "f:SetParent(g)", "Mixin(f, g)",
      "CreateFromMixins(g)", "ActionButtonMixin.OnLoad(f)", "GamepadMode.X()",
      'CreateFrame("Frame", nil, p, "SecureFrameTemplate")', 'CreateFrame("Button", nil, p, "ActionButtonTemplate")',
      'local t = "SmallActionButtonTemplate"', "local t = 'CooldownFrameTemplate2'", 'CreateFrame("Button", nil, p)',
      'CreateFrame("Frame", "SofaboundX", p)', 'CreateFrame("Frame", nil, p, name)', 'CreateFrame("Frame")',
      'CreateFrame("Cooldown", nil, p)', "local make = CreateFrame", "pcall(CreateFrame, a)",
      'CreateFrame("Frame", nil, p, "CooldownFrameTemplate")', 'f:CreateTexture(nil, "ARTWORK", "X")',
      'f:CreateTexture(nil, "ARTWORK", name, 1)', 'f:CreateMaskTexture(nil, "ARTWORK", "X")',
      "local CreateFrame, UIParent = CreateFrame, UIParent\nlocal CreateFrame, UIParent = CreateFrame, UIParent\n",
    }) do
      assert.is_truthy(FlyoutFileUse(bad), bad)
    end
    for _, good in ipairs({ "-- never SetAttribute, SecureHandlerExecute, SetBinding or ActionButtonTemplate",
      "local CreateFrame, UIParent = CreateFrame, UIParent\n", 'local f = CreateFrame("Frame", nil, ring.frame)',
      'CreateFrame("Cooldown", nil, entry, "CooldownFrameTemplate")', 'f:CreateTexture(nil, "BACKGROUND", nil, 1)',
      'f:CreateTexture(nil, "OVERLAY")', "f:CreateMaskTexture()", 'f:SetScript("OnShow", g)', "f:EnableMouse(false)",
      'f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")', "RingDisplay.IsSecret(icon)",
    }) do
      assert.is_nil(FlyoutFileUse(good), good)
    end
  end)

  it("RingFlyout.lua anchors its root only to UIParent, and changes nothing else about where it is (T6)", function()
    local found = FlyoutRootUse(Read(FLYOUT_FILE))
    assert.is_nil(found, FLYOUT_FILE .. ": " .. tostring(found))
  end)

  it("the root check needs each line unchanged, and flags other anchors, moves and changes", function()
    local text = Read(FLYOUT_FILE)
    local lines = { ROOT_CENTER }
    for _, line in ipairs(ROOT_LINES) do lines[#lines + 1] = line end
    for _, line in ipairs(lines) do
      local at, stop = text:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      assert.equal("missing: " .. line, FlyoutRootUse(text:sub(1, at) .. text:sub(stop)))
      assert.is_truthy(FlyoutRootUse(text .. "\n" .. line .. "\n"), "another: " .. line)
    end
    for _, bad in ipairs({ 'root:SetPoint("CENTER", button, "CENTER", 0, 0)', 'root:SetPoint("CENTER")',
      "flyout.root:SetPoint(a)", "root.SetPoint(root, a)", "pcall(root.SetPoint, root, a)", "root : SetPoint(a)",
      '(root):SetPoint("CENTER", button)', '(flyout.root):SetPoint("CENTER", button)', "(root).SetPoint(root, a)",
      '(root)["SetPoint"](root, a)', "((root)):SetPoint(a)", "( root ) : SetPoint(a)", "(root)\n:SetPoint(a)",
      "(root):SetAlpha(0)",
      "root:SetAllPoints(button)", "flyout.root:SetAllPoints()", 'root["SetPoint"](root, a)', "root:SetParent(a)",
      "root:SetAlpha(0)", "root:AdjustPointsOffset(1, 1)", "root:SetFrameLevel(1)", "f:SetFrameStrata(a)",
      "f:SetScale(1)", "f:SetClampedToScreen(true)", "f:SetClampRectInsets(1)", "f:SetMovable(true)",
      "f:StartMoving()", "f:SetToplevel(true)", "f:SetIgnoreParentScale(true)", "f:SetUserPlaced(true)",
      "local parent = UIParent", 'entry:SetPoint("CENTER", UIParent)', "UIParent:SetScale(1)",
      "ring.frame:SetPoint(a)", "ring.frame:ClearAllPoints()", "ring.frame.SetPoint(a)", "ring.frame[a] = 1",
      'f:SetPoint("CENTER", ring.frame, "CENTER")', "f:SetAllPoints(ring.frame)",
    }) do
      assert.is_truthy(FlyoutRootUse(text .. "\n" .. bad .. "\n"), bad)
    end
    for _, good in ipairs({ "-- root:SetAlpha(0) or UIParent", 'entry:SetPoint("CENTER", root, "CENTER", x, y)',
      "root:ClearAllPoints()", "flyout.root:IsVisible()", 'CreateFrame("Frame", nil, ring.frame)',
      "local root = ring.display.flyout.root", "arrow:SetFrameLevel(1)",
    }) do
      local found = FlyoutRootUse(text .. "\n" .. good .. "\n")
      assert.is_nil(found, good .. " -> " .. tostring(found))
    end
  end)

  it("only RingFlyoutTooltip.lua uses the shared tooltip, apart from Rings.lua's one type check (T6)", function()
    for _, file in ipairs(AllFiles()) do
      local found = TooltipUse(file, Read(file))
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
    assert.truthy(Read("Rings.lua"):find(TOOLTIP_TYPE_CHECK, 1, true))
    local _, uses = StripComments(Read(TOOLTIP_FILE)):gsub("%f[%w_]GameTooltip%f[^%w_]", "")
    assert.equal(3, uses)
  end)

  it("the tooltip check flags any use elsewhere, and other names there too", function()
    for _, bad in ipairs({ "GameTooltip:Hide()", "local t = GameTooltip", "_G.GameTooltip", '_G["GameTooltip"]',
      "x = _G['GameTooltip']", TOOLTIP_ANCHOR .. "(t, f)", "GameTooltip_Hide()", "GameTooltipTextLeft1:Hide()",
      'frame:GetObjectType() ~= "GameTooltip"' }) do
      for _, file in ipairs({ "RingFlyout.lua", "Core.lua", "Rings.lua" }) do
        assert.is_truthy(TooltipUse(file, bad), file .. ": " .. bad)
        assert.is_truthy(TooltipUse(file, TOOLTIP_TYPE_CHECK .. "\n" .. bad), file .. ": " .. bad)
      end
    end
    assert.is_nil(TooltipUse("Rings.lua", TOOLTIP_TYPE_CHECK))
    assert.equal(TOOLTIP, TooltipUse("Rings.lua", TOOLTIP_TYPE_CHECK .. "\n" .. TOOLTIP_TYPE_CHECK))
    assert.equal(TOOLTIP, TooltipUse("Core.lua", TOOLTIP_TYPE_CHECK))
    assert.equal("GameTooltip_Hide", TooltipUse(TOOLTIP_FILE, "GameTooltip_Hide()"))
    assert.equal("GameTooltipTextLeft1", TooltipUse(TOOLTIP_FILE, "GameTooltipTextLeft1:Hide()"))
    assert.is_nil(TooltipUse(TOOLTIP_FILE, "GameTooltip[name](GameTooltip) " .. TOOLTIP_ANCHOR .. "(a, b)"))
    for _, good in ipairs({ "-- GameTooltip:Hide()", "ns.RingFlyoutTooltip", "ItemRefTooltip", 'name:find("Tooltip$")',
      "MyGameTooltip" }) do
      assert.is_nil(TooltipUse("Core.lua", good), good)
    end
  end)

  it("RingFlyoutTooltip.lua only makes the allowed calls, and never hooks, scripts or writes (T6)", function()
    local found = TooltipFileUse(Read(TOOLTIP_FILE))
    assert.is_nil(found, TOOLTIP_FILE .. ": " .. tostring(found))
  end)

  it("the RingFlyoutTooltip.lua check flags what it should and allows what the file needs", function()
    local text = Read(TOOLTIP_FILE)
    for _, line in ipairs(TOOLTIP_LINES) do
      local at, stop = text:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      assert.equal("missing: " .. line, TooltipFileUse(text:sub(1, at) .. text:sub(stop)))
      assert.is_truthy(TooltipFileUse(text .. "\n" .. line .. "\n"), "another: " .. line)
    end
    for _, bad in ipairs({
      'hooksecurefunc(GameTooltip, "Show", f)', "local hook = hooksecurefunc", "tip:HookScript(a, b)",
      'tip:SetScript("OnHide", f)', "pcall(tip.SetScript, tip)", 'pcall(CallTooltip, "SetScript")',
      'pcall(CallTooltip, "HookScript")', 'pcall(CallTooltip, "SetOwner", root)', 'pcall(CallTooltip, "SetPoint")',
      'pcall(CallTooltip, "ClearLines")', 'pcall(CallTooltip, "FadeOut")', 'pcall(CallTooltip, "SetParent")',
      "rawset(tip, a, b)", "setmetatable(tip, a)", "getmetatable(tip)", "local t = GameTooltip",
      "GameTooltip.x = 1", "GameTooltip = nil", "GameTooltip[name] = f", "GameTooltip:Hide()",
      "GameTooltip_SetDefaultAnchor = f", "function GameTooltip.Show() end", "function GameTooltip:Show() end",
      "tip.x = 1", "tip . x = 1", "tip[x] = 1", "tip[x], y = 1, 2", "tip.x, y = 1, 2",
      "tip.x,\ny = 1, 2", "tip.x\n, y = 1, 2", "tip[x],\ny = 1, 2", "tip.x, y,\nz\n= 1, 2, 3",
      "y,\ntip.x = 1, 2", "y, tip.x = 1, 2",
      "info.name = nil", "root.UpdateTooltip = f", "ns.Other = f", "function tip.x() end", "function tip:x() end",
      "function tip . x() end", "function ns.RingFlyout.Update() end",
      'CreateFrame("Frame")', "TooltipDataProcessor.AddTooltipPostCall(a, b)", 'GetCVar("UberTooltips")',
      "local t = _G[a]", "getfenv()", "setfenv(f, t)", 'loadstring("x")', "tinsert(tip, a)", "wipe(info)",
      "root:Hide()", "info:x()", "(root):Hide()", "root : Hide()",
      "pcall(CallTooltip, 'SetScript')", "pcall(CallTooltip, [[SetScript]])", 'pcall(CallTooltip, "Set" .. "Text")',
      'pcall(CallTooltip, "\\83etScript")', 'local x = a .. "Hide"', "--[[ x ]] root.x = 1", "-- x\r root.x = 1",
    }) do
      assert.is_truthy(TooltipFileUse(text .. "\n" .. bad .. "\n"), bad)
    end
    for _, good in ipairs({ "-- never GameTooltip.x = 1, hooksecurefunc or SetScript", "local x = info.name",
      'pcall(CallTooltip, "Hide")', "if a.x == b.x or a[1] ~= b[1] then return end", "local a, b = info.x, info.y",
      "local t = { x = 1 }", "shownRoot, shownKey = nil, nil",
    }) do
      local found = TooltipFileUse(text .. "\n" .. good .. "\n")
      assert.is_nil(found, good .. " -> " .. tostring(found))
    end
  end)

  it("no ring editor file names Blizzard's stepper or dropdown templates", function()
    local checked = 0
    for _, file in ipairs(AllFiles()) do
      if file:find("^RingEditor") then
        checked = checked + 1
        local found = StepperTemplateUse(Read(file))
        assert.is_nil(found, file .. " names " .. tostring(found))
      end
    end
    assert.equal(6, checked) -- RingEditor, State, AddPicker, Place, Drag, Style
  end)

  it("the stepper check flags each Blizzard name anywhere and allows our names and plain words", function()
    for _, name in ipairs({ "DropdownWithSteppersTemplate", "DropdownWithSteppersLargeTemplate",
      "DropdownWithSteppersMixin", "SteppersIncrementButtonTemplate", "SteppersDecrementButtonTemplate",
      "WowStyle1DropdownTemplate", "WowStyle2DropdownTemplate", "WowStyle2IconButtonTemplate" }) do
      for _, bad in ipairs({ 'CreateFrame("Frame", nil, p, "' .. name .. '")', "-- copies " .. name,
        "local t = { " .. name .. " = 1 }", "x = _G." .. name, "[[" .. name .. "]]" }) do
        local found = StepperTemplateUse(bad)
        assert.is_truthy(found, bad)
        assert.is_truthy(bad:find(found, 1, true), bad)
      end
    end
    for _, good in ipairs({ "ns.RingEditorStyle = {}", "-- the stepper's look only, no template",
      "local STEP_SOUND = 1", "WowStyle1IconButton", "Dropdown", "Steppers", "Stepper", "-- a dropdown-like box",
      'button:SetScript("OnClick", f)' }) do
      assert.is_nil(StepperTemplateUse(good), good)
    end
  end)

  it("RingFlyoutButton.lua's code matches the reviewed copy", function()
    local change = BarReaderChange(Read(BAR_READER))
    assert.is_nil(change, BAR_READER .. " differs from READER_COPY. Review it against spec 023 first.\n"
      .. tostring(change))
  end)

  it("the copy check flags every line removed, repeated, swapped, joined or indented", function()
    local lines = {}
    for line in READER_COPY:gmatch("[^\n]+") do lines[#lines + 1] = line end
    local function With(i, ...)
      local changed = {}
      for at, line in ipairs(lines) do
        for _, new in ipairs(at == i and { ... } or { line }) do changed[#changed + 1] = new end
      end
      return table.concat(changed, "\n")
    end
    assert.is_nil(BarReaderChange(table.concat(lines, "\n")))
    for i, line in ipairs(lines) do
      assert.is_truthy(BarReaderChange(With(i)), "removed: " .. line)
      assert.is_truthy(BarReaderChange(With(i, line, line)), "repeated: " .. line)
      assert.is_truthy(BarReaderChange(With(i, "x.y,", line)), "joined to the line before: " .. line)
      assert.is_truthy(BarReaderChange(With(i, line, "and nil")), "joined to the line after: " .. line)
      assert.is_truthy(BarReaderChange(With(i, line .. " x = nil")), "with more: " .. line)
      assert.is_truthy(BarReaderChange(With(i, " " .. line)), "indented: " .. line)
      assert.is_truthy(BarReaderChange(With(i, "-- " .. line)), "commented out: " .. line)
      if lines[i + 1] and lines[i + 1] ~= line then
        local moved = { unpack(lines) }
        moved[i], moved[i + 1] = moved[i + 1], moved[i]
        assert.is_truthy(BarReaderChange(table.concat(moved, "\n")), "moved down: " .. line)
      end
    end
  end)

  it("the copy check names the first changed line in the real file", function()
    local text = Read(BAR_READER)
    local write, export = READER_LINES[3], "ns.RingFlyoutButton = RingFlyoutButton"
    local find = "function RingFlyoutButton.Find(ringID)"
    local bar = '    local bar = Field(Field(unit, anchorKey), "Bar")'
    local button = "      for _, buttonKey in ipairs(BUTTONS) do"
    -- Each case: a real line, what replaces it, and the first line that differs from the copy.
    local cases = {
      -- matches redefined so the write goes to a Blizzard frame, or another target for that write.
      { "  local matches = {}", "  local matches = unit", "  local matches = unit" },
      { bar, bar .. "\n    local matches = bar", "    local matches = bar" },
      { "  local matches = {}", '  local matches = ringID == "Square" and unit or {}',
        '  local matches = ringID == "Square" and unit or {}' },
      { write, "unit.x,\n" .. write, "unit.x," },
      { write, "side.x,\n" .. write, "side.x," },
      { button, "      for _, matches in ipairs(BUTTONS) do", "      for _, matches in ipairs(BUTTONS) do" },
      { find, "function RingFlyoutButton.Find(ringID, matches)",
        "function RingFlyoutButton.Find(ringID, matches)" },
      { write, "        local function Keep(matches)\n" .. write .. "\n        end\n        Keep(side)",
        "        local function Keep(matches)" },
      -- The export joined to the line before or after it.
      { export, "ns.x,\n" .. export, "ns.x," },
      { export, "ns.RingFlyoutLayout,\n" .. export, "ns.RingFlyoutLayout," },
      { export, export .. "\nand ns.RingFlyoutLayout", "and ns.RingFlyoutLayout" },
      { export, export .. "\nand nil", "and nil" },
      -- Module names kept, redefined or written.
      { find, "ns.RingFlyoutButton = unit\n" .. find, "ns.RingFlyoutButton = unit" },
      { find, "local ns = unit\nns.x = nil\n" .. find, "local ns = unit" },
      { find, "local RingFlyoutButton = unit\nfunction RingFlyoutButton.Find() end\n" .. find,
        "local RingFlyoutButton = unit" },
    }
    -- Every other name Find uses, redefined just before it.
    for _, name in ipairs({ "Field", "Match", "ipairs", "ANCHORS", "SIDES", "BUTTONS", BAR_FRAME }) do
      cases[#cases + 1] = { find, "local " .. name .. " = Place\n" .. find, "local " .. name .. " = Place" }
    end
    for _, case in ipairs(cases) do
      local line, new, first = case[1], case[2], case[3]
      local at, stop = text:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      local change = BarReaderChange(text:sub(1, at) .. new .. text:sub(stop))
      assert.truthy(change, new)
      assert.truthy((change .. "\n"):find("\nfound: " .. first .. "\n", 1, true), new .. " -> " .. change)
    end
    assert.equal("expected: (end of file)\nfound: x = nil", BarReaderChange(text .. "\nx = nil\n"))
  end)

  it("the copy check ignores only comments, blank lines and spaces at the end of a line", function()
    local text = Read(BAR_READER)
    assert.is_nil(BarReaderChange("-- note\n\n" .. text .. "  \n-- button.x = nil\n"))
    assert.is_nil(BarReaderChange((text:gsub("\n", "  -- note\n\n"))))
  end)

  it("both checks refuse control characters and block comments, which could hide code", function()
    local text = Read(BAR_READER)
    local find = "function RingFlyoutButton.Find(ringID)\n"
    local at, stop = text:find(find, 1, true)
    assert.truthy(at)
    for _, hidden in ipairs({ '  -- note\r if ringID == "never" then unit.x = nil end\n', "  -- note\r\n",
      "  -- note\t\n", "  -- note\0\n" }) do
      local bad = text:sub(1, stop) .. hidden .. text:sub(stop + 1)
      assert.equal("control character", BarReaderChange(bad))
      assert.equal("control character", BarReaderUse(bad))
      assert.equal("control character", BarReaderUse(hidden, true))
    end
    local block = text:sub(1, at - 1) .. "--[[\n" .. text:sub(at) .. "\n--]]\n"
    assert.equal("block comment", BarReaderChange(block))
    assert.equal("block comment", BarReaderUse(block))
  end)

  it("RingFlyoutButton.lua only does what spec 023 allows", function()
    local text = Read(BAR_READER)
    local found = BarReaderUse(text)
    assert.is_nil(found, BAR_READER .. ": " .. tostring(found))
    for _, name in ipairs({ "IsVisible", "GetButtonState", "GetCenter", "GetEffectiveScale" }) do
      assert.truthy(text:find('Call(button, "' .. name .. '")', 1, true), name)
    end
  end)

  it("the RingFlyoutButton.lua check needs each special line once, unchanged and in place", function()
    local text = Read(BAR_READER)
    for _, line in ipairs(READER_LINES) do
      local at, stop = text:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      assert.equal("missing line: " .. line, BarReaderUse(text:sub(1, at) .. text:sub(stop)))
      assert.is_truthy(BarReaderUse(text .. "\n" .. line .. "\n"), "twice: " .. line)
    end
    -- A second, unindented copy of the line that reads the bar frame.
    assert.is_truthy(BarReaderUse(text .. "\nlocal unit = Field(" .. BAR_FRAME .. ", \"PageUnit\")\n"))
  end)

  it("the check needs each top-level line once, unindented and outside every block", function()
    local text = Read(BAR_READER)
    for _, line in ipairs(READER_TOP_LINES) do
      local at, stop = text:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      local before, after = text:sub(1, at), text:sub(stop)
      local missing = "missing line: " .. line
      assert.equal(missing, BarReaderUse(before .. after))
      assert.equal(missing, BarReaderUse(before .. "  " .. line .. after), "indented: " .. line)
      assert.equal(missing, BarReaderUse(before .. line .. " local x = nil" .. after), "with more: " .. line)
      assert.is_truthy(BarReaderUse(text .. "\n" .. line .. "\n"), "twice: " .. line)
      local close = line:find("^function") and "\nend" or ""
      for _, opener in ipairs({ "if true then", "do", "for _, side in ipairs(SIDES) do",
        "local function Match(button)" }) do
        assert.equal("a top-level line in a block",
          BarReaderUse(opener .. "\n" .. line .. close .. "\nend", true), opener .. ": " .. line)
      end
      -- In the real file: the whole rest of the file in a block.
      assert.equal("a top-level line in a block",
        BarReaderUse(before .. "do\n" .. line .. after .. "\nend\n"), "file block: " .. line)
      -- A redefinition just before the line.
      for _, define in ipairs({ "local ns = value", "local ns", "local x, ns = value, value",
        "local function ns() end", "local RingFlyoutButton = value", "local RingFlyoutButton" }) do
        assert.is_truthy(BarReaderUse(before .. define .. "\n" .. line .. after), define .. " before " .. line)
      end
    end
    assert.is_truthy(BarReaderUse("@", true))
    assert.is_truthy(BarReaderUse("@function end", true))
  end)

  it("flags what RingFlyoutButton.lua must not do", function()
    local text = Read(BAR_READER)
    for _, bad in ipairs({
      -- Hooks, scripts, metatables, frames, and other ways to write.
      'hooksecurefunc(button, "Click", Place)', "local check = hooksecurefunc", "button:HookScript(Place)",
      "button:SetScript(Place)", "rawset(button, key, value)", "local check = rawset", "setmetatable(button, value)",
      "table.insert(button, value)", "tinsert(button, value)", 'local button = CreateFrame("Frame")',
      -- Widget, mixin and binding methods: called, aliased, passed to pcall or named in a string.
      "button:SetPoint(value)", "button:ClearAllPoints()", "button:SetParent(nil)", "button:SetAlpha(0)",
      "button:Show()", "button:Hide()", "button:SetAttribute(key, value)", "button:SetButtonState(value)",
      "local bar = unit:GetActiveBar()", "local bar = unit.GetActiveBar(unit)", "pcall(unit.GetActiveBar, unit)",
      'Call(unit, "GetActiveBar")', 'Call(button, "SetAlpha")', 'Field(button, "Click")', 'local key = "Hide"',
      "GamepadMode.CreateBindingGroup(value)", "button:IsVisible()", "button:GetCenter()",
      'Call(button, "GetParent")', "print(value)",
      -- Field writes, whatever the route.
      "button.action = nil", "button . action = nil", "button.x = nil", "local button = bar button.x = nil",
      "button[key] = value", "owner[key] = value", "x, button.y = value, value", "button.x, y = value, value",
      "matches[#matches] = button", "function button.x() end", "function button.Find() end", "function Place() end",
      "local method = function() end", BAR_FRAME .. " = nil", BAR_FRAME .. ".x = nil", "value = button",
      "chosen, value = button, nil", "ns.RingFlyoutLayout = value", "ns.x, ns.RingFlyoutButton = value, value",
      -- Writes through the module's names, kept, redefined or renamed.
      "local function Match(button) ns.RingFlyoutButton = button end",
      "local function Match(ns) ns.RingFlyoutButton = nil end",
      "local function Match(button) local ns = button ns.RingFlyoutButton = true end",
      "local function Match(RingFlyoutButton) function RingFlyoutButton.Find() end end",
      "local function Match(button) local RingFlyoutButton = button function RingFlyoutButton.Find() end end",
      "  ns.RingFlyoutButton = unit", "ns.RingFlyoutButton = unit", "function RingFlyoutButton.Find() end",
      "local ns = unit", "local ns", "local ns = ...", "local x, ns = value, value", "local ns, x = value, value",
      "local function ns() end", "local function Match(button, ns) end", "for ns in ipairs(SIDES) do end",
      "for _, ns in ipairs(SIDES) do end", "local value = ns", "local value = ns.RingFlyoutButton",
      "local RingFlyoutButton = unit", "local RingFlyoutButton", "local x, RingFlyoutButton = value, value",
      "local function RingFlyoutButton() end", "local function Match(button, RingFlyoutButton) end",
      "for _, RingFlyoutButton in ipairs(SIDES) do end", "local value = RingFlyoutButton",
      -- The list of matches redefined, kept, written elsewhere or used in another line.
      "local matches = unit", "local matches = bar", 'local matches = ringID == "Square" and unit or {}',
      "local matches", "local matches = {}", "local x, matches = value, value", "local matches, x = value, value",
      "local function matches() end", "local function Match(matches) end", "for matches in ipairs(SIDES) do end",
      "for _, matches in ipairs(SIDES) do end", "local value = matches", "matches = unit", "return matches",
      "Choose(matches)", "local chosen = ns.RingFlyoutLayout.Choose(matches) local x = nil",
      -- Frames returned, put in tables or kept.
      "local function Match(button) return button end", "local function Match(button) return x, button end",
      "local function Match(button) return (button) end", "local function Match(bar) return x and bar end",
      'local function Match(unit) return Field(unit, "Bar") end', "local value = { button }",
      "local value = { place = button }", "local value = { place = (button) }", "local value = { x, unit }",
      'local value = { place = Field(unit, "Bar") }', "local value = { owner = x }", "local value = { [key] = x }",
      "local button = " .. BAR_FRAME, "local value = { " .. BAR_FRAME .. " }", "return " .. BAR_FRAME,
      "local function Match(button) return { place = { button } } end",
      -- Calls of anything not listed, and calls without a plain "name(".
      "method(owner)", "value(button)", "pcall(value, button)", "pcall(check, button)", "(method)(owner)",
      'Field(button, "action")(button)', 'check "action"', "check { x }", "check{ x }", "(method) { x }",
      'Field(button, "action")"action"',
      -- Hidden or built names and code.
      'Call(button, "Set" .. "Alpha")', "Call(button, 'SetAlpha')", "Call(button, [[SetAlpha]])",
      "Call(button, [=[SetAlpha]=])", 'Call(button, "\\83etAlpha")', "--[[ x ]] button:Hide()",
      'local value = "--" button:Hide()',
      "local value = _G", "getfenv(value)", "loadstring(value)", "local x = value; local y = value",
    }) do
      assert.is_truthy(BarReaderUse(bad, true), bad)
      assert.is_truthy(BarReaderUse(text .. "\n" .. bad .. "\n"), "in the file: " .. bad)
    end
  end)

  it("allows guarded reads, calls through the helpers, and plain results", function()
    for _, good in ipairs({
      'local value = Field(button, "action")', 'local x, y = Call(button, "GetCenter")',
      'if Call(button, "IsVisible") ~= true then return nil end',
      "local ok, value = pcall(ReadKey, owner, key)", "local ok, first, second = pcall(method, owner)",
      "local active = bar ~= nil and bar == activeBar", "local value = { x = x, y = y, scale = scale }",
      "local function Match(button) return { place = Place(button), active = active } end",
      'local function Match(button) return { pushed = Call(button, "GetButtonState") == "PUSHED" } end',
      "local function Match(button) return Place(button) end", "if not (x and y) then return nil end",
      "local layout = ns.RingFlyoutLayout", table.concat(READER_TOP_LINES, "\n") .. "\n  return nil\nend",
      "local function Match(button)\n  if button then return nil end\nend\nns.RingFlyoutButton = RingFlyoutButton",
      'local ANCHORS = { "Left", "Right" }', "for _, side in ipairs(SIDES) do Place(side) end",
      "-- never GetActiveBar, SetPoint, hooksecurefunc or button.x = 1",
      "local function Match(button) if button then return nil end return x end local unit = bar",
      READER_LINES[1], READER_LINES[2], READER_LINES[3], READER_LINES[4], READER_LINES[5],
      table.concat({ READER_LINES[2], READER_LINES[3], READER_LINES[4] }, "\n"),
    }) do
      local found = BarReaderUse(good, true)
      assert.is_nil(found, good .. " -> " .. tostring(found))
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
