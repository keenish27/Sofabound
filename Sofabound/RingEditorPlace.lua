-- Placing a ring on the action bar (spec 033): hides the editor, shows the Place panel and binds the 8
-- action bar buttons until placing ends. RingPlaceSession decides what a press does.
--
-- Rules for this file:
--  * No protected call in combat. Combat and a loading screen end placing through RingEditor.Close.
--  * Only the 8 keys are bound, on an owner of its own. Every ending frees them, at
--    PLAYER_REGEN_ENABLED when lockdown has already started.
--  * The triggers only reach the bar while no window has Blizzard's focus. So the other windows are parked
--    (WindowFocus.lua), and while a window or pop-up still has focus, placing waits with its keys free.
--  * Never start with a pop-up or the Buy dialog open: it could get the focus, and the next A would accept or buy.
--  * Keys 1 and 3 are let go while Blizzard's Shortcuts bar is active: there they page the bar. Never
--    page it from here, which could taint it.
--  * No ending changes the bar, except B while the ring is being moved: it puts the held thing on the
--    ring's old slot, or names it in red. Otherwise what's held is left off the bar, as Blizzard does.
--  * Blizzard's gamepad edit frame taints when an addon drives it, so it's never used.
local _, ns = ...

local type, pcall, ipairs, pairs = type, pcall, ipairs, pairs
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
-- GetBindingKey, GetBindingAction, IsKeyDown, issecretvalue and C_Timer are read at call time.

local RingEditor, Internal = ns.RingEditor, ns.RingEditorInternal
local Panel, Actions, Layout = ns.RingEditorPlacePanel, ns.RingBarActions, ns.RingBarLayout
local Reader = ns.RingBarReader
local ShowError = Internal.ShowError

local PANEL_NAME = "SofaboundRing_PlacePanel"
local BUTTON_NAME = "SofaboundRing_Place_"
local COMMAND = "GAMEPADACTIONBUTTON"
-- Blizzard's own keys for the 8 commands, for one that has none (docs/client-facts.md).
local DEFAULT_KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local BACK_KEY, UNBIND_KEY = "PAD2", "PAD3" -- B and X, as the panel's footer shows them
local PAGE_KEYS = { [1] = true, [3] = true } -- D-pad left and right
local POLL_INTERVAL = 0.2
local DRAG_HINT = "Drag the ring onto an action bar to place it."
local POPUP_OPEN = "Finish with the open pop-up or loot window first."

local placing             -- { ring, thing, session, keys, pageKeysFree, waiting } while a ring is being placed
local owner               -- owns the override bindings, and polls them
local unbindPending = false
local macroCheckQueued = false

--- The red line when the ring's macro went away while placing.
function RingEditor.MACRO_GONE_TEXT(ring)
  return "The " .. ring.names.macro .. " macro no longer exists. Place the ring again to make a new one."
end

local function Draw()
  local ring, session = placing.ring, placing.session
  local held = session:Held()
  local heldRing = session:IsThisRing(held)
  local view = { ringID = ring.id, holding = held ~= nil, heldRing = heldRing, moving = session:IsMoving(),
    waiting = placing.waiting }
  if held and not heldRing then
    view.icon, view.name = held.icon, Layout.ThingName(held)
    if held.kind == "spell" or held.kind == "item" then view.tooltip = { kind = held.kind, id = held.arg } end
  else
    view.icon = Internal.Rings().WantedIcon(ring.record)
  end
  return Panel.Draw(view)
end

