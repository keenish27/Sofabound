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

-- The ring editor's files, the Window* files that hold its shared parts, the Settings window (spec 038),
-- the flight list's panel (spec 039) and What's New (spec 041).
local function IsEditorFile(file)
  return file:find("^RingEditor.*%.lua$") ~= nil or file:find("^Window.*%.lua$") ~= nil
    or file == "SettingsWindow.lua" or file == "SettingsSelect.lua" or file == "SettingsDefaults.lua"
    or file == "FlightListPanel.lua" or file == "WhatsNew.lua"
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
-- Spec 038 F1: joins Sofabound's windows to Blizzard's LT/RT switching. Its rules have their own check.
local WINDOW_FOCUS = "WindowFocus.lua"
local MARK_IGNORED_LINE = "  return (pcall(SmartNavigation_MarkFrameIgnored, window))"
-- Spec 039: its one line that checks the cursor call exists.
local FLIGHT_FILE = "FlightList.lua"
local SETTER_CHECK_LINE = '  return type(SmartNavigation) == "table" '
  .. 'and type(SmartNavigation.SetTargetButtonForFrame) == "function"'
-- Whole lines that may name the smart navigation, each once, in its own file only.
local SMART_NAV_LINES = { [WINDOW_FOCUS] = MARK_IGNORED_LINE, [FLIGHT_FILE] = SETTER_CHECK_LINE }
local BAR_ACTIONS = "RingBarActions.lua"
-- Spec 018 Behavior 3.4: the ring tab drag's one PickupMacro.
local DRAG_FILE = "RingEditorDrag.lua"

-- Spec 015 AC5: collections are read only. No file may call a collections setter (directly or
-- through a "C_...", "Set..." name pair such as CallAPI("C_ToyBox", "SetFilterString")), refilter
-- the Toy Box, load Blizzard_Collections, or name its frames. Only two state-changing calls are
-- allowed, each looked up once and only in Ring.lua: C_PetJournal.SummonPetByGUID (spec 015 T6) and
-- C_MountJournal.SummonByID (user decision, 2026-11-30). Every name that starts with Dismiss is banned
-- in every file (C_PetJournal.DismissSummonedPet too), so it's caught however it's called
-- (journal.Dismiss, CallAPI("C_MountJournal", "Dismiss")). Dismount has its own check.
local COLLECTION_WRITES = {
  "C_ToyBox%.Set", "C_ToyBoxInfo%.Set", "C_PetJournal%.Set", "C_MountJournal%.Set",
  "\"C_ToyBox\"%s*,%s*\"Set", "\"C_ToyBoxInfo\"%s*,%s*\"Set", "\"C_PetJournal\"%s*,%s*\"Set",
  "\"C_MountJournal\"%s*,%s*\"Set", "ForceToyRefilter", "SummonRandomPet",
  "PickupPet", "PickupToyBoxItem", "ClearFanfare", "%f[%w_]Dismiss",
}
local PET_SUMMON = "SummonPetByGUID"
local PET_SUMMON_FILE = "Ring.lua"
local MOUNT_SUMMON = "SummonByID"
local MOUNT_SUMMON_FILE = "Ring.lua"
-- Spec 026 T2: the only callers of Ring.lua's pick functions (SummonPickedPet, SummonPickedMount,
-- DismountPickedMount and, spec 030 T2, PerformPickedEmote), each with exactly this call once: the flick
-- buttons' PostClick, always with the release edge, because a mislabeled release is a down click. The A
-- button's PostClick goes through it. The ring button's never uses a slice (spec 043 T3).
local PICK_CALLERS = {
  { "local function OnFlickPostClick(flick)", "(flick, false)" },
}

-- The text of a top-level function from its header line to its closing "end" at column 0, or nil.
local function FunctionBody(text, header)
  local start = text:find(header, 1, true)
  if not start then return nil end
  local stop = text:find("\nend\n", start, true)
  if not stop then return nil end
  return text:sub(start, stop + 4)
end

--- What's wrong with the calls of Ring.<name> in `text` (Ring.lua), or nil: outside comments, the name
--  appears only in its definition and in each of PICK_CALLERS' functions, there in exactly that call,
--  once.
local function PickCallUse(text, name)
  local code = text:gsub("%-%-[^\n]*", "")
  local _, named = code:gsub(name, "")
  if named ~= 1 + #PICK_CALLERS then return name .. " is named " .. named .. " times" end
  if not code:find("\nfunction Ring%." .. name .. "%(button, down%)\n") then return "missing: its definition" end
  for _, caller in ipairs(PICK_CALLERS) do
    local body = FunctionBody(code, caller[1])
    local call = "Ring." .. name .. caller[2]
    if not body then return "missing: " .. caller[1] end
    local _, calls = body:gsub(call:gsub("%p", "%%%0"), "")
    if calls ~= 1 then return "missing: " .. call end
  end
  return nil
end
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
-- Spec 028: AHSearchShortcuts.lua may name the object only in exactly three lines, each a bare statement
-- alone on its line (only spaces before, nothing after but spaces or a comment): the SecureHelper-wrapped
-- SetTargetButtonForFrame (Blizzard_GamepadSmartNavigation/SmartNavigation.lua:1004-1015) with the AH
-- frame and its search box, its Filter button, or nil. Spec 034: AHSellPlace.lua may name it the same
-- way in exactly three lines: the AH frame with a sell panel's slot, its gold box, or nil; and AHXShortcuts.lua
-- in exactly two: the quantity box and nil. Spec 039: FlightList.lua the same way in exactly two: the flight map
-- with a point, or nil. The allowed lines
-- are per file: one file's lines stay banned in the other and everywhere else. SetTargetButtonForFrame is
-- banned as a whole identifier in every file, comments included, except inside one of its file's uses.
local SMART_NAV_TARGET_FILE = "AHSearchShortcuts.lua"
local SMART_NAV_SELL_FILE = "AHSellPlace.lua"
local SMART_NAV_X_FILE = "AHXShortcuts.lua"
local SMART_NAV_TARGET_CALLS = {
  [SMART_NAV_TARGET_FILE] = {
    ":SetTargetButtonForFrame(ah, bar.SearchBox)",
    ":SetTargetButtonForFrame(ah, bar.FilterButton)",
    ":SetTargetButtonForFrame(ah, nil)",
  },
  [SMART_NAV_SELL_FILE] = {
    ":SetTargetButtonForFrame(ah, panel.ItemDisplay)",
    ":SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.GoldBox)",
    ":SetTargetButtonForFrame(ah, nil)",
  },
  [SMART_NAV_X_FILE] = {
    ":SetTargetButtonForFrame(ah, input.InputBox)",
    ":SetTargetButtonForFrame(ah, nil)",
  },
  [FLIGHT_FILE] = {
    ":SetTargetButtonForFrame(map, point)",
    ":SetTargetButtonForFrame(map, nil)",
  },
}
local TARGET_SETTER = "SetTargetButtonForFrame"
local TARGET_SETTER_NAME = "%f[%w_]SetTargetButtonForFrame%f[^%w_]"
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

