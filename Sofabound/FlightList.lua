-- Runs the flight list beside TaxiFrame (spec 039): when it shows, its keys and Blizzard's cursor.
-- The map is only read: never hook, script, click or scroll it or its points. Only our own OnUpdate watches it.
local _, ns = ...

local type, pcall, ipairs = type, pcall, ipairs
local math_max = math.max
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
-- Blizzard's map, cursor, key reads and binding functions are read at call time.

local Data, State, Panel = ns.FlightListData, ns.FlightListState, ns.FlightListPanel
local WindowFocus, WindowKeys = ns.WindowFocus, ns.WindowKeys

local FlightList = {}
ns.FlightList = FlightList

ns.DB_DEFAULTS.flightList = { enabled = true }

local READ_INTERVAL = 0.2 -- seconds between checks for changed points
local AIM_INTERVAL = 0.2 -- the least time before the cursor is brought back
local REPEAT_START, REPEAT_DELAY = 0.4, 0.2 -- as SmartNavigation.lua's repeatStart and repeatDelay

local DIRECTIONS = { "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT" }
local BUMPERS = { "PADLSHOULDER", "PADRSHOULDER" }
local MOVES = { Up = { key = "PADDUP", step = -1 }, Down = { key = "PADDDOWN", step = 1 } }

local open = false -- between TAXIMAP_OPENED and TAXIMAP_CLOSED
local combat = false -- between OnCombatStart and OnCombatEnd
local letGo = false -- LetGo ran for this combat
local state, listed, signature -- this opening's model, whether it has flights to list, and what it was read from
local waiting -- the area to switch to once no direction is held
local held, repeatIn -- the MOVES entry that repeats, and the seconds to its next step
local sinceRead, sinceAim = 0, 0
local dirty, refreshLook, drawnFocused, revealed -- what the panel needs, and what it was last given

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------
--- The setting. True before SavedVariables are loaded.
function FlightList.IsEnabled()
  local settings = type(ns.db) == "table" and ns.db.flightList
  return type(settings) ~= "table" or settings.enabled ~= false
end

local function InCombat() return combat or WindowFocus.Locked() end

local function HasSetter()
  return type(SmartNavigation) == "table" and type(SmartNavigation.SetTargetButtonForFrame) == "function"
end

local function HasFunctions()
  return HasSetter() and type(IsKeyDown) == "function" and type(SetOverrideBindingClick) == "function"
    and type(ClearOverrideBindings) == "function"
end

--- Whether the panel may show, apart from having flights to list.
local function CanShow()
  return open and FlightList.IsEnabled() and ns.ControllerUI.IsGamepadStyle() and not InCombat()
    and type(TaxiFrame) == "table" and TaxiFrame:IsVisible() and HasFunctions()
end

--- Whether a Sofabound window has the controller keys. A read that raises counts.
local function HoldsKeys(window)
  local ok, holds = pcall(window.HoldsKeys)
  return not ok or holds
end

local function IsFocused()
  local ok, focused = pcall(WindowFocus.ManagerFocuses, TaxiFrame)
  return ok and focused and not HoldsKeys(ns.RingEditor) and not HoldsKeys(ns.SettingsWindow)
    and not HoldsKeys(ns.WhatsNew)
end

--- Read live: keys still bound can arrive late, or before the next update.
local function IsLive() return CanShow() and listed and Panel.IsShown() and IsFocused() end

--- True, false, or nil when it can't be read.
local function ReadKey(key)
  local ok, down = pcall(IsKeyDown, key)
  if not ok then return nil end
  return down and true or false
end

-- Taking a key mid-press hides its release from Blizzard: its cursor keeps moving (D-pad, also when freed mid-press),
-- or targeting mode sticks (LB/RB).
local function NoneHeld(keys)
  for _, key in ipairs(keys) do
    if ReadKey(key) ~= false then return false end
  end
  return true
end

local function PointButton(index)
  return _G["TaxiButton" .. index]
end

local function SelectedButton()
  local slot = state.slots[state.selected]
  return slot and PointButton(slot.point.index)
end

--- Reads the points again when they changed. Whether there are any to list.
local function UpdatePoints(elapsed)
  sinceRead = sinceRead + elapsed
  if sinceRead < READ_INTERVAL then return listed end
  sinceRead = 0
  local now = Data.Signature()
  if now == signature then return listed end
  signature = now
  local points = Data.Read()
  listed = points ~= nil
  if not points then return false end
  if state then State.SetPoints(state, points) else state = State.New(points, Panel.OtherText()) end
  dirty = true
  return true
end

---------------------------------------------------------------------------
-- Blizzard's cursor: only while focused and out of combat
---------------------------------------------------------------------------
local function TargetPoint(map, point)
  SmartNavigation:SetTargetButtonForFrame(map, point)
end

-- So Blizzard doesn't pull the cursor back to the point later.
local function ClearTarget(map)
  SmartNavigation:SetTargetButtonForFrame(map, nil)
end

local function Aim()
  local button = SelectedButton()
  if type(button) ~= "table" or InCombat() then return end
  sinceAim = 0
  pcall(TargetPoint, TaxiFrame, button)
  pcall(ClearTarget, TaxiFrame)
end

--- A presses whatever the cursor is on, so it must be the lit row's point.
local function KeepAim(elapsed)
  sinceAim = sinceAim + elapsed
  if sinceAim >= AIM_INTERVAL and ns.StickScroll.CurrentButton() ~= SelectedButton() then Aim() end
end

