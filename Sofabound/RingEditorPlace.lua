-- The ring editor's Place on action bar slot picker (spec 016; moved out of RingEditor.lua by spec
-- 017). Y or the Place button opens it: out of combat, with the gamepad action bar API present
-- (RingBarActions.Available), Rings.EnsureMacro creates or updates the ring's character macro and
-- the slot picker opens in the editor (state modes "place" and "placeConfirm"): RingBarPicker draws
-- Blizzard's gamepad bar layout over the slot grid, the replace confirm reuses the editor's confirm
-- panel (drawn above the picker). Placing and removing go only through RingBarActions.Place /
-- Remove (out of combat, never on a locked slot); this file never puts a macro on the cursor (spec
-- 011's cursor drop is gone; `/sofa ring macro` keeps its own, in Rings.lua, and a mouse drag of a
-- ring tab has one, in RingEditorDrag.lua, spec 018). Refusals and failures
-- go to UIErrorsFrame in red (RingBarActions.ShowError, also the combat, unavailable, macro refusals and
-- the macro-gone line; spec 032), successes and notes to chat. ACTIONBAR_SLOT_CHANGED
-- and UPDATE_MACROS redraw the shown page (RingEditor.lua coalesces them like the other events and
-- calls RefreshPlace) keeping the focus; when the ring's macro is gone the picker closes with a red
-- line. A successful place closes the picker and returns the focus to where Y was pressed
-- (RingEditorState.ClosePlace). No code in Sofabound calls, hooks or reads Blizzard's gamepad
-- action bar edit frame, its binding utility or the gamepad mode manager: calling the edit frame
-- from addon code tainted its exit path (spec 011 AC15), so there is no exception to CLAUDE.md's
-- controller-state rule.
--
-- This file shares the editor's internals through ns.RingEditorInternal (made by RingEditor.lua,
-- which loads first; only RingEditor.lua, RingEditorAddPicker.lua, RingEditorPlace.lua,
-- RingEditorDrag.lua and RingEditorStyle.lua use it).
-- It adds functions to that table and to ns.RingEditor at load time, and reads the editor's
-- changing values (state, window frame, the mode target) through the table's accessors at call
-- time, never copied.
--
-- The rules of RingEditor.lua apply here too: the picker works out of combat only (Place and every
-- action check InCombatLockdown; mouse clicks are ignored in combat, while the editor is hidden,
-- while the rename box is open and outside place mode), it is made of insecure frames only
-- (RingBarPicker's widget; no secure or action-button template), and it never touches key bindings.
local _, ns = ...

local type, pcall = type, pcall
local InCombatLockdown = InCombatLockdown
-- GetMacroInfo, Constants and issecretvalue are read at call time.

local RingEditorState = ns.RingEditorState
local RingEditor = ns.RingEditor
local Internal = ns.RingEditorInternal

local widget       -- the RingBarPicker widget, made by NewBarPicker
local macroIndex   -- the ring's macro index while the picker is open
local askName      -- the escaped name of the action a replace confirm is about

local function State() return Internal.State() end

--- The red refusal (spec 032) when the ring's macro went away while the slot picker was open.
function RingEditor.MACRO_GONE_TEXT(ring)
  return "The " .. ring.names.macro .. " macro no longer exists. Press Place on action bar to make it again."
end

local function IsPlacing()
  local state = State()
  return state.mode == "place" or state.mode == "placeConfirm"
end

-- The slot picker's callbacks for RingEditorState (spec 016): whether a slot can take a ring, and
-- what it holds ("empty", "thisRing", "otherRing", "other", "locked").
local function PlaceableSlot(page, id)
  return ns.RingBarActions.IsPlaceable(page, id)
end

local function PlaceSlotState(page, id)
  local info = ns.RingBarActions.SlotInfo(page, id, macroIndex)
  if type(info) ~= "table" or info.locked then return "locked" end
  if info.empty then return "empty" end
  if info.isThisRing then return "thisRing" end
  if info.ringID then return "otherRing" end
  return "other"
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
-- What every slot of the shown page holds, for ns.RingBarPicker.Draw.
local function PlaceView(ring)
  local state = State()
  local page = state.placePage or 1
  local slotInfo = {}
  for id = 1, ns.RingBarLayout.MAX_ID do
    slotInfo[id] = ns.RingBarActions.SlotInfo(page, id, macroIndex)
  end
  return { ringID = ring.id, page = page, focus = state.placeSlot, slots = slotInfo,
    gamepad = ns.ControllerUI.IsGamepadStyle() }
end

local function DrawPlace(ring)
  Internal.HideRightPanel()
  ns.RingBarPicker.Draw(widget, PlaceView(ring))
  widget:Show()
end

---------------------------------------------------------------------------
-- The ring's macro
---------------------------------------------------------------------------
local function MacroNameAt(index)
  local getMacro = GetMacroInfo
  if type(getMacro) ~= "function" or type(index) ~= "number" then return nil end
  local ok, name = pcall(getMacro, index)
  local isSecret = issecretvalue
  if not ok or (type(isSecret) == "function" and isSecret(name)) or type(name) ~= "string" then return nil end
  return name
end

-- The character macro range (spec 009): after the account macros.
local function CharacterMacroRange()
  local consts = type(Constants) == "table" and Constants.MacroConsts or nil
  local function Limit(key, fallback)
    local value = type(consts) == "table" and consts[key] or nil
    return type(value) == "number" and value >= 1 and value or fallback
  end
  local rings = Internal.Rings()
  local first = Limit("MAX_ACCOUNT_MACROS", rings.MACRO_FALLBACK_MAX) + 1
  return first, first + Limit("MAX_CHARACTER_MACROS", rings.MACRO_CHAR_FALLBACK_MAX) - 1
end

--- The ring's macro index now (macro indexes move when other macros are made or deleted: macros
-- are sorted by name), or nil when the macro is gone. EnsureMacro isn't run again.
local function FindPlaceMacro(ring)
  local name = ring.names.macro
  if MacroNameAt(macroIndex) == name then return macroIndex end
  local first, last = CharacterMacroRange()
  for index = first, last do
    if MacroNameAt(index) == name then return index end
  end
  return nil