---------------------------------------------------------------------------
-- The 8 keys
---------------------------------------------------------------------------
-- `f(...)`'s first result, or nil when it's missing, raises or answers a secret.
local function Call(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, value = pcall(f, ...)
  local isSecret = issecretvalue
  if not ok or (type(isSecret) == "function" and isSecret(value)) then return nil end
  return value
end

local function ReadKeys()
  local keys = {}
  for i, default in ipairs(DEFAULT_KEYS) do
    local key = Call(GetBindingKey, COMMAND .. i, 1)
    keys[i] = type(key) == "string" and key ~= "" and key or default
  end
  return keys
end

local function IsLetGo(index) return placing.pageKeysFree and PAGE_KEYS[index] == true end

-- Once let go, both must be up before they're taken back, so Blizzard gets the release of its press.
local function WantPageKeysFree()
  if Reader.IsShortcutsActive() then return true end
  if not placing.pageKeysFree then return false end
  for index in pairs(PAGE_KEYS) do
    if Call(IsKeyDown, placing.keys[index]) == true then return true end
  end
  return false
end

local function BindKeys()
  ClearOverrideBindings(owner)
  for i, key in ipairs(placing.keys) do
    if not IsLetGo(i) then SetOverrideBindingClick(owner, true, key, BUTTON_NAME .. i, "LeftButton") end
  end
end

local function FreeKeys()
  if not owner then return end
  owner:SetScript("OnUpdate", nil)
  unbindPending = InCombatLockdown() and true or false
  if not unbindPending then ClearOverrideBindings(owner) end
end

-- False when other UI took a key that isn't let go: the last owner to set a key wins.
local function OwnsKeys()
  if type(GetBindingAction) ~= "function" then return true end
  for i, key in ipairs(placing.keys) do
    if not IsLetGo(i) and GetBindingAction(key, true) ~= "CLICK " .. BUTTON_NAME .. i .. ":LeftButton" then
      return false
    end
  end
  return true
end

-- Whether a window or pop-up has the focus. When that changes, the keys and looks go or come back. The redraw can run
-- other addons' hooks, which can end placing.
local function CheckWaiting()
  local waiting = ns.WindowFocus.IsUIFocused()
  if waiting ~= placing.waiting then
    placing.waiting = waiting
    if waiting then
      ClearOverrideBindings(owner)
    else
      placing.pageKeysFree = WantPageKeysFree()
      BindKeys()
    end
    Draw()
  end
  return waiting
end

local function Poll(self, elapsed)
  if not placing or InCombatLockdown() or CheckWaiting() or not placing then return end
  -- Every frame, so a quick LB+RB and D-pad press reaches Blizzard.
  local free = WantPageKeysFree()
  if free ~= placing.pageKeysFree then
    placing.pageKeysFree = free
    BindKeys()
  end
  self.since = self.since + (type(elapsed) == "number" and elapsed or 0)
  if self.since < POLL_INTERVAL then return end
  self.since = 0
  if not OwnsKeys() then BindKeys() end
end

local function HoldKeys()
  unbindPending = false
  placing.pageKeysFree = WantPageKeysFree()
  if not placing.waiting then BindKeys() end
  owner.since = 0
  owner:SetScript("OnUpdate", Poll)
end

---------------------------------------------------------------------------
-- Ending
---------------------------------------------------------------------------
-- Ends placing once: `placing` is dropped first, since hiding the panel calls this again. The editor comes
-- back unless `keepHidden`.
local function EndPlacing(keepHidden)
  local run = placing
  if not run then return end
  placing = nil
  FreeKeys()
  run.session:End()
  Panel.Hide()
  ns.WindowFocus.Unpark() -- before the editor, which then takes the focus and gives it back to them
  if not keepHidden then Internal.ShowAfterPlacing() end
end

-- B, out of combat only: the one ending that can change the bar.
local function GoBack()
  local lost = placing.session:GoBack()
  EndPlacing()
  if lost then ShowError(Layout.NotPutBackText({ lost })) end
end

--- Ends placing, if a ring is being placed, and leaves the editor hidden.
function Internal.ClosePlacing() EndPlacing(true) end

function Internal.IsPlacing() return placing ~= nil end

--- Whether placing has the 8 keys. Read live: false as soon as a window or pop-up has the focus.
function Internal.PlacingHoldsKeys() return placing ~= nil and not ns.WindowFocus.IsUIFocused() end

-- False once the ring is deleted or renamed. The ID, not the key: a rename can change only its case.
local function RingIsLive()
  for _, ring in ipairs(Internal.LiveRings()) do
    if ring.record == placing.ring.record and ring.id == placing.ring.id then return true end
  end
  return false
end

-- Ends placing when the ring or its macro is gone. Returns true while placing goes on.
local function CheckRing()
  if not placing then return false end
  local ring = placing.ring
  if not RingIsLive() then
    EndPlacing()
  elseif not Actions.HasMacro(placing.thing) then
    EndPlacing()
    ShowError(RingEditor.MACRO_GONE_TEXT(ring))
  end
  return placing ~= nil
end

---------------------------------------------------------------------------
-- A press
---------------------------------------------------------------------------
-- The chat line for the ring: `text` is Layout.PlacedText or RemovedText.
local function PrintRing(text, ring, slot)
  local page, id = Actions.PageAndID(slot)
  Internal.Print(text(ring.id, page, id, _G))
end

local function Unbind()
  local session, ring = placing.session, placing.ring
  local thing, from = session:Unbind()
  if not thing then
    ShowError(from) -- Blizzard doesn't let this one be unbound
    return
  end
  EndPlacing()
  if session:IsThisRing(thing) then
    PrintRing(Layout.RemovedText, ring, from)
  else
    Internal.Print(Layout.UnboundText(thing))
  end
end

local function PressSlot(slot)
  local session, ring = placing.session, placing.ring
  local result, text = session:Press(slot)
  if not placing then return end
  if result == "refused" then
    ShowError(text)
    if session:IsOver() then EndPlacing() end -- the held action is gone
  elseif result == "placedRing" then
    EndPlacing()
    PrintRing(Layout.PlacedText, ring, slot)
  elseif result == "placedAction" then
    EndPlacing()
  else
    Draw()
  end
end

local function PressKey(index)
  if not placing or InCombatLockdown() or CheckWaiting() or not CheckRing() then return end
  local left, right = Call(IsKeyDown, "PADLTRIGGER") == true, Call(IsKeyDown, "PADRTRIGGER") == true
  local key, noTrigger = placing.keys[index], not (left or right)
  local slot, refusal = Actions.ResolvePress(index, left, right)
  if slot then
    PressSlot(slot)
  elseif noTrigger and key == BACK_KEY then
    GoBack()
  elseif noTrigger and key == UNBIND_KEY and placing.session:IsMoving() then
    Unbind()
  else
    ShowError(refusal)
  end
end

---------------------------------------------------------------------------
-- Starting
---------------------------------------------------------------------------
local function CreateKeyButtons()
  owner = CreateFrame("Frame", nil, UIParent)
  owner:EnableMouse(false)
  for i in ipairs(DEFAULT_KEYS) do
    local button = CreateFrame("Button", BUTTON_NAME .. i, owner)
    button:SetSize(1, 1)
    button:SetAlpha(0)
    button:EnableMouse(false)
    button:RegisterForClicks("AnyDown")
    button:SetScript("OnClick", function() PressKey(i) end)
  end
  Panel.SetOnHide(Internal.ClosePlacing)
  Internal.AddToSpecialFrames(PANEL_NAME)
end

-- The ring's macro as a held thing, or nil after the refusal is shown.
local function MacroThing(ring)
  local rings = Internal.Rings()
  local index, message, note = rings.EnsureMacro(ring)
  local thing = index and Actions.RingThing(index)
  if not thing then ShowError(message or rings.MACRO_FAILED_TEXT) end
  Internal.Print(note)
  return thing
end

--- Starts placing `ring` on the action bar. Does nothing in combat.
function Internal.StartPlacing(ring)
  if not ring or placing or InCombatLockdown() then return end
  if not (Actions.Available() and ns.ControllerUI.IsGamepadStyle()) then
    ShowError(DRAG_HINT)
    return
  end
  if ns.WindowFocus.HasPopup() or ns.AHBuyConfirm.IsDialogVisible() then
    ShowError(POPUP_OPEN)
    return
  end
  local thing = MacroThing(ring)
  if not thing then return end
  if not owner then CreateKeyButtons() end
  local run = { ring = ring, thing = thing, session = ns.RingPlaceSession.New(Actions, thing), keys = ReadKeys(),
    pageKeysFree = false }
  placing = run
  Internal.HideForPlacing()
  -- Other addons' hooks on the focus change, the panel or its tooltip can end placing at each step.
  if placing == run then ns.WindowFocus.Park() end
  if placing ~= run then return end
  run.waiting = ns.WindowFocus.IsUIFocused()
  Draw()
  Panel.Show()
  if placing == run then HoldKeys() end
end

function Internal.ACTIONS.place(action, rings)
  Internal.StartPlacing(rings[action.ringIndex] or Internal.SelectedRing(rings))
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
-- UPDATE_MACROS can come in the middle of an edit or a rename, so the macro is checked on the next frame.
local function OnMacrosChanged()
  if not placing or macroCheckQueued then return end
  macroCheckQueued = true
  C_Timer.After(0, function()
    macroCheckQueued = false
    if not InCombatLockdown() then CheckRing() end
  end)
end

local function Redraw()
  if placing then Draw() end
end

ns.OnInitialize(function()
  local rings = Internal.Rings()
  if not rings then return end
  -- Under pcall: an error here would stop the ring's own edit.
  rings.OnChange(function()
    if placing and not RingIsLive() then pcall(EndPlacing) end
  end)
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  if unbindPending and not InCombatLockdown() then FreeKeys() end
end)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", Redraw)
-- Both under pcall, so an event Forever lacks can't break the file.
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", Redraw)
pcall(ns.RegisterEvent, "UPDATE_MACROS", OnMacrosChanged)