--- Selects the listed point the cursor is on, or none.
local function FollowCursor()
  local button, index = ns.StickScroll.CurrentButton(), nil
  for _, slot in ipairs(button and state.slots or {}) do
    if slot.point and PointButton(slot.point.index) == button then index = slot.point.index end
  end
  local before = state.selected
  State.Follow(state, index)
  if state.selected ~= before then dirty = true end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function Redraw(focused)
  if dirty or refreshLook or focused ~= drawnFocused or not Panel.IsShown() then
    Panel.Draw(state, focused, refreshLook)
    dirty, refreshLook, drawnFocused = false, false, focused
  end
  if state.selected ~= revealed then
    revealed = state.selected
    Panel.Reveal(state)
  end
end

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------
local function Move(step)
  local moved = State.Move(state, step)
  dirty, revealed = true, nil -- also scrolls back to a row the mouse wheel took out of view
  Redraw(true)
  if moved then Aim() end
end

local function OnDirection(input)
  local move = MOVES[input]
  if not move or state == nil or state.area ~= "list" or not IsLive() then return end
  held, repeatIn = move, REPEAT_START
  Move(move.step)
end

local function OnBumper(area)
  if not IsLive() then return end
  waiting = area ~= state.area and area or nil
end

--- One step at most per update, as Blizzard. A key that can't be read stops it.
local function Repeat(elapsed)
  if not held then return end
  if ReadKey(held.key) ~= true then
    held = nil
    return
  end
  repeatIn = repeatIn - elapsed
  if repeatIn > 0 then return end
  repeatIn = math_max(repeatIn + REPEAT_DELAY, 0)
  Move(held.step)
end

--- One key set on an owner of its own, not a child of the panel or the map: it can stay bound after both close.
local function NewKeys(bindings, onInput, mayTake)
  return { bound = false, mayTake = mayTake, set = WindowKeys.New({
    owner = CreateFrame("Frame"), prefix = "SofaboundFlightList_Key", bindings = bindings, onInput = onInput,
    mayTake = mayTake,
  }) }
end

local bumpers = NewKeys({
  { key = "PADLSHOULDER", input = "map", suffix = "LB" },
  { key = "PADRSHOULDER", input = "list", suffix = "RB" },
}, OnBumper, function() return IsLive() and NoneHeld(BUMPERS) end)

local dpad = NewKeys({
  { key = "PADDUP", input = "Up", suffix = "Up" },
  { key = "PADDDOWN", input = "Down", suffix = "Down" },
  { key = "PADDLEFT", input = "Left", suffix = "Left" },
  { key = "PADDRIGHT", input = "Right", suffix = "Right" },
}, OnDirection, function() return IsLive() and state.area == "list" and NoneHeld(DIRECTIONS) end)

--- Binds a set once it may be taken, or frees it. In lockdown it stays as it is, for the first update after combat.
local function Hold(keys, want)
  if keys.bound == want or InCombatLockdown() then return end
  if want and not keys.mayTake() then return end
  if want then keys.set.Bind() else keys.set.Unbind() end
  keys.bound = want
end

---------------------------------------------------------------------------
-- The update
---------------------------------------------------------------------------
--- Combat starts: everything goes at once, also with a direction held.
local function LetGo()
  letGo = true
  waiting, held = nil, nil
  Panel.Hide()
  Hold(bumpers, false)
  Hold(dpad, false)
end

local function UpdateArea()
  if waiting and NoneHeld(DIRECTIONS) then
    State.SetArea(state, waiting)
    waiting, held, dirty = nil, nil, true
  end
  if state.area == "map" then FollowCursor() end
end

local function UpdateDpad(want)
  if dpad.bound == want or not NoneHeld(DIRECTIONS) then return end
  Hold(dpad, want)
  if want and dpad.bound then Aim() end
end

local driver = CreateFrame("Frame")

local function Update(_, elapsed)
  local inCombat = InCombat()
  if inCombat and not letGo then LetGo() end
  letGo = inCombat
  local shown = CanShow() and UpdatePoints(elapsed)
  local focused = shown and IsFocused() or false
  if focused then UpdateArea() else waiting, held = nil, nil end
  if shown then
    Redraw(focused) -- before the keys: IsLive needs the panel
  else
    sinceRead = READ_INTERVAL -- read at once when it can show
    if Panel.IsShown() then Panel.Hide() end
  end
  Hold(bumpers, focused)
  UpdateDpad(focused and state.area == "list")
  if focused and dpad.bound then
    Repeat(elapsed)
    KeepAim(elapsed)
  end
  if not (open or bumpers.bound or dpad.bound) then driver:SetScript("OnUpdate", nil) end
end

--- Called after the setting changed. Applies at once, or after combat.
function FlightList.SettingsChanged()
  if open then Update(nil, 0) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Forget()
  state, listed, signature, revealed, waiting, held = nil, false, nil, nil, nil, nil
end

-- Our listener may run before Blizzard shows the map, so the update waits for it.
ns.RegisterEvent("TAXIMAP_OPENED", function()
  Forget()
  open, sinceRead = true, READ_INTERVAL
  driver:SetScript("OnUpdate", Update)
end)

ns.RegisterEvent("TAXIMAP_CLOSED", function()
  if not open then return end
  open = false
  Forget()
  Update(nil, 0)
end)

ns.OnCombatStart(function()
  combat = true
  LetGo()
end)

ns.OnCombatEnd(function() combat = false end)

local function OnInputChanged() refreshLook = true end

ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", OnInputChanged)
-- Unverified on Forever: an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnInputChanged)