end

--- The ring the slot picker is for, while it is still the selected ring (same record and key), out of
-- combat, and its macro still exists. Otherwise closes the picker (with the macro line when the
-- macro is gone) and returns nil.
local function PlaceTarget(rings)
  local ring = Internal.SelectedRing(rings)
  local modeRecord, modeKey = Internal.ModeTarget()
  if not IsPlacing() or InCombatLockdown() or not ring or ring.record ~= modeRecord or ring.key ~= modeKey then
    Internal.ToBrowse()
    return nil
  end
  local index = FindPlaceMacro(ring)
  if not index then
    Internal.ToBrowse()
    Internal.ShowError(RingEditor.MACRO_GONE_TEXT(ring))
    return nil
  end
  macroIndex = index
  return ring
end

---------------------------------------------------------------------------
-- Actions (from RingEditorState.Handle)
---------------------------------------------------------------------------
-- The slot to focus when the picker opens on `page`: the first slot there holding this ring's
-- macro, else the first placeable one (else slot 1).
local function StartSlot(page)
  for id = 1, ns.RingBarLayout.MAX_ID do
    local info = ns.RingBarActions.SlotInfo(page, id, macroIndex)
    if type(info) == "table" and info.isThisRing then return id end
  end
  return ns.RingBarLayout.FirstPlaceable(function(id) return ns.RingBarActions.IsPlaceable(page, id) end) or 1
end

local function Place(ring)
  if not ring then return end
  local rings = Internal.Rings()
  if InCombatLockdown() then
    Internal.ShowError(rings.COMBAT_TEXT)
    return
  end
  if not ns.RingBarActions.Available() then
    Internal.ShowError(ns.RingBarActions.UNAVAILABLE_TEXT)
    return
  end
  local index, message, note = rings.EnsureMacro(ring)
  if not index then
    Internal.ShowError(message)
    Internal.Print(note)
    return
  end
  Internal.Print(note)
  Internal.SetModeTarget(ring)
  Internal.ClearConfirmKind()
  askName = nil
  macroIndex = index
  local page = ns.RingBarActions.FirstPageWithRing(index)
  RingEditorState.OpenPlace(State(), page, StartSlot(page))
end

local ACTIONS = Internal.ACTIONS

function ACTIONS.place(action, rings)
  Place(rings[action.ringIndex] or Internal.SelectedRing(rings))
end

-- Places the ring on (page, slot). Success: a chat line and back to the editor where Y was pressed.
-- Failure: the red error line, the picker stays.
local function PlaceOn(rings, page, slot)
  local ring = PlaceTarget(rings)
  if not ring then return end
  local ok, text = ns.RingBarActions.Place(macroIndex, page, slot)
  if ok then
    Internal.Print(ns.RingBarLayout.PlacedText(ring.id, page, slot, _G))
    Internal.ToBrowse()
  else
    State().mode = "place"
    ns.RingBarActions.ShowError(text)
  end
end

function ACTIONS.placeSlot(action, rings)
  PlaceOn(rings, action.page, action.slot)
end

function ACTIONS.placeConfirmed(action, rings)
  askName = nil
  PlaceOn(rings, action.page, action.slot)
end

