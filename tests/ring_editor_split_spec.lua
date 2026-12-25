-- Spec 017: the ring editor's pickers live in their own files. These tests pin what must not change
-- by the split: the global frame names, the public ns.RingEditor API and (T2) using the Add picker and
-- Place in any order.
local wow = require("tests.wow_stubs")

local SPELL = 5

local function Press(...)
  for _, key in ipairs({ ... }) do wow.PressKey(key) end
end

local function GlobalNames()
  local set = {}
  for key in pairs(_G) do
    if type(key) == "string" and key:find("^Sofabound") then set[key] = true end
  end
  return set
end

-- Names in `after` that `before` didn't have.
local function Added(before, after)
  local set = {}
  for key in pairs(after) do
    if not before[key] then set[key] = true end
  end
  return set
end

local function Sorted(set)
  local list = {}
  for key in pairs(set) do list[#list + 1] = key end
  table.sort(list)
  return list
end

-- The 0.7.5 editor globals: the editor, the template's children (made from the window's name;
-- Bg, Portrait and TitleText are textures and font strings), the ten key buttons and the footer.
local GLOBAL_NAMES = {
  "SofaboundRing_Editor",
  "SofaboundRing_EditorBg",
  "SofaboundRing_EditorCloseButton",
  "SofaboundRing_EditorFooter",
  "SofaboundRing_EditorInset",
  "SofaboundRing_EditorPortrait",
  "SofaboundRing_EditorTitleText",
  "SofaboundRing_Editor_A",
  "SofaboundRing_Editor_B",
  "SofaboundRing_Editor_Down",
  "SofaboundRing_Editor_LB",
  "SofaboundRing_Editor_Left",
  "SofaboundRing_Editor_RB",
  "SofaboundRing_Editor_Right",
  "SofaboundRing_Editor_Up",
  "SofaboundRing_Editor_X",
  "SofaboundRing_Editor_Y",
  -- Placing (spec 033).
  "SofaboundRing_PlaceFooter",
  "SofaboundRing_PlacePanel",
  "SofaboundRing_Place_1",
  "SofaboundRing_Place_2",
  "SofaboundRing_Place_3",
  "SofaboundRing_Place_4",
  "SofaboundRing_Place_5",
  "SofaboundRing_Place_6",
  "SofaboundRing_Place_7",
  "SofaboundRing_Place_8",
}

