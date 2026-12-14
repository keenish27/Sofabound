-- Placing a ring on the action bar (spec 033): hides the editor, shows the Place panel and binds the 8
-- action bar buttons until placing ends. RingPlaceSession decides what a press does.
--
-- Rules for this file:
--  * No protected call in combat. Combat and a loading screen end placing through RingEditor.Close.
--  * Only the 8 keys are bound, on an owner of its own. Every ending frees them, at
--    PLAYER_REGEN_ENABLED when lockdown has already started.
--  * Keys 1 and 3 are let go while Blizzard's Shortcuts bar is active: there they page the bar. Never
--    page it from here, which could taint it.
--  * Every ending puts the bar back, or names in red what it couldn't, except after a placement or an
--    unbind.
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

-- The endings. All but "placed" and "unbound" undo. All but "closed" bring the editor back.
local PLACED, UNBOUND, CANCELLED, CLOSED = "placed", "unbound", "cancelled", "closed"

local placing             -- { ring, thing, session, keys, pageKeysFree } while a ring is being placed
local owner               -- owns the override bindings, and polls them
local unbindPending = false
local macroCheckQueued = false

--- The red line when the ring's macro went away while placing.
function RingEditor.MACRO_GONE_TEXT(ring)
  return "The " .. ring.names.macro .. " macro no longer exists. Place the ring again to make a new one."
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

local function Poll(self, elapsed)
  if not placing or InCombatLockdown() then return end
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
  BindKeys()
  owner.since = 0
  owner:SetScript("OnUpdate", Poll)
end

---------------------------------------------------------------------------
-- Ending
---------------------------------------------------------------------------
-- Puts the bar back. Returns the names of what's still off it. Nothing can be put back in lockdown.
local function Restore(session)
  if not InCombatLockdown() then return session:Undo() end
  local held = session:Held()
  return held and { Layout.ThingName(held) } or {}
end

-- Ends placing once: `placing` is dropped first, since hiding the panel calls this again.
local function EndPlacing(reason)
  local run = placing
  if not run then return end
  placing = nil
  FreeKeys()
  local lost = (reason == PLACED or reason == UNBOUND) and {} or Restore(run.session)
  Panel.Hide()
  if #lost > 0 then ShowError(Layout.NotPutBackText(lost)) end
  if reason ~= CLOSED then Internal.ShowAfterPlacing() end
end

--- Cancels placing, if a ring is being placed, and leaves the editor hidden.
function Internal.ClosePlacing() EndPlacing(CLOSED) end

function Internal.IsPlacing() return placing ~= nil end

-- False once the ring is deleted or renamed. The ID, not the key: a rename can change only its case.
local function RingIsLive()
  for _, ring in ipairs(Internal.LiveRings()) do
    if ring.record == placing.ring.record and ring.id == placing.ring.id then return true end
  end
  return false
end

-- Cancels when the ring or its macro is gone. Returns true while placing goes on.
local function CheckRing()
  if not placing then return false end
  local ring = placing.ring
  if not RingIsLive() then
    EndPlacing(CANCELLED)
  elseif not Actions.HasMacro(placing.thing) then
    EndPlacing(CANCELLED)
    ShowError(RingEditor.MACRO_GONE_TEXT(ring))
  end
  return placing ~= nil
end

---------------------------------------------------------------------------
-- A press
---------------------------------------------------------------------------
local function Draw()
  local ring, held = placing.ring, placing.session:Held()
  local heldRing = placing.session:IsThisRing(held)
  local view = { ringID = ring.id, holding = held ~= nil, heldRing = heldRing }
  if held and not heldRing then
    view.icon, view.name = held.icon, Layout.ThingName(held)
    if held.kind == "spell" or held.kind == "item" then view.tooltip = { kind = held.kind, id = held.arg } end
  else
    view.icon = Internal.Rings().WantedIcon(ring.record)
  end
  return Panel.Draw(view)
end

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
  EndPlacing(UNBOUND)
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
    if session:IsOver() then EndPlacing(UNBOUND) end -- the held action is gone
  elseif result == "placedRing" then
    EndPlacing(PLACED)
    PrintRing(Layout.PlacedText, ring, slot)
  elseif result == "placedAction" then
    EndPlacing(PLACED)
  else
    Draw()
  end
end

local function PressKey(index)
  if not placing or InCombatLockdown() or not CheckRing() then return end
  local left, right = Call(IsKeyDown, "PADLTRIGGER") == true, Call(IsKeyDown, "PADRTRIGGER") == true
  local key, noTrigger = placing.keys[index], not (left or right)
  local slot, refusal = Actions.ResolvePress(index, left, right)
  if slot then
    PressSlot(slot)
  elseif noTrigger and key == BACK_KEY then
    EndPlacing(CANCELLED)
  elseif noTrigger and key == UNBIND_KEY and placing.session:Held() then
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
  local thing = MacroThing(ring)
  if not thing then return end
  if not owner then CreateKeyButtons() end
  local run = { ring = ring, thing = thing, session = ns.RingPlaceSession.New(Actions, thing), keys = ReadKeys(),
    pageKeysFree = false }
  placing = run
  Draw()
  Internal.HideForPlacing()
  Panel.Show()
  -- Other addons' hooks on the panel or its tooltip can end placing already.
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
    if placing and not RingIsLive() then pcall(EndPlacing, CANCELLED) end
  end)
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  if unbindPending and not InCombatLockdown() then FreeKeys() end
end)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", Redraw)
-- Both under pcall, so an event Forever lacks can't break the file.
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", Redraw)
pcall(ns.RegisterEvent, "UPDATE_MACROS", OnMacrosChanged)