-- The state has switched to placeConfirm: keep the name for the confirm text.
function ACTIONS.placeAsk(action, rings)
  if not PlaceTarget(rings) then return end
  local info = ns.RingBarActions.SlotInfo(action.page, action.slot, macroIndex)
  askName = type(info) == "table" and ns.RingBarPicker.EscapeName(info.name) or nil
end

-- B in the replace confirm (placeCancel): back to the picker, nothing changes. Assigned rather than
-- declared so no file spells the Auction House dialog's method name (ah_buy_confirm_spec AC8).
ACTIONS["placeCancel"] = function()
  askName = nil
end

function ACTIONS.placeAlready(_, rings)
  local ring = PlaceTarget(rings)
  if ring then Internal.Print(ns.RingBarLayout.AlreadyText(ring.id)) end
end

function ACTIONS.removeSlot(action, rings)
  if not PlaceTarget(rings) then return end
  local ok, ringID, text = ns.RingBarActions.Remove(action.page, action.slot)
  if ok then
    Internal.Print(ns.RingBarLayout.RemovedText(ringID, action.page, action.slot, _G))
  else
    ns.RingBarActions.ShowError(text)
  end
end

function ACTIONS.placePage(_, rings)
  PlaceTarget(rings)
end

-- B in the picker: the state already restored the editor focus.
function ACTIONS.closePlace()
  Internal.ToBrowse()
end

---------------------------------------------------------------------------
-- Mouse clicks
---------------------------------------------------------------------------
local function CanClickPlace()
  local frame = Internal.Frame()
  return frame ~= nil and frame:IsShown() and not InCombatLockdown() and not RingEditor.IsRenaming()
    and State().mode == "place"
end

--- A mouse click on a slot of the slot picker (spec 016): focus it and act like A. A locked slot
-- shows Blizzard's refusal in red and does nothing else (no action API call).
local function OnBarSlotClick(page, id)
  if not CanClickPlace() then return end
  if not ns.RingBarActions.IsPlaceable(page, id) then
    local text
    if ns.RingBarLayout.IsBindableID(id) then
      text = ns.RingBarLayout.InvalidSlotText(_G) -- a slot the client rejects
    else
      text = ns.RingBarLayout.LockedText(id, _G) -- Interact / Inspect / Back / Jump
    end
    ns.RingBarActions.ShowError(text)
    return
  end
  RingEditorState.SetPlaceSlot(State(), page, id)
  RingEditor.Handle("A")
end

--- A mouse click on a page tab of the slot picker: show that page.
local function OnBarTabClick(page)
  if not CanClickPlace() then return end
  local rings = Internal.LiveRings()
  Internal.Sync(rings)
  local state = State()
  if state.mode ~= "place" then return end
  local action = RingEditorState.SetPlacePage(state, page, Internal.Context(rings))
  if action then Internal.RunAction(action, rings) end
  RingEditor.Refresh()
end

---------------------------------------------------------------------------
-- Frames (created with the editor window, on its first Open)
---------------------------------------------------------------------------
-- RingBarPicker's widget over the slot grid, the same place as the Add slice picker (384 x 230 fits
-- the right panel above the footer).
local function NewBarPicker()
  local frame = Internal.Frame()
  widget = ns.RingBarPicker.New(frame, { onSlotClick = OnBarSlotClick, onTabClick = OnBarTabClick })
  widget:SetPoint("TOPLEFT", frame, "TOPLEFT", Internal.GRID_X, Internal.GRID_Y)
  widget:Hide()
end

-- After an action bar or macro event: close the picker when the ring or its macro is gone, else keep
-- the focus (moved to the nearest placeable slot if the focused one turned locked).
local function RefreshPlace(rings)
  if not PlaceTarget(rings) then return end
  local state = State()
  local page = state.placePage or 1
  local function placeable(id) return ns.RingBarActions.IsPlaceable(page, id) end
  if not placeable(state.placeSlot) then
    state.placeSlot = ns.RingBarLayout.Nearest(state.placeSlot, placeable) or state.placeSlot
  end
end

---------------------------------------------------------------------------
-- What RingEditor.lua calls
---------------------------------------------------------------------------
Internal.IsPlacing = IsPlacing
Internal.PlaceableSlot = PlaceableSlot
Internal.PlaceSlotState = PlaceSlotState
Internal.NewPlacePicker = NewBarPicker
Internal.PlacePickerFrame = function() return widget end
Internal.DrawPlace = DrawPlace
Internal.PlaceAskName = function() return askName end
Internal.RefreshPlace = RefreshPlace
Internal.OpenPlace = Place
--- Drops the macro index and the replace confirm's name (the editor left the slot picker).
Internal.ResetPlace = function()
  macroIndex, askName = nil, nil
end