-- The ones of those that are frames (CreateFrame with a name).
local FRAME_NAMES = {}
for _, name in ipairs(GLOBAL_NAMES) do
  if not (name:find("Bg$") or name:find("Portrait$") or name:find("TitleText$")) then
    FRAME_NAMES[#FRAME_NAMES + 1] = name
  end
end

-- Every ns.RingEditor field of 0.7.5 and its type (spec 017 AC6), less ROW_HOVER_ATLAS and FOCUS_ROW_ATLAS
-- (removed by spec 024: the rows' old mouse-over art and the old blue focus art), plus Refusal
-- (spec 032: buttons check it before opening the editor), less BUTTON_WIDTHS
-- (spec 033: the bottom strip's buttons fit their text), less ADD_RING_TEXT and ROW_SELECTED_ATLAS and plus
-- SLOT_DOWN_ATLAS (spec 033 T6), less CANCEL_LABEL, CONFIRM_LABEL and RENAME_LABEL (spec 033 T7: the popup's
-- own Okay / Cancel / Yes / No), less PICKER_TAB_TEMPLATE and PICKER_TITLE and plus PickerTabLabel (spec 033 T8:
-- the Add picker's tabs are side tabs, named by PickerTabLabel), plus HoldsKeys (spec 038 F1).
local API = {
  BINDINGS = "table", BUTTON_LABELS = "table",
  BUTTON_TEMPLATE = "string", ConfirmText = "function", EMPTY_TEXTS = "table",
  FALLBACK_PORTRAIT_ICON = "string", FOCUS_SLOT_ATLAS = "string",
  GetFrame = "function", GetOwner = "function", GetState = "function", GetWidgets = "function",
  HINT_TEXT = "string", Handle = "function", HoldsKeys = "function", INPUT_TEMPLATE = "string",
  INSET_TEMPLATE = "string", IsRenaming = "function", IsShown = "function",
  MACRO_GONE_TEXT = "function", NAME = "string", NO_ITEMS_TEXT = "string",
  NO_SPELLS_TEXT = "string", NewFromTemplate = "function", Open = "function",
  OpenLast = "function",
  PICKER_TAB_LABELS = "table", PickerTabLabel = "function",
  POLL_INTERVAL = "number", Refusal = "function",
  Refresh = "function", SLOT_BACKGROUND_ATLAS = "string", SLOT_DOWN_ATLAS = "string",
  SLOT_BORDER_ATLAS = "string", SelectPickerTab = "function", SetArt = "function",
  TITLE = "string", WINDOW_TEMPLATE = "string", Close = "function",
}

describe("ring editor split (spec 017)", function()
  local ns

  local function Setup()
    local saved = { SofaboundCharDB = { rings = { list = {
      { id = "1", slices = { { kind = "item", id = 111 } } },
      { id = "Food", slices = {} },
    } } } }
    ns = wow.LoadAndInit({ savedVariables = saved })
    wow.items[111] = { name = "Conjured Bread", icon = 1001, count = 5 }
    wow.items[222] = { name = "Healing Potion", icon = 1002, count = 3 }
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.InstallMacros()
    wow.InstallActionBar()
    wow.MakeGamepadActionBar()
    wow.AllowBarReads()
    wow.spells[SPELL] = { name = "Fireball", icon = 999, known = true, usable = true }
  end

  local function State() return ns.RingEditor.GetState() end

  describe("the global frame names (AC5)", function()
    it("creates no editor frame or global at load (the pickers' files included)", function()
      Setup()
      for key in pairs(GlobalNames()) do
        assert.is_falsy(key:find("^SofaboundRing_Editor") or key:find("^SofaboundRing_Place"), key)
      end
      for _, frame in ipairs(wow.frames) do
        assert.is_falsy(type(frame.name) == "string" and (frame.name:find("^SofaboundRing_Editor")
          or frame.name:find("^SofaboundRing_Place")))
      end
    end)

    it("the editor, the Add picker and placing create exactly the listed names", function()
      Setup()
      local before, framesBefore = GlobalNames(), #wow.frames
      ns.RingEditor.Open()
      Press("PADDDOWN", "PAD1", "PADDRIGHT", "PAD1") -- select Food, then A on its empty slot 1
      assert.equal("picker", State().mode)
      Press("PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER",
        "PADRSHOULDER", "PADRSHOULDER")
      Press("PADLSHOULDER", "PADLSHOULDER", "PADLSHOULDER", "PADLSHOULDER", "PADLSHOULDER", "PADLSHOULDER",
        "PADLSHOULDER", "PADLSHOULDER")
      for _, name in ipairs({ "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes",
          "macros" }) do
        ns.RingEditor.SelectPickerTab(name)
      end
      Press("PAD2") -- B closes the picker
      assert.equal("browse", State().mode)
      Press("PAD4") -- Y: Place on action bar
      assert.is_true(_G.SofaboundRing_PlacePanel:IsShown())
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "spell", id = SPELL, texture = 999 }
      Press("PADDLEFT", "PAD2") -- hold the spell, then cancel
      assert.is_true(ns.RingEditor.GetFrame():IsShown())
      ns.RingEditor.Close()
      assert.same(GLOBAL_NAMES, Sorted(Added(before, GlobalNames())))
      local named = {}
      for i = framesBefore + 1, #wow.frames do
        local name = wow.frames[i].name -- some frames reuse the field for a name font string
        if type(name) == "string" then named[name] = true end
      end
      assert.same(FRAME_NAMES, Sorted(named))
    end)
  end)

  describe("the Add picker and Place in any order (spec 017 T2 edge case)", function()
    -- `what`: "browse", "picker" or "place".
    local function AssertShown(what)
      assert.equal(what == "picker" and "picker" or "browse", State().mode)
      assert.equal(what == "picker", ns.RingEditor.GetWidgets().picker:IsShown())
      assert.equal(what ~= "place", ns.RingEditor.GetFrame():IsShown())
      local panel = _G.SofaboundRing_PlacePanel
      assert.equal(what == "place", panel ~= nil and panel:IsShown())
    end

    local function PlacedCount()
      local n = 0
      for _, line in ipairs(wow.chat) do
        if line:find("placed on", 1, true) then n = n + 1 end
      end
      return n
    end

    it("Add, Place, Add, Place twice, then a place on an empty slot: no errors, the listed names", function()
      Setup()
      local before, framesBefore = GlobalNames(), #wow.frames
      ns.RingEditor.Open()
      Press("PADDDOWN", "PAD1", "PADDRIGHT") -- select Food (no slices), focus its slot 1
      AssertShown("browse")
      local function AddThenPlace()
        Press("PAD1") -- A on the empty slot: the Add picker
        AssertShown("picker")
        Press("PAD2") -- B: back
        AssertShown("browse")
        Press("PAD4") -- Y: Place on action bar
        AssertShown("place")
      end
      local function Back()
        Press("PAD2") -- B: back where Y was pressed
        AssertShown("browse")
      end
      -- Add -> back -> Place -> back -> Add -> back -> Place, twice.
      for round = 1, 2 do
        AddThenPlace()
        Back()
        AddThenPlace()
        if round == 1 then Back() end
      end
      local storage = ns.RingBarActions.StorageSlot(1, 1)
      assert.is_nil(wow.actions[storage])
      Press("PADDLEFT")
      AssertShown("browse")
      assert.equal("macro", wow.actions[storage].type)
      assert.equal(1, PlacedCount())
      ns.RingEditor.Close()
      assert.same(GLOBAL_NAMES, Sorted(Added(before, GlobalNames())))
      local named = {}
      for i = framesBefore + 1, #wow.frames do
        local name = wow.frames[i].name
        if type(name) == "string" then named[name] = true end
      end
      assert.same(FRAME_NAMES, Sorted(named))
    end)
  end)

  describe("the public API (AC6)", function()
    it("ns.RingEditor has exactly the 0.7.5 fields, with their types", function()
      Setup()
      local seen = {}
      for key, value in pairs(ns.RingEditor) do seen[key] = type(value) end
      local want = {}
      for key, kind in pairs(API) do want[key] = kind end
      assert.same(want, seen)
    end)
  end)
end)