--- Whether the bare name SmartNavigation, spanning `line` from `first` to `last`, is one of `calls` (a
--  file's target setter calls, specs 028 and 034) standing alone on the line; if so, the position where
--  scanning resumes.
local function SmartNavigationTargetUse(line, first, last, calls)
  if not line:sub(1, first - 1):match("^%s*$") then return nil end
  local rest = line:sub(last + 1)
  for _, call in ipairs(calls) do
    if rest:sub(1, #call) == call then
      local tail = rest:sub(#call + 1)
      if tail:match("^%s*$") or tail:match("^%s*%-%-") then return last + #call + 1 end
    end
  end
  return nil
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

--- `text` without the first of its file's whole line in SMART_NAV_LINES.
local function DropSmartNavLine(text, file)
  local allowed = file and SMART_NAV_LINES[file]
  if not allowed then return text end
  local first, last = ("\n" .. text .. "\n"):find("\n" .. allowed .. "\n", 1, true)
  if not first then return text end
  return text:sub(1, first - 1) .. text:sub(last)
end

--- The first banned identifier `text` (the contents of `file`, optional) uses, or nil.
local function BlizzardIdentifierUse(text, file)
  text = DropSmartNavLine(text, file)
  local isNavFile = file == SMART_NAV_FILE
  local targetCalls = file and SMART_NAV_TARGET_CALLS[file]
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    line = StripCommentPaths(line)
    local pos, setterUses, targetUses = 1, 0, 0
    while true do
      local first, stop, name = line:find("%f[%w_](SmartNavigation[%w_]*)", pos)
      if not stop then break end
      if not SMART_NAV_ALLOWED[name] then
        local resume, isSetter
        if isNavFile and name == "SmartNavigation" then resume, isSetter = SmartNavigationUse(line, first, stop) end
        if targetCalls and name == "SmartNavigation" then
          resume = SmartNavigationTargetUse(line, first, stop, targetCalls)
          if resume then targetUses = targetUses + 1 end
        end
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
    local _, targetNames = line:gsub(TARGET_SETTER_NAME, "")
    if targetNames > targetUses then return TARGET_SETTER end
    local toggleText = isNavFile and CodeOf(line) or line
    local toggle = toggleText:match(STICK_TOGGLE_NAME)
    if toggle then return toggle end
  end
  return nil
end

-- Spec 028 AC3: opening a Blizzard menu from addon code failed probe R3 (taint). OpenMenu and
-- SetMenuOpen are banned as whole identifiers in every file, comments included (longer names such as
-- OpenMenuX or IsMenuOpen don't count).
local MENU_OPENER_NAMES = { "%f[%w_]OpenMenu%f[^%w_]", "%f[%w_]SetMenuOpen%f[^%w_]" }

--- The first menu-opening name `text` uses, or nil.
local function MenuOpenerUse(text)
  for _, pattern in ipairs(MENU_OPENER_NAMES) do
    local found = text:match(pattern)
    if found then return found end
  end
  return nil
end

-- Specs 029 AC6, 034 AC7: placing an item on the Sell tab stays Blizzard's. These are banned as whole
-- identifiers in every file, comments included; longer names (MySetPostItem) don't count.
local SELL_SLOT_NAMES = {
  "%f[%w_]SwitchItemWithCursor%f[^%w_]", "%f[%w_]OnOverlayClick%f[^%w_]", "%f[%w_]SetPostItem%f[^%w_]",
}

--- The first banned Sell slot name in `text`, or nil.
local function SellSlotUse(text)
  for _, pattern in ipairs(SELL_SLOT_NAMES) do
    local found = text:match(pattern)
    if found then return found end
  end
  return nil
end

-- Spec 034 AC7: the calls that write into Blizzard's AH panels, place an item, or press a Blizzard button
-- ("Combat & taint considerations"). Banned in the code of every AH*.lua file as whole identifiers, so passing
-- a method to pcall counts too; comments may name them.
local AH_WRITE_NAMES = {
  "SetQuantity", "SetNumber", "SetText", "Insert", "SetInputChangedCallback", "GetInputChangedCallback",
  "inputChangedCallback", "SetPostItem", "ClearCursor", "SetFocus", "SetAmount", "Click", "Clear", "Reset", "SetItem",
  "SetItemLocation",
}
-- The whole lines that may hold one, each once per file: the search box's keyboard focus (spec 028), and two
-- setup checks that only read whether a method exists.
local AH_WRITE_LINES = {
  ["AHSearchShortcuts.lua"] = {
    "  bar.SearchBox:SetFocus()",
    '  if not HasMethods(bar.SearchBox, "SetFocus", "IsVisible") or not HasMethods(bar.FilterButton, "IsVisible") then',
  },
  ["AHBuyConfirm.lua"] = {
    '  return type(button) == "table" and IsFunction(button.Click) and IsFunction(button.IsShown)',
  },
}

--- The first of AH_WRITE_NAMES that `file`'s code (`text`) uses outside its AH_WRITE_LINES, or nil.
local function AuctionHouseWriteUse(file, text)
  local left = {}
  for _, line in ipairs(AH_WRITE_LINES[file] or {}) do left[line] = true end
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    if left[line] then
      left[line] = nil
    else
      for _, name in ipairs(AH_WRITE_NAMES) do
        if CodeOf(line):find("%f[%w_]" .. name .. "%f[^%w_]") then return name end
      end
    end
  end
  return nil
end

-- Specs 020, 027 and 034: buying and posting stay Blizzard's. The purchase and posting functions (the API's and
-- the sell panels' own), the sell panels' max setter and Max button, the Bid button, the Post button and the
-- Auction House API are banned in every file, comments included. All but the API are whole identifiers. The one
-- exception: AHXShortcuts.lua may read the Post button as a plain field (`x.PostButton`, not called, indexed,
-- assigned or concatenated), for spec 034's hold X.
local AH_NAMES = {
  "%f[%w_]StartCommoditiesPurchase%f[^%w_]", "%f[%w_]ConfirmCommoditiesPurchase%f[^%w_]",
  "%f[%w_]PostCommodity%f[^%w_]", "%f[%w_]PostItem%f[^%w_]", "%f[%w_]ConfirmPostCommodity%f[^%w_]",
  "%f[%w_]ConfirmPostItem%f[^%w_]", "%f[%w_]StartPost%f[^%w_]", "%f[%w_]ConfirmPost%f[^%w_]",
  "%f[%w_]SetToMaxQuantity%f[^%w_]", "%f[%w_]MaxButton%f[^%w_]", "%f[%w_]BidButton%f[^%w_]", "C_AuctionHouse",
}
local AH_SELL_FILE = "AHSellPlace.lua"
local AH_POST_FILE = "AHXShortcuts.lua"
local POST_BUTTON = "PostButton"

--- The Post button's name when `text` (from `file`) uses it other than as a plain field read in AH_POST_FILE.
local function PostButtonUse(text, file)
  for before, at in text:gmatch("()%f[%w_]" .. POST_BUTTON .. "%f[^%w_]()") do
    local plain = file == AH_POST_FILE and text:sub(before - 1, before - 1) == "."
      and text:sub(before - 2, before - 2) ~= "." and not text:find("^%s*[%.:%[%(\"'{]", at)
      and not text:find("^%s*=[^=]", at)
    if not plain then return POST_BUTTON end
  end
  return nil
end

--- The first of AH_NAMES in `text` (the contents of `file`, optional), or the Post button's name when it's not
--  allowed there, or nil.
local function AuctionHouseUse(text, file)
  for _, pattern in ipairs(AH_NAMES) do
    local found = text:match(pattern)
    if found then return found end
  end
  return PostButtonUse(text, file)
end

-- Spec 034 T5: AHXShortcuts.lua arms its secure click only in Arm (clickbutton, then type) and clears it only in
-- Disarm (type, then clickbutton). Outside those two, its code names neither attribute nor SetClickTarget, and
-- writes no attribute but useOnKeyDown at setup.
local X_ATTRIBUTE_FILE = "AHXShortcuts.lua"
local X_ATTRIBUTE_BODIES = {
  { "local function Arm(held)",
    { '  xButton:SetAttribute("clickbutton", held.button)\n', '  xButton:SetAttribute("type", "click")\n' } },
  { "local function Disarm()", { 'xButton:SetAttribute("type", nil)', 'xButton:SetAttribute("clickbutton", nil)' } },
}
local X_SETUP_WRITE = '\n  button:SetAttribute("useOnKeyDown", false)\n'

--- What's wrong with how `text` (AHXShortcuts.lua) writes SofaboundAHX's type and clickbutton, or nil.
local function XAttributeUse(text)
  local code = text:gsub("%-%-[^\n]*", "")
  for _, entry in ipairs(X_ATTRIBUTE_BODIES) do
    local header, writes = entry[1], entry[2]
    local body = FunctionBody(code, header)
    if not body then return "missing: " .. header end
    local pos = 1
    for _, write in ipairs(writes) do
      local at = body:find(write, pos, true)
      if not at then return header .. " lacks, in this order: " .. write end
      pos = at + #write
    end
    local _, count = body:gsub("SetAttribute", "")
    if count ~= #writes then return header .. " writes " .. count .. " attributes" end
    local start = code:find(body, 1, true)
    code = code:sub(1, start - 1) .. code:sub(start + #body)
  end
  local _, count = code:gsub("SetAttribute", "")
  if count ~= 1 or not code:find(X_SETUP_WRITE, 1, true) then return "SetAttribute outside Arm and Disarm" end
  for _, word in ipairs({ "clickbutton", '"type"', "'type'", "SetClickTarget" }) do
    if code:find(word, 1, true) then return word .. " outside Arm and Disarm" end
  end
  return nil
end

-- Spec 034 AC8: the quantity picker is gone. Its name in any capitals, also as two words, or nil. The one
-- exception: AHXShortcuts.lua's line that deletes its saved key (T4), once.
local QUANTITY_PICKER_LINES = { ["AHXShortcuts.lua"] = "  db.ahQuantityPicker = nil" }
local function QuantityPickerUse(text, file)
  local allowed = file and QUANTITY_PICKER_LINES[file]
  if allowed then
    local lines, left = {}, true
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
      if left and line == allowed then left = false else lines[#lines + 1] = line end
    end
    text = table.concat(lines, "\n")
  end
  return text:lower():match("quantity ?picker")
end

-- Spec 047: the one place outside Settings.lua that may name Blizzard's Options window, and what its file never uses.
local OPTIONS_ENTRY = 'frameName = "SettingsPanel",'
local OPTIONS_WORDS = { "SettingsPanel", "HideUIPanel", "ShowUIPanel" }
local OPTIONS_TAB_BANNED = { "tabsGroup", "KeybindListener", "SetSelected", ":Click(" }

local function FindWord(text, words)
  for _, word in ipairs(words) do
    if text:find(word, 1, true) then return word end
  end
  return nil
end

--- The first banned name in `text` (TabSwitchWindows.lua, comments included), apart from one OPTIONS_ENTRY.
local function OptionsTabUse(text)
  local first, last = text:find(OPTIONS_ENTRY, 1, true)
  if first then text = text:sub(1, first - 1) .. text:sub(last + 1) end
  return FindWord(text, OPTIONS_WORDS) or FindWord(text, OPTIONS_TAB_BANNED)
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
    -- RingMath, RingBarLayout, RingFlyoutLayout, RingPress, RingData, RingCommands, RingEditorState, RingDisplay,
    -- RingFlyoutTooltip, RingFlyout, Ring, RingBarWatch, Rings, RingFlick, RingBarActions, RingFlyoutButton,
    -- RingPicker, RingEditor, RingEditorAddPicker, RingEditorPlace, RingEditorDrag,
    -- RingEditorStyle, RingEmotes, RingBarReader, RingPlaceSession, RingEditorArt, RingEditorTooltip,
    -- RingEditorPlacePanel, RingEditorList, RingEditorPopup, RingMacros, RingHint, RingForms,
    -- RingCommandHandler
    assert.equal(34, count)
  end)

  it("AC15: no file touches Blizzard's controller menu or binding groups", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      for _, word in ipairs({ "GamepadRadial", "CreateBindingGroup", "AddAxisBinding", "ActivateBindingGroup" }) do
        assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
      end
      if (IsRingFile(file) or IsEditorFile(file)) and file ~= WINDOW_FOCUS then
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

  it("no file has the empty-ring message's old wording (spec 045 AC7)", function()
    for _, file in ipairs(files) do
      assert.is_nil(Read(file):find("Add items with", 1, true), file)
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
    for _, text in ipairs({ ns.Rings.UNAVAILABLE_TEXT, ns.Rings.COMBAT_TEXT, ns.RingCommandHandler.NO_RINGS_TEXT,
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

  it("the Options window and UI panel calls appear only in Settings.lua, but for its tab entry", function()
    local entryFile = false
    for _, file in ipairs(files) do
      if file == "TabSwitchWindows.lua" then
        entryFile = true
        assert.is_truthy(Read(file):find(OPTIONS_ENTRY, 1, true))
        assert.is_nil(OptionsTabUse(Read(file)), file)
      elseif file ~= "Settings.lua" then
        assert.is_nil(FindWord(Read(file), OPTIONS_WORDS), file)
      end
    end
    assert.is_true(entryFile, "TabSwitchWindows.lua is in the TOC")
    assert.is_nil(Read("Settings.lua"):find("ShowUIPanel", 1, true))
  end)

  it("the Options tab entry's check catches a second name, a call and a write (spec 047 AC9)", function()
    local entry = "  " .. OPTIONS_ENTRY .. "\n"
    assert.is_nil(OptionsTabUse(entry))
    for _, bad in ipairs({ OPTIONS_ENTRY, 'local name = "SettingsPanel"', '_G["SettingsPanel"]',
      "SettingsPanel:Open()", "SettingsPanel.x = 1", "-- SettingsPanel", "window.tabsGroup:SelectAtIndex(2)",
      "KeybindListener:StopListening()", "tab:SetSelected(true)", "tab:Click()", "HideUIPanel(window)" }) do
      assert.is_truthy(OptionsTabUse(entry .. bad), bad)
    end
  end)

  it("no editor file names the UI panel manager's window table (spec 013)", function()
    for _, file in ipairs(files) do
      if IsEditorFile(file) then assert.is_nil(Read(file):find("UIPanelWindows", 1, true), file) end
    end
  end)

  it("AC5 (spec 015): no collections setter, refilter or Blizzard_Collections load", function()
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

  -- The whole function, so an extra call, a changed argument or a moved or missing check fails.
  local MOUNT_SUMMON_BODY = [[
function Ring.SummonPickedMount(button, down)
  if down or InCombatLockdown() then
    return false
  end
  local mountID = button:GetAttribute("mount-id")
  if not IsPositiveInteger(mountID) then
    return false
  end
  local journal = _G.C_MountJournal
  local summon = type(journal) == "table" and journal.SummonByID
  if type(summon) ~= "function" then
    return false
  end
  pcall(summon, mountID)
  return true
end
]]

  it("SummonByID is used once, in Ring.lua's SummonPickedMount, which only the flick PostClick calls", function()
    local seen = false
    for _, file in ipairs(files) do
      local text = Read(file)
      local code = text:gsub("%-%-[^\n]*", "")
      local _, named = code:gsub("SummonPickedMount", "")
      if file == MOUNT_SUMMON_FILE then
        seen = true
        assert.equal(1, select(2, code:gsub(MOUNT_SUMMON, "")))
        assert.equal(MOUNT_SUMMON_BODY, FunctionBody(text, "function Ring.SummonPickedMount(button, down)"))
        assert.is_nil(PickCallUse(text, "SummonPickedMount"))
      else
        assert.is_nil(text:find(MOUNT_SUMMON, 1, true), file .. " names " .. MOUNT_SUMMON)
        assert.equal(0, named, file .. " names SummonPickedMount")
      end
    end
    assert.is_true(seen, "Ring.lua is in the TOC")
  end)

  local DISMOUNT_BODY = [[
function Ring.DismountPickedMount(button, down)
  if down or not InCombatLockdown() then
    return false
  end
  local mountID = button:GetAttribute("mount-id")
  if not IsPositiveInteger(mountID) or not IsActiveMount(mountID) then
    return false
  end
  local dismount = _G.Dismount
  if type(dismount) ~= "function" then
    return false
  end
  pcall(dismount)
  return true
end
]]

  it("Dismount() is used once, in Ring.lua's DismountPickedMount, which only the flick PostClick calls", function()
    local seen = false
    for _, file in ipairs(files) do
      local text = Read(file)
      local code = text:gsub("%-%-[^\n]*", "")
      local _, uses = code:gsub("%f[%w_]Dismount%f[^%w_]", "")
      local _, named = code:gsub("DismountPickedMount", "")
      if file == MOUNT_SUMMON_FILE then
        seen = true
        assert.equal(1, uses)
        assert.equal(DISMOUNT_BODY, FunctionBody(text, "function Ring.DismountPickedMount(button, down)"))
        assert.is_nil(PickCallUse(text, "DismountPickedMount"))
      else
        assert.equal(0, uses, file .. " names Dismount")
        assert.equal(0, named, file .. " names DismountPickedMount")
      end
    end
    assert.is_true(seen, "Ring.lua is in the TOC")
  end)

  -- Spec 030 T2: the emote call, in and out of combat (P1 passed in game). The whole function, so a
  -- second argument, a moved or missing check, or an attribute write fails.
  local PERFORM_EMOTE_BODY = [[
function Ring.PerformPickedEmote(button, down)
  if down then
    return false
  end
  local token = button:GetAttribute("emote-token")
  if not RingData.IsValidEmoteToken(token) then
    return false
  end
  token = PlayerEmoteToken(token)
  local chat = _G.C_ChatInfo
  local perform = type(chat) == "table" and chat.PerformEmote
  if type(perform) ~= "function" then
    return false
  end
  pcall(perform, token)
  return true
end
]]
  -- The faction swap it calls: only reads, and keeps the read token unless PlayerToken gives a valid one.
  local PLAYER_EMOTE_TOKEN_BODY = [[
local function PlayerEmoteToken(token)
  local emotes = ns.RingEmotes
  if type(emotes) ~= "table" or type(emotes.PlayerToken) ~= "function" then
    return token
  end
  local ok, swapped = pcall(emotes.PlayerToken, token)
  if ok and RingData.IsValidEmoteToken(swapped) then
    return swapped
  end
  return token
end
]]

  -- Spec 040: every line of BuffThanks.lua that names the emote call, comments left out.
  local BUFF_THANKS_FILE = "BuffThanks.lua"
  local BUFF_THANKS_EMOTE_LINES = {
    "local C_ChatInfo, C_PartyInfo, C_UnitAuras = C_ChatInfo, C_PartyInfo, C_UnitAuras",
    'local performEmote = Function(C_ChatInfo, "PerformEmote")',
    "if not (getAura and getCaster and isInGroup and performEmote and GetPlayerInfoByGUID and UnitGUID) then "
      .. "return end",
    '  pcall(performEmote, "THANK", name, true)',
  }

  it("PerformEmote and C_ChatInfo are used once, in Ring.lua's PerformPickedEmote, which only the flick "
    .. "PostClick calls (spec 030 T2), and once in BuffThanks.lua, always with a name (spec 040)", function()
    local seen, seenThanks = false, false
    for _, file in ipairs(files) do
      local text = Read(file)
      local code = text:gsub("%-%-[^\n]*", "")
      local _, performs = code:gsub("PerformEmote", "")
      local _, chats = code:gsub("C_ChatInfo", "")
      local _, named = code:gsub("PerformPickedEmote", "")
      if file == MOUNT_SUMMON_FILE then
        seen = true
        local body = FunctionBody(text, "function Ring.PerformPickedEmote(button, down)")
        assert.equal(PERFORM_EMOTE_BODY, body)
        assert.equal(PLAYER_EMOTE_TOKEN_BODY, FunctionBody(text, "local function PlayerEmoteToken(token)"))
        -- PerformEmote and C_ChatInfo once each, both inside that function ("PerformPickedEmote" is
        -- another name: the frontier keeps it out).
        local _, apiUses = code:gsub("%f[%w_]PerformEmote%f[^%w_]", "")
        assert.same({ 1, 1 }, { apiUses, chats })
        assert.equal(1, select(2, body:gsub("chat%.PerformEmote%f[^%w_]", "")))
        assert.equal(1, select(2, body:gsub("_G%.C_ChatInfo%f[^%w_]", "")))
        assert.is_nil(PickCallUse(text, "PerformPickedEmote"))
        assert.equal(2, select(2, code:gsub("PlayerEmoteToken", "")), "its definition and one call")
      elseif file == BUFF_THANKS_FILE then
        seenThanks = true
        local lines = {}
        for line in code:gmatch("[^\n]+") do
          if line:lower():find("performemote", 1, true) or line:find("C_ChatInfo", 1, true) then
            lines[#lines + 1] = line
          end
        end
        assert.same(BUFF_THANKS_EMOTE_LINES, lines)
        assert.equal(0, named, file)
      else
        assert.same({ 0, 0, 0 }, { performs, chats, named }, file)
      end
    end
    assert.is_true(seen, "Ring.lua is in the TOC")
    assert.is_true(seenThanks, "BuffThanks.lua is in the TOC")
  end)

  it("SummonPickedPet is named only in Ring.lua, and only the flick PostClick calls it", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == PET_SUMMON_FILE then
        assert.is_nil(PickCallUse(text, "SummonPickedPet"))
      else
        assert.is_nil(text:gsub("%-%-[^\n]*", ""):find("SummonPickedPet", 1, true), file)
      end
    end
  end)

  -- Spec 043 AC13. What's New keeps its older notes. A comment's line break is read as a space.
  it("no file but WhatsNewNotes.lua has the old Use Slices With choices, comments included", function()
    for _, file in ipairs(files) do
      if file ~= "WhatsNewNotes.lua" then
        local text = Read(file):gsub("%s*\n[%s%-]*", " "):lower()
        assert.is_nil(text:find("flick or tap", 1, true), file)
        assert.is_nil(text:find("tap only", 1, true), file)
      end
    end
  end)

  -- Only the flick PostClick is allowed as a caller.
  it("the pick call check flags any other caller, a missing or changed call, and a moved definition", function()
    local text = Read(MOUNT_SUMMON_FILE)
    for _, name in ipairs({ "SummonPickedPet", "SummonPickedMount", "DismountPickedMount",
      "PerformPickedEmote" }) do
      assert.is_nil(PickCallUse(text, name), name)
      local bads = {
        text .. "\nRing." .. name .. "(x, false)\n",
        text .. "\nlocal function Other(flick)\n  Ring." .. name .. "(flick, false)\nend\n",
        text .. "\nlocal f = Ring." .. name .. "\n",
        text .. '\nlocal f = Ring["' .. name .. '"]\n',
      }
      for _, caller in ipairs(PICK_CALLERS) do
        local call = "Ring." .. name .. caller[2]
        local body = FunctionBody(text, caller[1])
        local at = text:find(body, 1, true)
        local function Swap(new)
          local changed = body:gsub(call:gsub("%p", "%%%0"), (new:gsub("%%", "%%%%")))
          return text:sub(1, at - 1) .. changed .. text:sub(at + #body)
        end
        bads[#bads + 1] = Swap("Ring." .. name .. "(flick, down)") -- another edge
        bads[#bads + 1] = Swap("Ring.Other" .. caller[2])
        -- The call moved out of this caller into another function: the count stays the same.
        bads[#bads + 1] = Swap("x()") .. "\nlocal function Other(flick)\n  " .. call .. "\nend\n"
        bads[#bads + 1] = Swap(call .. " or " .. call)
      end
      bads[#bads + 1] = text:gsub("\nfunction Ring%." .. name .. "%(button, down%)\n",
        "\nfunction Ring." .. name .. "(button)\n")
      for i, bad in ipairs(bads) do
        assert.is_truthy(PickCallUse(bad, name), name .. " bad " .. i)
      end
    end
  end)

  -- The flyout's center icon, the editor, the picker and the macro icon keep the mount's own icon.
  it("only RingDisplay.lua's ShowIcon uses the active mount icon", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      local code = text:gsub("%-%-[^\n]*", "")
      local _, named = code:gsub("ACTIVE_MOUNT_ICON", "")
      local _, path = code:gsub("WispSplode", "")
      if file == "RingDisplay.lua" then
        assert.same({ 2, 1 }, { named, path }, "its definition and ShowIcon")
        local body = FunctionBody(text, "local function ShowIcon(slice, info)")
        assert.is_truthy(body and body:find("slice.icon:SetTexture(RingDisplay.ACTIVE_MOUNT_ICON)", 1, true))
      else
        assert.same({ 0, 0 }, { named, path }, file)
      end
    end
  end)

  it("Ring.lua uses its two journal locals only for the two allowed summons", function()
    local code = Read(MOUNT_SUMMON_FILE):gsub("%-%-[^\n]*", "")
    local uses = {}
    for line in code:gmatch("[^\n]+") do
      if line:find("%f[%w_]journal%f[^%w_]") or line:find("C_MountJournal", 1, true)
          or line:find("C_PetJournal", 1, true) then
        uses[#uses + 1] = line:match("^%s*(.-)%s*$")
      end
    end
    assert.same({
      "local journal = _G.C_PetJournal",
      'local summon = type(journal) == "table" and journal.SummonPetByGUID',
      "local journal = _G.C_MountJournal",
      'local summon = type(journal) == "table" and journal.SummonByID',
    }, uses)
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
    assert.is_true(Writes("C_MountJournal.Dismiss()"))
    assert.is_true(Writes("pcall(journal.Dismiss)"))
    assert.is_true(Writes("C_PetJournal.DismissSummonedPet(guid)"))
    assert.is_false(Writes("pcall(dismount) _G.Dismount")) -- checked by its own test
    assert.is_true(Writes('CallAPI("C_MountJournal", "Dismiss")'))
    assert.is_true(Writes("C_PetJournal.SummonRandomPet(true)"))
    assert.is_true(Writes("C_PetJournal.PickupPet(guid)"))
    assert.is_false(Writes("C_PetJournal.SummonPetByGUID(guid)")) -- checked by its own test
    assert.is_false(Writes("C_MountJournal.SummonByID(mountID)")) -- checked by its own test
    assert.is_false(Writes('CallAPI("C_ToyBox", "GetToyInfo", 1) C_PetJournal.GetOwnedPetIDs()'))
  end)

  -- Spec 016 AC11: Blizzard's gamepad bar binding utility and the gamepad mode manager stay out of
  -- every file and the TOC. The exceptions for GamepadMode: TabSwitch.lua only reads the frame controls
  -- manager to see whether a window has focus (spec 004), and WindowFocus.lua joins it (spec 038 F1).
  it("AC11 (spec 016): no file names the gamepad bar binding utility; GamepadMode only in two files", function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      local text = Read(file)
      assert.is_nil(text:find(BINDING_UTIL, 1, true), file .. " names " .. BINDING_UTIL)
      assert.is_nil(text:find(EDIT_FRAME, 1, true), file .. " names " .. EDIT_FRAME)
      if file ~= GAMEPAD_MODE_READER and file ~= WINDOW_FOCUS then
        assert.is_nil(text:find("GamepadMode", 1, true), file .. " names GamepadMode")
      end
    end
  end)

  it("no file names a gamepad bar atlas (the slot picker that used them is gone, spec 033)", function()
    for _, file in ipairs(files) do
      assert.is_nil(Read(file):find("gamepad-actionbar", 1, true), file .. " names a gamepad bar atlas")
    end
  end)

  it("AC11 (spec 016), spec 033: the action and type pickups are named only in RingBarActions.lua", function()
    for _, file in ipairs(files) do
      if file ~= BAR_ACTIONS then
        local text = Read(file)
        for _, word in ipairs({ "PlaceAction", "PickupAction", "PickupSpell", "PickupItem", "PickupSpellBookItem",
          "PickupEquipmentSet" }) do
          -- Bare names (frontier), so an alias like `local place = PlaceAction` is caught too.
          assert.is_nil(text:find("%f[%w_]" .. word .. "%f[^%w_]"), file .. " names " .. word)
        end
      end
    end
    local text = Read(BAR_ACTIONS)
    assert.truthy(text:find("pcall(PlaceAction, ", 1, true))
    assert.truthy(text:find("pcall(PickupAction, ", 1, true))
  end)

  -- Spec 016 closed the editor's cursor path; spec 018 Behavior 3.4 brings it back for mouse drags
  -- of a ring tab only: exactly one PickupMacro( call, inside RingEditorDrag.lua's PickUpRingMacro,
  -- and the name nowhere else in that file.
  it("Behavior 3.4 (spec 018), spec 033: PickupMacro only in RingBarActions' re-pick, /sofa ring macro and "
      .. "the ring tab drag", function()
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
        local repick = FunctionBody(text, "local function RepickMacro(thing)")
        assert.truthy(repick, "RingBarActions.lua RepickMacro not found")
        local _, inside = repick:gsub("PickupMacro", "")
        assert.equal(1, inside, "RepickMacro names PickupMacro once")
        local at = text:find(repick, 1, true)
        local outside = text:sub(1, at - 1) .. text:sub(at + #repick)
        assert.is_nil(outside:find("PickupMacro", 1, true),
          "RingBarActions.lua names PickupMacro outside RepickMacro")
      elseif file == "Rings.lua" then
        local _, total = text:gsub("PickupMacro", "")
        assert.equal(1, total, "Rings.lua names PickupMacro only in MACRO_APIS")
        assert.truthy(text:find('\nRings.MACRO_APIS = { "CreateMacro", "EditMacro", "GetNumMacros", "PickupMacro" }\n',
          1, true))
      elseif file == "RingCommandHandler.lua" then
        local macro = FunctionBody(text, "local function Macro(ring)")
        assert.truthy(macro, "RingCommandHandler.lua Macro() not found")
        local _, inside = macro:gsub("PickupMacro%(", "")
        local _, total = text:gsub("PickupMacro%(", "")
        assert.equal(1, inside, "RingCommandHandler.lua Macro() calls PickupMacro once")
        assert.equal(1, total, "RingCommandHandler.lua calls PickupMacro only in Macro()")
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
  -- (T6) has its own check below. Spec 028 adds a second exception:
  -- AHSearchShortcuts.lua's three SetTargetButtonForFrame lines, each alone on its line, each exactly once.
  -- Spec 034 sets a third: AHSellPlace.lua's three SetTargetButtonForFrame lines (the Sell slot, the gold
  -- box, nil), the same way, and AHXShortcuts.lua two (the quantity box, nil). Each file's lines are its own
  -- (SMART_NAV_TARGET_CALLS).
  it("AC15 (spec 020/021, 028, 034, 039): only StickScroll.lua, AHSearchShortcuts.lua, AHSellPlace.lua, "
    .. "AHXShortcuts.lua and FlightList.lua name the smart-navigation object", function()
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
    -- Specs 028, 034 and 039: each target file's lines, each exactly once, and no other SmartNavigation name.
    for file, calls in pairs(SMART_NAV_TARGET_CALLS) do
      local source = DropSmartNavLine(Read(file), file)
      for _, call in ipairs(calls) do
        local _, count = source:gsub(("SmartNavigation" .. call):gsub("%p", "%%%0"), "")
        assert.equal(1, count, file .. ": " .. call)
      end
      local names = 0
      for line in (source .. "\n"):gmatch("([^\n]*)\n") do
        names = names + select(2, CodeOf(line):gsub("%f[%w_]SmartNavigation%f[^%w_]", ""))
      end
      assert.equal(#calls, names, file .. "'s code names SmartNavigation only in its allowed lines")
    end
  end)

  -- Spec 038 F1 and F2 (CLAUDE.md's exception). The manager's other methods aren't wrapped, and it reads its fields
  -- unguarded.
  local MANAGER_NAMES = { "HandlePopupShown", "HandlePopupHide", "FrameShown", "FrameHidden", "FocusFrame",
    "FocusNextFrame", "FocusPreviousFrame", "SetUIFocusState", "ToggleUIFocus", "UseCustomNavigation",
    "useCustomNavigation", "SkipGamepadAutoFocus", "skipGamepadAutoFocus", "shownFrames", "focusedFrame",
    "returnToPlayerControl", "dismissOnUnfocus", "disableFrameFocusPagingWhenFocused", "skipFrameDeactivation",
    "FrameControlManagerGroup", "disallowGamepadUnfocus", "suspendedButton", "unsuspendToFrame",
    "isPopupFrame", "popupReturnFrames" }
  -- Everything WindowFocus.lua does with the manager, and how often. Any other mention of it fails.
  local MANAGER_USES = {
    ["local function Manager()"] = 1,
    ['local manager = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager'] = 1,
    ['type(manager) == "table" and manager or nil'] = 1,
    ["local manager = Manager()"] = 9,
    ["local frames, manager = parked, Manager()"] = 1,
    ["local manager, tried, run = Manager(), {}, {}"] = 1,
    ["manager ~= nil"] = 4,
    ["if not (manager and"] = 1,
    ["if not (parked and manager and"] = 1,
    ["if manager then"] = 1,
    ['type(manager.HandlePopupShown) == "function"'] = 1,
    ['type(manager.HandlePopupHide) == "function"'] = 1,
    ['type(manager.GetActiveFrame) == "function"'] = 2,
    ["manager.isUIFocused == true and manager:GetActiveFrame() == window"] = 1,
    -- F2: parking only reads these, and calls these two.
    ["manager.isUIFocused == true and ns.ControllerUI.IsGamepadStyle()"] = 1,
    ['type(manager.FrameShown) == "function"'] = 1,
    ['type(manager.FrameHidden) == "function"'] = 1,
    ['type(manager.shownFrames) == "table"'] = 2,
    ['type(manager.isPopupFrame) == "table"'] = 1,
    ["manager.isUIFocused == true and manager:GetActiveFrame() or nil, nil"] = 1,
    ["ipairs(manager.shownFrames)"] = 3,
    ["not manager.isPopupFrame[frame]"] = 1,
    ["if manager.isPopupFrame[frame] and not entries[frame]"] = 1,
    ["pcall(manager.FrameHidden, manager, frame)"] = 1,
    ["pcall(manager.FrameShown, manager, frame, false, not WindowFocus.IsUIFocused())"] = 1,
    ["pcall(manager.HandlePopupShown, manager, window)"] = 1,
    ["pcall(manager.HandlePopupHide, manager, window)"] = 1,
  }

  local function CodeLines(text)
    local code = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do code[#code + 1] = CodeOf(line) end
    return table.concat(code, "\n")
  end

  local function ManagerNameUse(text, file)
    local code = CodeLines(text)
    if file == WINDOW_FOCUS then
      -- Longest first, so no use hides inside another.
      local uses = {}
      for use in pairs(MANAGER_USES) do uses[#uses + 1] = use end
      table.sort(uses, function(a, b) return #a > #b end)
      for _, use in ipairs(uses) do
        code = code:gsub(use:gsub("%p", "%%%0"), "", MANAGER_USES[use])
      end
      for _, name in ipairs({ "manager", "Manager", "FrameControlsManager", "GamepadMode" }) do
        local found = code:match("[^\n]*%f[%w_]" .. name .. "%f[^%w_][^\n]*")
        if found then return found end
      end
    end
    for _, name in ipairs(MANAGER_NAMES) do
      if code:find("%f[%w_]" .. name .. "%f[^%w_]") then return name end
    end
    return nil
  end

  it("spec 038 F1: only WindowFocus.lua calls the frame controls manager, with its four wrapped calls only", function()
    for _, file in ipairs(files) do
      local found = ManagerNameUse(Read(file), file)
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
    local code = CodeLines(Read(WINDOW_FOCUS))
    for _, line in ipairs({ "pcall(manager.HandlePopupShown, manager, window)",
        "pcall(manager.HandlePopupHide, manager, window)", "pcall(manager.FrameHidden, manager, frame)",
        "pcall(manager.FrameShown, manager, frame, false, not WindowFocus.IsUIFocused())", MARK_IGNORED_LINE }) do
      assert.equal(1, select(2, code:gsub(line:gsub("%p", "%%%0"), "")), line)
    end
  end)

  -- Spec 038 F2: Blizzard's frames pass through WindowFocus.lua. It may only call these on them, and writes only to
  -- its own tables.
  local FRAME_CALLS = { "frame:IsForbidden()", "frame:IsShown()", 'frame:IsObjectType("EditBox")',
    "frame:GetParent()", "parent:GetParent()", "manager:GetActiveFrame()" }
  local WRITTEN = { ns = true, WindowFocus = true, entries = true, entry = true, parked = true, tried = true,
    run = true }
  local ONLY_READ = { manager = true, types = true, api = true, registry = true, table = true, GamepadMode = true,
    Enum = true, C_Timer = true }

  -- The first line that breaks that, or nil.
  local function FrameMisuse(text)
    for line in (CodeLines(text) .. "\n"):gmatch("([^\n]*)\n") do
      local code = line
      for _, call in ipairs(FRAME_CALLS) do code = code:gsub("%f[%w_]" .. call:gsub("%p", "%%%0"), "nil") end
      code = code:gsub('"[^"]*"', '""')
      if code:find(":%s*[%a_]") and not code:find("^function ") then return line end
      -- What a list holds is a Blizzard frame: parked[1].x, parked[1]:Hide().
      if code:find("%]%s*[%.%[]") then return line end
      for name in code:gmatch("%f[%w_%.]([%a_][%w_]*)%s*[%.%[]") do
        if not (WRITTEN[name] or ONLY_READ[name]) then return line end
      end
      for target in code:gsub("[=~<>]=", " "):gmatch("([^=]*)=") do
        for name in target:gmatch("%f[%w_%.]([%a_][%w_]*)%s*[%.%[]") do
          if not WRITTEN[name] and not code:find("^%s*local ") then return line end
        end
      end
    end
    return nil
  end

  it("spec 038 F2: WindowFocus.lua writes no field on a frame, and calls only read methods on one", function()
    assert.is_nil(FrameMisuse(Read(WINDOW_FOCUS)))
  end)

  it("the spec 038 F2 frame check flags writes and other methods", function()
    for _, line in ipairs({ "frame.sofaParked = true", "frame:Hide()", "    if x then frame.sofaParked = true end",
        'frame["x"] = 1', "window.x = 1", "parent.x = nil", "focused.x, entry.open = 1, true", "parked[1].x = 1",
        "parked[1]:Hide()", "window:Show()", "parent:Hide()", "frame:SetParent(UIParent)", "pcall(frame.Hide, frame)",
        "UIParent:Show()", 'frame:HookScript("OnHide", F)', "manager.x = 1", "GamepadMode.x = 1",
        'frame:IsObjectType("Frame")' }) do
      assert.equal(line, FrameMisuse(Read(WINDOW_FOCUS) .. "\n" .. line))
    end
    for _, line in ipairs({ "-- frame:Hide()", "entry.open = frame:IsShown()", "parked[1] = frame" }) do
      assert.is_nil(FrameMisuse(line), line)
    end
  end)

  it("spec 038 F2: no file names RunBinding, which is blocked for addon code", function()
    for _, file in ipairs(files) do
      assert.is_nil(Read(file):find("RunBinding", 1, true), file .. " names RunBinding")
    end
  end)

  it("spec 042: no file names RunMacro or RunMacroText: only Blizzard's secure action runs a macro", function()
    for _, file in ipairs(files) do
      assert.is_nil(Read(file):find("RunMacro", 1, true), file .. " names RunMacro")
    end
  end)

  it("spec 044: no file names a function that casts or cancels: only Blizzard's macro commands do that", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      for _, name in ipairs({ "CancelShapeshiftForm", "CastSpellByName", "CastSpellByID", "CastShapeshiftForm",
          "CancelSpellByName" }) do
        assert.is_nil(text:find(name, 1, true), file .. " names " .. name)
      end
    end
  end)

  it("the spec 038 F1 check flags each name elsewhere, and any other use in WindowFocus.lua", function()
    local real = Read(WINDOW_FOCUS)
    for _, name in ipairs(MANAGER_NAMES) do
      for _, line in ipairs({ "\nmanager." .. name .. "(manager, window)", "\nwindow." .. name .. " = true" }) do
        assert.is_truthy(ManagerNameUse(line, "RingEditor.lua"), name)
        assert.is_truthy(ManagerNameUse(real .. line, WINDOW_FOCUS), name)
      end
      assert.is_nil(ManagerNameUse("-- " .. name, "RingEditor.lua"), name)
    end
    for _, line in ipairs({ "manager.isUIFocused = true", "manager:SuspendFrame()", "manager:HideActiveFrames()",
        "Manager():SuspendFrame()", "manager.anything = 1", 'manager["x"] = 1',
        "GamepadMode.FrameControlsManager:SuspendFrame()", "local manager = Manager()",
        "pcall(manager.HandlePopupHide, manager, window)", "manager.shownFrames[1] = nil",
        "manager.isPopupFrame[frame] = nil", "manager.popupReturnFrames[window] = nil",
        "pcall(manager.FrameHidden, manager, frame)" }) do
      assert.is_truthy(ManagerNameUse(real .. "\n" .. line, WINDOW_FOCUS), line)
    end
    assert.equal("SmartNavigation_MarkFrameIgnored",
      BlizzardIdentifierUse(real .. "\n" .. MARK_IGNORED_LINE, WINDOW_FOCUS))
    assert.equal("SmartNavigation_MarkFrameIgnored", BlizzardIdentifierUse(MARK_IGNORED_LINE, "RingEditor.lua"))
  end)

  it("the spec 028 check allows only the three target lines, alone on a line, in AHSearchShortcuts.lua", function()
    local A = SMART_NAV_TARGET_FILE
    assert.is_nil(BlizzardIdentifierUse("  SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchBox)", A))
    assert.is_nil(BlizzardIdentifierUse("  SmartNavigation:SetTargetButtonForFrame(ah, bar.FilterButton)", A))
    assert.is_nil(BlizzardIdentifierUse("  SmartNavigation:SetTargetButtonForFrame(ah, nil)", A))
    assert.is_nil(BlizzardIdentifierUse("SmartNavigation:SetTargetButtonForFrame(ah, nil) -- clear", A))
    assert.is_nil(BlizzardIdentifierUse(
      "local function F(ah, bar)\n  SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchBox)\nend", A))
    -- Other arguments, forms, methods, aliases, chains and assignments stay banned there.
    for _, bad in ipairs({
      "SmartNavigation:SetTargetButtonForFrame(ah, box)", "SmartNavigation:SetTargetButtonForFrame(ah)",
      "SmartNavigation:SetTargetButtonForFrame(x, bar.SearchBox)", "SmartNavigation:SetTargetButtonForFrame(ah, bar)",
      "SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchButton)",
      "SmartNavigation:SetTargetButtonForFrame(ah,nil)", "SmartNavigation:SetTargetButtonForFrame(ah, nil, 1)",
      "SmartNavigation.SetTargetButtonForFrame(SmartNavigation, ah, nil)",
      "SmartNavigation.SetTargetButtonForFrame(ah, nil)",
      "SmartNavigation:SetTargetButtonForFrame(ah, nil):Show()",
      "SmartNavigation:SetTargetButtonForFrame(ah, nil).x = 1",
      "SmartNavigation:SetTargetButtonForFrame(ah, nil)()",
      "SmartNavigation:SetTargetButtonForFrame(ah, nil) x = 1",
      "SmartNavigation:SetTargetButtonForFrame(ah, nil) SmartNavigation:SetTargetButtonForFrame(ah, nil)",
      "local ok = SmartNavigation:SetTargetButtonForFrame(ah, nil)",
      "x = SmartNavigation:SetTargetButtonForFrame(ah, nil)",
      "if a then SmartNavigation:SetTargetButtonForFrame(ah, nil) end",
      "return SmartNavigation:SetTargetButtonForFrame(ah, nil)", "  return SmartNavigation:GetCurrentButton()",
      "SmartNavigation:GetCurrentButton()", "SmartNavigation:SelectButton(bar.SearchBox)",
      "SmartNavigation:HideCursor(true)", "SmartNavigation:ShowCursor(false)", "SmartNavigation:GetActiveFrame()",
      "SmartNavigation:SetScrollFrameForFrame(w, b)", "local nav = SmartNavigation", "local nav = _G.SmartNavigation",
      "pcall(SmartNavigation.SetTargetButtonForFrame, SmartNavigation, ah, nil)",
      "SmartNavigation.targetButton = 1", "-- calls SmartNavigation:SetTargetButtonForFrame(ah, nil)",
      "SmartNavigation",
      "SmartNavigationMixin.SetTargetButtonForFrame(SmartNavigation, ah, nil)",
    }) do
      local found = BlizzardIdentifierUse(bad, A)
      assert.is_truthy(found and found:find("^SmartNavigation"), bad)
      assert.is_truthy(BlizzardIdentifierUse("  SmartNavigation:SetTargetButtonForFrame(ah, nil)\n" .. bad, A), bad)
    end
    -- The setter's name on its own (an alias's call, a string, a comment) stays banned there too.
    for _, bad in ipairs({ "nav:SetTargetButtonForFrame(ah, nil)", 'local m = "SetTargetButtonForFrame"',
      "-- see SetTargetButtonForFrame",
      "  SmartNavigation:SetTargetButtonForFrame(ah, nil) -- SetTargetButtonForFrame" }) do
      assert.equal("SetTargetButtonForFrame", BlizzardIdentifierUse(bad, A), bad)
    end
    assert.equal("SelectButton", BlizzardIdentifierUse("x:SelectButton(bar.SearchBox)", A))
    assert.is_nil(BlizzardIdentifierUse("local SetTargetButtonForFrameCount = 1", A))
    -- The three lines stay banned in every other file (AHSellPlace.lua shares only the nil line).
    for _, other in ipairs({ SMART_NAV_FILE, "AHBuyConfirm.lua", SMART_NAV_SELL_FILE, "Core.lua", false }) do
      local f = other or nil
      for _, call in ipairs(SMART_NAV_TARGET_CALLS[A]) do
        if not (other == SMART_NAV_SELL_FILE and call == ":SetTargetButtonForFrame(ah, nil)") then
          assert.equal("SmartNavigation", BlizzardIdentifierUse("  SmartNavigation" .. call, f), call)
        end
      end
      assert.equal("SetTargetButtonForFrame", BlizzardIdentifierUse("x:SetTargetButtonForFrame(ah, nil)", f))
      assert.equal("SetTargetButtonForFrame", BlizzardIdentifierUse("-- SetTargetButtonForFrame", f))
    end
  end)

  it("the spec 034 check allows only the three target lines, alone on a line, in AHSellPlace.lua", function()
    local S = SMART_NAV_SELL_FILE
    local GOLD = "SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.GoldBox)"
    local SLOT = "SmartNavigation:SetTargetButtonForFrame(ah, panel.ItemDisplay)"
    assert.is_nil(BlizzardIdentifierUse("  " .. GOLD, S))
    assert.is_nil(BlizzardIdentifierUse("  " .. SLOT, S))
    assert.is_nil(BlizzardIdentifierUse("  SmartNavigation:SetTargetButtonForFrame(ah, nil)", S))
    assert.is_nil(BlizzardIdentifierUse(GOLD .. " -- the price", S))
    assert.is_nil(BlizzardIdentifierUse(
      "local function F(ah, panel)\n  " .. GOLD .. "\nend\nlocal function G(ah)\n"
      .. "  SmartNavigation:SetTargetButtonForFrame(ah, nil)\nend", S))
    -- Other arguments, forms, chains and assignments stay banned there, and so do the search file's lines.
    for _, bad in ipairs({
      "SmartNavigation:SetTargetButtonForFrame(ah, panel.ItemDisplay.ItemButton)",
      "SmartNavigation:SetTargetButtonForFrame(ah, panel)", "return " .. SLOT,
      "SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput)",
      "SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame)",
      "SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.SilverBox)",
      "SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.CopperBox)",
      "SmartNavigation:SetTargetButtonForFrame(ah, box)", "SmartNavigation:SetTargetButtonForFrame(ah)",
      "SmartNavigation:SetTargetButtonForFrame(x, panel.PriceInput.MoneyInputFrame.GoldBox)",
      "SmartNavigation:SetTargetButtonForFrame(x, nil)",
      "SmartNavigation:SetTargetButtonForFrame(ah, other.PriceInput.MoneyInputFrame.GoldBox)",
      "SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchBox)",
      "SmartNavigation:SetTargetButtonForFrame(ah, bar.FilterButton)",
      "return " .. GOLD, "local ok = " .. GOLD, "x = " .. GOLD, "if a then " .. GOLD .. " end",
      GOLD .. ":Show()", GOLD .. ".x = 1", GOLD .. "()", GOLD .. " x = 1", GOLD .. " " .. GOLD,
      "return SmartNavigation:SetTargetButtonForFrame(ah, nil)",
      "local ok = SmartNavigation:SetTargetButtonForFrame(ah, nil)",
      "SmartNavigation.SetTargetButtonForFrame(SmartNavigation, ah, nil)",
      "pcall(SmartNavigation.SetTargetButtonForFrame, SmartNavigation, ah, nil)",
      "SmartNavigation:GetCurrentButton()", "SmartNavigation:SelectButton(panel.PriceInput.MoneyInputFrame.GoldBox)",
      "SmartNavigation:HideCursor(true)", "SmartNavigation:SetScrollFrameForFrame(w, b)", "local nav = SmartNavigation",
      "-- calls " .. GOLD, "SmartNavigation",
    }) do
      local found = BlizzardIdentifierUse(bad, S)
      assert.is_truthy(found and found:find("^SmartNavigation"), bad)
      assert.is_truthy(BlizzardIdentifierUse("  SmartNavigation:SetTargetButtonForFrame(ah, nil)\n" .. bad, S), bad)
    end
    for _, bad in ipairs({ "nav:SetTargetButtonForFrame(ah, nil)", "-- see SetTargetButtonForFrame",
      "  " .. GOLD .. " -- SetTargetButtonForFrame" }) do
      assert.equal("SetTargetButtonForFrame", BlizzardIdentifierUse(bad, S), bad)
    end
    assert.equal("SelectButton", BlizzardIdentifierUse("x:SelectButton(box)", S))
    -- The slot and gold box lines stay banned in every other file, the search file included.
    for _, other in ipairs({ SMART_NAV_FILE, "AHBuyConfirm.lua", SMART_NAV_TARGET_FILE, "Core.lua", false }) do
      assert.equal("SmartNavigation", BlizzardIdentifierUse("  " .. GOLD, other or nil), tostring(other))
      assert.equal("SmartNavigation", BlizzardIdentifierUse("  " .. SLOT, other or nil), tostring(other))
    end
    for _, other in ipairs({ SMART_NAV_FILE, "AHBuyConfirm.lua", "Core.lua", false }) do
      assert.equal("SmartNavigation",
        BlizzardIdentifierUse("  SmartNavigation:SetTargetButtonForFrame(ah, nil)", other or nil), tostring(other))
    end
  end)

  it("the spec 034 check allows only the two target lines, alone on a line, in AHXShortcuts.lua", function()
    local F = SMART_NAV_X_FILE
    local BOX = "SmartNavigation:SetTargetButtonForFrame(ah, input.InputBox)"
    local NIL = "SmartNavigation:SetTargetButtonForFrame(ah, nil)"
    assert.is_nil(BlizzardIdentifierUse("  " .. BOX, F))
    assert.is_nil(BlizzardIdentifierUse("  " .. NIL, F))
    assert.is_nil(BlizzardIdentifierUse(BOX .. " -- the box", F))
    for _, bad in ipairs({
      "SmartNavigation:SetTargetButtonForFrame(ah, input)", "SmartNavigation:SetTargetButtonForFrame(ah, box)",
      "SmartNavigation:SetTargetButtonForFrame(ah, input.InputBox.x)",
      "SmartNavigation:SetTargetButtonForFrame(x, input.InputBox)",
      "SmartNavigation:SetTargetButtonForFrame(ah, panel.ItemDisplay)",
      "SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.GoldBox)",
      "SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchBox)",
      "return " .. BOX, "local ok = " .. BOX, "if a then " .. BOX .. " end", BOX .. ":Show()", BOX .. " " .. NIL,
      "pcall(SmartNavigation.SetTargetButtonForFrame, SmartNavigation, ah, nil)",
      "SmartNavigation:SelectButton(input.InputBox)", "SmartNavigation:GetCurrentButton()",
      "local nav = SmartNavigation", "-- calls " .. BOX,
    }) do
      local found = BlizzardIdentifierUse(bad, F)
      assert.is_truthy(found and found:find("^SmartNavigation"), bad)
    end
    assert.equal("SetTargetButtonForFrame", BlizzardIdentifierUse("-- see SetTargetButtonForFrame", F))
    -- The box line stays banned in every other file.
    for _, other in ipairs({ SMART_NAV_FILE, "AHBuyConfirm.lua", SMART_NAV_TARGET_FILE, SMART_NAV_SELL_FILE, false }) do
      assert.equal("SmartNavigation", BlizzardIdentifierUse("  " .. BOX, other or nil), tostring(other))
    end
  end)

  it("the spec 039 check allows only the two target lines and the one check line, in FlightList.lua", function()
    local POINT = "SmartNavigation:SetTargetButtonForFrame(map, point)"
    local NIL = "SmartNavigation:SetTargetButtonForFrame(map, nil)"
    for _, good in ipairs({ "  " .. POINT, "  " .. NIL, SETTER_CHECK_LINE }) do
      assert.is_nil(BlizzardIdentifierUse(good, FLIGHT_FILE), good)
      for _, other in ipairs({ SMART_NAV_FILE, SMART_NAV_TARGET_FILE, SMART_NAV_X_FILE, "FlightListPanel.lua" }) do
        assert.equal("SmartNavigation", BlizzardIdentifierUse(good, other), other .. ": " .. good)
      end
    end
    local real = Read(FLIGHT_FILE)
    assert.is_truthy(real:find("\n" .. SETTER_CHECK_LINE .. "\n", 1, true))
    for _, bad in ipairs({ SETTER_CHECK_LINE, "  " .. SETTER_CHECK_LINE, "SmartNavigation:SelectButton(point)",
        "SmartNavigation:SetTargetButtonForFrame(map, button)", "SmartNavigation:SetTargetButtonForFrame(ah, nil)",
        "return " .. POINT, "pcall(SmartNavigation.SetTargetButtonForFrame, SmartNavigation, map, nil)",
        "local nav = SmartNavigation", "SmartNavigation:GetCurrentButton()" }) do
      assert.is_truthy(BlizzardIdentifierUse(real .. "\n" .. bad, FLIGHT_FILE), bad)
    end
  end)

  -- Spec 039: Blizzard's flight map is only read and anchored to. A flight point reaches our code only in the flight
  -- list's files, so these names are banned there, and on TaxiFrame everywhere.
  local MAP_NAMES = { "HookScript", "SetScript", "hooksecurefunc", "Click", "SetVerticalScroll",
    "SetHorizontalScroll", "SetScrollPercentage", "ScrollToOffset", "RunAttribute", "SetAttribute", "GetScript" }
  local FLIGHT_FILES = { ["FlightListData.lua"] = true, ["FlightListState.lua"] = true,
    ["FlightListPanel.lua"] = true, [FLIGHT_FILE] = true }

  --- What `text` (the contents of `file`) does to the flight map or its points, or nil.
  local function FlightMapUse(text, file)
    if text:find("TakeTaxiNode", 1, true) then return "TakeTaxiNode" end
    local code = CodeLines(text)
    local method = code:gsub("%f[%w_]TaxiFrame:IsVisible%(%)", ""):match("%f[%w_]TaxiFrame%s*[:%.%[][^\n]*")
    if method then return method end
    if code:find("%f[%w_]hooksecurefunc%s*%(%s*TaxiFrame") then return "hooksecurefunc" end
    if not FLIGHT_FILES[file] then
      return code:match("%f[%w_]TaxiFrame%f[^%w_]") or code:match("TaxiButton") or code:match("TaxiRouteMap")
    end
    code = code:gsub('%f[%w_]driver:SetScript%("OnUpdate", [%w]+%)', "")
    for _, name in ipairs(MAP_NAMES) do
      if code:find("%f[%w_]" .. name .. "%f[^%w_]") then return name end
    end
    return nil
  end

  it("spec 039: no file takes a flight, or hooks, scripts, clicks or scrolls the flight map or its points", function()
    for _, file in ipairs(files) do
      local found = FlightMapUse(Read(file), file)
      assert.is_nil(found, file .. ": " .. tostring(found))
    end
  end)

  it("the spec 039 flight map check flags each use", function()
    local real = Read(FLIGHT_FILE)
    for _, bad in ipairs({ "TakeTaxiNode(1)", 'TaxiFrame:HookScript("OnShow", F)', "TaxiFrame:Hide()",
        "TaxiFrame.x = 1", 'hooksecurefunc(TaxiFrame, "Show", F)', 'button:SetScript("OnClick", F)',
        "button:Click()", "pcall(button.Click, button)", 'map:HookScript("OnHide", F)' }) do
      assert.is_truthy(FlightMapUse(real .. "\n" .. bad, FLIGHT_FILE), bad)
    end
    for _, bad in ipairs({ "TakeTaxiNode(1)", "TaxiFrame:Hide()", "local map = TaxiFrame",
        'local b = _G["TaxiButton1"]' }) do
      assert.is_truthy(FlightMapUse(bad, "Core.lua"), bad)
    end
  end)

  -- Spec 030: Blizzard's emote globals are read only. Code (comments dropped) may not assign to
  -- EmoteList, TextEmoteSpeechList, MAXEMOTEINDEX or an EMOTEn_TOKEN / EMOTEn_CMD1 global, and may not
  -- hand EmoteList or TextEmoteSpeechList to a sort, insert, remove or wipe.
  local function EmoteGlobalUse(text)
    local code = text:gsub("%-%-[^\n]*", "")
    local names = { "EmoteList", "TextEmoteSpeechList", "MAXEMOTEINDEX" }
    for _, name in ipairs(names) do
      local from = 1
      while true do
        local first, last = code:find("%f[%w_]" .. name .. "%f[^%w_]", from)
        if not first then break end
        local rest = code:sub(last + 1, last + 80):match("^[^\n]*")
        if rest:match("^%s*=[^=]") or rest:match("^%s*%[[^%]]*%]%s*=[^=]") then
          return "assigns " .. name
        end
        from = last + 1
      end
    end
    for line in code:gmatch("[^\n]+") do
      if line:match("%f[%w_]EMOTE%d+_TOKEN%s*=[^=]") or line:match("%f[%w_]EMOTE%d+_CMD1%s*=[^=]") then
        return "assigns an EMOTEn global"
      end
      if line:match("_G%s*%[[^%]]*EMOTE[^%]]*%]%s*=[^=]") or line:match("rawset%s*%(%s*_G%s*,[^,]*EMOTE") then
        return "assigns a built EMOTEn global"
      end
      for _, name in ipairs({ "EmoteList", "TextEmoteSpeechList" }) do
        for _, call in ipairs({ "table%.sort", "table%.insert", "table%.remove", "table%.wipe", "table_sort",
          "table_insert", "table_remove", "tinsert", "tremove", "wipe" }) do
          if line:match("%f[%w_]" .. call .. "%s*%(%s*[%w_%.]-%f[%w_]" .. name .. "%f[^%w_]") then
            return "changes " .. name .. " with " .. call
          end
        end
      end
    end
    return nil
  end

  it("spec 030: no file writes to Blizzard's emote globals or changes their tables", function()
    for _, file in ipairs(files) do
      local found = EmoteGlobalUse(Read(file))
      assert.is_nil(found, file .. " " .. tostring(found))
    end
    for _, bad in ipairs({
      "EmoteList = {}", "_G.EmoteList = x", "TextEmoteSpeechList = nil", "MAXEMOTEINDEX = 5",
      "EmoteList[3] = 'X'", "_G.TextEmoteSpeechList[#_G.TextEmoteSpeechList + 1] = 'X'",
      "EMOTE5_TOKEN = 'X'", "_G.EMOTE5_CMD1 = 'x'", '_G["EMOTE" .. i .. "_TOKEN"] = x',
      'rawset(_G, "EMOTE" .. i .. "_CMD1", x)',
      "table.sort(EmoteList)", "table.sort(_G.TextEmoteSpeechList, f)", "table.insert(EmoteList, 'X')",
      "table.remove( TextEmoteSpeechList, 1)", "tinsert(_G.EmoteList, 'X')", "tremove(EmoteList)",
      "table_sort(EmoteList)", "wipe(TextEmoteSpeechList)",
    }) do
      assert.is_truthy(EmoteGlobalUse(bad), bad)
    end
    for _, fine in ipairs({
      "local list = _G.EmoteList", "if EmoteList == nil then end", "for i, t in ipairs(_G.EmoteList) do end",
      "-- EmoteList = {}", "AddList(out, seen, _G.EmoteList)", "local x = EMOTE5_TOKEN",
      "if _G.MAXEMOTEINDEX ~= 5 then end",
      "table.sort(out)", "table.insert(out, _G.EmoteList[1])",
    }) do
      assert.is_nil(EmoteGlobalUse(fine), fine)
    end
  end)

  it("AC3 (spec 028): no file names OpenMenu or SetMenuOpen, comments included", function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      local found = MenuOpenerUse(Read(file))
      assert.is_nil(found, file .. " names " .. tostring(found))
    end
    assert.equal("OpenMenu", MenuOpenerUse("x:OpenMenu()"))
    assert.equal("OpenMenu", MenuOpenerUse("bar.FilterButton:OpenMenu()"))
    assert.equal("SetMenuOpen", MenuOpenerUse("bar.FilterButton:SetMenuOpen(true)"))
    assert.equal("OpenMenu", MenuOpenerUse("-- never OpenMenu here"))
    assert.equal("SetMenuOpen", MenuOpenerUse('local m = "SetMenuOpen"'))
    assert.equal("OpenMenu", MenuOpenerUse("f[\"OpenMenu\"](f)"))
    assert.is_nil(MenuOpenerUse("local OpenMenuX = 1"))
    assert.is_nil(MenuOpenerUse("x:IsMenuOpen()"))
    assert.is_nil(MenuOpenerUse("local MyOpenMenu, SetMenuOpenNow = 1, 2"))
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
    -- Hiding and showing the cursor is banned in every file (spec 034 removed the one exception).
    for _, f in ipairs({ S, "AHBuyConfirm.lua", "AHSellPlace.lua", "Core.lua" }) do
      assert.equal("SmartNavigation", BlizzardIdentifierUse("  SmartNavigation:HideCursor(true)", f), f)
      assert.equal("SmartNavigation", BlizzardIdentifierUse("  SmartNavigation:ShowCursor(false)", f), f)
    end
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
    for _, other in ipairs({ "StickScrollWindows.lua", "AHBuyConfirm.lua", "Core.lua", false }) do
      local f = other or nil
      assert.equal("SmartNavigation", BlizzardIdentifierUse("  return SmartNavigation:GetActiveFrame()", f))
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

  it("AC7 (spec 034): no file names a purchase or posting function, the Bid or Post button or the AH API",
    function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      local found = AuctionHouseUse(Read(file), file)
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
  end)

  it("the Post button may be read as a plain field in AHXShortcuts.lua only", function()
    for _, good in ipairs({ "  return NewPanel(frame, frame.PostButton, frame.QuantityInput or false, true)",
      "local button = panel.PostButton\n", "if b == x.PostButton then end" }) do
      assert.is_nil(AuctionHouseUse(good, AH_POST_FILE), good)
      assert.equal("PostButton", AuctionHouseUse(good, AH_SELL_FILE), good)
      assert.equal("PostButton", AuctionHouseUse(good), good)
    end
    for _, bad in ipairs({ "panel.PostButton:Click()", "panel.PostButton.Click(b)", "panel.PostButton[k]",
      "panel.PostButton()", 'panel["PostButton"]', "-- the PostButton", "local PostButton = 1",
      "panel.PostButton = b", 'x = "a"..PostButton', "panel:PostButton()", "panel.PostButton {}",
      "local n = 'PostButton'" }) do
      assert.equal("PostButton", AuctionHouseUse(bad, AH_POST_FILE), bad)
    end
    assert.equal("BidButton", AuctionHouseUse("local b = frame.BidFrame.BidButton", AH_POST_FILE))
  end)

  it("spec 034 T5: AHXShortcuts.lua writes type and clickbutton only in Arm and Disarm, in their order", function()
    local text = Read(X_ATTRIBUTE_FILE)
    assert.is_nil(XAttributeUse(text))
    local arm = '  xButton:SetAttribute("clickbutton", held.button)\n  xButton:SetAttribute("type", "click")\n'
    local disarm = 'then xButton:SetAttribute("type", nil) end'
    assert.is_truthy(text:find(arm, 1, true))
    for what, bad in pairs({
      ["Arm's order swapped"] = text:gsub(arm:gsub("%p", "%%%0"),
        '  xButton:SetAttribute("type", "click")\n  xButton:SetAttribute("clickbutton", held.button)\n'),
      ["a third write in Disarm"] = text:gsub(disarm:gsub("%p", "%%%0"),
        disarm .. '\n  xButton:SetAttribute("useOnKeyDown", true)'),
      ["a write elsewhere"] = text .. '\nlocal function F() xButton:SetAttribute("type", nil) end\n',
      ["a write through a local name"] = text .. '\nlocal function F(b) b:SetAttribute(K, nil) end\n',
      ["clickbutton named elsewhere"] = text .. '\nlocal K = "clickbutton"\n',
      ["SetClickTarget"] = text .. "\nlocal function F(b) ns.ControllerUI.SetClickTarget(b, nil) end\n",
      ["Disarm missing"] = text:gsub("local function Disarm%(%)", "local function Clear()"),
    }) do
      assert.is_truthy(XAttributeUse(bad), what)
    end
    assert.is_nil(XAttributeUse(text .. "\n-- type and clickbutton are written in Arm\n"))
  end)

  it("AC8 (spec 034): no file names the quantity picker, comments included", function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      assert.is_nil(QuantityPickerUse(Read(file), file), file .. " names the quantity picker")
    end
    -- T4's one line deleting the old saved key: there, once, and nowhere else.
    local line = QUANTITY_PICKER_LINES["AHXShortcuts.lua"]
    assert.is_truthy(("\n" .. Read("AHXShortcuts.lua") .. "\n"):find("\n" .. line .. "\n", 1, true))
    assert.is_nil(QuantityPickerUse("a\n" .. line .. "\nb", "AHXShortcuts.lua"))
    assert.is_truthy(QuantityPickerUse(line .. "\n" .. line, "AHXShortcuts.lua"))
    assert.is_truthy(QuantityPickerUse(line .. " -- x", "AHXShortcuts.lua"))
    assert.is_truthy(QuantityPickerUse("  db.ahQuantityPicker = {}", "AHXShortcuts.lua"))
    assert.is_truthy(QuantityPickerUse(line, "AHSellPlace.lua"))
    assert.is_truthy(QuantityPickerUse(line))
    for _, bad in ipairs({ "AHQuantityPicker.lua", "ns.QuantityPicker.IsOpen()", "db.ahQuantityPicker = nil",
      '"SOFABOUND_AHQUANTITYPICKER_ENABLED"', "-- the quantity picker is open" }) do
      assert.is_truthy(QuantityPickerUse(bad), bad)
    end
    assert.is_nil(QuantityPickerUse("local quantity, picker = 1, ns.RingPicker"))
  end)

  it("AC6 (spec 029): AHSellPlace.lua names no binding function", function()
    local text = Read(AH_SELL_FILE)
    for _, word in ipairs({ "SetOverrideBinding", "ClearOverrideBindings", "SetBinding" }) do
      assert.is_nil(text:find(word, 1, true), word)
    end
  end)

  it("AC7 (spec 034): no file names SwitchItemWithCursor, OnOverlayClick or SetPostItem", function()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(files) do all[#all + 1] = file end
    for _, file in ipairs(all) do
      local found = SellSlotUse(Read(file))
      assert.is_nil(found, file .. " names " .. tostring(found))
    end
  end)

  it("the Sell slot check flags each name, in code and comments, and allows longer names", function()
    for bad, found in pairs({
      ["self.ItemDisplay:SwitchItemWithCursor()"] = "SwitchItemWithCursor",
      ["-- never SwitchItemWithCursor"] = "SwitchItemWithCursor",
      ['local m = "OnOverlayClick"'] = "OnOverlayClick",
      ["panel:OnOverlayClick(button)"] = "OnOverlayClick",
      ["  pcall(ah.SetPostItem, ah, loc)"] = "SetPostItem",
      ["-- see SetPostItem"] = "SetPostItem",
      ['local m = "SetPostItem"'] = "SetPostItem",
    }) do
      assert.equal(found, SellSlotUse(bad), bad)
    end
    for _, good in ipairs({ "local SwitchItemWithCursorNow = 1", "x:MyOnOverlayClick()", "local OnOverlayClicks = 2",
      "local MySetPostItem, SetPostItems = 1, 2", "-- the Sell slot" }) do
      assert.is_nil(SellSlotUse(good), good)
    end
  end)

  it("AC7 (spec 034): no AH module writes into Blizzard's panels, but for the search box's focus", function()
    local checked = {}
    for _, file in ipairs(files) do
      if file:find("^AH.*%.lua$") then
        checked[file] = true
        local found = AuctionHouseWriteUse(file, Read(file))
        assert.is_nil(found, file .. " uses " .. tostring(found))
      end
    end
    for _, file in ipairs({ "AHBuyConfirm.lua", "AHSearchShortcuts.lua", "AHSellPlace.lua", "AHXShortcuts.lua" }) do
      assert.is_true(checked[file], file)
    end
    for bad, found in pairs({
      ["input:SetQuantity(5)"] = "SetQuantity", ["box:SetNumber(5)"] = "SetNumber", ['box:SetText("5")'] = "SetText",
      ['box:Insert("5")'] = "Insert", ["box:SetInputChangedCallback(f)"] = "SetInputChangedCallback",
      ["local f = box:GetInputChangedCallback()"] = "GetInputChangedCallback",
      ["box.inputChangedCallback()"] = "inputChangedCallback", ["pcall(ah.SetPostItem, ah, loc)"] = "SetPostItem",
      ["ClearCursor()"] = "ClearCursor", ["local clear = ClearCursor"] = "ClearCursor",
      ["panel.PriceInput.MoneyInputFrame.GoldBox:SetFocus()"] = "SetFocus",
      ["panel.PriceInput:SetAmount(1)"] = "SetAmount", ["button:Click()"] = "Click",
      ["panel.PriceInput:Clear()"] = "Clear", ["panel.QuantityInput:Reset()"] = "Reset",
      ["panel:SetItem(loc)"] = "SetItem", ["panel.ItemDisplay:SetItemLocation(loc)"] = "SetItemLocation",
    }) do
      for file in pairs(checked) do
        assert.equal(found, AuctionHouseWriteUse(file, "local x = 1\n" .. bad), file .. ": " .. bad)
      end
    end
    for _, good in ipairs({ "-- never ClearCursor or SetFocus", 'f:SetScript("OnClick", g)', "tinsert(t, 1)",
      "if button:HasFocus() then return end", "ClearOverrideBindings(owner)" }) do
      assert.is_nil(AuctionHouseWriteUse(AH_SELL_FILE, good), good)
    end
  end)

  it("the AH write check allows each listed line once, in its own file only", function()
    for file, lines in pairs(AH_WRITE_LINES) do
      local source = "\n" .. Read(file)
      for _, line in ipairs(lines) do
        assert.is_truthy(source:find("\n" .. line .. "\n", 1, true), file .. " no longer has: " .. line)
        assert.is_nil(AuctionHouseWriteUse(file, line), line)
        assert.is_truthy(AuctionHouseWriteUse(file, line .. "\n" .. line), line .. " (twice)")
        assert.is_truthy(AuctionHouseWriteUse(file, line .. " x()"), line .. " (longer)")
        assert.is_truthy(AuctionHouseWriteUse(AH_SELL_FILE, line), line .. " (another file)")
      end
    end
  end)

  it("the buying and posting check flags each name, in code and comments, and allows longer names", function()
    for bad, found in pairs({
      ["ah:StartCommoditiesPurchase(1)"] = "StartCommoditiesPurchase",
      ["-- never ConfirmCommoditiesPurchase"] = "ConfirmCommoditiesPurchase",
      ["C_AuctionHouse.PostCommodity(item, 1, 2, 3)"] = "PostCommodity",
      ["panel:PostItem()"] = "PostItem",
      ["-- never ConfirmPostCommodity"] = "ConfirmPostCommodity",
      ['local name = "ConfirmPostItem"'] = "ConfirmPostItem",
      ["frame:StartPost(a, b)"] = "StartPost",
      ["AuctionHouseFrame.ItemSellFrame:ConfirmPost()"] = "ConfirmPost",
      ["panel:SetToMaxQuantity()"] = "SetToMaxQuantity",
      ["local max = panel.QuantityInput.MaxButton"] = "MaxButton",
      ["-- the MaxButton is Blizzard's"] = "MaxButton",
      ["  local button = panel.PostButton\n"] = "PostButton",
      ["panel.PostButton:Click()"] = "PostButton",
      ['panel["PostButton"]'] = "PostButton",
      ["-- the PostButton"] = "PostButton",
      ["local bid = gear.BidFrame.BidButton"] = "BidButton",
      ["-- never the BidButton"] = "BidButton",
      ["C_AuctionHouse.PlaceBid(1, 2)"] = "C_AuctionHouse",
      ["C_AuctionHouse.MakeItemKey(5)"] = "C_AuctionHouse",
      ["local api = C_AuctionHouse"] = "C_AuctionHouse",
      ['local api = _G["C_AuctionHouse"]'] = "C_AuctionHouse",
      ["-- the C_AuctionHouse API"] = "C_AuctionHouse",
    }) do
      assert.equal(found, AuctionHouseUse(bad), bad)
    end
    -- SetPostItem has its own check (SellSlotUse).
    for _, good in ipairs({
      "self:GetAuctionHouseFrame():SetPostItem(item)", "local x = MyPostItemCount", "button:SetScript(\"OnClick\", f)",
      "-- the Post button and Blizzard's Max button", "local StartPosting = 1", "x.PostItems = 2",
      "x:StartCommoditiesPurchaseLater()", "-- the Auction House API", "local MyBidButtons = 1", "-- the Bid button",
    }) do
      assert.is_nil(AuctionHouseUse(good), good)
    end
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

local ESCAPES = { a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v" }

-- What the inside of a quoted string means. Lua drops the "\" from "\B", so that could hide a name.
local function Unescape(text)
  return (text:gsub("\\(.)(%d?%d?)", function(char, digits)
    if not char:find("%d") then return (ESCAPES[char] or char) .. digits end
    local code = tonumber(char .. digits)
    return code < 256 and string.char(code) or "?"
  end))
end

--- Splits Lua text into strings ({ raw, value }) and the code between them ({ raw }). Each comment
--  becomes a space. Unlike StripComments, it reads strings and block comments as Lua does, so neither
--  can hide code.
local function LuaPieces(text)
  local pieces, pos = {}, 1
  local function AddCode(code)
    local last = pieces[#pieces]
    if last and not last.value then last.raw = last.raw .. code else pieces[#pieces + 1] = { raw = code } end
  end
  while pos <= #text do
    local start = text:find("[\"'%[%-]", pos) or #text + 1
    AddCode(text:sub(pos, start - 1))
    local comment = text:sub(start, start + 1) == "--"
    local open = comment and start + 2 or start
    local quote, equals = text:match("^[\"']", open), text:match("^%[(=*)%[", open)
    local stop, value = start, nil
    if equals then
      local from, to = text:find("]" .. equals .. "]", open, true)
      stop, value = to or #text, text:sub(open + #equals + 2, (from or #text + 1) - 1)
    elseif comment then
      stop = (text:find("[\r\n]", open) or #text + 1) - 1
    elseif quote then
      stop = open + 1
      while stop <= #text and text:sub(stop, stop) ~= quote do
        stop = stop + (text:sub(stop, stop) == "\\" and 2 or 1)
      end
      value = Unescape(text:sub(open + 1, stop - 1))
    end
    if comment then
      AddCode(" ")
    elseif value then
      pieces[#pieces + 1] = { raw = text:sub(start, stop), value = value }
    else
      AddCode(text:sub(start, stop))
    end
    pos = stop + 1
  end
  return pieces
end

-- Lua text with each comment as a space and nothing else changed.
local function CommentFree(text)
  local raw = {}
  for i, piece in ipairs(LuaPieces(text)) do raw[i] = piece.raw end
  return table.concat(raw)
end

-- "\n", the text without blank lines and spaces at the ends of lines, then "\n".
local function TrimLines(text)
  return (("\n" .. text .. "\n"):gsub("[ \t\r]*\n[%s]*\n", "\n"):gsub("[ \t\r]+\n", "\n"))
end

--- What the checks read in `text` (the contents of `file`):
--  * its code, with strings joined by ".." or using escapes written as one plain "...";
--  * the same code with every string as "";
--  * every string's value.
--  XML is read without its comments, with character codes such as &#83; decoded, and again as Lua, for
--  the code in its scripts. TOC files are only read as text, without comments.
local function ReadCode(file, text)
  local kind = file:lower():match("%.(%a+)$")
  if kind == "toc" then
    text = TrimLines((("\n" .. text):gsub("\n#[^#\n][^\n]*", "\n")))
    return text, text, {}
  end
  local xml = ""
  if kind == "xml" then
    local function Char(base)
      return function(digits)
        local code = tonumber(digits, base)
        return code and code < 256 and string.char(code) or "?"
      end
    end
    text = text:gsub("<!%-%-.-%-%->", " "):gsub("&#x(%x+);", Char(16)):gsub("&#(%d+);", Char(10))
    xml = text .. "\n"
  end
  local pieces, full, bare, values, i = LuaPieces(text), {}, {}, {}, 1
  while pieces[i] do
    local raw, value = pieces[i].raw, pieces[i].value
    if value then
      while pieces[i + 2] and pieces[i + 2].value and pieces[i + 1].raw:find("^[%s()]*%.%.[%s()]*$") do
        i = i + 2
        value = value .. pieces[i].value
        raw = nil
      end
      values[#values + 1] = value
      if not raw or raw:find("^[\"'].*\\") then raw = '"' .. value .. '"' end
    end
    full[#full + 1], bare[#bare + 1] = raw, value and '""' or raw
    i = i + 1
  end
  return TrimLines(xml .. table.concat(full)), TrimLines(xml .. table.concat(bare)), values
end

-- The line of `code` where `pattern` first matches, or nil.
local function LineWith(code, pattern)
  local at = code:find(pattern)
  while at and at > 1 and code:sub(at - 1, at - 1) ~= "\n" do at = at - 1 end
  return at and code:match("^\n*([^\n]*)", at)
end

--- `code` without each listed line (or group of lines), indentation included. An entry is one use, or
--  { text, how many times }. Returns nil and the text when there are too few. Any extra ones stay.
local function TakeLines(code, list)
  for _, entry in ipairs(list or {}) do
    local lines, times = entry, 1
    if type(entry) == "table" then lines, times = entry[1], entry[2] end
    for _ = 1, times do
      local at, stop = code:find("\n" .. lines .. "\n", 1, true)
      if not at then return nil, "missing: " .. lines end
      code = code:sub(1, at) .. code:sub(stop + 1)
    end
  end
  return code
end

-- Every Lua, XML and TOC file in Sofabound/, by name: its text.
local function AddonFiles()
  local files = {}
  local handle = io.popen("find Sofabound -type f")
  for path in handle:lines() do
    local file, lower = path:gsub("^Sofabound/", ""), path:lower()
    if lower:find("%.lua$") or lower:find("%.xml$") or lower:find("%.toc$") then files[file] = Read(file) end
  end
  handle:close()
  return files
end

-- What to do when a check fails, added to its message.
local CHECK_HELP = {
  BarFrameUse = "only BAR_READER, BAR_WATCHER and SLOT_READER may name Blizzard's bar frame. Review against "
    .. "spec 023 (AC17) and spec 033 (AC7 i).",
  SlotReaderUse = "see the SLOT_READER lists. Review against spec 033 (AC7 i) before changing them.",
  BarReaderUse = "see the READER lists. Review against spec 023 (AC17) before changing them or READER_COPY.",
  BarWatcherUse = "see the WATCHER lists. Review against spec 023 (AC30) before changing them or WATCHER_COPY.",
  WrapUse = "wrapping is only allowed in WATCHER_WRAP, WATCHER_CHECK, OWN_WRAPS and WRAP_API_CHECK, each once. "
    .. "Review against spec 023 (AC30) before changing them.",
  NameUse = "a name in NAMES or FILE_NAMES is used on a line that isn't in NAME_LINES, or a listed line "
    .. "changed. Review against spec 023 (AC30) before changing NAME_LINES.",
  AliasUse = "use ns.Name and Ring.Name directly. Any other use of ns or Ring must be in ALIAS_LINES. "
    .. "Review against spec 023 (AC30) before changing it.",
  VarargUse = "the file's own \"...\" may only be used on its first line of code (local _, ns = ... or "
    .. "local addonName, ns = ...). A function can use its own, if it's declared with \"...\".",
  DisguiseUse = "an unlisted use of _G (GLOBAL_LINES), a string with a secure handler name "
    .. "(HANDLER_STRINGS), or getfenv or setfenv, which aren't allowed. Review against spec 023 (AC30) "
    .. "before changing either list.",
}

-- Fails if `use` (the check called `check`) finds something in any of `files`. The message says what it
-- found in each file, and what to do about it.
local function AssertClean(check, use, files)
  local problems = {}
  for file, text in pairs(files) do
    local found = use(file, text)
    if found then problems[#problems + 1] = file .. ": " .. found end
  end
  table.sort(problems)
  assert.is_true(#problems == 0, check .. ": " .. CHECK_HELP[check] .. "\n" .. table.concat(problems, "\n"))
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
local BAR_WATCHER = "RingBarWatch.lua"
local SLOT_READER = "RingBarReader.lua" -- spec 033
local BAR_FILES = { [BAR_READER] = true, [BAR_WATCHER] = true, [SLOT_READER] = true }

--- The first name in `text` (the contents of `file`) that reaches Blizzard's gamepad action bar
--  frame, or nil. It matches, comments included, every whole identifier that starts with BAR_FRAME
--  (so its named children and its mixin too). BAR_FILES may use the exact name only. What they do
--  with it is checked separately (BarReaderUse, BarWatcherUse, SlotReaderUse). Blizzard's file
--  MainActionBarFrame.xml doesn't start with it, so a comment may cite it.
local function BarFrameUse(file, text)
  -- The text as it is, then its code, for names that are joined or use escapes.
  local all = text .. "\n" .. ReadCode(file, text)
  for name in all:gmatch("%f[%w_]" .. BAR_FRAME .. "[%w_]*") do
    if not BAR_FILES[file] or name ~= BAR_FRAME then return name end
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

-- Spec 023: the addon uses no Settings dropdown (see Settings.lua's header). These parts of
-- names cover Blizzard's builders, option lists, setup helpers and templates, under any alias. A name
-- in a string counts; one in a comment doesn't.
local SETTINGS_DROPDOWN_NAMES = { "CreateDropdown", "CreateControlTextContainer", "InitDropdown",
  "Settings%w*Dropdown", "Setup%w+Dropdown" }

--- The first Settings dropdown name used in `text`'s code, or nil.
local function SettingsDropdownUse(text)
  local code = StripComments(text)
  for _, pattern in ipairs(SETTINGS_DROPDOWN_NAMES) do
    local found = code:match(pattern)
    if found then return found end
  end
  return nil
end

-- Spec 023 T5: the flyout's art names and what its drawing file may use.
local FLYOUT_FILE = "RingFlyout.lua"
local FLYOUT_ATLASES = { "gamepad-flyout", "gamepad-largecursor" }
-- The choice box's pointer uses the cursor's art (F3). These are its only lines that name it, once each.
local POINTER_FILE = "ChoiceBox.lua"
local POINTER_ART_LINES = {
  'local POINTER_ATLAS = "gamepad-largecursor-white"', 'local POINTER_GOLD_ATLAS = "gamepad-largecursor"',
}

--- The first flyout art name in `text` (the contents of `file`) outside FLYOUT_FILE's one ART table and
--  POINTER_FILE's POINTER_ART_LINES, or nil. Plain text, comments and strings included. Only the first
--  `local ART = {...}` counts.
local function FlyoutAtlasUse(file, text)
  if file == FLYOUT_FILE then text = text:gsub("local ART = %b{}", "", 1) end
  if file == POINTER_FILE then
    for _, line in ipairs(POINTER_ART_LINES) do
      local at, stop = ("\n" .. text):find("\n" .. line .. "\n", 1, true)
      if at then text = text:sub(1, at - 1) .. text:sub(stop) end
    end
  end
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

-- Spec 023 T6: the shared tooltip. Spec 033 adds a second file for the ring editor.
local TOOLTIP = "GameTooltip"
local TOOLTIP_FILE, EDITOR_TOOLTIP_FILE = "RingFlyoutTooltip.lua", "RingEditorTooltip.lua"
local TOOLTIP_ANCHOR = "GameTooltip_SetDefaultAnchor"
-- The type check Rings.lua's window check had (spec 025 removed it). No file may have it now.
local TOOLTIP_TYPE_CHECK = 'frame:GetObjectType() == "GameTooltip"'

-- Spec 039: Blizzard's money format config for tooltips, not the tooltip. Only this line may name it, once.
local TOOLTIP_NAMED_LINES = { ["FlightListPanel.lua"] = {
  '  local text = type(util) == "table" and Formatted(util.FormatMoney, cost, GameTooltipMoneyFormat)' } }

--- The first name in `file`'s code (comments removed) that reaches the shared tooltip, or nil: any
--  whole identifier that starts with TOOLTIP, in strings too. TOOLTIP_FILE may use TOOLTIP and
--  TOOLTIP_ANCHOR, and EDITOR_TOOLTIP_FILE only TOOLTIP (TooltipFileUse checks how). No other file may use
--  either. It only checks text, so a name built at runtime (_G["Game" .. "Tooltip"]) and code
--  StripComments hides get past it and need review.
local function TooltipUse(file, text)
  local code, missing = TakeLines(StripComments(text), TOOLTIP_NAMED_LINES[file])
  if not code then return missing end
  for name in code:gmatch("%f[%w_]" .. TOOLTIP .. "[%w_]*") do
    local allowed = (name == TOOLTIP and (file == TOOLTIP_FILE or file == EDITOR_TOOLTIP_FILE))
      or (name == TOOLTIP_ANCHOR and file == TOOLTIP_FILE)
    if not allowed then return name end
  end
  return nil
end

-- What each tooltip file may use. `strings`: every string, which limits the tooltip methods it can name.
-- `lines`: the only lines that may name the tooltip, each used once. `params`: its public functions'
-- parameters, as a pattern.
local TOOLTIP_RULES = {
  [TOOLTIP_FILE] = {
    strings = { GetOwner = true, SetText = true, Show = true, Hide = true, SetItemByID = true,
      SetSpellByID = true, SetMountBySpellID = true, SetToyByItemID = true, SetCompanionPet = true,
      table = true, string = true, [""] = true },
    lines = { "  return GameTooltip[name](GameTooltip, ...)", "  GameTooltip_SetDefaultAnchor(GameTooltip, root)" },
    params = "root,? ?%a*",
  },
  [EDITOR_TOOLTIP_FILE] = {
    strings = { GetOwner = true, SetOwner = true, SetPoint = true, ClearAllPoints = true, SetText = true,
      AddLine = true, SetSpellByID = true, SetItemByID = true, Show = true, Hide = true, ANCHOR_NONE = true,
      TOPLEFT = true,
      TOPRIGHT = true, number = true, string = true, [""] = true },
    lines = { "  return GameTooltip[name](GameTooltip, ...)" },
    params = "owner[%a, ]*",
  },
}
local TOOLTIP_LINES = TOOLTIP_RULES[TOOLTIP_FILE].lines
local TOOLTIP_BANNED = { "hooksecurefunc", "HookScript", "SetScript", "GetScript", "rawset", "setmetatable",
  "getmetatable", "CreateFrame", "TooltipDataProcessor", "UberTooltips", "GetCVar", "_G", "getfenv", "setfenv",
  "loadstring", "RunScript", "tinsert", "wipe" }

--- The first thing in `text` (the contents of `file`, TOOLTIP_FILE by default) that spec 023 or 033 doesn't
--  allow, or nil: a TOOLTIP_BANNED word, one of its `lines` missing or used twice, another use of the
--  tooltip, a string that isn't in its `strings` or is joined or written another way, a method call with a
--  colon, or a write to any field except adding the module to ns and defining its functions. Control
--  characters and block comments, which could hide code, are refused. It only checks text, so these
--  get past it and need review: a table changed by a function that isn't in TOOLTIP_BANNED, and a
--  method name built at runtime (string.char(...) passed to CallTooltip).
local function TooltipFileUse(text, file)
  local rules, module = TOOLTIP_RULES[file or TOOLTIP_FILE], (file or TOOLTIP_FILE):gsub("%.lua$", "")
  if text:find("[%z\1-\9\11-\31\127]") then return "control character" end
  if text:find("%-%-%[=*%[") then return "block comment" end
  local code = "\n" .. StripComments(text) .. "\n"
  for _, word in ipairs(TOOLTIP_BANNED) do
    if code:find("%f[%w_]" .. word .. "%f[^%w_]") then return word end
  end
  for _, line in ipairs(rules.lines) do
    local at, stop = code:find("\n" .. line .. "\n", 1, true)
    if not at then return "missing: " .. line end
    code = code:sub(1, at) .. code:sub(stop)
  end
  local use = code:match("%f[%w_]" .. TOOLTIP .. "[^\n]*")
  if use then return use end
  if code:find("'", 1, true) or code:find("\\", 1, true) or code:find("%[=*%[") then return "another kind of string" end
  for value in code:gmatch('"([^"\n]*)"') do
    if not rules.strings[value] then return value end
  end
  code = code:gsub("%.%.%.", "args")
  if code:find("..", 1, true) then return "joined strings" end
  code = code:gsub('"[^"\n]*"', '""')
  local call = code:match("[%w_%)%]]%s*:%s*[%a_][^\n]*")
  if call then return call end
  code = code:gsub("\nns%." .. module .. " = " .. module .. "\n", "\n", 1)
  code = code:gsub("\nfunction " .. module .. "%.%a+%(" .. rules.params .. "%)\n", "\n")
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

--- `text` (BAR_READER's or BAR_WATCHER's contents) without its comments, or nil and why it's refused.
--  Comments are found as Lua finds them, so a "--" in a string hides nothing. These two files still
--  can't have block comments or any control character but a newline (tabs too).
local function ReaderCode(text)
  if text:find("[^\n%C]") then return nil, "control character" end
  if text:find("--[", 1, true) then return nil, "block comment" end
  return CommentFree(text)
end

--- The first difference between the code in `text` and `copy` (default READER_COPY), with the
--  expected and found lines, or nil. Only comments, blank lines and spaces at the end of a line may
--  differ. Indentation and line breaks must match. It looks at this file only, not at what other files
--  do to ns or the modules this one calls.
local function BarReaderChange(text, copy)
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
  local expected, found = Lines(copy or READER_COPY), Lines(code)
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

-- Spec 023 item 7 (AC30): watching Blizzard's bar buttons. BAR_WATCHER's whole code must match
-- WATCHER_COPY, the reviewed copy (comments don't count), so no line can be added, removed or changed.
-- BarWatcherUse also checks it separately, so an edit made to both is still checked. To change the code
-- on purpose, review it against spec 023, then change WATCHER_COPY to match.
local WATCHER_COPY = [=[
local _, ns = ...
local type, pcall, ipairs, select = type, pcall, ipairs, select
local InCombatLockdown = InCombatLockdown
local Ring = ns.Ring
local RingBarWatch = {}
ns.RingBarWatch = RingBarWatch
local ANCHORS = { "TopCenteredAnchor", "LeftCenteredAnchor", "RightCenteredAnchor", "BottomCenteredAnchor" }
local SIDES = { "Left", "Right" }
local BUTTONS = { "ActionButton1", "ActionButton2", "ActionButton3", "ActionButton4" }
local started = false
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
local function Call(header, name, frame, ...)
  local ok, first, second = pcall(Field(header, name), frame, ...)
  if not ok or IsSecret(first) or IsSecret(second) then return nil end
  return first, second
end
local function CanWrap(header, frame)
  return Call(header, "HasAccessConstraints", frame) == false
    and Call(header, "HasAnyForbiddenAspects", frame) == false
    and select(2, Call(header, "IsProtected", frame)) == true
end
local function ReadClick(header, frame)
  local first = Call(header, "GetScript", frame, "OnClick")
  local second = Call(header, "GetScript", frame, "OnClick")
  return type(first) == "function" and first == second and first or nil
end
local function FindButtons(header)
  local found, seen = {}, {}
  local unit = Field(GamepadMainActionBarFrame, "PageUnit")
  for _, anchorKey in ipairs(ANCHORS) do
    local bar = Field(Field(unit, anchorKey), "Bar")
    for _, sideKey in ipairs(SIDES) do
      local side = Field(bar, sideKey)
      for _, buttonKey in ipairs(BUTTONS) do
        local button = Field(side, buttonKey)
        if type(button) ~= "table" or seen[button] then return nil end
        if not CanWrap(header, button) or not ReadClick(header, button) then return nil end
        seen[button] = true
        found[#found + 1] = button
      end
    end
  end
  return found
end
local function WrapButton(header, button)
  local before = ReadClick(header, button)
  if not before or not CanWrap(header, header) or not CanWrap(header, button) then return false end
  SecureHandlerWrapScript(button, "OnClick", header, Ring.BAR_PRE_SNIPPET, Ring.BAR_POST_SNIPPET)
  local after = ReadClick(header, button)
  return after ~= nil and after ~= before
end
local function WrapAll(header)
  if type(SecureHandlerWrapScript) ~= "function" or not CanWrap(header, header) then return false end
  local buttons = FindButtons(header)
  if not buttons then return false end
  started = true
  for _, button in ipairs(buttons) do
    if not WrapButton(header, button) then return false end
  end
  return true
end
function RingBarWatch.Wrap(header)
  if started or InCombatLockdown() then return false end
  local ok, all = pcall(WrapAll, header)
  return ok and all == true
end
]=]

local WRAP_NAME = "SecureHandlerWrapScript"
-- The one wrap of a Blizzard frame: BAR_WATCHER has this whole line once.
local WATCHER_WRAP = "  SecureHandlerWrapScript(button, \"OnClick\", header, "
  .. "Ring.BAR_PRE_SNIPPET, Ring.BAR_POST_SNIPPET)"
local WATCHER_CHECK = "  if type(SecureHandlerWrapScript) ~= \"function\" or not CanWrap(header, header) "
  .. "then return false end"
-- Ring.lua's wraps of Sofabound's own buttons, each once: each ring's button and close button, and the
-- four flick buttons, in one loop (spec 026 T2, F5), and the A button (spec 043).
local OWN_WRAPS = {
  "  SecureHandlerWrapScript(button, \"OnClick\", header, Ring.PRE_CLICK_SNIPPET)",
  "  SecureHandlerWrapScript(close, \"OnClick\", header, Ring.CLOSE_CLICK_SNIPPET)",
  "    SecureHandlerWrapScript(flick, \"OnClick\", header, Ring.FLICK_SNIPPET)",
  "  SecureHandlerWrapScript(use, \"OnClick\", header, Ring.USE_SNIPPET)",
}
-- Rings.lua only checks that the API exists, with this text, once.
local WRAP_API_CHECK = "\"SecureHandlerWrapScript\", \"SecureHandlerExecute\", \"SecureHandlerSetFrameRef\","

--- The first wrap in `text`'s code (the contents of `file`) that isn't allowed, or nil. Flags any name
--  containing WrapScript or Unwrap, in strings too (joined ones included), except the lines above in
--  their own files, each exactly once. Comments and strings are read as Lua reads them, so neither can
--  hide a wrap. Names built from variables or by a function get past it.
local function WrapUse(file, text)
  local code = ReadCode(file, text)
  local allowed = {}
  if file == BAR_WATCHER then allowed = { WATCHER_WRAP, WATCHER_CHECK } end
  if file == "Ring.lua" then allowed = OWN_WRAPS end
  for _, line in ipairs(allowed) do
    local at, stop = code:find("\n" .. line .. "\n", 1, true)
    if not at then return "missing: " .. line end
    code = code:sub(1, at) .. code:sub(stop)
  end
  if file == "Rings.lua" then
    local at, stop = code:find(WRAP_API_CHECK, 1, true)
    if at then code = code:sub(1, at - 1) .. code:sub(stop + 1) end
  end
  return code:match("[%w_]*WrapScript[%w_]*") or code:match("[%w_]*[Uu]nwrap[%w_]*")
end

-- Every string BAR_WATCHER may use, which limits the fields and methods it can name.
local WATCHER_STRINGS = WordSet([[PageUnit TopCenteredAnchor LeftCenteredAnchor RightCenteredAnchor
  BottomCenteredAnchor Bar Left Right ActionButton1 ActionButton2 ActionButton3 ActionButton4
  HasAccessConstraints HasAnyForbiddenAspects IsProtected GetScript OnClick function table]])
-- Every identifier it may use.
local WATCHER_NAMES = WordSet([[local function return if then end for in do and or not nil true false
  type pcall ipairs select InCombatLockdown issecretvalue GamepadMainActionBarFrame
  SecureHandlerWrapScript ns Ring BAR_PRE_SNIPPET BAR_POST_SNIPPET RingBarWatch Wrap WrapAll WrapButton
  ANCHORS SIDES BUTTONS started IsSecret ReadKey Field Call CanWrap ReadClick FindButtons _ value check
  owner key ok first second header name frame found seen unit anchorKey bar sideKey side buttonKey button
  buttons before after all]])
-- Every assignment to something that isn't a new local, each once, and the one read with "[...]".
local WATCHER_WRITES = { "ns.RingBarWatch = RingBarWatch", "        seen[button] = true",
  "        found[#found + 1] = button", "  started = true" }
local WATCHER_READS = { "local function ReadKey(owner, key) return owner[key] end",
  "        if type(button) ~= \"table\" or seen[button] then return nil end" }

--- The first thing in `text` (BAR_WATCHER's contents) that the watching rules don't allow, or nil: a
--  wrap WrapUse flags, a string or identifier that isn't listed, another kind of string, joined strings,
--  a method call with a colon, a write that isn't in WATCHER_WRITES, or another "[". It only checks
--  text, so it doesn't follow values. BarReaderChange with WATCHER_COPY covers the rest.
local function BarWatcherUse(text)
  local code, bad = ReaderCode(text)
  if not code then return bad end
  local wrap = WrapUse(BAR_WATCHER, text)
  if wrap then return wrap end
  code = "\n" .. code .. "\n"
  for _, list in ipairs({ WATCHER_WRITES, WATCHER_READS }) do
    for _, line in ipairs(list) do
      local at, stop = code:find("\n" .. line .. "\n", 1, true)
      if not at then return "missing: " .. line end
      code = code:sub(1, at) .. code:sub(stop)
    end
  end
  if code:find("'", 1, true) or code:find("\\", 1, true) or code:find("[", 1, true) then return "[ or a string" end
  for value in code:gmatch('"([^"\n]*)"') do
    if not WATCHER_STRINGS[value] then return value end
  end
  code = code:gsub('"[^"\n]*"', '""'):gsub("%.%.%.", "args")
  if code:find("..", 1, true) then return "joined strings" end
  if code:find(":", 1, true) then return "a method call" end
  for name in code:gmatch("[%a_][%w_]*") do
    if name ~= "args" and not WATCHER_NAMES[name] then return name end
  end
  for line in code:gmatch("[^\n]+") do
    local plain = line:gsub("[=~<>]=", "")
    if plain:find("=", 1, true) and not plain:find("^%s*local [%w_, ]+ =[^=]*$") then return line end
  end
  return nil
end

-- What SLOT_READER may use (spec 033 AC7 i): the two fields and the four methods it reads, each string this
-- many times, then every identifier, then every line that isn't a comparison or a new local inside a
-- function but has "=" or "[".
local SLOT_READER_STRINGS = { PageUnit = 3, ShortcutsActionBar = 1, GetActiveBar = 2, GetActionButtonByIndex = 1,
  GetID = 1, GetCurrentPage = 1, ["function"] = 2, table = 2, number = 2 }
local SLOT_READER_NAMES = WordSet([[local function return if then end or and not nil true
  type pcall issecretvalue GamepadMainActionBarFrame ns RingBarReader ActiveSlot Page IsShortcutsActive
  BUTTONS  IsSecret ReadKey Field Call Number _ value check owner key ok method arg index unit bar button]])
local SLOT_READER_LINES = { "local _, ns = args", "local type, pcall = type, pcall", "local RingBarReader = {}",
  "ns.RingBarReader = RingBarReader", "local BUTTONS = 8",
  "local function ReadKey(owner, key) return owner[key] end" }

--- The first thing in `text` (SLOT_READER's contents) that spec 033 doesn't allow, or nil. Every other
--  method, hook, write, page change or kept value needs a name, string or line that isn't listed.
--  Like BarWatcherUse, it reads words, not values. The runtime tests check what comes back.
local function SlotReaderUse(text)
  local code, bad = ReaderCode(text)
  if not code then return bad end
  if code:find("['\\]") then return "another kind of string" end
  local count = {}
  for value in code:gmatch('"([^"\n]*)"') do count[value] = (count[value] or 0) + 1 end
  for value, times in pairs(count) do
    if SLOT_READER_STRINGS[value] ~= times then return value end
  end
  code = "\n" .. code:gsub('"[^"\n]*"', '""'):gsub("%.%.%.", "args"):gsub(" +\n", "\n") .. "\n"
  for _, line in ipairs(SLOT_READER_LINES) do
    local at, stop = code:find("\n" .. line .. "\n", 1, true)
    if not at then return "missing: " .. line end
    code = code:sub(1, at) .. code:sub(stop)
  end
  if code:find("..", 1, true) then return "joined strings" end
  local other = code:match("[:%[{]")
  if other then return other end
  for name in code:gmatch("[%a_][%w_]*") do
    if not SLOT_READER_NAMES[name] then return name end
  end
  for line in code:gmatch("[^\n]+") do
    local plain = line:gsub("[=~<>]=", "")
    if plain:find("=", 1, true) and not plain:find("^ +local [%w_, ]+ =[^=]*$") then return line end
  end
  return nil
end

describe("Blizzard bar and flyout static checks (spec 023 T2: AC17)", function()
  local function AllFiles()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(wow.TocFiles()) do all[#all + 1] = file end
    return all
  end

  it("only three files name Blizzard's gamepad action bar frame, comments and TOC included", function()
    AssertClean("BarFrameUse", BarFrameUse, AddonFiles())
    assert.truthy(Read(BAR_READER):find(BAR_FRAME, 1, true))
    assert.truthy(Read(BAR_WATCHER):find(BAR_FRAME, 1, true))
    assert.truthy(Read(SLOT_READER):find(BAR_FRAME, 1, true))
  end)

  it("RingBarReader.lua reads only its two fields and four methods (spec 033 AC7 i)", function()
    local text = Read(SLOT_READER)
    AssertClean("SlotReaderUse", function(_, code) return SlotReaderUse(code) end, { [SLOT_READER] = text })
    for _, bad in ipairs({ "unit.activeBar = nil", "  unit.x = bar", 'Call(unit, "SetCurrentPage", 2)',
      'Call(button, "Hide")', 'Call(unit, "GetActiveBar")', 'Field(unit, "ShortcutsActionBar")', "return bar, kept",
      'Call(unit, "NextActionBarPage")', "bar:Hide()", "bar.Hide(bar)", "local kept",
      "local kept = " .. BAR_FRAME, "RingBarReader.unit = unit", 'hooksecurefunc(unit, "GetActiveBar", check)',
      "RingBarReader[1] = unit", "Number({ unit })", "Call(unit, 'Hide')", "CreateFrame()", "_G.x = unit",
      'Call(unit, "Get" .. "Parent")', "value = bar" }) do
      assert.is_truthy(SlotReaderUse(text .. "\n" .. bad .. "\n"), bad)
    end
    assert.is_nil(SlotReaderUse(text .. "\n-- unit:Hide() is never called\n"))
  end)

  it("the bar frame check flags the name everywhere else, and longer names there too", function()
    for _, bad in ipairs({ "local f = " .. BAR_FRAME, "_G." .. BAR_FRAME .. ".PageUnit", "-- see " .. BAR_FRAME,
      '_G["' .. BAR_FRAME .. '"]', "UIParent." .. BAR_FRAME .. ":Hide()" }) do
      assert.equal(BAR_FRAME, BarFrameUse("RingFlyout.lua", bad), bad)
      assert.equal(BAR_FRAME, BarFrameUse("Sofabound.toc", bad), bad)
      -- What these two do with it is checked separately.
      assert.is_nil(BarFrameUse(BAR_READER, bad), bad)
      assert.is_nil(BarFrameUse(BAR_WATCHER, bad), bad)
    end
    for _, bad in ipairs({ '_G["GamepadMain" .. "ActionBarFrame"]', 'x("\\71amepadMainActionBarFrame")' }) do
      for _, file in ipairs({ "Core.lua", "Extra.xml" }) do assert.equal(BAR_FRAME, BarFrameUse(file, bad), bad) end
    end
    assert.equal(BAR_FRAME .. "PageUnit", BarFrameUse("Core.lua", BAR_FRAME .. "PageUnit:Hide()"))
    assert.equal(BAR_FRAME .. "PageUnit", BarFrameUse(BAR_READER, "Field(" .. BAR_FRAME .. "PageUnit, k)"))
    assert.equal(BAR_FRAME .. "Mixin", BarFrameUse(BAR_READER, BAR_FRAME .. "Mixin"))
    assert.equal(BAR_FRAME .. "PageUnit", BarFrameUse(BAR_WATCHER, BAR_FRAME .. "PageUnit"))
    assert.equal(BAR_FRAME .. "Mixin", BarFrameUse(BAR_WATCHER, BAR_FRAME .. "Mixin"))
    assert.is_nil(BarFrameUse("Core.lua", "-- Blizzard_GamepadActionBars/MainActionBarFrame.xml:3"))
    assert.is_nil(BarFrameUse("Core.lua", "local My" .. BAR_FRAME .. " = 1"))
  end)

  it("RingBarWatch.lua's code matches the reviewed copy, and only does what item 7 allows", function()
    local text = Read(BAR_WATCHER)
    local change = BarReaderChange(text, WATCHER_COPY)
    assert.is_nil(change, BAR_WATCHER .. " differs from WATCHER_COPY. Review it against spec 023 first.\n"
      .. tostring(change))
    AssertClean("BarWatcherUse", function(_, code) return BarWatcherUse(code) end, { [BAR_WATCHER] = text })
    assert.is_nil(BarWatcherUse(WATCHER_COPY))
    for line in WATCHER_COPY:gmatch("[^\n]+") do
      local at, stop = WATCHER_COPY:find(line, 1, true)
      assert.is_truthy(BarReaderChange(WATCHER_COPY:sub(1, at - 1) .. WATCHER_COPY:sub(stop + 1), WATCHER_COPY), line)
      assert.is_truthy(BarReaderChange(WATCHER_COPY:sub(1, stop) .. " x()" .. WATCHER_COPY:sub(stop + 1),
        WATCHER_COPY), line)
    end
  end)

  it("the RingBarWatch.lua check flags what it must not do, without the copy", function()
    local text = Read(BAR_WATCHER)
    for _, bad in ipairs({
      -- Writes, scripts, hooks, framerefs, attributes and other calls on a button.
      "button.x = nil", "button.x, value = nil, nil", "header.x = true", "button[key] = value",
      "rawset(button, key, value)", "seen[button] = false", "started = false", "ns.RingBarWatch = button",
      "found = button",
      'button:SetScript("OnClick", nil)', 'button:HookScript("OnClick", check)', "button:Click()", "button:Hide()",
      'hooksecurefunc(button, "Click", check)', "SecureHandlerSetFrameRef(header, name, button)",
      "SecureHandlerExecute(header, name)", 'Call(header, "SetScript", button, "OnClick")',
      'Call(header, "SetAttribute", button)', 'Call(header, "SetForbidden", button)',
      'Call(header, "HookScript", button)',
      'Call(header, "Click", button)', 'Field(unit, "GetActiveBar")', 'Field(unit, "PossessBar")',
      'Field(side, "ActionButton5")', 'Call(header, "GetScript", button, "PreClick")', "header.SetScript(button)",
      -- A second wrap, another script or snippet, an alias, and unwrapping.
      WATCHER_WRAP, WATCHER_WRAP:sub(3), (WATCHER_WRAP:gsub("OnClick", "PreClick")),
      WATCHER_WRAP:gsub("BAR_POST_SNIPPET", "CLOSE_SNIPPET"), "local value = SecureHandlerWrapScript",
      "pcall(SecureHandlerWrapScript, button)", 'header:WrapScript(button, "OnClick", name)',
      'SecureHandlerUnwrapScript(button, "OnClick")', "header:UnwrapScript(button)",
      -- Hidden names and code, printing, and other globals.
      "print(value)", "error(value)", "local value = _G", "getfenv(value)", "CreateFrame(name)", "C_Timer.After(value)",
      "local value = 'GetScript'", "local value = [[SetScript]]", 'local value = "Set" .. "Script"',
      'local value = "\\83etScript"', "--[[ x ]] button.x = nil", "\r button.x = nil",
    }) do
      assert.is_truthy(BarWatcherUse(text .. "\n" .. bad .. "\n"), bad)
      assert.is_truthy(BarReaderChange(text .. "\n" .. bad .. "\n", WATCHER_COPY), bad)
    end
    for _, good in ipairs({ 'local value = Field(side, "ActionButton1")', "if value ~= nil then return nil end",
      'local first, second = Call(header, "IsProtected", button)', "-- SetScript, HookScript and the rest (prose)",
      'if type(value) == "function" and first == second then return true end' }) do
      assert.is_nil(BarWatcherUse(text .. "\n" .. good .. "\n"), good)
    end
    for _, list in ipairs({ WATCHER_WRITES, WATCHER_READS, { WATCHER_WRAP, WATCHER_CHECK } }) do
      for _, line in ipairs(list) do
        local at, stop = text:find("\n" .. line .. "\n", 1, true)
        assert.truthy(at, line)
        assert.equal("missing: " .. line, BarWatcherUse(text:sub(1, at) .. text:sub(stop)))
      end
    end
  end)

  it("only RingBarWatch.lua wraps a Blizzard button, once, and nothing unwraps", function()
    AssertClean("WrapUse", WrapUse, AddonFiles())
  end)

  it("the wrap check flags every other wrap and unwrap, and allows each listed line once", function()
    for _, bad in ipairs({ WATCHER_WRAP, "local wrap = SecureHandlerWrapScript", "_G.SecureHandlerWrapScript(f)",
      '_G["SecureHandlerWrapScript"](f)', 'header:WrapScript(f, "OnClick", s)', "header.WrapScript(header, f)",
      'header["UnwrapScript"](header, f)', 'SecureHandlerUnwrapScript(f, "OnClick")', "x() -- y\nf:UnwrapScript()",
      OWN_WRAPS[1], OWN_WRAPS[2], OWN_WRAPS[3], OWN_WRAPS[4],
      '--[[ x ]] SecureHandlerWrapScript(f, "OnClick", h, "return false")',
      '--[==[ ]]\n]==] SecureHandlerWrapScript(f, "OnClick", h, "return false")',
      'local d = "--" SecureHandlerWrapScript(f, "OnClick", h, "return false")',
      "local d = '--' SecureHandlerWrapScript(f)", "local d = [[--]] SecureHandlerWrapScript(f)",
      'local d = "\\"--" SecureHandlerWrapScript(f)', "-- x\rSecureHandlerWrapScript(f)",
      'local dashes = "--" local w = SecureHandlerWrapScript\nlocal function Unused(f) w(f) end',
      'local w = _G["SecureHandlerWrap" .. "Script"]', 'h["Un" .. --[[ x ]] "wrapScript"](h, f)',
      'x("\\87rapScript")' }) do
      assert.is_truthy(WrapUse("Settings.lua", bad), bad)
      assert.is_truthy(WrapUse("Extra.lua", bad), bad)
      assert.is_truthy(WrapUse("Extra.xml", "<OnLoad>" .. bad .. "</OnLoad>"), bad)
      assert.is_truthy(WrapUse("Core.lua", bad), bad)
      assert.is_truthy(WrapUse("Rings.lua", Read("Rings.lua") .. "\n" .. bad .. "\n"), bad)
      assert.is_truthy(WrapUse("Ring.lua", Read("Ring.lua") .. "\n" .. bad .. "\n"), bad)
      assert.is_truthy(WrapUse(BAR_WATCHER, Read(BAR_WATCHER) .. "\n" .. bad .. "\n"), bad)
    end
    assert.is_truthy(WrapUse("Extra.xml", "<OnLoad>&#83;ecureHandler&#x57;rapScript(self)</OnLoad>"))
    for _, good in ipairs({ "--[[ SecureHandlerWrapScript(f)\n]] x()", 'local d = "--" x()', "label:SetWordWrap(true)",
      "x() -- \"SecureHandlerWrapScript\"", "local text = [[a -- b\nc]]" }) do
      assert.is_nil(WrapUse("Settings.lua", good), good)
    end
    assert.is_nil(WrapUse("Extra.xml", "<!-- SecureHandlerWrapScript -->"))
    assert.is_truthy(WrapUse("Rings.lua", WRAP_API_CHECK .. "\n" .. WRAP_API_CHECK))
    assert.is_nil(WrapUse("Rings.lua", WRAP_API_CHECK))
    assert.equal(WRAP_NAME, WrapUse("Core.lua", WRAP_API_CHECK))
    assert.is_nil(WrapUse("Core.lua", "-- SecureHandlerWrapScript and SecureHandlerUnwrapScript (prose)"))
    for _, line in ipairs(OWN_WRAPS) do
      local text = Read("Ring.lua")
      local at, stop = text:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      local changed = line:gsub('"OnClick"', '"PreClick"')
      assert.equal("missing: " .. line, WrapUse("Ring.lua", text:sub(1, at) .. changed .. text:sub(stop)))
    end
  end)

  -- What the two bar snippets may use. Any other name fails, which also bans every method but these,
  -- `self`, and the action, macro, stick and page.
  local PRE_NAMES = WordSet("if down true or not owner GetAttribute then return end nil")
  local POST_NAMES = WordSet("if owner GetAttribute and message then RunAttribute end")
  local PRE_STRINGS = WordSet("bars-watched opener-index session")
  local POST_STRINGS = WordSet("opener-index session _ring-closeall")

  --- The first thing a bar snippet does that isn't allowed, or nil: an unlisted name or string, a
  --  write, a brace, or another kind of string.
  local function BarSnippetUse(text, names, strings)
    local banned = text:match("[{}'%[%]\\%%;]") or text:match("%-%-")
    if banned then return banned end
    for value in text:gmatch('"([^"]*)"') do
      if not strings[value] then return value end
    end
    local code = text:gsub('"[^"]*"', " ")
    if code:find('"', 1, true) then return '"' end
    for name in code:gmatch("[%a_][%w_]*") do
      if not names[name] then return name end
    end
    if code:gsub("[=~]=", ""):find("=", 1, true) then return "=" end
    return nil
  end

  --- The first `return` in the pre-body that could return anything but nothing, or nil and the
  --  session number, or nil if there's none.
  local function PreReturnUse(text)
    local rest = text:gsub("then return end\n", "\n", 1)
    rest = rest:gsub('\nreturn nil, owner:GetAttribute%("session"%)\n$', "\n", 1)
    return rest:match("return[^\n]*")
  end

  it("the bar snippets only read the session and close it, and can't cancel or change a click", function()
    local Ring = wow.LoadAddon().Ring
    local pre, post = Ring.BAR_PRE_SNIPPET, Ring.BAR_POST_SNIPPET
    assert.is_nil(BarSnippetUse(pre, PRE_NAMES, PRE_STRINGS))
    assert.is_nil(BarSnippetUse(post, POST_NAMES, POST_STRINGS))
    assert.is_nil(PreReturnUse(pre))
    assert.is_nil(post:find("return", 1, true))
    assert.is_nil(pre:find("function", 1, true))
    assert.is_nil(post:find("function", 1, true))
    -- Every result the pre-body can return, whatever the attributes are.
    for _, down in ipairs({ true, false, "true", 1 }) do
      for _, watched in ipairs({ true, false }) do
        for _, opener in ipairs({ 1, false }) do
          local values = { ["bars-watched"] = watched, ["opener-index"] = opener or nil, session = 7 }
          local chunk = assert(loadstring("return function(owner, self, down) " .. pre .. "\nend"))()
          setfenv(chunk, {})
          local owner = { GetAttribute = function(_, name) return values[name] end }
          local result, message = chunk(owner, nil, down)
          assert.is_nil(result)
          assert.equal(down == true and watched and opener and 7 or nil, message)
        end
      end
    end
  end)

  it("the bar snippet check flags cancelling, changing, writing and anything else", function()
    local Ring = wow.LoadAddon().Ring
    local pre, post = Ring.BAR_PRE_SNIPPET, Ring.BAR_POST_SNIPPET
    for _, bad in ipairs({ "return false", 'return "LeftButton"', "return owner", "return nil, true", "return down",
      "return nil", "return true" }) do
      assert.is_truthy(PreReturnUse(bad .. "\n" .. pre), bad)
      assert.is_truthy(PreReturnUse(pre .. bad .. "\n"), bad)
      assert.is_truthy(PreReturnUse((pre:gsub("return nil, [^\n]*", bad))), bad)
    end
    for _, bad in ipairs({ 'self:SetAttribute("x", true)', "self:Hide()", "self:Show()", "self:ClearAllPoints()",
      'owner:SetAttribute("session", nil)', "owner:ClearBindings()", 'owner:SetBindingClick(true, "PAD2", self)',
      'self:GetAttribute("action")', 'owner:RunAttribute("_ring-hide", 1)', "local x = owner", "x = owner",
      "down = nil", "message = nil", "GetGamePadState()", "control:Hide()", "owner:CallMethod()", "local t = {}",
      "owner:GetFrameRef()", 'owner:GetAttribute("shown-index")', "-- comment", "owner:GetAttribute('session')",
      "owner:GetAttribute([[session]])" }) do
      assert.is_truthy(BarSnippetUse(pre .. bad, PRE_NAMES, PRE_STRINGS), bad)
      assert.is_truthy(BarSnippetUse(post .. bad, POST_NAMES, POST_STRINGS), bad)
    end
    assert.is_truthy(BarSnippetUse(pre .. 'owner:RunAttribute("_ring-closeall")', PRE_NAMES, PRE_STRINGS))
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

  it("the flyout's art names are only in RingFlyout.lua's ART table and the choice box's pointer lines (T5, F3)",
    function()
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

  it("the choice box may name the cursor's art only in its pointer lines, once each (F3)", function()
    local lines = table.concat(POINTER_ART_LINES, "\n") .. "\n"
    local real = Read(POINTER_FILE)
    assert.is_truthy(real:find("\n" .. lines, 1, true))
    for _, text in ipairs({ lines, "local a = 1\n" .. lines .. "local b = 2\n" }) do
      assert.is_nil(FlyoutAtlasUse(POINTER_FILE, text))
      assert.equal("gamepad-largecursor", FlyoutAtlasUse("RingEditorStyle.lua", text))
      assert.equal("gamepad-largecursor", FlyoutAtlasUse(FLYOUT_FILE, text))
    end
    for _, text in ipairs({ lines, real }) do
      for _, bad in ipairs({ POINTER_ART_LINES[1], POINTER_ART_LINES[2], "-- " .. POINTER_ART_LINES[1],
        'art:SetAtlas("gamepad-largecursor")', 'local OTHER = "gamepad-largecursor-white"',
        "-- gamepad-largecursor" }) do
        assert.equal("gamepad-largecursor", FlyoutAtlasUse(POINTER_FILE, text .. bad .. "\n"), bad)
      end
      assert.equal("gamepad-flyout", FlyoutAtlasUse(POINTER_FILE, text .. 'x("gamepad-flyout-square-base")\n'))
    end
    assert.equal("gamepad-largecursor",
      FlyoutAtlasUse(POINTER_FILE, '  local POINTER_ATLAS = "gamepad-largecursor-white"\n'))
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

  it("only RingFlyoutTooltip.lua and RingEditorTooltip.lua (spec 033) use the shared tooltip", function()
    for _, file in ipairs(AllFiles()) do
      local found = TooltipUse(file, Read(file))
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
    assert.is_nil(Read("Rings.lua"):find("GameTooltip", 1, true))
    local _, uses = StripComments(Read(TOOLTIP_FILE)):gsub("%f[%w_]GameTooltip%f[^%w_]", "")
    assert.equal(3, uses)
    _, uses = StripComments(Read(EDITOR_TOOLTIP_FILE)):gsub("%f[%w_]GameTooltip%f[^%w_]", "")
    assert.equal(2, uses)
  end)

  it("the tooltip check flags any use elsewhere, and other names there too", function()
    local panel = Read("FlightListPanel.lua")
    for _, bad in ipairs({ "GameTooltip:Hide()", "local f = GameTooltipMoneyFormat" }) do
      assert.is_truthy(TooltipUse("FlightListPanel.lua", panel .. "\n" .. bad .. "\n"), bad)
    end
    for _, bad in ipairs({ "GameTooltip:Hide()", "local t = GameTooltip", "_G.GameTooltip", '_G["GameTooltip"]',
      "x = _G['GameTooltip']", TOOLTIP_ANCHOR .. "(t, f)", "GameTooltip_Hide()", "GameTooltipTextLeft1:Hide()",
      'frame:GetObjectType() ~= "GameTooltip"' }) do
      for _, file in ipairs({ "RingFlyout.lua", "Core.lua", "Rings.lua", "RingEditor.lua",
        "RingEditorPlacePanel.lua" }) do
        assert.is_truthy(TooltipUse(file, bad), file .. ": " .. bad)
        assert.is_truthy(TooltipUse(file, TOOLTIP_TYPE_CHECK .. "\n" .. bad), file .. ": " .. bad)
      end
    end
    for _, file in ipairs({ "Rings.lua", "Core.lua", "RingFlyout.lua" }) do
      assert.equal(TOOLTIP, TooltipUse(file, TOOLTIP_TYPE_CHECK), file)
    end
    assert.equal("GameTooltip_Hide", TooltipUse(TOOLTIP_FILE, "GameTooltip_Hide()"))
    assert.equal("GameTooltipTextLeft1", TooltipUse(TOOLTIP_FILE, "GameTooltipTextLeft1:Hide()"))
    assert.is_nil(TooltipUse(TOOLTIP_FILE, "GameTooltip[name](GameTooltip) " .. TOOLTIP_ANCHOR .. "(a, b)"))
    assert.is_nil(TooltipUse(EDITOR_TOOLTIP_FILE, "GameTooltip[name](GameTooltip)"))
    assert.equal(TOOLTIP_ANCHOR, TooltipUse(EDITOR_TOOLTIP_FILE, TOOLTIP_ANCHOR .. "(a, b)"))
    assert.equal("GameTooltip_Hide", TooltipUse(EDITOR_TOOLTIP_FILE, "GameTooltip_Hide()"))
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

  it("RingEditorTooltip.lua only makes its listed calls, and never hooks, scripts or writes (spec 033)", function()
    local text = Read(EDITOR_TOOLTIP_FILE)
    local found = TooltipFileUse(text, EDITOR_TOOLTIP_FILE)
    assert.is_nil(found, EDITOR_TOOLTIP_FILE .. ": " .. tostring(found))
    local line = TOOLTIP_RULES[EDITOR_TOOLTIP_FILE].lines[1]
    local at, stop = text:find("\n" .. line .. "\n", 1, true)
    assert.equal("missing: " .. line, TooltipFileUse(text:sub(1, at) .. text:sub(stop), EDITOR_TOOLTIP_FILE))
    -- Not vacuous: each listed method is used.
    for _, name in ipairs({ "GetOwner", "SetOwner", "SetPoint", "ClearAllPoints", "SetText", "SetSpellByID",
      "SetItemByID", "AddLine", "Show", "Hide" }) do
      assert.is_truthy(text:find('"' .. name .. '"', 1, true), name)
    end
    for _, bad in ipairs({ line, 'pcall(CallTooltip, "SetScript")', 'pcall(CallTooltip, "HookScript")',
      'pcall(CallTooltip, "ClearLines")', 'pcall(CallTooltip, "SetParent")', 'pcall(CallTooltip, "SetToyByItemID")',
      'hooksecurefunc(GameTooltip, "Show", f)', "local t = GameTooltip", "GameTooltip.x = 1", "GameTooltip:Hide()",
      "GameTooltip_SetDefaultAnchor(a, b)", "owner.x = 1", "owner[x] = 1", "owner:Hide()", "ns.Other = f",
      "function RingFlyoutTooltip.Hidden(root)\nend", 'CreateFrame("Frame")', "rawset(owner, a, b)",
      'pcall(CallTooltip, "Set" .. "Text")', "pcall(CallTooltip, 'SetText')" }) do
      assert.is_truthy(TooltipFileUse(text .. "\n" .. bad .. "\n", EDITOR_TOOLTIP_FILE), bad)
    end
  end)

  it("no ring editor file names Blizzard's stepper or dropdown templates", function()
    local checked = 0
    for _, file in ipairs(AllFiles()) do
      if IsEditorFile(file) then
        checked = checked + 1
        local found = StepperTemplateUse(Read(file))
        assert.is_nil(found, file .. " names " .. tostring(found))
      end
    end
    -- RingEditor, State, AddPicker, Place, Drag, Style, Art, Tooltip, PlacePanel, List, Popup, WindowParts,
    -- WindowFocus, WindowKeys, SettingsWindow, SettingsSelect, SettingsDefaults, FlightListPanel, WhatsNew
    assert.equal(19, checked)
  end)

  -- Spec 024 AC19: the rows' old mouse-over art. Plain text, comments included.
  local NAV_HIGHLIGHT = "auctionhouse-nav-button-highlight"
  local function NavHighlightUse(text) return text:find(NAV_HIGHLIGHT, 1, true) ~= nil end

  it("no ring editor file names the old row mouse-over art (spec 024 AC19)", function()
    local checked = 0
    for _, file in ipairs(AllFiles()) do
      if IsEditorFile(file) then
        checked = checked + 1
        assert.is_false(NavHighlightUse(Read(file)), file)
      end
    end
    -- RingEditor, State, AddPicker, Place, Drag, Style, Art, Tooltip, PlacePanel, List, Popup, WindowParts,
    -- WindowFocus, WindowKeys, SettingsWindow, SettingsSelect, SettingsDefaults, FlightListPanel, WhatsNew
    assert.equal(19, checked)
  end)

  it("the old mouse-over art check catches the name in code and comments", function()
    for _, bad in ipairs({ 'local ROW_HOVER_ATLAS = "' .. NAV_HIGHLIGHT .. '"', "-- " .. NAV_HIGHLIGHT,
      "t:SetAtlas('" .. NAV_HIGHLIGHT .. "')" }) do
      assert.is_true(NavHighlightUse("local x = 1\n" .. bad .. "\n"), bad)
    end
    for _, good in ipairs({ 'local ROW_SELECTED_ATLAS = "auctionhouse-nav-button-select"',
      "-- the gray band (common-dropdown-customize-mouseover)" }) do
      assert.is_false(NavHighlightUse(good), good)
    end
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

  it("no file uses a Settings dropdown", function()
    local all, checkedSettings = AllFiles(), false
    for _, file in ipairs(all) do
      checkedSettings = checkedSettings or file == "Settings.lua"
      local found = SettingsDropdownUse(Read(file))
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
    assert.is_true(checkedSettings)
  end)

  it("the Settings dropdown check flags each name under any alias, and allows comments and other names", function()
    for _, name in ipairs({ "CreateDropdown", "CreateDropdownInitializer", "CreateDropdownOptionInserter",
      "CreateControlTextContainer", "InitDropdown", "SetupCVarDropdown", "SetupModifiedClickDropdown",
      "SettingsDropdownControlTemplate", "CreateSettingsCheckboxDropdownInitializer" }) do
      for _, bad in ipairs({ "Settings." .. name .. "(cat)", "local init = api." .. name .. "(cat, setting)",
        "local make = Settings." .. name, 'api["' .. name .. '"](cat)', "pcall(api." .. name .. ", cat)",
        "local x = " .. name .. " -- a comment", "-- a comment\n" .. name .. "()" }) do
        local found = SettingsDropdownUse(bad)
        assert.is_truthy(found, bad)
        assert.is_truthy(name:find(found, 1, true), bad)
      end
      assert.is_nil(SettingsDropdownUse("-- never api." .. name .. "\nlocal x = 1 -- " .. name), name)
    end
    for _, good in ipairs({ "api.CreateCheckbox(cat, setting, tip)", "api.RegisterProxySetting(cat)",
      '"common-dropdown-icon-back"', "-- No dropdowns: a Settings dropdown", "Dropdown", "SetupStyleRow()" }) do
      assert.is_nil(SettingsDropdownUse(good), good)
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
    AssertClean("BarReaderUse", function(_, code) return BarReaderUse(code) end, { [BAR_READER] = text })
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

-- Spec 023 item 7 (AC30): these checks, with WrapUse, limit ordinary changes and common disguised ones to
-- what RingBarWatch.lua puts on Blizzard's buttons, the snippets and our header. They read every Lua, XML
-- and TOC file in Sofabound/, listed in the TOC or not. Comments don't count. To change a listed line on
-- purpose, review it against spec 023, then change the list.
--
-- They only read text, so they can't stop deliberately hidden code. These get past them, and need a
-- human review:
--  * A name built from a variable or by a function (string.char, :format, gsub, :upper, table.concat),
--    in pieces kept in separate locals, or joined inside a snippet's own text.
--  * Code built as text and run with loadstring or RunScript.
--  * Our modules or header reached indirectly: through RingDisplay.lua's `ring`, through a replaced or
--    hooked client function that's given or returns one (CreateFrame, say), or found some other way
--    than the names in NAMES. Parameters and returned values aren't followed.
--  * A listed line that's moved, or whose other names mean something else there.
--  * Code in XML that's hidden some other way than a join, an escape or a character code.
--    The camera hold checks below also allow only one XML file, with exactly the reviewed content.
-- For the file's own "...", VarargUse finds every use in a Lua file after the approved first line,
-- however it's written, because the compiler decides. It uses LuaJIT's compiler, not the client's. It
-- doesn't look inside text run as code (which can only be given the file's "..." by a use it finds),
-- or follow `ns` after the first line. AliasUse checks how `ns` is used.
-- The runtime tests (the fingerprints in ring_spec.lua, and BarWraps and the header test in
-- ring_bar_watch_spec.lua) don't depend on how a change is written, but they only see what the code
-- they run does.
describe("watched bar button code static checks (spec 023 AC30)", function()
  -- Lua patterns for the names only NAME_LINES may use, in strings too:
  --  * every snippet, the watched flag, the module, its Wrap, Ring.WatchBars (and Rings.lua's own
  --    WatchBars);
  --  * the session attributes the bar snippets read. Only the snippets may change them. If other code
  --    did, a press could leave its ring open, or close a newer one. `session` must be in quotes, so
  --    messages can use the word;
  --  * the header's own snippets, GetHeader (only tests call it), and the functions that take the header
  --    or could be hooked to get it;
  --  * ways to find the header without those (it's an unnamed child of UIParent), or `ns` without the
  --    file's first line (C_AddOns.GetAddOnLocalTable, which needs that TOC field).
  local NAMES = { "_SNIPPET", "BAR_PRE", "BAR_POST", "bars%-watched", "RingBarWatch", "WatchBars",
    "%f[%w_]Wrap%f[^%w_]", "[%[\"']session[%]\"']", "opener%-index", "_ring%-", "_onstate", "GetHeader",
    "SecureHandler", "StateDriver", "GetChildren", "EnumerateFrames", "GetAddOnLocalTable",
    "AllowAddOnTableAccess" }
  -- The same, in one file only: Ring.lua's local `header`, the function that makes it, and its
  -- OnAttributeChanged hook (spec 026 F3), which is given the header.
  local FILE_NAMES = { ["Ring.lua"] = { "%f[%w_]header%f[^%w_]", "EnsureHeader", "OnHeaderAttributeChanged" } }
  local ENSURE_HEADER = [=[
local function EnsureHeader()
  if header then
    return header
  end
  local frame = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  frame:SetAttribute("_ring-hide", Ring.HIDE_SNIPPET)
  frame:SetAttribute("_ring-close", Ring.CLOSE_SNIPPET)
  frame:SetAttribute("_ring-closeall", Ring.CLOSE_ALL_SNIPPET)
  frame:SetAttribute("_onstate-ringblock", Ring.STATE_SNIPPET)
  frame:SetAttribute("ring-count", 0)
  frame:SetAttribute("rings-enabled", wantEnabled)
  frame:SetAttribute("flick-enabled", wantFlick)
  frame:SetAttribute("press-enabled", wantPress)
  frame:SetAttribute("leave-form-text", leaveFormText)
  frame:SetAttribute("stick-index", stickIndex)
  frame:HookScript("OnAttributeChanged", OnHeaderAttributeChanged)
  header = frame
  NewFlickButtons()
  NewUseButton()
  RegisterStateDriver(frame, "ringblock", Ring.STATE_DRIVER)
  return frame
end]=]
  -- Spec 026 F3: the header's OnAttributeChanged hook gets the header as its first argument, so its whole
  -- text is fixed here (any change to it fails NameUse). It must only read `opener-index`'s change and
  -- tell RingFlick.SessionChanged; review any change against spec 026 F3 and AC30.
  local ON_HEADER_ATTRIBUTE_CHANGED = [=[
local function OnHeaderAttributeChanged(_, name, value)
  if name ~= "opener-index" then
    return
  end
  local flick = ns.RingFlick
  if type(flick) == "table" and type(flick.SessionChanged) == "function" then
    xpcall(flick.SessionChanged, ReportHookError, value ~= nil)
  end
end]=]
  local WATCH_BARS = [=[
function Ring.WatchBars()
  if not header or InCombatLockdown() then
    return false
  end
  local watch = ns.RingBarWatch
  if not header:GetAttribute("bars-watched") and type(watch) == "table" and watch.Wrap(header) then
    header:SetAttribute("bars-watched", true)
  end
  return header:GetAttribute("bars-watched") == true
end]=]
  local WHEN_TO_WATCH = [=[
local function WatchBars()
  if barsReady and status == "ready" and #ordered > 0 and Rings.IsEnabled() then
    ns.Ring.WatchBars()
  end
end]=]
  local NAME_LINES = {
    ["Sofabound.toc"] = { BAR_WATCHER },
    -- All of this file's code must also match WATCHER_COPY.
    [BAR_WATCHER] = { "local RingBarWatch = {}", "ns.RingBarWatch = RingBarWatch", WATCHER_WRAP,
      WATCHER_CHECK, "function RingBarWatch.Wrap(header)" },
    ["CameraHold.lua"] = { "  HideAll(made:GetChildren())" },
    ["Ring.lua"] = {
      "Ring.HIDE_SNIPPET = [[", "Ring.CLOSE_ALL_SNIPPET = [[", "Ring.CLOSE_SNIPPET = [[",
      "Ring.STATE_SNIPPET = [[", "Ring.PRE_CLICK_SNIPPET = [[", "Ring.CLOSE_CLICK_SNIPPET = [[",
      "Ring.BAR_PRE_SNIPPET = [[", "Ring.BAR_POST_SNIPPET = [[", "Ring.FLICK_SNIPPET = [[",
      "Ring.USE_SNIPPET = [[",
      -- Inside the snippets, which the fingerprints cover too.
      '  if use or not owner:GetAttribute("bars-watched") then',
      '  owner:SetAttribute("session", (tonumber(owner:GetAttribute("session")) or 0) + 1)',
      'if down ~= true or not owner:GetAttribute("bars-watched") or not owner:GetAttribute("opener-index") '
        .. "then return end",
      'return nil, owner:GetAttribute("session")',
      'if owner:GetAttribute("opener-index") and owner:GetAttribute("session") == message then',
      'self:SetAttribute("opener-index", nil)',
      'if index == tonumber(self:GetAttribute("opener-index")) then',
      '  owner:SetAttribute("opener-index", index)',
      '  self:RunAttribute("_ring-hide", i)', '  self:RunAttribute("_ring-hide", index)',
      { '  self:RunAttribute("_ring-closeall")', 2 }, { '  owner:RunAttribute("_ring-closeall")', 2 },
      { 'owner:RunAttribute("_ring-close", self:GetAttribute("ring-index"))', 2 },
      -- The flick (spec 026 T2) and A (spec 043) snippets read the session's opener and close it after a use.
      { 'local index = tonumber(owner:GetAttribute("opener-index"))', 2 },
      { 'owner:RunAttribute("_ring-close", index)', 2 },
      -- Where the snippets and the header are used.
      "local header", ENSURE_HEADER, "  EnsureHeader()", "function Ring.GetHeader()\n  return header\nend",
      WATCH_BARS, OWN_WRAPS[1], OWN_WRAPS[2],
      '  local index = header and tonumber(header:GetAttribute("stick-index"))',
      -- Spec 026 T2, F5: the flick buttons' framerefs and wraps (in one loop), and Ring.GetFlickAim's reads.
      '    SecureHandlerSetFrameRef(header, "ring-flick-" .. key, flick)', OWN_WRAPS[3],
      '  local aim = header and header:GetAttribute("flick-aim")',
      '    if header:GetAttribute("flick-key-" .. name) then',
      -- Spec 043: the A button's frameref and wrap, the mode flag, and the reads of both press attributes.
      '  SecureHandlerSetFrameRef(header, "ring-use", use)', OWN_WRAPS[4],
      '    header:SetAttribute("press-enabled", wantPress)', '  if header:GetAttribute("press-open") then',
      '  return header ~= nil and header:GetAttribute("press-enabled") == true',
      '  if header and header:GetAttribute("leave-form-text") ~= text then', -- spec 044
      '    header:SetAttribute("leave-form-text", text)',
      '  return header ~= nil and header:GetAttribute("press-open") == true',
      "  SecureHandlerExecute(header, 'self:RunAttribute(\"_ring-close\", ' .. ring.index .. ')')",
      "    SecureHandlerExecute(header, 'self:RunAttribute(\"_ring-closeall\")')",
      "  if not header then", { "  if header then", 5 },
      '  return self.index == tonumber(header:GetAttribute("opener-index"))',
      '      or not header:GetAttribute("rings-enabled")\n'
        .. '      or header:GetAttribute("state-ringblock") == "block" then',
      '  SecureHandlerSetFrameRef(button, "ring-frame", frame)',
      '  SecureHandlerSetFrameRef(button, "ring-close", close)',
      '  SecureHandlerSetFrameRef(close, "ring-button", button)',
      '  SecureHandlerSetFrameRef(header, "ring-" .. ringCount, button)',
      '  header:SetAttribute("ring-count", ringCount)',
      '    header:SetAttribute("rings-enabled", wantEnabled)',
      '    header:SetAttribute("flick-enabled", wantFlick)', -- spec 026 T1
      -- Spec 026 F3: the header hook (set in ENSURE_HEADER, whole text fixed) reacts only to the opener, and
      -- RingFlick.lua reads the session and flick flag through these two read-only functions (never the
      -- header itself).
      ON_HEADER_ATTRIBUTE_CHANGED,
      '  return header ~= nil and header:GetAttribute("opener-index") ~= nil',
      '  return header ~= nil and header:GetAttribute("flick-enabled") == true',
      '    header:SetAttribute("stick-index", stickIndex)',
    },
    ["Rings.lua"] = { WHEN_TO_WATCH, { "  WatchBars()", 2 }, "    WatchBars()", "      WatchBars()",
      "  " .. WRAP_API_CHECK, '  "RegisterStateDriver", "CreateFrame",' },
  }

  --- The first line of `file`'s code that uses one of NAMES or its FILE_NAMES and isn't listed, a listed
  --  one that's missing, or nil.
  local function NameUse(file, text)
    local code, missing = TakeLines((ReadCode(file, text)), NAME_LINES[file])
    if not code then return missing end
    for _, names in ipairs({ NAMES, FILE_NAMES[file] or {} }) do
      for _, name in ipairs(names) do
        local line = LineWith(code, name)
        if line then return line end
      end
    end
    return nil
  end

  -- Lines that may use `ns` or `Ring` without reading a named field from it.
  local ALIAS_LINES = {
    ["Ring.lua"] = { "local Ring = {}", "ns.Ring = Ring" },
    [BAR_WATCHER] = { "local Ring = ns.Ring" },
    ["RingDisplay.lua"] = {
      "  local ring = ns.Ring\n  local index = ring and ring.GetStickIndex and ring.GetStickIndex()",
      -- Spec 026 T3: the display reads the flick's remembered aim; a missing Ring or function
      -- falls back to the live stick. (ReadCode empties the strings, so "table" reads as "".)
      '  local ring = ns.Ring\n  local get = type(ring) == "" and ring.GetFlickAim' },
    -- Spec 043: a missing Ring module or function leaves A and B with the dialog.
    ["AHBuyConfirm.lua"] = { '  if type(ns.Ring) ~= "" or not IsFunction(ns.Ring.IsPressOpen) then return false end' },
    -- Spec 026 T1: a missing Ring module or function changes nothing.
    -- (ReadCode empties the strings, so "table" and "function" read as "".)
    -- Spec 026 F3: the same for its two reads of the session (Ring.IsSessionOpen, Ring.IsFlickEnabled).
    ["RingFlick.lua"] = { '  if type(ns.Ring) == "" and type(ns.Ring.SetFlickEnabled) == "" then',
      '  if type(ns.Ring) ~= "" or type(ns.Ring.IsSessionOpen) ~= "" then',
      '  if type(ns.Ring) ~= "" or type(ns.Ring.IsFlickEnabled) ~= "" then',
      '  if type(ns.Ring) == "" and type(ns.Ring.SetPressEnabled) == "" then', -- spec 043
      '  if type(ns.Ring) ~= "" or type(ns.Ring.IsPressEnabled) ~= "" then' },
  }

  --- The first use of `ns` or `Ring` in `file`'s code (strings don't count) that could reach a snippet
  --  or the module without naming it, or nil: anything but `ns.Name` and `Ring.Name`, so another name
  --  for either, `ns[key]`, `pairs(Ring)`, `ns.Ring[key]` or replacing `ns.Ring`. Each file gets `ns`
  --  from its first line (see VarargUse).
  local function AliasUse(file, text)
    local _, bare = ReadCode(file, text)
    local code, missing = TakeLines(bare, ALIAS_LINES[file])
    if not code then return missing end
    code = code:gsub("^\nlocal _, ns = %.%.%.\n", "\n"):gsub("^\nlocal addonName, ns = %.%.%.\n", "\n")
    for _, name in ipairs({ "ns", "Ring" }) do
      for at in code:gmatch("%f[%w_]" .. name .. "%f[^%w_]()") do
        if not code:find("^%s*%.%s*[%a_]", at) then return name .. code:match("^[^\n]*", at) end
      end
    end
    return LineWith(code, "%f[%w_]Ring%s*=%f[^=]")
  end

  --- The first line of `file` that uses the file's own "..." (which holds `ns`) after its first line of
  --  code, `local _, ns = ...` or `local addonName, ns = ...`, or nil. The compiler decides. The rest of
  --  the file is compiled, but never run, inside a function declared without "...". There, the file's
  --  "..." is an error, but the "..." of a function declared with it isn't. The whole file must compile
  --  on its own too, so it can't close that function early. Any "..." in XML is flagged.
  local function VarargUse(file, text)
    local kind = file:lower():match("%.(%a+)$")
    if kind == "toc" then return nil end
    if kind == "xml" then return LineWith((ReadCode(file, text)), "%.%.%.") end
    local code = CommentFree(text)
    local ok, problem = loadstring(code, "=" .. file)
    if not ok then return "doesn't compile: " .. problem end
    local first = code:match("^%s*local _, ns = %.%.%.[ \t\r]*\n")
      or code:match("^%s*local addonName, ns = %.%.%.[ \t\r]*\n") or ""
    ok, problem = loadstring(first .. "return function() " .. code:sub(#first + 1) .. "\nend", "=" .. file)
    if ok then return nil end
    local number = problem:find("outside a vararg function", 1, true) and tonumber(problem:match(":(%d+):"))
    local count = 0
    for line in (code .. "\n"):gmatch("([^\n]*)\n") do
      count = count + 1
      if count == number then return line end
    end
    return problem
  end

  -- Lines that may use _G in any way but `_G.Name` and `local _G = _G`. Most look up a name from our own
  -- tables and fixed names, or RingData.Names. The rest pass _G to Util.Text or RingBarLayout, which only read
  -- Blizzard's text.
  local GLOBAL_LINES = {
    ["AHBuyConfirm.lua"] = { "  local ah = _G[AH_FRAME_NAME]" },
    ["AHSearchShortcuts.lua"] = { "  local ah = _G[AH_FRAME_NAME]" }, -- spec 028: ResolveSetup
    ["AHSellPlace.lua"] = { "  local ah = _G[AH_FRAME_NAME]" }, -- spec 029: ResolveSetup
    ["AHXShortcuts.lua"] = { "  local ah = _G[AH_FRAME_NAME]" }, -- spec 034: ResolveSetup
    ["FlightList.lua"] = { '  return _G["TaxiButton" .. index]' }, -- spec 039: Blizzard's flight points
    ["FlightListPanel.lua"] = { -- spec 039: Blizzard's flight map and footer texts, read only
      "local function Text(name, fallback) return ns.Util.Text(_G, name, fallback) end" },
    ["Ring.lua"] = {
      "  local ring = byButton[_G[names.button]]",
      "      and _G[names.close] == ring.closeButton then",
      "  if _G[names.button] ~= nil or _G[names.close] ~= nil then",
      "    if _G[Ring.FLICK_NAMES[key]] ~= nil then", -- spec 026 T2, F5
      "  if _G[Ring.USE_NAME] ~= nil then", -- spec 043
    },
    ["RingBarActions.lua"] = {
      '  return ns.Util.Text(_G, "UNKNOWN", RingBarActions.UNKNOWN_FALLBACK)',
      'local function CombatText() return ns.Util.Text(_G, "ERR_NOT_IN_COMBAT", RingBarActions.COMBAT_FALLBACK) end',
      "  if Layout.IsBindableID(id) then return Layout.InvalidSlotText(_G) end",
      "  return Layout.LockedText(id, _G) or Layout.InvalidSlotText(_G)",
      "  if thing.ringID then return Layout.FailureText(thing.ringID, _G) end",
      "  return Layout.ActionFailureText(thing.name, _G)",
      '  return ns.Util.Text(_G, "ERR_GAMEPAD_CANNOT_CLEAR_ACTION", RingBarActions.CANT_UNBIND_FALLBACK)',
    },
    ["RingDisplay.lua"] = { "  local api = _G[space]", "  local color = _G[name]" },
    ["RingEditor.lua"] = { -- Blizzard's DELETE, EMPTY, SETTINGS and footer labels, read only
      "  ControllerUI.SetFooterPrompts(footer, RingEditorState.Prompts(state, Context(rings), _G), refreshLook)",
      '  slot.empty:SetText(ns.Util.Text(_G, "EMPTY", "Empty"))',
      '  local label = name == "delete" and ns.Util.Text(_G, "DELETE", RingEditor.BUTTON_LABELS.delete)',
      '  local button = WindowParts.NewRedButton(frame, at.w, BUTTON_H, '
        .. 'ns.Util.Text(_G, "SETTINGS", "Settings"))',
    },
    ["RingEmotes.lua"] = { -- spec 030: the walk over Blizzard's EMOTEn globals, read only
      '    local token = PlainString(_G["EMOTE" .. i .. "_TOKEN"])',
      '      local name = NameFromCommand(_G["EMOTE" .. i .. "_CMD1"])',
    },
    ["RingEditorPlace.lua"] = {
      "  Internal.Print(text(ring.id, page, id, _G))",
    },
    ["RingEditorPlacePanel.lua"] = { -- spec 033: Blizzard's dialog and footer text
      "local function Text(entry) return ns.Util.Text(_G, entry[1], entry[2]) end" },
    ["RingEditorAddPicker.lua"] = { -- spec 033 T8: Forever's MOUNTS, PET_JOURNAL and TOY_BOX tab names, read only
      "  if TAB_GLOBALS[name] then return ns.Util.Text(_G, TAB_GLOBALS[name], fallback) end" },
    ["RingEditorPopup.lua"] = { -- spec 033: Blizzard's OKAY, CANCEL, YES and NO labels
      "local function Text(name, fallback) return ns.Util.Text(_G, name, fallback) end" },
    ["RingHint.lua"] = { -- spec 043: Blizzard's Use and Close prompt labels, read only
      '  local close = Text(_G, "FRAME_ACTION_CLOSE", Text(_G, "CLOSE", "Close"))',
      '    { label = Text(_G, "CONTEXT_ACTION_LABEL_USE", "Use"), enabled = true },' },
    ["RingEditorStyle.lua"] = { '  return ns.Util.Text(_G, "DEFAULT", "Default")' },
    ["RingPicker.lua"] = { "  local api = _G[space]" },
    ["Core.lua"] = { "  local api = _G[space]" }, -- ns.CallAPI
    ["Rings.lua"] = { { '    if type(_G[name]) ~= "function" then', 2 } },
    ["SettingsDefaults.lua"] = { -- spec 038: Blizzard's dialog button labels, read only
      "local function Text(name, fallback) return ns.Util.Text(_G, name, fallback) end" },
    ["SettingsWindow.lua"] = { -- spec 038: Blizzard's SETTINGS_DEFAULTS and footer labels, read only
      "    ControllerUI.SetFooterPrompts(footer, SettingsState.Prompts(state, CanGoBack(), _G), refreshLook)",
      '  local text = ns.Util.Text(_G, "SETTINGS_DEFAULTS", "Defaults")' },
    ["StickScroll.lua"] = { "  local window = _G[entry.frameName]", "  local window = _G[rec.entry.frameName]" },
    ["TabSwitch.lua"] = { "  local window = _G[entry.frameName]" },
    ["WhatsNew.lua"] = { -- spec 041: Blizzard's CLOSE label, read only
      '  local text = ns.Util.Text(_G, "CLOSE", "Close")' },
  }
  -- Strings that may contain a secure handler or wrapping name, each once: the header's template, and
  -- Rings.lua's check that the functions exist.
  local HANDLER_STRINGS = {
    ["Ring.lua"] = { "SecureHandlerStateTemplate" },
    ["Rings.lua"] = { "SecureHandlerWrapScript", "SecureHandlerExecute", "SecureHandlerSetFrameRef" },
  }

  --- The first thing in `file`'s code that could disguise a call to a secure handler function, or nil: a
  --  string that has one's name or the start of it, also when joined from plain strings with "..", an
  --  unlisted use of _G (see GLOBAL_LINES), or getfenv or setfenv. Broader bans on "..", gsub and
  --  :format would flag a lot of ordinary code. See above for what gets past this.
  local function DisguiseUse(file, text)
    local full, _, values = ReadCode(file, text)
    local left = {}
    for _, value in ipairs(HANDLER_STRINGS[file] or {}) do left[value] = true end
    for _, value in ipairs(values) do
      if left[value] then
        left[value] = nil
      elseif value:find("SecureHandler", 1, true) or value:find("WrapScript", 1, true)
        or value:find("[Uu]nwrap") then
        return value
      end
    end
    if next(left) then return "missing: " .. next(left) end
    local code, missing = TakeLines(full, GLOBAL_LINES[file])
    if not code then return missing end
    code = code:gsub("\nlocal _G = _G%f[\n]", "\n")
    for at in code:gmatch("%f[%w_]_G%f[^%w_]()") do
      if not code:find("^%s*%.%s*[%a_]", at) then return "_G" .. code:match("^[^\n]*", at) end
    end
    return code:match("%f[%w_][gs]etfenv%f[^%w_]")
  end

  it("the checks read every file in the TOC, and every file with listed lines", function()
    local files = AddonFiles()
    for _, file in ipairs(wow.TocFiles()) do assert.is_truthy(files[file], file) end
    for _, list in ipairs({ NAME_LINES, ALIAS_LINES, GLOBAL_LINES, HANDLER_STRINGS }) do
      for file in pairs(list) do assert.is_truthy(files[file], file) end
    end
  end)

  local CHECKS = { NameUse = NameUse, AliasUse = AliasUse, VarargUse = VarargUse, DisguiseUse = DisguiseUse }
  for name, check in pairs(CHECKS) do
    it(name .. " finds nothing in any Lua, XML or TOC file", function() AssertClean(name, check, AddonFiles()) end)
  end

  it("each check's failure names the check, what to do, the file and what it found", function()
    local bads = {
      BarFrameUse = { BarFrameUse, "x(" .. BAR_FRAME .. ")", BAR_FRAME },
      BarReaderUse = { function(_, text) return BarReaderUse(text) end, "-- x", "missing line: " },
      BarWatcherUse = { function(_, text) return BarWatcherUse(text) end, "-- x", "missing: " },
      SlotReaderUse = { function(_, text) return SlotReaderUse(text) end, "-- x", "missing: " },
      WrapUse = { WrapUse, "f:UnwrapScript()", "UnwrapScript" },
      NameUse = { NameUse, "ns.Ring.WatchBars()", "ns.Ring.WatchBars()" },
      AliasUse = { AliasUse, "local r = ns.Ring", "Ring" },
      VarargUse = { VarargUse, "x()\nlocal unit = ...", "local unit = ..." },
      DisguiseUse = { DisguiseUse, "_G[key]()", "_G[key]()" },
    }
    for name, help in pairs(CHECK_HELP) do
      assert.is_truthy(bads[name], name)
      local use, text, found = unpack(bads[name])
      local ok, message = pcall(AssertClean, name, use, { ["New.lua"] = text, ["Other.lua"] = text })
      message = type(message) == "table" and message.message or message
      message = tostring(message)
      assert.is_false(ok, name)
      for _, part in ipairs({ name .. ": " .. help, "New.lua: " .. found, "Other.lua: " .. found }) do
        assert.is_truthy(message:find(part, 1, true), name .. ": " .. part .. "\n" .. message)
      end
      AssertClean(name, function() return nil end, { ["New.lua"] = text })
    end
    for name, list in pairs({ NameUse = "NAME_LINES", AliasUse = "ALIAS_LINES", DisguiseUse = "GLOBAL_LINES",
      WrapUse = "OWN_WRAPS" }) do
      assert.is_truthy(CHECK_HELP[name]:find(list, 1, true), name)
    end
    assert.is_truthy(CHECK_HELP.DisguiseUse:find("HANDLER_STRINGS", 1, true))
  end)

  it("the name check flags reads, writes, calls, strings, joins and escapes in every kind of file", function()
    for _, name in ipairs({ "BAR_PRE_SNIPPET", "BAR_POST_SNIPPET", "PRE_CLICK_SNIPPET", "CLOSE_ALL_SNIPPET",
      "FLICK_SNIPPET" }) do
      for _, bad in ipairs({ "local s = ns.Ring." .. name, "ns.Ring." .. name .. ' = "x"',
        'r["' .. name .. '"] = ""', "rawset(r, '" .. name .. "', x)", "r[ [[" .. name .. "]] ]", "-- fine\nx." .. name,
        'r["' .. name:sub(1, 5) .. '" .. "' .. name:sub(6) .. '"] = ""' }) do
        for _, file in ipairs({ "Settings.lua", "New.lua", "Other.xml" }) do
          if file ~= "Other.xml" or not bad:find('" .. "', 1, true) then
            assert.is_truthy(NameUse(file, bad), file .. " " .. bad)
          end
        end
      end
    end
    local bads = {
      'h:SetAttribute("bars-watched", true)', 'h:SetAttribute("bars-watched", nil)', "h:GetAttribute('bars-watched')",
      [[h:SetAttribute("bars-" .. 'watched', true)]], 'local key = ("bars-" .. --[[ x ]]\n ("watched"))',
      'SecureHandlerExecute(h, [[self:SetAttribute("bars-watched", true)]])', 'x("\\98ars-watched")',
      'x("bars\\-watched")', 'x("--") h:SetAttribute("bars-watched", true)',
      '--[[ x\n]] h:SetAttribute("bars-watched", true)', '-- x\rh:SetAttribute("bars-watched", true)',
      '--[==[ ]] ]==] h:SetAttribute("bars-watched", true)',
      "ns.RingBarWatch.Wrap(h)", "ns.RingBarWatch = {}", 'ns["RingBarWatch"]', "local w = watch.Wrap",
      'watch["Wrap"](h)', "watch . Wrap(h)", "watch.Wrap = x", "function watch.Wrap() end", "ns.Ring.WatchBars()",
      "local f = Ring.WatchBars", 'Ring["WatchBars"]()', "ns.Ring.WatchBars = x", "Rings.WatchBars()",
      'h:SetAttribute("session", 1)', "h:SetAttribute('session', nil)", "h:GetAttribute([[session]])",
      "x([=[session]=])", 'x("ses" .. "sion")', "SecureHandlerExecute(h, [[self:SetAttribute('session', 1)]])",
      'ns.Ring.GetHeader():SetAttribute("_ring-closeall", "")', "SecureHandlerExecute(ns.Ring.GetHeader(), body)",
      'ns.Ring.GetHeader():SetAttribute("opener-index", 1)', "local get = ns.Ring.GetHeader",
      'ns.Ring["GetHeader"]()', 'x["Get" .. "Header"]()', "ns.Ring.GetHeader = x",
      'x:SetAttribute("_ring-closeall", "")', 'x:SetAttribute("_ring-" .. part, "")', "x('_ring-hide')",
      'x:SetAttribute("_onstate-ringblock", "")', 'x:SetAttribute("opener-index", nil)',
      'x:SetAttribute("opener-" .. "index", 1)', "SecureHandlerExecute(x, body)", "SecureHandlerSetFrameRef(x, k, f)",
      'hooksecurefunc("RegisterStateDriver", f)', "UnregisterStateDriver(x, k)",
      'hooksecurefunc("SecureHandlerSetFrameRef", f)', "local all = { UIParent:GetChildren() }",
      "local frame = EnumerateFrames()", 'C_AddOns.GetAddOnLocalTable("Sofabound")',
    }
    local real = { "Ring.lua", "Rings.lua", BAR_WATCHER }
    for _, bad in ipairs(bads) do
      assert.is_truthy(NameUse("Settings.lua", bad), bad)
      for _, file in ipairs(real) do
        assert.is_truthy(NameUse(file, Read(file) .. "\n" .. bad .. "\n"), file .. " " .. bad)
      end
    end
    for _, bad in ipairs({ "return header", "ns.x = header", 'header:SetAttribute("shown-index", 1)', "header:Hide()",
      "function Ring.Other() return header end", "f(header)", "local h = EnsureHeader()" }) do
      assert.is_truthy(NameUse("Ring.lua", Read("Ring.lua") .. "\n" .. bad .. "\n"), bad)
    end
    for _, bad in ipairs({ "RingBarWatch.lua", "RingBarWatch.xml", "## X-Test: bars-watched",
      "## AllowAddOnTableAccess: 1" }) do
      assert.is_truthy(NameUse("Sofabound.toc", Read("Sofabound.toc") .. "\n" .. bad .. "\n"), bad)
      assert.is_truthy(NameUse("Other.toc", bad), bad)
    end
    assert.is_truthy(NameUse("Other.XML", "<OnLoad>ns.RingBarWatch.Wrap(self)</OnLoad>"))
  end)

  it("the name check needs each listed line, exactly as often as listed and unchanged", function()
    for file, list in pairs(NAME_LINES) do
      local code = ReadCode(file, Read(file))
      for _, entry in ipairs(list) do
        local line = type(entry) == "table" and entry[1] or entry
        -- The last one, because a listed function may have the same line.
        local at, stop = code:find("\n" .. line .. "\n", 1, true)
        assert.truthy(at, line)
        local after, last = code:find("\n" .. line .. "\n", stop, true)
        while after do
          at, stop = after, last
          after, last = code:find("\n" .. line .. "\n", stop, true)
        end
        -- One fewer, one more, and one changed.
        assert.equal("missing: " .. line, NameUse(file, code:sub(1, at) .. code:sub(stop)))
        assert.is_truthy(NameUse(file, code:sub(1, stop) .. line .. code:sub(stop)), line)
        assert.is_truthy(NameUse(file, code:sub(1, stop - 1) .. " x()" .. code:sub(stop)), line)
      end
    end
    local text = Read("Ring.lua")
    local changed, count = text:gsub("if not header or InCombatLockdown%(%) then", "if not header then", 1)
    assert.equal(1, count)
    assert.equal("missing: " .. WATCH_BARS, NameUse("Ring.lua", changed))
  end)

  it("the checks allow comments, similar names and ordinary code", function()
    for _, good in ipairs({
      "-- Ring.BAR_PRE_SNIPPET, `bars-watched`, RingBarWatch.Wrap, WatchBars and \"session\"",
      "--[[ ns.RingBarWatch.Wrap(h)\n_G[key] getfenv() ]] x()", "x() -- ns[key], Ring[key] and SecureHandlerWrapScript",
      'local text = "Closed for this session"', "label:SetWordWrap(true)", "WrapText(x)",
      'local text = "This session\'s over"', 'ns.Print("Ring " .. id)', 'local name = "SB Ring " .. id',
      "ns.Ring.SetEnabled(true)", "local open = ns.Rings.Get(id)", "Ring.New(record)", "ns.Core = x",
      "local api = _G.C_ToyBox", "\nlocal _G = _G\n", "if Ring.x == y then end", "local all = { ... }",
      "local header = f:CreateFontString()", "local shown = ring:IsOpen()",
      'local art = "a" .. "b"', 'local text = "It\'s " .. x .. "\\n"',
      "local a = b[c - 1] - d[ [[e]] ]", 'local dashes = "-- not a comment --" x()',
      "local long = [==[ a -- b\n]] c ]==] --[=[ d\n]] ]=] x()",
      -- A new, ordinary file.
      [=[
-- A new module.
local addonName, ns = ...
local _G = _G
local select, pcall, ipairs = select, pcall, ipairs
local New = {}
ns.New = New
local function Pass(ok, ...) if ok then return ... end end
function New.Call(fn, ...) return Pass(pcall(fn, ...)) end
ns.RegisterEvent("UNIT_AURA", function(...)
  local unit = ...
  for _, value in ipairs({ ... }) do ns.Print(select("#", ...) .. value) end
  if unit == "player" and not ns.Ring.IsOpen() then ns.Print("Once per session -- " .. addonName) end
end)
]=],
    }) do
      for name, check in pairs(CHECKS) do
        -- VarargUse needs whole files, which its own test covers.
        local found = (check ~= VarargUse or good:find("local addonName", 1, true))
          and check("Settings.lua", good .. "\n")
        assert.is_true(not found, name .. ": " .. good .. " -> " .. tostring(found))
      end
    end
    assert.is_nil(NameUse("Sofabound.toc", "# bars-watched\n" .. Read("Sofabound.toc") .. "\n# RingBarWatch.lua\n"))
    assert.is_nil(NameUse("Other.xml", "<!-- bars-watched\nWatchBars -->"))
    assert.is_nil(AliasUse("Core.lua", "-- x\n\nlocal addonName, ns = ... -- y\nns.x = 1"))
  end)

  it("the alias check flags other names for ns and Ring, keys and replacing either", function()
    for _, bad in ipairs({ "local r = ns.Ring", "local R = ns . Ring\n", "local a, b = ns.Ring, ns.Rings",
      "f(ns.Ring)", "for k in pairs(ns.Ring) do end", "ns.Ring[key] = x", "(ns.Ring)[key] = x", "local n = ns", "f(ns)",
      "ns[key] = x", 'ns["Ring"].x = 1', "rawset(ns, key, x)", "for k, v in pairs(ns) do end", "return Ring",
      "Ring[key] = x", "local t = { Ring }", "setmetatable(Ring, {})", "ns.Ring = {}", "ns.Ring = x.y",
      "ns.Ring --[[ x ]] = x",
      "ns.Ring\n= x", "ns.x() ns[key] = x", "Ring.x(Ring)",
      "x()\nlocal _, ns = ..." }) do
      assert.is_truthy(AliasUse("Settings.lua", bad), bad)
      for file in pairs(ALIAS_LINES) do
        assert.is_truthy(AliasUse(file, Read(file) .. "\n" .. bad .. "\n"), file .. " " .. bad)
      end
    end
    for file, list in pairs(ALIAS_LINES) do
      local _, bare = ReadCode(file, Read(file))
      for _, line in ipairs(list) do
        local at, stop = bare:find("\n" .. line .. "\n", 1, true)
        assert.equal("missing: " .. line, AliasUse(file, bare:sub(1, at) .. bare:sub(stop)))
      end
    end
  end)

  it("the vararg check flags every use of the file's own \"...\", and allows a function's own", function()
    local bads = { "local two = select(2, ...) for _, m in pairs(two) do m[k] = v end",
      "local two = ({ ... })[2]\ntwo[a][k] = v", "local two = { ... }", "local _, n = ...", "local n = (...)",
      "f(...)", "f(1, ...)", "x:y(...)", "x = function() end, ...", "do local _, n = ... end", "if ... then end",
      "for _, v in ipairs({ ... }) do end", "for _, v in pairs(select(2, ...)) do end", "t = { a = select(2, ...) }",
      "t[...] = 1", "local n = --[[ x ]] ...", "local d = '--' local _, n = ...", "x('a' .. (...))",
      "local n = function(...) return ... end, ...", "(function(...) local _, n = ... end)(...)",
      "local function f(...) end f(...)", "local n = select(2,\n...)", "return ...", "return select(2, ...)" }
    local goods = { "local function f(...) local unit = ... return unit end",
      "function x.f(a, ...) return g(a, ...) end",
      "f(function(_, ...) xpcall(g, h, ...) end)", "local f = function(...) return { ... }, select(2, ...) end",
      "local function f(...) return (function(...) return ... end)(...) end", "local text = '...' -- ...",
      "--[[ local _, n = ...\n]] x()", "local text = [[local _, n = ...]]", "local s = a .. b", "return x" }
    for _, first in ipairs({ "local _, ns = ...\n", "-- x\n\nlocal addonName, ns = ... -- y\n" }) do
      for _, bad in ipairs(bads) do assert.is_truthy(VarargUse("Settings.lua", first .. bad), bad) end
      for _, good in ipairs(goods) do
        assert.is_nil(VarargUse("Settings.lua", first .. good), good)
        assert.is_nil(VarargUse("Settings.lua", good), good)
      end
      -- Only the first line, as it is.
      for _, bad in ipairs({ first .. first, "x()\n" .. first, (first:gsub("%.%.%.", "(...)")),
        (first:gsub("ns = ", "n = ")), (first:gsub("%.%.%.", "... or {}")), first .. "or {}", first .. ", ..." }) do
        assert.is_truthy(VarargUse("Settings.lua", bad), bad)
      end
    end
    for _, file in ipairs({ "Settings.lua", "Ring.lua", "Rings.lua", BAR_WATCHER }) do
      for _, bad in ipairs(bads) do
        assert.is_truthy(VarargUse(file, Read(file) .. "\n" .. bad .. "\n"), file .. " " .. bad)
      end
    end
    assert.equal("local unit = ...", VarargUse("New.lua", "local _, ns = ...\n\n-- x\nlocal unit = ..."))
    for _, bad in ipairs({ "local x = (", "x() end local f = function(...) f(...)",
      "x() end, function(...) f(...)" }) do
      local found = VarargUse("New.lua", "local _, ns = ...\n" .. bad)
      assert.is_truthy(found and found:find("^doesn't compile: "), bad)
    end
    assert.is_truthy(VarargUse("Extra.xml", "<Script>local _, n = ...</Script>"))
    assert.is_nil(VarargUse("Extra.xml", "<!-- ... --><Script>x()</Script>"))
  end)

  it("the disguise check flags built names and global keys, and allows each listed line as often as listed",
    function()
      for _, bad in ipairs({ '_G["SecureHandlerWrap" .. "Script"](f)',
        '_G["Secure" .. "Handler" .. "Wrap" .. "Script"]',
        'x("SecureHandlerWr" .. rest)', "x('Secure' .. [[Handler]] .. rest)", 'x(("Secure") .. --[[ y ]]\n"HandlerX")',
        'x("\\83ecureHandlerWrapScript")', 'x("Secure\\HandlerWrapScript")', 'h["Wrap" .. "Script"](h)',
        'h["Un" .. "wrapScript"](h)', '("SecureHandler%s"):format(x)', 'local name = "SecureHandlerStateTemplate"',
        "_G[key]()", "_G [key]", "_G\n[key]", '_G["x"]', "local g = _G", "local _G, x = _G, y", "f(_G)",
        "rawget(_G, key)", "for k in pairs(_G) do end", "_G._G[key]", "_G.x(_G[key])",
        'CallAPI("_G", key)', "(_G)[key]",
        "getfenv(1)[key]", "getfenv()", "setfenv(f, t)", "_G.getfenv()", 'x["getfenv"]' }) do
        assert.is_truthy(DisguiseUse("Settings.lua", bad), bad)
        for file in pairs(HANDLER_STRINGS) do
          assert.is_truthy(DisguiseUse(file, Read(file) .. "\n" .. bad .. "\n"), file .. " " .. bad)
        end
      end
      for file, list in pairs(GLOBAL_LINES) do
        local code = ReadCode(file, Read(file))
        for _, entry in ipairs(list) do
          local line = type(entry) == "table" and entry[1] or entry
          local at, stop = code:find("\n" .. line .. "\n", 1, true)
          assert.truthy(at, line)
          assert.equal("missing: " .. line, DisguiseUse(file, code:sub(1, at) .. code:sub(stop)))
          assert.is_truthy(DisguiseUse(file, code:sub(1, stop) .. line .. code:sub(stop)), line)
          assert.is_truthy(DisguiseUse("Util.lua", line), line) -- a file with no listed lines
        end
      end
    end)
end)

-- Gamepad button handlers (spec 023 AC26): in game, they blocked jump and abilities even when they
-- returned true. Comments may name them. Names built at runtime get past this check.
local BUTTON_HANDLERS = { "OnGamePadButtonDown", "OnGamePadButtonUp", "EnableGamePadButton" }
-- Spec 023 AC28: the one exception. The camera hold's template has a button handler, so its file turns
-- button input off with exactly this line, once (its tests check that this comes first).
local HOLD_LUA, HOLD_XML = "CameraHold.lua", "CameraHold.xml"
local BUTTON_OFF_LINE = "\n  made:EnableGamePadButton(false)\n"

-- XML without its comments. Other files: Lua or TOC text without Lua comments.
local function StripFileComments(file, text)
  if file:find("%.xml$") then return (text:gsub("<!%-%-.-%-%->", "")) end
  return StripComments(text)
end

--- The first gamepad button handler name in `text`'s code (the contents of `file`), or nil. Only
--  HOLD_LUA may have BUTTON_OFF_LINE, once.
local function ButtonHandlerUse(text, file)
  local code = StripFileComments(file or "Any.lua", text)
  if file == HOLD_LUA then
    local first, last = code:find(BUTTON_OFF_LINE, 1, true)
    if first then code = code:sub(1, first) .. code:sub(last) end
  end
  for _, name in ipairs(BUTTON_HANDLERS) do
    if code:find(name, 1, true) then return name end
  end
  return nil
end

describe("gamepad button handler static checks (spec 023 AC26)", function()
  it("no file uses a gamepad button handler", function()
    for _, file in ipairs(wow.TocFiles()) do
      local found = ButtonHandlerUse(Read(file), file)
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
  end)

  it("the check flags each name in code, and allows comments and the stick handlers", function()
    for _, name in ipairs(BUTTON_HANDLERS) do
      for _, bad in ipairs({ 'f:SetScript("' .. name .. '", g)', "f:" .. name .. "(true)", "f." .. name .. " = g",
        'f["' .. name .. '"](f, true)', "pcall(f." .. name .. ", f, true)", "x() -- fine\nf:" .. name .. "()" }) do
        assert.equal(name, ButtonHandlerUse(bad), bad)
      end
      assert.is_nil(ButtonHandlerUse("-- never " .. name), name)
      assert.is_nil(ButtonHandlerUse("f:Hide() -- " .. name .. "(true)"), name)
    end
    for _, good in ipairs({ 'f:SetScript("OnGamePadStick", g)', "f:EnableGamePadStick(true)", "IsKeyDown(key)" }) do
      assert.is_nil(ButtonHandlerUse(good), good)
    end
  end)

  it("allows only the camera hold's one line that turns button input off (AC28)", function()
    local name = "EnableGamePadButton"
    local allowed = "x()" .. BUTTON_OFF_LINE .. "y()\n"
    assert.is_nil(ButtonHandlerUse(allowed, HOLD_LUA))
    for _, file in ipairs({ "Ring.lua", HOLD_XML, "Any.lua" }) do
      assert.equal(name, ButtonHandlerUse(allowed, file), file)
    end
    assert.equal(name, ButtonHandlerUse(allowed .. allowed, HOLD_LUA)) -- twice
    for _, args in ipairs({ "(true)", "(on)", "()", "(false, true)", "(not true)", "( false )", "(nil)" }) do
      assert.equal(name, ButtonHandlerUse((allowed:gsub("%(false%)", args)), HOLD_LUA), args)
    end
    for _, bad in ipairs({ "\n  other:EnableGamePadButton(false)\n", "\n  made.EnableGamePadButton(made, false)\n",
      "\n  pcall(made.EnableGamePadButton, made, true)\n", "\n  made:EnableGamePadButton(false) x()\n" }) do
      assert.equal(name, ButtonHandlerUse(bad, HOLD_LUA), bad)
    end
    assert.equal("OnGamePadButtonDown", ButtonHandlerUse(allowed .. 'f:SetScript("OnGamePadButtonDown", g)', HOLD_LUA))
    assert.equal("OnGamePadButtonDown", ButtonHandlerUse("<OnGamePadButtonDown>x()</OnGamePadButtonDown>", HOLD_XML))
  end)
end)

-- Spec 023 AC28: the camera hold's template and stick handler. These checks only read text: names
-- built at runtime get past them.
local WHEEL_NAMES = { "radialwheel", "processgamepadstickinput", "processgamepadbuttondown",
  "registerfortransitions", "endgamepadstickselection" }
-- The "Add slice" picker's own stick handler is out of scope. It's the only file allowed to have one.
local STICK_HANDLER_FILE = "ScrollList.lua"

--- The first Blizzard wheel name in `text`'s code (the contents of `file`), in any capitals, or nil.
--  HOLD_XML may name its parent template once.
local function WheelUse(file, text)
  local code = StripFileComments(file, text)
  if file == HOLD_XML then code = code:gsub('inherits="RadialWheelFrameTemplate"', "", 1) end
  code = code:lower()
  for _, name in ipairs(WHEEL_NAMES) do
    if code:find(name, 1, true) then return name end
  end
  return nil
end

--- How many times `text`'s code (the contents of `file`) names our own hold template, in any capitals,
--  strings included.
local function HoldTemplateCount(file, text)
  local code = StripFileComments(file:lower(), text):lower()
  return select(2, code:gsub("sofaboundcameraholdtemplate", ""))
end

--- Whether `file` names our hold template as often as it may: once in HOLD_LUA and once in HOLD_XML,
--  and never anywhere else. A frame another file made from it would skip CameraHold.lua's setup.
local function HoldTemplateAllowed(file, text)
  local allowed = (file == HOLD_LUA or file == HOLD_XML) and 1 or 0
  return HoldTemplateCount(file, text) == allowed
end

--- Whether `text`'s code (the contents of `file`) names the stick handler script. Only
--  STICK_HANDLER_FILE may. Enabling stick input is allowed: in game, it blocked nothing on plain frames
--  with no handler, out of combat.
local function StickHandlerUse(file, text)
  if file == STICK_HANDLER_FILE then return false end
  return StripFileComments(file, text):lower():find("ongamepadstick", 1, true) ~= nil
end

describe("camera hold static checks (spec 023 AC28)", function()
  local function Files()
    local all = { "Sofabound.toc" }
    for _, file in ipairs(wow.TocFiles()) do all[#all + 1] = file end
    return all
  end

  it("only CameraHold.xml names Blizzard's wheel, and no ring or hold code has a stick handler", function()
    for _, file in ipairs(Files()) do
      local found = WheelUse(file, Read(file))
      assert.is_nil(found, file .. " uses " .. tostring(found))
      assert.is_false(StickHandlerUse(file, Read(file)), file .. " uses a stick handler")
    end
  end)

  it("our template is named once in CameraHold.lua, once in CameraHold.xml and nowhere else", function()
    local seen = {}
    local handle = io.popen("find Sofabound -type f") -- files missing from the TOC too
    for path in handle:lines() do
      local file = path:gsub("^Sofabound/", "")
      local lower = file:lower()
      if lower:find("%.lua$") or lower:find("%.xml$") or lower:find("%.toc$") then
        seen[file] = true
        local text = Read(file)
        assert.is_true(HoldTemplateAllowed(file, text),
          file .. " names it " .. HoldTemplateCount(file, text) .. " times")
      end
    end
    handle:close()
    for _, file in ipairs(Files()) do assert.is_true(seen[file], file) end
  end)

  it("the template check flags other files, extra or missing names and any capitals, and ignores comments",
    function()
      local name = "SofaboundCameraHoldTemplate"
      local lua = 'local TEMPLATE = "' .. name .. '"\n'
      local xml = '<Frame name="' .. name .. '"/>\n'
      for _, case in ipairs({ { HOLD_LUA, lua }, { HOLD_XML, xml } }) do
        local file, good = case[1], case[2]
        assert.is_true(HoldTemplateAllowed(file, good), file)
        assert.is_false(HoldTemplateAllowed(file, good .. good), file)
        assert.is_false(HoldTemplateAllowed(file, good .. good:upper()), file)
        assert.is_false(HoldTemplateAllowed(file, ""), file)
      end
      assert.is_true(HoldTemplateAllowed(HOLD_LUA, lua .. "x() -- " .. name))
      assert.is_false(HoldTemplateAllowed(HOLD_LUA, "-- " .. name))
      assert.is_true(HoldTemplateAllowed(HOLD_XML, xml .. "<!-- one\n" .. name .. " -->"))
      assert.is_false(HoldTemplateAllowed(HOLD_XML, "<!-- " .. name .. " -->"))
      for _, written in ipairs({ name, name:lower(), name:upper() }) do
        for _, bad in ipairs({ 'CreateFrame("Frame", nil, nil, "' .. written .. '")', "x('" .. written .. "')",
          "x([[" .. written .. "]])", 'x("SecureFrameTemplate, ' .. written .. '")', "x() -- fine\ny." .. written }) do
          assert.is_false(HoldTemplateAllowed("Ring.lua", bad), bad)
        end
        for _, file in ipairs({ "Other.xml", "Other.XML" }) do
          assert.is_false(HoldTemplateAllowed(file, '<!-- one --><Frame inherits="' .. written .. '"/>'), file)
        end
        assert.is_false(HoldTemplateAllowed("Sofabound.toc", "## X-Template: " .. written), written)
      end
      assert.is_true(HoldTemplateAllowed("Ring.lua", "CameraHold.TurnOn() -- " .. name))
      assert.is_true(HoldTemplateAllowed("Other.xml", "<!-- one\n" .. name .. " -->"))
      assert.is_true(HoldTemplateAllowed("Sofabound.toc", "CameraHold.lua\nCameraHold.xml\n"))
    end)

  it("the XML is exactly one virtual template that only replaces OnLoad, with no second XML file", function()
    local code = StripFileComments(HOLD_XML, Read(HOLD_XML)):gsub("^<Ui [^>]*>", "<Ui>"):gsub("%s+", " ")
    assert.equal('<Ui> <Frame name="SofaboundCameraHoldTemplate" inherits="RadialWheelFrameTemplate" '
      .. 'hidden="true" virtual="true"> <Scripts> <OnLoad>self:Hide()</OnLoad> </Scripts> </Frame> </Ui> ', code)
    local xml, onDisk = {}, {}
    for _, file in ipairs(wow.TocFiles()) do
      if file:find("%.xml$") then xml[#xml + 1] = file end
    end
    local handle = io.popen('find Sofabound -iname "*.xml"')
    for path in handle:lines() do onDisk[#onDisk + 1] = path end
    handle:close()
    assert.same({ HOLD_XML }, xml)
    assert.same({ "Sofabound/" .. HOLD_XML }, onDisk)
  end)

  it("CameraHold.lua makes one frame from that template and has no script but OnUpdate", function()
    local code = StripComments(Read(HOLD_LUA))
    local rest, made = code:gsub('pcall%(CreateFrame, "Frame", nil, nil, TEMPLATE%)', "", 1)
    rest = rest:gsub("local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown\n", "", 1)
    assert.equal(1, made)
    assert.is_nil(rest:find("CreateFrame", 1, true))
    assert.truthy(code:find('local TEMPLATE = "SofaboundCameraHoldTemplate"\n', 1, true))
    local scripts = {}
    for name in code:gmatch("Script(%b())") do scripts[#scripts + 1] = name end
    assert.same({ '("OnUpdate", onUpdate)' }, scripts)
    for _, banned in ipairs({ "GetScript", "HookScript", "hooksecurefunc", "Mixin", "SetAttribute", "SetParent",
      "SetPoint", "SetAllPoints", "EnableKeyboard", "Binding", "Secure", "loadstring" }) do
      assert.is_nil(code:find(banned, 1, true), banned)
    end
  end)

  it("the checks flag each name in Lua, XML and any capitals, and ignore comments", function()
    for _, name in ipairs({ "RadialWheelFrameTemplate", "RadialWheelFrameMixin", "ProcessGamepadStickInput",
      "processgamepadstickinput", "RegisterForTransitions", "EndGamepadStickSelection" }) do
      for _, file in ipairs({ "Ring.lua", HOLD_LUA, "Sofabound.toc" }) do
        assert.is_truthy(WheelUse(file, "f." .. name .. " = g"), file .. " " .. name)
        assert.is_nil(WheelUse(file, "x() -- " .. name), file .. " " .. name)
      end
      assert.is_truthy(WheelUse("Other.xml", '<Frame inherits="' .. name .. '"/>'), name)
      assert.is_truthy(WheelUse(HOLD_XML, '<Frame mixin="' .. name .. '"/>'), name)
      assert.is_nil(WheelUse(HOLD_XML, "<!-- one\n" .. name .. " -->"), name)
    end
    local parent = 'inherits="RadialWheelFrameTemplate"'
    assert.is_nil(WheelUse(HOLD_XML, parent))
    assert.is_truthy(WheelUse(HOLD_XML, parent .. " " .. parent))
    assert.is_truthy(WheelUse("Other.xml", parent))
    for _, bad in ipairs({ 'f:SetScript("OnGamePadStick", g)', 'f:HookScript("OnGamepadStick", g)',
      "function Ring.OnGamePadStick() end" }) do
      for _, file in ipairs({ "Ring.lua", "RingFlyout.lua", HOLD_LUA, "Rings.lua" }) do
        assert.is_true(StickHandlerUse(file, bad), file .. " " .. bad)
      end
    end
    assert.is_true(StickHandlerUse(HOLD_XML, '<OnGamePadStick method="Mine"/>'))
    assert.is_false(StickHandlerUse(HOLD_XML, "<!-- OnGamePadStick -->"))
    assert.is_false(StickHandlerUse("Ring.lua", "f:EnableGamePadStick(true) -- no OnGamePadStick"))
  end)
end)

-- Spec 023 AC32: what the shared choice box may use. It's plain frames, with mouse scripts and the
-- pointer's two scripts only.
local CHOICE_FILE = "ChoiceBox.lua"
-- Words banned in its code, strings included. A leading or trailing [%w_]* also matches longer names.
local CHOICE_BANNED = {
  -- Ring code and saved data.
  "%f[%w_]Rings?[%w_]*", "%f[%w_]Sofabound[%w_]*DB%f[^%w_]",
  -- Bindings, and key, gamepad and stick input.
  "%f[%w_][%w_]*Binding[%w_]*", "%f[%w_]EnableKeyboard%f[^%w_]", "%f[%w_]IsKeyDown%f[^%w_]",
  "%f[%w_][%w_]*GamePad[%w_]*", "%f[%w_][%w_]*Gamepad[%w_]*", "%f[%w_][%w_]*Propagate[%w_]*",
  -- Secure code and hooks.
  "%f[%w_][%w_]*Secure[%w_]*", "%f[%w_][%w_]*Attribute[%w_]*", "%f[%w_][%w_]*StateDriver[%w_]*",
  "%f[%w_]SetFrameRef%f[^%w_]", "%f[%w_]WrapScript%f[^%w_]", "%f[%w_]hooksecurefunc%f[^%w_]",
  "%f[%w_]HookScript%f[^%w_]",
  -- Smart navigation, templates, mixins, and Blizzard's menus, dropdowns and steppers. The art names
  -- have a small "dropdown", so they don't match.
  "%f[%w_]SmartNav[%w_]*", "%f[%w_][%w_]*Template[%w_]*", "%f[%w_][%w_]*Mixin[%w_]*",
  "%f[%w_][%w_]*Menu[%w_]*", "%f[%w_][%w_]*Dropdown[%w_]*", "%f[%w_][%w_]*Stepper[%w_]*",
  -- Events, drags, letting clicks through, running text as code, sound, catching clicks elsewhere, and
  -- looking up other globals.
  "%f[%w_][%w_]*Register[%w_]*", "%f[%w_]GLOBAL_[%w_]*", "%f[%w_][%w_]*Drag[%w_]*",
  "%f[%w_][%w_]*PassThrough[%w_]*", "%f[%w_]loadstring%f[^%w_]",
  "%f[%w_]RunScript%f[^%w_]",
  "%f[%w_]PlaySound[%w_]*", "%f[%w_]SOUNDKIT%f[^%w_]", "%f[%w_]UIParent%f[^%w_]", "%f[%w_]WorldFrame%f[^%w_]",
  "%f[%w_]_G%f[^%w_]",
  -- Settings (CVars), Blizzard's cursor, glow and callbacks, and its controller globals. What CHOICE_LINES
  -- allows is taken out first.
  "%f[%w_][%w_]*CVar[%w_]*", "%f[%w_][%w_]*Callback[%w_]*", "%f[%w_][%w_]*Glow[%w_]*",
  "%f[%w_]ConsoleExec%f[^%w_]", "%f[%w_]GAMEPAD_[%w_]*", "%f[%w_]OnShow%f[^%w_]",
}
-- The lines that may break a rule below, once each (F3): the guarded reader, the one setting it reads
-- (the color; never the opacity since 024 F1), and the pointer's tint, OnShow and movement
-- (CreateAnimation takes the type first, not a name).
local CHOICE_LINES = {
  '  if type(GetCVar) ~= "function" then return nil end',
  "  local ok, value = pcall(GetCVar, name)",
  '  return ChoiceBox.OutlineColor(ReadSetting("GamepadFocusStateColor"))',
  "  local r, g, b = ReadColor(GAMEPAD_SMARTNAV_CURSOR_COLOR)",
  '  pointer:SetScript("OnShow", StartMove)',
  '  local step = group:CreateAnimation("Translation")',
}
-- Its only other use of ReadSetting, so it can't be given another name or stored under one.
local READ_SETTING = "local function ReadSetting(name)"
local CHOICE_SCRIPTS = { OnClick = true, OnEnter = true, OnLeave = true, OnMouseDown = true, OnMouseUp = true,
  OnHide = true }

--- The first thing in `text` (CHOICE_FILE's contents) that AC32 doesn't allow, or nil. Each
--  CHOICE_LINES line is allowed once. Otherwise, it's a use of ReadSetting, a CHOICE_BANNED word,
--  anything from ns but ChoiceBox and ControllerUI, any use of ControllerUI but HasAtlas (its
--  others make secure buttons and key prompts), a script that isn't in CHOICE_SCRIPTS, a texture, font
--  string or animation group whose name isn't nil, or a frame with a name or a fourth argument.
--  Comments don't count, except that they can't name a Blizzard stepper or dropdown template, like
--  the ring editor's. It only checks text, so names built at runtime get past it.
local function ChoiceBoxUse(text)
  local code = ReadCode(CHOICE_FILE, text)
  for _, line in ipairs(CHOICE_LINES) do code = TakeLines(code, { line }) or code end
  code = TakeLines(code, { READ_SETTING }) or code
  if code:find("%f[%w_]ReadSetting%f[^%w_]") then return "ReadSetting" end
  for _, pattern in ipairs(CHOICE_BANNED) do
    local found = code:match(pattern)
    if found then return found end
  end
  for name in code:gmatch("%f[%w_]ns%s*%.%s*([%w_]+)") do
    if name ~= "ChoiceBox" and name ~= "ControllerUI" then return "ns." .. name end
  end
  for name in code:gmatch("%f[%w_]ControllerUI%s*[%.:]%s*([%w_]+)") do
    if name ~= "HasAtlas" then return "ControllerUI." .. name end
  end
  for args in code:gmatch("%f[%w_]SetScript%f[^%w_]([^\n]*)") do
    local script = args:match('^%("(%w+)",')
    if not script or not CHOICE_SCRIPTS[script] then return "SetScript" .. args end
  end
  -- CreateTexture(), CreateFontString() and the like take the name first.
  for maker, args in code:gmatch("[%.:]%s*(Create[%w_]+)([^\n]*)") do
    if not args:find("^%(nil[,%)]") and not args:find("^%(%)") then return maker .. args end
  end
  code = code:gsub("\nlocal CreateFrame = CreateFrame\n", "\n", 1)
  code = code:gsub("CreateFrame%(([^\n]-)%)", function(args)
    return args:match('^["%w]+, nil, [%w_%.]+$') and "" or nil
  end)
  return code:match("%f[%w_]CreateFrame[^\n]*") or StepperTemplateUse(text)
end

describe("choice box static checks (spec 023 AC32)", function()
  it("ChoiceBox.lua only uses what it may", function()
    local text = Read(CHOICE_FILE)
    assert.is_nil(ChoiceBoxUse(text))
    -- Not vacuous: the check sees its frames and scripts.
    local code = ReadCode(CHOICE_FILE, text)
    -- Box, cover, arrow, list row, list, outline and pointer.
    assert.equal(7, select(2, code:gsub("CreateFrame%(", "")))
    assert.is_truthy(TakeLines(code, CHOICE_LINES))
    assert.is_truthy(TakeLines(code, { READ_SETTING }))
    assert.is_true(select(2, code:gsub("SetScript%(", "")) >= 9)
    assert.is_truthy(code:find("ControllerUI.HasAtlas(", 1, true))
  end)

  it("the check flags what it should, also added to the real file", function()
    local real = Read(CHOICE_FILE)
    for _, bad in ipairs({
      "ns.RingData.StepStyle(a)", "local Rings = x", "RingEditor.Refresh()", "ns.Util.x()", "ns.Print(a)",
      "SofaboundDB.x = 1", "SofaboundCharDB.x = 1",
      'SetOverrideBindingClick(f, true, "PAD1", "X")', "SetBinding(k)", "ClearOverrideBindings(f)",
      "f:EnableKeyboard(true)", "f:EnableGamePadStick(true)", "f:EnableGamePadButton(true)", "IsKeyDown(k)",
      "f:SetPropagateKeyboardInput(true)", "f:SetPropagateMouseClicks(true)", "GamepadMode.X()",
      'f:SetScript("OnKeyDown", g)', 'f:SetScript("OnKeyUp", g)', 'f:SetScript("OnChar", g)',
      'f:SetScript("OnGamePadButtonDown", g)', 'f:SetScript("OnGamePadStick", g)', 'f:SetScript("OnEvent", g)',
      'f:SetScript("OnUpdate", g)', 'f:SetScript("OnMouseWheel", g)', 'f:SetScript("OnReceiveDrag", g)',
      'f:SetScript("On" .. "KeyDown", g)', "f:SetScript(name, g)", "pcall(f.SetScript, f, name, g)",
      'f:SetAttribute("type", "macro")', "SecureHandlerExecute(f, s)", "RegisterStateDriver(f)",
      "hooksecurefunc(a, b)", 'f:HookScript("OnShow", g)', "f:WrapScript(a)",
      "ControllerUI.NewSecureClickButton(n)", "ControllerUI.NewFooter(n)", "ns.ControllerUI.TryCreateFrame(a)",
      "SmartNavigation:SelectButton(b)", "SmartNavigation_MarkFrameIgnored(f)",
      "MenuUtil.CreateContextMenu(f, g)", "Menu.GetManager()", "local m = MenuStyle2Mixin",
      "Settings.CreateDropdown(a)", 'local t = "DropdownButton"', "WowStyle2DropdownMixin.OnLoad(f)",
      "Mixin(f, g)", "CreateFromMixins(g)",
      'CreateFrame("Button", nil, p, "UIPanelButtonTemplate")', 'CreateFrame("Button", nil, p, x)',
      'CreateFrame("Frame", "SofaboundX", p)', 'CreateFrame("Frame", name, p)', 'CreateFrame("Frame")',
      "local make = CreateFrame", "pcall(CreateFrame, a)",
      'f:RegisterEvent("X")', 'local e = "GLOBAL_MOUSE_DOWN"', 'f:RegisterForDrag("LeftButton")',
      'f:SetPassThroughButtons("LeftButton")', 'loadstring("x = 1")()', "local run = loadstring", "RunScript(s)",
      'f:CreateTexture("SofaboundX", "ARTWORK")', 'f:CreateFontString("SofaboundX")', "f:CreateTexture(name)",
      'f:CreateMaskTexture("X")', 'f:CreateAnimationGroup("X")', "f.CreateTexture(f, name)",
      "f:SetAllPoints(UIParent)", "PlaySound(1)", "local s = SOUNDKIT", 'local x = _G["Menu"]',
      "-- like WowStyle2DropdownTemplate",
      -- F3: changing or watching settings, reading others or elsewhere, and Blizzard's cursor and glow.
      'SetCVar("GamepadFocusStateColor", 1)', "SetCVar(name, 1)", 'C_CVar.SetCVar("x", 1)', "C_CVar.GetCVar(name)",
      'ConsoleExec("x 1")', 'local n = "GamepadFocusStateColor"', 'GetCVar("GamepadFocusStateOpacity")',
      "local read = GetCVar", "GetCVarBool(name)", 'ReadSetting("GamepadFocusStateOpacity")',
      'ReadSetting("autoLootDefault")', "ReadSetting(name)", "local read = ReadSetting",
      'ReadSetting("GamepadFocus" .. "StateColor")',
      -- 024 F1: the outline no longer follows the opacity setting.
      '  outline:SetAlpha(ChoiceBox.OutlineOpacity(ReadSetting("GamepadFocusStateOpacity")))',
      'outline:SetAlpha(tonumber(GetCVar("GamepadFocusStateOpacity")))',
      "CVarCallbackRegistry:RegisterCallback(a, b, c)", "f.callbacks = OnCVarCallback",
      "FrameGlowMixin.OnLoad(f)", 'local t = "FrameGlowTemplate"', "list.FrameGlow:Show()",
      'CreateFrame("Frame", nil, list, "SmartNavigationPointerTemplate")', "SmartNavigation.Pointer.Icon:Hide()",
      "GAMEPAD_SMARTNAV_CURSOR_COLOR:SetRGB(1, 1, 1)", "GAMEPAD_SMARTNAV_CURSOR_COLOR.r = 1",
      "GAMEPAD_SMARTNAV_CURSOR_COLOR = {}", "local c = GAMEPAD_SMARTNAV_TARGETING_CURSOR_COLOR",
      'box:SetScript("OnShow", g)', 'pointer:SetScript("OnShow", function() end)',
      'pointer:SetScript("OnUpdate", StartMove)', 'pointer.move:SetScript("OnUpdate", g)',
      'pointer.move:SetScript("OnLoop", g)', 'group:CreateAnimation("Scale")',
      'f:CreateAnimationGroup(nil, "FrameGlowTemplate")',
    }) do
      assert.is_truthy(ChoiceBoxUse(bad), bad)
      assert.is_truthy(ChoiceBoxUse(real .. "\n" .. bad .. "\n"), bad)
    end
    for _, line in ipairs(CHOICE_LINES) do -- each only once, and only on its own line
      assert.is_truthy(ChoiceBoxUse(real .. "\n" .. line .. "\n"), line)
      assert.is_truthy(ChoiceBoxUse("if x then " .. line .. " end"), line)
    end
    assert.is_truthy(ChoiceBoxUse(real .. "\n" .. READ_SETTING .. "\n"))
  end)

  it("the check allows comments and what the control needs", function()
    for _, line in ipairs(CHOICE_LINES) do assert.is_nil(ChoiceBoxUse(line), line) end
    for _, good in ipairs({
      "-- no RingData, SetBinding, SecureHandlerExecute, OnKeyDown, SmartNavigation, MenuUtil or OnEvent",
      "local _, ns = ...", "ns.ChoiceBox = ChoiceBox", "local ControllerUI = ns.ControllerUI",
      "ControllerUI.HasAtlas(atlas)", "\nlocal CreateFrame = CreateFrame\n",
      'local f = CreateFrame("Frame", nil, control.parent)', 'CreateFrame("Button", nil, list)',
      "CreateFrame(frameType, nil, control.parent)", 'f:SetScript("OnClick", function() onClick() end)',
      'f:SetScript("OnHide", g)', 'f:SetScript("OnMouseDown", g)', "f:EnableMouse(true)", "f:GetRect()",
      'f:CreateTexture(nil, "ARTWORK", nil, 1)', "f:CreateTexture()",
      'f:CreateFontString(nil, "OVERLAY", "GameFontNormal")',
      "issecretvalue(x)",
      'local a = "gamepad-menuproxy-focus-prototype"', "f:SetFrameLevel(3)", "f:CreateAnimationGroup()",
      "ReadColor(NORMAL_FONT_COLOR)",
      "-- GetCVar, CVarCallbackRegistry, FrameGlow, OnShow, GAMEPAD_SMARTNAV_CURSOR_COLOR, ReadSetting",
      "local String, during, spring = 1, 2, 3",
    }) do
      assert.is_nil(ChoiceBoxUse(good), good)
    end
  end)
end)

-- Spec 038 AC19: Blizzard's addon menu calls one global function by its TOC name. It's Sofabound's only one.
describe("addon menu entry (spec 038 F3)", function()
  local NAME = "Sofabound_OnAddonCompartmentClick"

  --- Every global function that `text` defines, as `function Name(` or `_G.Name =`.
  local function GlobalFunctions(text)
    local code, found = "\n" .. StripComments(text), {}
    code = code:gsub("local%s+function%s", "")
    for name in code:gmatch("%f[%w_]function%s+([%a_][%w_]*)%s*%(") do
      -- `function Name(` also fills in a `local Name` declared above it.
      if not code:find("\nlocal [^\n=]*%f[%w_]" .. name .. "%f[^%w_]") then found[#found + 1] = name end
    end
    for name in code:gmatch("%f[%w_]_G%s*%.%s*([%a_][%w_]*)%s*=%f[^=]") do found[#found + 1] = name end
    return found
  end

  it("the TOC names the one global function, which only MinimapButton.lua defines", function()
    assert.equal(NAME, wow.TocMetadata("AddonCompartmentFunc"))
    for _, file in ipairs(wow.TocFiles()) do
      assert.same(file == "MinimapButton.lua" and { NAME } or {}, GlobalFunctions(Read(file)), file)
    end
  end)

  it("the check finds both ways to define one, and allows locals and fields", function()
    assert.same({ "Foo", "Bar" }, GlobalFunctions("  function Foo(x) end\n_G.Bar = x"))
    assert.same({}, GlobalFunctions("local Draw\nfunction Draw() end\nlocal function A() end\n"
      .. "function ns.B() end\nfunction C:D() end\nlocal f = function() end\nif _G.X == y then end"))
  end)

  it("no file names Blizzard's addon menu button, comments and TOC included", function()
    for file, text in pairs(AddonFiles()) do
      assert.is_nil(text:find("AddonCompartmentFrame", 1, true), file)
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

  it("every Lua file in the TOC still compiles with 20 more top-level locals", function()
    local compiled, files = 0, wow.TocFiles()
    for _, file in ipairs(files) do
      if not file:find("%.xml$") then
        local chunk, err = Compile(file)
        assert.is_function(chunk, file .. " is too close to the 200-local limit: " .. tostring(err))
        compiled = compiled + 1
      end
    end
    assert.equal(#files - 1, compiled) -- all but CameraHold.xml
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

-- Spec 024 AC14: the ring editor's focus art, in the code (not comments) of every RingEditor*.lua and
-- Window*.lua file and ChoiceBox.lua, strings included. A leading or trailing [%w_]* also matches longer names.
local FOCUS_ART_FILE = "ChoiceBox.lua"
local FOCUS_ART_BANNED = {
  -- Blizzard's cursor: smart navigation, its setters (SmartNavigation_*), its pointer template and any
  -- upper-case SMARTNAV global, its glow, and its focus code. And the old blue focus art.
  "%f[%w_]SmartNav[%w_]*", "%f[%w_][%w_]*SMARTNAV[%w_]*", "%f[%w_][%w_]*FrameGlow[%w_]*",
  "%f[%w_]FocusEnter%f[^%w_]", "%f[%w_]FocusExit%f[^%w_]", "search%-highlight",
}
-- The one line that may name a SMARTNAV global: the pointer's color, read in ChoiceBox.lua (once).
-- And WindowFocus.lua's one line that marks a window ignored (spec 038 F1).
local FOCUS_ART_LINES = { [FOCUS_ART_FILE] = { "  local r, g, b = ReadColor(GAMEPAD_SMARTNAV_CURSOR_COLOR)" },
  [WINDOW_FOCUS] = { MARK_IGNORED_LINE } }
-- Only ChoiceBox.lua makes the arrow's art and movement, and only ShowPointer shows, hides or stops one.
local ARROW_MAKING = {
  "%f[%w_]CreateAnimation[%w_]*", "%f[%w_]SetLooping%f[^%w_]", "largecursor", "%f[%w_]move%s*:%s*Play%f[^%w_]",
  "%f[%w_]move%s*:%s*Stop%f[^%w_]", "[Aa]rrow%s*:%s*Show%s*%(", "[Aa]rrow%s*:%s*Hide%s*%(",
  "[Aa]rrow%s*:%s*SetShown%s*%(", "%.pointer%s*:%s*Show%s*%(", "%.pointer%s*:%s*Hide%s*%(",
  "%.pointer%s*:%s*SetShown%s*%(",
}

--- The first focus-art use AC14 doesn't allow in `text` (the contents of `file`), or nil.
local function FocusArtUse(file, text)
  local code = ReadCode(file, text)
  for _, line in ipairs(FOCUS_ART_LINES[file] or {}) do code = TakeLines(code, { line }) or code end
  for _, pattern in ipairs(FOCUS_ART_BANNED) do
    local found = code:match(pattern)
    if found then return found end
  end
  if file ~= FOCUS_ART_FILE then
    for _, pattern in ipairs(ARROW_MAKING) do
      local found = code:match(pattern)
      if found then return found end
    end
  end
  return nil
end

describe("ring editor focus art static checks (spec 024 AC14)", function()
  local function Files()
    local out = {}
    for _, file in ipairs(wow.TocFiles()) do
      if IsEditorFile(file) or file == FOCUS_ART_FILE then out[#out + 1] = file end
    end
    return out
  end

  it("no editor file or the arrow's code uses Blizzard's cursor, glow or focus code, or the old art", function()
    local files = Files()
    -- RingEditor, State, AddPicker, Place, Drag, Style, Art, Tooltip, PlacePanel, List, Popup, WindowParts,
    -- WindowFocus, WindowKeys, SettingsWindow, SettingsSelect, SettingsDefaults, FlightListPanel, WhatsNew,
    -- and ChoiceBox
    assert.equal(20, #files)
    for _, file in ipairs(files) do
      local found = FocusArtUse(file, Read(file))
      assert.is_nil(found, file .. " uses " .. tostring(found))
    end
  end)

  -- Its handler stops the player walking (docs/client-facts.md, "Gamepad sticks").
  it("What's New never names the list's right-stick scrolling (spec 041)", function()
    assert.is_nil(Read("WhatsNew.lua"):find("AttachStick", 1, true))
  end)

  it("the arrow is made once, in ChoiceBox.lua, and the windows' five arrows use NewPointer and ShowPointer",
    function()
    local code = ReadCode(FOCUS_ART_FILE, Read(FOCUS_ART_FILE))
    assert.equal(1, select(2, code:gsub("function ChoiceBox%.NewPointer%(", "")))
    assert.equal(1, select(2, code:gsub("function ChoiceBox%.ShowPointer%(", "")))
    assert.equal(1, select(2, code:gsub("local function NewPointerArt%(", "")))
    assert.equal(1, select(2, code:gsub("CreateAnimationGroup%(", "")))
    assert.equal(1, select(2, code:gsub("SetLooping%(", "")))
    assert.is_truthy(TakeLines(code, FOCUS_ART_LINES[FOCUS_ART_FILE]))
    -- The editor's, the Add slice picker's, the Style row's, the Settings window's and the flight list's arrows.
    for file, made in pairs({ ["RingEditor.lua"] = "frame.focusArrow = ChoiceBox.NewPointer(frame, \"LEFT\")",
        ["RingEditorAddPicker.lua"] = "content.arrow = ChoiceBox.NewPointer(content, \"LEFT\")",
        ["RingEditorStyle.lua"] = "row.pointer = ChoiceBox.NewPointer(row, \"RIGHT\")",
        ["SettingsWindow.lua"] = "frame.focusArrow = ChoiceBox.NewPointer(frame, \"RIGHT\")",
        ["FlightListPanel.lua"] = "arrow = ChoiceBox.NewPointer(panel, \"RIGHT\")" }) do
      local text = ReadCode(file, Read(file))
      assert.equal(1, select(2, text:gsub("NewPointer%(", "")), file)
      assert.is_truthy(text:find(made, 1, true), file)
      assert.is_truthy(text:find("ChoiceBox.ShowPointer(", 1, true), file)
    end
    for _, file in ipairs({ "RingEditorState.lua", "RingEditorPlace.lua", "RingEditorDrag.lua",
      "RingEditorArt.lua", "RingEditorTooltip.lua", "RingEditorPlacePanel.lua", "RingEditorList.lua",
      "RingEditorPopup.lua", "WindowParts.lua", "WindowFocus.lua", "WindowKeys.lua", "SettingsSelect.lua",
      "SettingsDefaults.lua", "WhatsNew.lua" }) do
      local other = ReadCode(file, Read(file))
      assert.is_nil(other:find("NewPointer", 1, true), file)
      assert.is_nil(other:find("ShowPointer", 1, true), file)
    end
  end)

  it("the check flags what it should, also added to the real files", function()
    local bad = {
      "SmartNavigation:SelectButton(b)", "local nav = SmartNavigation", "SmartNavigation_MarkFrameIgnored(f)",
      'CreateFrame("Frame", nil, f, "SmartNavigationPointerTemplate")', "SmartNavigationMixin.ShowCursor(x)",
      'CreateFrame("Frame", nil, f, "FrameGlowTemplate")', "FrameGlowMixin.OnLoad(f)", "f.FrameGlow:Show()",
      "button:FocusEnter()", "FocusExit(button)", 'local t = "FocusEnter"', 'tex:SetAtlas("search-highlight")',
      'local FOCUS_ROW_ATLAS = "search-highlight"', "local c = GAMEPAD_SMARTNAV_TARGETING_CURSOR_COLOR",
      "local c = GAMEPAD_SMARTNAV_CURSOR_COLOR", 'local a = "search" .. "-highlight"',
    }
    local arrows = {
      "local g = f:CreateAnimationGroup()", 'g:CreateAnimation("Translation")', 'g:SetLooping("REPEAT")',
      'art:SetAtlas("gamepad-largecursor-white")', "frame.focusArrow.move:Play()", "picker.arrow.move:Stop()",
      "frame.focusArrow:Show()", "picker.arrow:Hide()", "arrow:SetShown(true)", "row.pointer:Show()",
      "row.pointer:SetShown(false)", "self.pointer:Hide()",
    }
    for _, file in ipairs(Files()) do
      local real = Read(file)
      for _, line in ipairs(bad) do
        assert.is_truthy(FocusArtUse(file, line .. "\n"), file .. ": " .. line)
        assert.is_truthy(FocusArtUse(file, real .. "\n" .. line .. "\n"), file .. ": " .. line)
      end
      for _, line in ipairs(arrows) do
        local found = FocusArtUse(file, real .. "\n" .. line .. "\n")
        if file == FOCUS_ART_FILE then
          assert.is_nil(found, file .. ": " .. line)
        else
          assert.is_truthy(found, file .. ": " .. line)
        end
      end
    end
    -- The color line is allowed once, in ChoiceBox.lua only.
    local line = FOCUS_ART_LINES[FOCUS_ART_FILE][1]
    assert.is_truthy(FocusArtUse(FOCUS_ART_FILE, Read(FOCUS_ART_FILE) .. "\n" .. line .. "\n"))
    assert.is_truthy(FocusArtUse("RingEditor.lua", "\n" .. line .. "\n"))
    assert.is_nil(FocusArtUse(FOCUS_ART_FILE, "\n" .. line .. "\n"))
  end)

  it("the check allows comments, plain words and the editor's own drawing", function()
    for _, file in ipairs({ "RingEditor.lua", FOCUS_ART_FILE }) do
      for _, good in ipairs({
        "-- no SmartNavigation, FrameGlowTemplate, FocusEnter, FocusExit or search-highlight here",
        "-- Blizzard_GamepadSmartNavigation/SmartNavigation.xml:59-71",
        "ChoiceBox.ShowPointer(frame.focusArrow, false)", "local focusArrow = ChoiceBox.NewPointer(frame, \"LEFT\")",
        "button:LockHighlight()", "button:UnlockHighlight()", "slot.focus:SetShown(true)",
        'local FOCUS_SLOT_ATLAS = "UI-HUD-ActionBar-IconFrame-Mouseover"', "local focusLook = true",
        "arrow:SetFrameLevel(5)", "arrow:ClearAllPoints()", "local smartness, glowing = 1, 2",
      }) do
        assert.is_nil(FocusArtUse(file, good .. "\n"), file .. ": " .. good)
      end
    end
  end)
end)

-- Spec 025 AC6: paging between rings is gone. The code of the PAGING_FILES (strings and snippet text
-- included, comments not) names none of what only paging used: the bumper keys, the page buttons, their
-- snippet and step, the page order and the shown ring.
describe("no paging between rings (spec 025 AC6)", function()
  local PAGING_FILES = { "Ring.lua", "Rings.lua", "RingCommandHandler.lua" }
  local PAGING_WORDS = { "PADLSHOULDER", "PADRSHOULDER", "PagePrev", "PageNext", "page-count", '"page-',
    "page-step", "SetPageOrder", "PAGE_SNIPPET", "shown-index" }

  --- The first paging word in `file`'s code (comments don't count), or nil.
  local function PagingUse(file, text)
    local code = ReadCode(file, text)
    for _, word in ipairs(PAGING_WORDS) do
      if code:find(word, 1, true) then return word end
    end
    return nil
  end

  it("the rings' files name nothing that only paging used", function()
    for _, file in ipairs(PAGING_FILES) do
      assert.is_nil(PagingUse(file, Read(file)), file)
    end
  end)

  it("the check catches each word in code and strings, and ignores comments", function()
    local bads = {
      'owner:SetBindingClick(true, "PADLSHOULDER", "x")', 'owner:SetBindingClick(true, "PADRSHOULDER", "x")',
      'Ring.PAGE_PREV_NAME = "SofaboundRing_PagePrev"', 'Ring.PAGE_NEXT_NAME = "SofaboundRing_PageNext"',
      'frame:SetAttribute("page-count", 0)', 'header:SetAttribute("page-" .. i, nil)',
      'button:SetAttribute("page-step", step)', "ns.Ring.SetPageOrder(list)", "Ring.PAGE_SNIPPET = [[\nx\n]]",
      'owner:SetAttribute("shown-index", index)', 'Ring.PRE_CLICK_SNIPPET = [[\nowner:GetAttribute("shown-index")\n]]',
      'local s = "PADR" .. "SHOULDER"', 'local s = "shown-" .. "index"',
    }
    for _, file in ipairs(PAGING_FILES) do
      local real = Read(file)
      for _, bad in ipairs(bads) do
        assert.is_truthy(PagingUse(file, real .. "\n" .. bad .. "\n"), file .. ": " .. bad)
      end
      for _, good in ipairs({ "-- LB and RB (PADLSHOULDER, PADRSHOULDER) aren't bound: no PagePrev or shown-index",
        "--[[ SetPageOrder, PAGE_SNIPPET, page-count ]]", 'local page = "Page 1"' }) do
        assert.is_nil(PagingUse(file, real .. "\n" .. good .. "\n"), file .. ": " .. good)
      end
    end
  end)
end)

-- Spec 025 AC3: the window check is gone. The code of Rings.lua (strings included, comments not) names
-- none of the window signals it read. RingEditor.lua still adds its window to UISpecialFrames, for
-- Escape; that file isn't checked here.
describe("no window check in Rings.lua (spec 025 AC3)", function()
  local WINDOW_WORDS = { "GetUIPanel", "UISpecialFrames", "IsAnyBagOpen", "WorldMapFrame" }

  --- The first window signal named in `text`'s code (comments don't count), or nil.
  local function WindowUse(text)
    local code = ReadCode("Rings.lua", text)
    for _, word in ipairs(WINDOW_WORDS) do
      if code:find("%f[%w_]" .. word .. "%f[^%w_]") then return word end
    end
    return nil
  end

  it("Rings.lua and RingCommandHandler.lua read no window signal", function()
    assert.is_nil(WindowUse(Read("Rings.lua")))
    assert.is_nil(WindowUse(Read("RingCommandHandler.lua")))
  end)

  it("the check catches each signal in code and strings, and ignores comments", function()
    local real = Read("Rings.lua")
    for word, bads in pairs({
      GetUIPanel = { 'local panel = GetUIPanel("left")', "local get = GetUIPanel", "_G.GetUIPanel(key)" },
      UISpecialFrames = { "for _, name in pairs(UISpecialFrames) do end", 'local names = _G["UISpecialFrames"]',
        'local names = _G["UISpecial" .. "Frames"]' },
      IsAnyBagOpen = { "if IsAnyBagOpen() then end", "local anyBag = IsAnyBagOpen" },
      WorldMapFrame = { "local open = WorldMapFrame:IsVisible()", "local map = _G.WorldMapFrame" },
    }) do
      for _, bad in ipairs(bads) do
        assert.equal(word, WindowUse(real .. "\n" .. bad .. "\n"), bad)
      end
    end
    for _, good in ipairs({ "-- GetUIPanel, UISpecialFrames, IsAnyBagOpen and WorldMapFrame are gone",
      "--[[ WorldMapFrame:IsVisible() ]]", "local panelKeys = {}", "local MyWorldMapFrameX = 1" }) do
      assert.is_nil(WindowUse(real .. "\n" .. good .. "\n"), good)
    end
  end)
end)

-- Spec 026 T1: only RingFlick.lua names C_CVar (and SetCVar), and there only in its one reader and
-- one writer, both for its own CVar name. Other files are checked with their comments, so even a
-- mention elsewhere fails; RingFlick.lua's comments (its header explains the rules) are skipped.
describe("C_CVar static checks (spec 026 T1)", function()
  local FLICK_FILE = "RingFlick.lua"
  local CVAR_LINES = {
    '  if type(C_CVar) ~= "table" or type(C_CVar.AreCVarsLoaded) ~= "function" then',
    "  local ok, loaded = pcall(C_CVar.AreCVarsLoaded)",
    '  if type(C_CVar) ~= "table" or type(C_CVar.GetCVar) ~= "function" then',
    "  local ok, value = pcall(C_CVar.GetCVar, CVAR_NAME)",
    '  if type(C_CVar) ~= "table" or type(C_CVar.SetCVar) ~= "function" then',
    "  local ok, result = pcall(C_CVar.SetCVar, CVAR_NAME, value)",
  }
  local NAME_LINES = { 'RingFlick.CVAR_NAME = "GamePadStickAxisButtons"', "local CVAR_NAME = RingFlick.CVAR_NAME" }
  local BANNED = { "%f[%w_]C_CVar%f[^%w_]", "%f[%w_]SetCVar%f[^%w_]" }

  local function Count(text, plain)
    local n, at = 0, 1
    while true do
      local start, stop = text:find(plain, at, true)
      if not start then return n end
      n, at = n + 1, stop + 1
    end
  end

  --- The first problem in `file` (text `text`), or nil.
  local function CVarUse(file, text)
    if file ~= FLICK_FILE then
      for _, pattern in ipairs(BANNED) do
        local at = text:find(pattern)
        if at then return file .. ": " .. text:match("[^\n]*", at) end
      end
      return nil
    end
    local code = "\n" .. text:gsub("%-%-[^\n]*", "") .. "\n"
    for _, line in ipairs(CVAR_LINES) do
      if Count(code, "\n" .. line .. "\n") ~= 1 then return "not exactly once: " .. line end
      code = code:gsub("\n" .. line:gsub("%p", "%%%0") .. "\n", "\n", 1)
    end
    for _, line in ipairs(NAME_LINES) do
      if Count(code, "\n" .. line .. "\n") ~= 1 then return "not exactly once: " .. line end
    end
    local assigns = 0
    for _ in code:gmatch("CVAR_NAME%s*=[^=]") do assigns = assigns + 1 end
    if assigns ~= #NAME_LINES then return "CVAR_NAME assigned elsewhere" end
    for _, pattern in ipairs(BANNED) do
      local at = code:find(pattern)
      if at then return "extra use: " .. code:match("[^\n]*", at) end
    end
    return nil
  end

  it("only RingFlick.lua's load check, reader and writer name C_CVar, for GamePadStickAxisButtons", function()
    local files = { "Sofabound.toc" }
    for _, file in ipairs(wow.TocFiles()) do files[#files + 1] = file end
    local seen = false
    for _, file in ipairs(files) do
      if file == FLICK_FILE then seen = true end
      assert.is_nil(CVarUse(file, Read(file)), file)
    end
    assert.is_true(seen)
  end)

  it("flags a use in any other file, and extra or changed uses in RingFlick.lua", function()
    for _, bad in ipairs({ "C_CVar.SetCVar(\"x\", \"1\")", "local c = C_CVar", "SetCVar(\"x\", \"1\")",
      "_G.C_CVar.GetCVar(\"x\")", "-- C_CVar" }) do
      assert.is_truthy(CVarUse("Rings.lua", Read("Rings.lua") .. "\n" .. bad .. "\n"), bad)
      assert.is_truthy(CVarUse("Settings.lua", bad), bad)
    end
    local real = Read(FLICK_FILE)
    for _, bad in ipairs({ "local set = C_CVar.SetCVar", "C_CVar.SetCVar(\"Other\", \"1\")",
      "pcall(SetCVar, CVAR_NAME, \"1\")", "CVAR_NAME = \"Other\"", "local CVAR_NAME = \"Other\"" }) do
      assert.is_truthy(CVarUse(FLICK_FILE, real .. "\n" .. bad .. "\n"), bad)
    end
    for _, line in ipairs(CVAR_LINES) do
      assert.is_truthy(CVarUse(FLICK_FILE, real .. "\n" .. line .. "\n"), "twice: " .. line)
      local other = line:find("CVAR_NAME", 1, true) and line:gsub("CVAR_NAME", "\"Other\"")
        or line:gsub("\"function\"", "\"table\"")
      if other == line then other = line:gsub("%)$", ", \"Other\")") end -- the load check's call
      assert.are_not.equal(line, other)
      local changed = real:gsub(line:gsub("%p", "%%%0"), (other:gsub("%%", "%%%%")), 1)
      assert.is_truthy(CVarUse(FLICK_FILE, changed), "changed: " .. line)
    end
    assert.is_truthy(CVarUse(FLICK_FILE, (real:gsub("GamePadStickAxisButtons", "Other"))))
    assert.is_nil(CVarUse(FLICK_FILE, real .. "\n-- C_CVar.SetCVar in a comment\n"))
  end)
end)

-- Spec 026 T2 (AC11), F5: the four flick buttons' global names are each written once, in Ring.lua's
-- Ring.FLICK_NAMES, and the right stick's four direction keys appear only in Ring.lua's open snippet,
-- where it binds each to its own button. The same for the A button's name (spec 043), and Ring.lua binds
-- nothing but the listed keys. Code and strings count (plain strings joined with ".." too);
-- comments don't. Names built from variables get past it.
describe("flick static checks (spec 026 T2, F5)", function()
  local FLICK_FILE = "Ring.lua"
  local NAME_LINES = {
    '  KeyUp = "SofaboundRing_FlickUp",',
    '  KeyDown = "SofaboundRing_FlickDown",',
    '  KeyLeft = "SofaboundRing_FlickLeft",',
    '  KeyRight = "SofaboundRing_FlickRight",',
    'Ring.USE_NAME = "SofaboundRing_Use"',
  }
  local BIND_LINES = {
    '      owner:SetBindingClick(true, "PADRSTICKUP", flickUp, "KeyUp")',
    '      owner:SetBindingClick(true, "PADRSTICKDOWN", flickDown, "KeyDown")',
    '      owner:SetBindingClick(true, "PADRSTICKLEFT", flickLeft, "KeyLeft")',
    '      owner:SetBindingClick(true, "PADRSTICKRIGHT", flickRight, "KeyRight")',
    '    owner:SetBindingClick(true, "PAD2", self:GetFrameRef("ring-close"))',
    '    owner:SetBindingClick(true, "PAD1", use)',
  }
  local LISTED = { unpack(NAME_LINES) }
  for _, line in ipairs(BIND_LINES) do LISTED[#LISTED + 1] = line end

  --- The first line of `file`'s code that names a flick button, the A button or a stick direction key (or,
  --  in Ring.lua, binds any key) and isn't listed above, a listed line that's missing (Ring.lua only), or nil.
  local function FlickUse(file, text)
    local code = ReadCode(file, text)
    if file == FLICK_FILE then
      local missing
      code, missing = TakeLines(code, LISTED)
      if not code then return missing end
      local bind = LineWith(code, "SetBindingClick")
      if bind then return bind end
    end
    return LineWith(code, "Ring_Flick") or LineWith(code, "Ring_Use") or LineWith(code, "PADRSTICK[UDLR]")
  end

  it("only Ring.lua names the SofaboundRing_Flick* and SofaboundRing_Use buttons (once each) and the four "
    .. "stick keys (in its open snippet)", function()
    for file, text in pairs(AddonFiles()) do
      assert.is_nil(FlickUse(file, text), file)
    end
    local Ring = wow.LoadAddon().Ring
    assert.is_nil(Ring.FLICK_NAME)
    assert.same({ KeyUp = "SofaboundRing_FlickUp", KeyDown = "SofaboundRing_FlickDown",
      KeyLeft = "SofaboundRing_FlickLeft", KeyRight = "SofaboundRing_FlickRight" }, Ring.FLICK_NAMES)
    assert.equal("SofaboundRing_Use", Ring.USE_NAME)
    for _, line in ipairs(BIND_LINES) do
      local _, count = Ring.PRE_CLICK_SNIPPET:gsub("\n" .. line:gsub("%p", "%%%0") .. "\n", "")
      assert.equal(1, count, line)
      for key, text in pairs(Ring) do
        if type(key) == "string" and key:find("_SNIPPET$") and key ~= "PRE_CLICK_SNIPPET" then
          assert.is_nil(text:find("PADRSTICK", 1, true), key)
        end
      end
    end
  end)

  it("flags another use anywhere, and a missing, changed or extra listed line in Ring.lua", function()
    local bads = { 'CreateFrame("Button", "SofaboundRing_Flick", UIParent)', "_G.SofaboundRing_Flick:Click()",
      "_G.SofaboundRing_FlickUp:Click()", 'local b = _G["SofaboundRing_FlickLeft"]',
      'local n = "SofaboundRing_" .. "Flick"', 'SetOverrideBindingClick(f, true, "PADRSTICKUP", "x")',
      'local k = "PADRSTICK" .. "LEFT"', 'IsKeyDown("PADRSTICKRIGHT")', 'x = [[PADRSTICKDOWN]]',
      "_G.SofaboundRing_Use:Click()", 'local n = "SofaboundRing_" .. "Use"' }
    local real = Read(FLICK_FILE)
    for _, bad in ipairs(bads) do
      for _, file in ipairs({ "Settings.lua", "RingPress.lua", "RingFlick.lua", "Rings.lua" }) do
        assert.is_truthy(FlickUse(file, Read(file) .. "\n" .. bad .. "\n"), file .. ": " .. bad)
      end
      assert.is_truthy(FlickUse(FLICK_FILE, real .. "\n" .. bad .. "\n"), bad)
      assert.is_truthy(FlickUse("Extra.xml", "<OnLoad>" .. bad .. "</OnLoad>"), bad)
    end
    assert.is_truthy(FlickUse(FLICK_FILE, real .. '\nowner:SetBindingClick(true, "PAD3", use)\n'))
    local code = ReadCode(FLICK_FILE, real)
    for _, line in ipairs(LISTED) do
      local at, stop = code:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      assert.equal("missing: " .. line, FlickUse(FLICK_FILE, code:sub(1, at) .. code:sub(stop)))
      assert.is_truthy(FlickUse(FLICK_FILE, code:sub(1, stop) .. line .. code:sub(stop)), "twice: " .. line)
      assert.is_truthy(FlickUse(FLICK_FILE, code:sub(1, stop - 1) .. " x()" .. code:sub(stop)), "changed: " .. line)
    end
    for _, good in ipairs({ "-- SofaboundRing_Flick and PADRSTICKUP in a comment", "--[[ PADRSTICKLEFT ]] x()",
      'local key = "PADRSTICK"' }) do
      assert.is_nil(FlickUse("Settings.lua", good .. "\n"), good)
      assert.is_nil(FlickUse(FLICK_FILE, real .. "\n" .. good .. "\n"), good)
    end
  end)
end)

describe("UIErrorsFrame static checks (spec 032)", function()
  -- Only ns.ShowError (Core.lua) may name the shared error frame, and only with these lines: call-only
  -- use of AddExternalErrorMessage, else AddMessage, each guarded (no hooks, field writes, suppression).
  local OWNER = "Core.lua"
  local LISTED = {
    "  local frame, color = UIErrorsFrame, RED_FONT_COLOR",
    "  if type(frame) == \"table\" then",
    "    if type(frame.AddExternalErrorMessage) == \"function\" then",
    "      local ok = pcall(function() frame:AddExternalErrorMessage(text) end)",
    "    if type(frame.AddMessage) == \"function\" and type(color) == \"table\" and type(color.GetRGB) == "
      .. "\"function\" then",
    "      local ok = pcall(function() frame:AddMessage(text, color:GetRGB()) end)",
  }
  local BANNED = { "UIErrorsMixin", "SetMessagesSuppressed", "SuppressMessagesThisFrame",
    "TryFlashingExistingMessage", "CheckAddMessage" }

  --- The first disallowed use of the error frame in `file`'s `text`, or nil.
  local function ErrorFrameUse(file, text)
    local code, _, values = ReadCode(file, text)
    for _, value in ipairs(values) do
      if value:find("UIErrorsFrame", 1, true) then return value end
    end
    for _, name in ipairs(BANNED) do
      if code:find(name, 1, true) then return name end
    end
    if file == OWNER then
      local rest, missing = TakeLines(code, LISTED)
      if not rest then return missing end
      code = rest:gsub("%f[%w_]frame%f[^%w_]", "UIErrorsFrame")
    end
    return LineWith(code, "%f[%w_]UIErrorsFrame%f[^%w_]")
  end

  it("only ns.ShowError names UIErrorsFrame, with its listed calls only", function()
    for file, text in pairs(AddonFiles()) do
      assert.is_nil(ErrorFrameUse(file, text), file)
    end
  end)

  it("flags another use anywhere, and a missing or extra use in Core.lua", function()
    local real = Read(OWNER)
    local bads = { "UIErrorsFrame:AddMessage(\"x\")", "hooksecurefunc(UIErrorsFrame, \"AddMessage\", f)",
      "UIErrorsFrame.flag = true", "local f = _G[\"UIErrors\" .. \"Frame\"]", "x:SetMessagesSuppressed(true)",
      "y:CheckAddMessage(\"x\")" }
    for _, bad in ipairs(bads) do
      assert.is_truthy(ErrorFrameUse("RingEditor.lua", Read("RingEditor.lua") .. "\n" .. bad .. "\n"), bad)
      assert.is_truthy(ErrorFrameUse(OWNER, real .. "\n" .. bad .. "\n"), bad)
    end
    assert.is_truthy(ErrorFrameUse(OWNER, real .. "\nframe.flag = true\n"))
    local code = ReadCode(OWNER, real)
    for _, line in ipairs(LISTED) do
      local at, stop = code:find("\n" .. line .. "\n", 1, true)
      assert.truthy(at, line)
      assert.equal("missing: " .. line, ErrorFrameUse(OWNER, code:sub(1, at) .. code:sub(stop)))
    end
    assert.is_nil(ErrorFrameUse("RingEditor.lua", "-- UIErrorsFrame in a comment\nlocal x = 1\n"))
  end)
end)

describe("ring editor chat lines (spec 032 AC8)", function()
  -- Every line in an editor file that calls Print(, ns.Print( or Internal.Print( is pinned here, so a new
  -- chat call (a refusal that should be red) or a removed one fails this test. The remaining ones are
  -- successes, notes or slash output. Refusals go to ShowError (see RingEditor.lua's "Messages" rule).
  local PINNED = {
    ["RingEditor.lua"] = {
      "if message ~= nil then ns.Print(message) end", -- the Print helper's own body
      "Print(message)", -- Delete success ("Deleted ...")
      "Print(message)", -- rename success ("Renamed ...")
      "Print(why)", -- Open's chat refusal (slash commands)
    },
    ["RingEditorAddPicker.lua"] = {},
    ["RingEditorPlace.lua"] = {
      "Internal.Print(note)", -- the old account macro note (after any red line)
      "Internal.Print(text(ring.id, page, id, _G))", -- the ring was placed or unbound
      "Internal.Print(Layout.UnboundText(thing))", -- another held action was unbound
    },
    ["RingEditorDrag.lua"] = {
      "if ok then Internal.Print(message) else ns.ShowError(message) end", -- drag-out: success only
      "Internal.Print(note)", -- the old account macro note, on a refusal (after the red line)
      "Internal.Print(note)", -- the same note on success
    },
    ["RingEditorStyle.lua"] = {},
    ["RingEditorArt.lua"] = {},
    ["RingEditorTooltip.lua"] = {},
    ["RingEditorPlacePanel.lua"] = {},
    ["RingEditorList.lua"] = {},
    ["WindowParts.lua"] = {},
    ["WindowKeys.lua"] = {},
    ["SettingsWindow.lua"] = {},
    ["SettingsSelect.lua"] = {},
    ["SettingsDefaults.lua"] = {},
    ["WhatsNew.lua"] = {
      "if why then ns.Print(why) else WhatsNew.Open() end", -- /sofa new's refusal
    },
  }
  -- Settings.lua: the lines that may call ns.Print (none of them is in OnOpenSettings).
  local SETTINGS_PRINTS = {
    "ns.Print(why)", -- slash output
  }

  --- The trimmed code lines of `text` that call a Print function, skipping comments and the helper's
  -- definition, sorted.
  local function PrintLines(text)
    local out = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
      local trimmed = line:match("^%s*(.-)%s*$")
      if trimmed:sub(1, 2) ~= "--" and trimmed:find("%f[%w_]Print%(")
          and not trimmed:find("^local function Print%(") then
        out[#out + 1] = trimmed
      end
    end
    table.sort(out)
    return out
  end

  --- Whether `text`'s print lines are exactly `list` (sorted copy compared); nil if so, else a message.
  local function Mismatch(text, list)
    local want = {}
    for i, line in ipairs(list) do want[i] = line end
    table.sort(want)
    local got = PrintLines(text)
    if #got ~= #want then return "expected " .. #want .. " chat calls, found " .. #got end
    for i = 1, #got do
      if got[i] ~= want[i] then return "unlisted: " .. got[i] end
    end
    return nil
  end

  --- The text of the Settings.lua function OnOpenSettings.
  local function OpenSettingsBody(text)
    local from = text:find("local function OnOpenSettings()", 1, true)
    local stop = from and text:find("\nend\n", from, true)
    return from and stop and text:sub(from, stop) or ""
  end

  it("each editor file's chat calls are exactly the pinned successes, notes and slash output", function()
    for file, list in pairs(PINNED) do
      assert.is_nil(Mismatch(Read(file), list), file)
    end
  end)

  it("fails on a planted extra chat call and on a removed one", function()
    local text = Read("RingEditorDrag.lua")
    local list = PINNED["RingEditorDrag.lua"]
    assert.is_nil(Mismatch(text, list))
    assert.is_truthy(Mismatch(text .. "\n  Internal.Print(message)\n", list))
    assert.is_truthy(Mismatch(text .. "\n  ns.Print(\"x\")\n", list))
    assert.is_truthy(Mismatch(text .. "\n  Print(why)\n", list))
    assert.is_truthy(Mismatch(text:gsub("\n    Internal.Print%(note%)", "", 1), list))
    assert.is_nil(Mismatch(text .. "\n  -- Internal.Print(message)\n", list)) -- a comment is fine
    assert.is_truthy(Mismatch("", list))
  end)

  it("the Options page's button has no chat call of its own, and Settings.lua's are pinned", function()
    local text = Read("Settings.lua")
    local body = OpenSettingsBody(text)
    assert.truthy(body:find("ShowError(", 1, true))
    assert.same({}, PrintLines(body))
    assert.is_nil(Mismatch(text, SETTINGS_PRINTS))
    assert.is_truthy(Mismatch(text, {}))
    local planted = text:gsub("(local function OnOpenSettings%(%)\n)", "%1  ns.Print(why)\n", 1)
    assert.is_truthy(#PrintLines(OpenSettingsBody(planted)) > 0)
  end)
end)

-- The game font draws no arrows: string literals may hold only ASCII, the middle dot and plus-minus.
describe("string literal characters (spec 033 F5)", function()
  local function BadLiteral(text)
    for _, piece in ipairs(LuaPieces(text)) do
      if piece.value then
        local plain = piece.value:gsub("\194\183", ""):gsub("\194\177", "")
        if plain:find("[\128-\255]") then return piece.value end
      end
    end
    return nil
  end

  it("every addon Lua file's string literals are ASCII, middle dot or plus-minus", function()
    for _, file in ipairs(wow.TocFiles()) do
      if file:match("%.lua$") then assert.is_nil(BadLiteral(Read(file)), file) end
    end
  end)

  it("fails on an arrow typed as a literal or written as byte escapes", function()
    assert.is_truthy(BadLiteral('local a = "Collections \226\134\146 Toys"'))
    assert.is_truthy(BadLiteral('local a = "Collections \\226\\134\\146 Toys"'))
    assert.is_truthy(BadLiteral("local a = 'x \\226\\134\\146'"))
  end)

  it("allows comments with other characters and the two allowed characters", function()
    assert.is_nil(BadLiteral('-- Page \226\134\146 \194\183 \226\128\166\nlocal a = "x"'))
    assert.is_nil(BadLiteral('local a = "Page 1 \194\183 LT \194\177 \\194\\183 \\194\\177"'))
  end)
end)

describe("wording (spec 045 AC10)", function()
  it("no string in the addon says Blizzard doesn't allow something", function()
    local found = {}
    for _, file in ipairs(wow.TocFiles()) do
      if file:find("%.lua$") then
        local _, _, values = ReadCode(file, Read(file))
        for _, value in ipairs(values) do
          if value:find("Blizzard") and value:find("allow") then found[#found + 1] = file .. ": " .. value end
        end
      end
    end
    assert.same({}, found)
  end)
end)
