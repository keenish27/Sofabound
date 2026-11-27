-- One controller item ring (spec 008): a hidden secure button that a macro clicks
-- (`/click CouchcraftRing<ID>`), a protected ring frame, and a close button bound to B while
-- the ring is open. Tap once to open, aim with the right stick, tap again to use the slice the
-- stick points at (or close with the stick centered). Every ring is an instance made by
-- Ring.New(record); there is no module-level "the ring".
--
-- Rules for this file (combat and taint):
--  * Global names follow the spec's patterns, from RingData.Names: CouchcraftRing<ID> (the
--    button) and CouchcraftRing<ID>_Close (the close button, named because SetBindingClick binds
--    by name). They must be global for `/click` and SetBindingClick (CLAUDE.md's
--    Couchcraft-prefixed global-name exception). IDs can't contain "_", so no ring's button can
--    take another ring's close-button name. Ring.New refuses when either name already exists.
--    The ring frame and the header stay unnamed; a header that ever needs a name must use
--    CouchcraftRing_<Name>.
--  * In combat only the restricted environment changes anything: the snippets below set `open`,
--    `type`, `item` and `spell`, show/hide the ring frame, and bind/unbind B. Insecure code sets
--    attributes and framerefs only out of combat; every insecure API returns false (or nil)
--    in combat and changes nothing.
--  * Insecure code never shows the ring frame. It hides it only by running the close snippet
--    through SecureHandlerExecute, out of combat.
--  * One shared header (SecureHandlerStateTemplate) holds every ring's frameref, the
--    enabled flag, the stick index, the close snippets and the state driver that closes rings
--    on death, vehicle UI or a pet battle. A new ring only registers itself with it.
--  * Nothing touches Blizzard's gamepad-mode binding groups, its binding manager or its
--    Start-button menu (their names are kept out of this file for the static checks), and no
--    Blizzard templates other than the secure ones (SecureActionButtonTemplate,
--    SecureFrameTemplate, SecureHandlerStateTemplate).
--  * The ring frame's slices, highlight and text are plain unprotected children made by
--    RingDisplay.Attach (optional: checked at call time). They redraw themselves when the secure
--    code shows the frame, and never set attributes.
--  * Snippets run in Blizzard's restricted environment: their text (comments included) never
--    contains the word for a Lua closure or any table-constructor brace, and they use only
--    math.*, tonumber, frame handles and GetGamePadState. The slot math (always 8 fixed slots)
--    is not retyped here; it is RingMath.SnippetFragment(), shared with the insecure highlight.
--  * Only a snippet's `self` can be a frame handle: the client scrubs every other argument
--    (RunAttribute's extras included) to strings, numbers and booleans, so a handle passed there
--    arrives as nil. Snippets pass a ring's registration index (attribute `ring-index` on its
--    button and close button) and look the ring up on the header as frameref `ring-<index>`.
local _, ns = ...

local pcall, setmetatable, tonumber, tostring, type, ipairs = pcall, setmetatable, tonumber, tostring, type, ipairs
local math_floor = math.floor
local CreateFrame, InCombatLockdown, UIParent = CreateFrame, InCombatLockdown, UIParent
local _G = _G
-- SecureHandler*, RegisterStateDriver and C_GamePad are read at call time (T7's Rings.lua will
-- check they exist before creating any ring).

local RingMath, RingData = ns.RingMath, ns.RingData

local Ring = {}
ns.Ring = Ring

Ring.FALLBACK_STICK_INDEX = 2 -- the right stick on a standard pad when the lookup fails
Ring.MAX_STICKS = 8           -- how far the stick-name lookup looks without a stickCount
Ring.FRAME_SIZE = 320
Ring.STATE_DRIVER = "[dead][vehicleui][petbattle] block; open"
Ring.CAMERA_STICK_NAME = "Camera" -- the stick config name the camera follows
-- Stick names the open ring keeps from the game. OnGamePadStick gets config names, not indexes:
-- "Camera" is the mapped right stick (InputAxisBinding.lua); "Right" is the raw right stick, which
-- Blizzard's own stick-aimed selector in Blizzard_SharedXML also keeps (it passes only "Left" and
-- "Movement").
Ring.CONSUMED_STICKS = { [Ring.CAMERA_STICK_NAME] = true, Right = true }
Ring.CAMERA_HOLD_MAX = 0.5 -- seconds the camera stays held after a ring closes, at most

---------------------------------------------------------------------------
-- Restricted snippets (built once). See the file header for the text rules.
---------------------------------------------------------------------------
-- Header attribute: closes one ring. Run as header:RunAttribute("_ring-close", ringIndex).
Ring.CLOSE_SNIPPET = [[
local index = tonumber((...))
if not index then return end
local ring = self:GetFrameRef("ring-" .. index)
if not ring then return end
local frame = ring:GetFrameRef("ring-frame")
if frame then
  frame:Hide()
  frame:EnableGamePadStick(false)
  frame:ClearBindings()
end
ring:SetAttribute("open", false)
]]

-- Header attribute: closes every registered ring.
Ring.CLOSE_ALL_SNIPPET = [[
local total = tonumber(self:GetAttribute("ring-count")) or 0
for i = 1, total do
  self:RunAttribute("_ring-close", i)
end
]]

-- Header _onstate-ringblock: the state driver closes every ring when the state becomes "block".
Ring.STATE_SNIPPET = [[
if newstate == "block" then
  self:RunAttribute("_ring-closeall")
end
]]

-- Ring button pre-click (self = ring button, owner = header). Down clicks are ignored, so one tap
-- toggles once. Closed: open (or refuse) and cancel the click. Open: pick the slot (1..8) from the
-- stick, copy its action into type/item/spell (or clear type), close, and let the click run. A slot
-- past slice-count is empty and takes the dead-zone path: type cleared, ring closed (spec 010).
Ring.PRE_CLICK_SNIPPET = [[
if down then return false end
local n = tonumber(self:GetAttribute("slice-count")) or 0
if not self:GetAttribute("open") then
  self:SetAttribute("type", nil)
  if not owner:GetAttribute("rings-enabled") then return false end
  if owner:GetAttribute("state-ringblock") == "block" then return false end
  if n < 1 then return false end
  owner:RunAttribute("_ring-closeall")
  local frame = self:GetFrameRef("ring-frame")
  frame:Show()
  frame:EnableGamePadStick(true)
  frame:SetBindingClick(true, "PAD2", self:GetFrameRef("ring-close"))
  self:SetAttribute("open", true)
  return false
end
local x, y = 0, 0
local dead = ]] .. tostring(RingMath.DEAD_ZONE) .. "\n" .. [[
local fallback = ]] .. tostring(Ring.FALLBACK_STICK_INDEX) .. "\n" .. [[
local pad = GetGamePadState()
local sticks = pad and pad.sticks
local stick = sticks and sticks[tonumber(owner:GetAttribute("stick-index")) or fallback]
if stick then
  x = tonumber(stick.x) or 0
  y = tonumber(stick.y) or 0
end
local slice
if n >= 1 then
]] .. RingMath.SnippetFragment() .. [[
end
if slice and slice > n then slice = nil end
local kind = slice and self:GetAttribute("slice-" .. slice .. "-type")
self:SetAttribute("item", nil)
self:SetAttribute("spell", nil)
if kind == "item" or kind == "spell" then
  self:SetAttribute("type", kind)
  self:SetAttribute(kind, self:GetAttribute("slice-" .. slice .. "-value"))
else
  self:SetAttribute("type", nil)
end
owner:RunAttribute("_ring-close", self:GetAttribute("ring-index"))
]]

-- Close button pre-click (self = close button): close its ring and cancel the click.
Ring.CLOSE_CLICK_SNIPPET = [[
owner:RunAttribute("_ring-close", self:GetAttribute("ring-index"))
return false
]]

---------------------------------------------------------------------------
-- Shared header (module-level state: the header and the registration counter)
---------------------------------------------------------------------------
local header
local ringCount = 0
local wantEnabled = true
local stickIndex = Ring.FALLBACK_STICK_INDEX

local function EnsureHeader()
  if header then
    return header
  end
  local frame = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  frame:SetAttribute("_ring-close", Ring.CLOSE_SNIPPET)
  frame:SetAttribute("_ring-closeall", Ring.CLOSE_ALL_SNIPPET)
  frame:SetAttribute("_onstate-ringblock", Ring.STATE_SNIPPET)
  frame:SetAttribute("ring-count", 0)
  frame:SetAttribute("rings-enabled", wantEnabled)
  frame:SetAttribute("stick-index", stickIndex)
  header = frame
  RegisterStateDriver(frame, "ringblock", Ring.STATE_DRIVER)
  return frame
end

--- The shared header frame, or nil before the first ring (read only; for tests and display).
function Ring.GetHeader()
  return header
end

--- The stick index the snippet reads (the header's `stick-index`), for the insecure highlight.
-- Read only; safe any time.
function Ring.GetStickIndex()
  local index = header and tonumber(header:GetAttribute("stick-index"))
  return index or stickIndex
end

---------------------------------------------------------------------------
-- Instance
---------------------------------------------------------------------------
local RingMeta = {}
RingMeta.__index = RingMeta

local function IsPositiveInteger(v)
  return type(v) == "number" and v > 0 and v == math_floor(v)
end

--- Action attributes for one saved slice, or nil when the slice isn't usable.
local function SliceAction(slice)
  if type(slice) ~= "table" or not IsPositiveInteger(slice.id) then
    return nil
  end
  if slice.kind == "item" then
    return "item", "item:" .. slice.id
  elseif slice.kind == "spell" then
    return "spell", slice.id
  end
  return nil
end

local function RunClose(ring)
  SecureHandlerExecute(header, 'self:RunAttribute("_ring-close", ' .. ring.index .. ')')
end

--- Closes the ring (out of combat only). Returns false in combat and changes nothing.
function RingMeta:Close()
  if InCombatLockdown() then
    return false
  end
  RunClose(self)
  return true
end

--- Shown state of the ring frame; safe any time.
function RingMeta:IsOpen()
  return self.frame:IsShown() and true or false
end

--- Redraws the display after SetSlices (out of combat, like SetSlices). RingDisplay is looked up
-- at call time, so a ring still works without it.
function RingMeta:OnSlicesChanged()
  local display = ns.RingDisplay
  if display and self.display then
    display.Layout(self)
    display.Update(self)
  end
end

--- Writes the slice attributes from a saved slice list (out of combat only), closing the ring
-- first if it's open. Invalid entries are skipped; at most RingMath.MAX_SLICES are used.
-- Returns false in combat and changes nothing.
function RingMeta:SetSlices(slices)
  if InCombatLockdown() then
    return false
  end
  if self:IsOpen() then
    RunClose(self)
  end
  local button, count = self.button, 0
  if type(slices) == "table" then
    for _, slice in ipairs(slices) do
      if count >= RingMath.MAX_SLICES then
        break
      end
      local kind, value = SliceAction(slice)
      if kind then
        count = count + 1
        button:SetAttribute("slice-" .. count .. "-type", kind)
        button:SetAttribute("slice-" .. count .. "-value", value)
      end
    end
  end
  for i = count + 1, RingMath.MAX_SLICES do
    button:SetAttribute("slice-" .. i .. "-type", nil)
    button:SetAttribute("slice-" .. i .. "-value", nil)
  end
  button:SetAttribute("slice-count", count)
  self:OnSlicesChanged()
  return true
end

local function NewSecureButton(name, clicks)
  local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:RegisterForClicks(clicks)
  return button
end

--- Insecure OnGamePadStick on the ring frame. The frame only gets stick input while the open
-- snippet has called EnableGamePadStick(true), i.e. while the ring is open. Returning false keeps
-- the camera stick from turning the camera; true passes every other stick (movement) to the game,
-- the same convention as Blizzard's soft cursor (SoftCursor.lua). It only returns a value: no
-- attributes, no show/hide, no protected calls, so it works the same in combat.
-- Taint: the script is set once by insecure code at creation, out of combat (Ring.New refuses in
-- combat). The frame has no secure handler on this script, so nothing secure is replaced; the
-- ring button's insecure PostClick follows the same pattern. Blizzard's own OnGamePadStick frames
-- (the Blizzard_SharedXML selector, soft cursor, color picker) aren't protected, so the export can't confirm that the
-- client honors this return value on a protected frame; that needs an in-game check.
function Ring.OnGamePadStick(_, stick)
  if Ring.CONSUMED_STICKS[stick] then
    return false
  end
  return true
end

---------------------------------------------------------------------------
-- Camera hold after a close (insecure; safe in combat)
---------------------------------------------------------------------------
-- When a ring closes the player's stick is usually still pushed, and the camera would jump. One
-- shared, unnamed, unprotected frame keeps the camera stick (same Ring.OnGamePadStick rule; the
-- movement stick passes) until the stick is back inside RingMath.DEAD_ZONE, CAMERA_HOLD_MAX
-- seconds pass, or a ring opens again. It has no parent, so hiding the UI doesn't hide it. It only
-- shows/hides itself, toggles its own stick input and returns values: no attributes, no protected
-- frames, no bindings. Show, Hide and EnableGamePadStick are protected only on protected frames
-- (the client's API docs flag all three the same way), so this works in combat.
local holdFrame
local holdElapsed = 0

local function StickCentered()
  local display = ns.RingDisplay
  local x, y
  if display and display.ReadStick then
    x, y = display.ReadStick()
  end
  if type(x) ~= "number" or type(y) ~= "number" then
    return true -- no controller or no readable stick: nothing to hold
  end
  return x * x + y * y < RingMath.DEAD_ZONE * RingMath.DEAD_ZONE
end

--- Ends the camera hold (no-op when none is running).
function Ring.EndCameraHold()
  if holdFrame and holdFrame:IsShown() then
    holdFrame:EnableGamePadStick(false)
    holdFrame:Hide()
  end
end

local function OnHoldUpdate(_, elapsed)
  holdElapsed = holdElapsed + (tonumber(elapsed) or 0)
  if holdElapsed >= Ring.CAMERA_HOLD_MAX or StickCentered() then
    Ring.EndCameraHold()
  end
end

local function EnsureHoldFrame()
  if not holdFrame then
    local frame = CreateFrame("Frame")
    frame:Hide()
    frame:SetScript("OnGamePadStick", Ring.OnGamePadStick)
    frame:SetScript("OnUpdate", OnHoldUpdate)
    holdFrame = frame
  end
  return holdFrame
end

--- Starts (or restarts) the camera hold, unless the stick is already centered.
function Ring.StartCameraHold()
  if StickCentered() then
    Ring.EndCameraHold()
    return false
  end
  local frame = EnsureHoldFrame()
  holdElapsed = 0
  frame:Show()
  frame:EnableGamePadStick(true)
  return true
end

--- The shared camera-hold frame, or nil before the first ring (read only; for tests).
function Ring.GetCameraHoldFrame()
  return holdFrame
end

--- True while the camera hold runs (read only; for tests).
function Ring.IsCameraHeld()
  return holdFrame ~= nil and holdFrame:IsShown() and true or false
end

--- Insecure, after the click: the empty-ring message, once per tap (up clicks only).
local function OnPostClick(ring, _, down)
  if down then
    return
  end
  local button = ring.button
  if button:GetAttribute("open") or not header:GetAttribute("rings-enabled")
      or header:GetAttribute("state-ringblock") == "block" then
    return
  end
  if (tonumber(button:GetAttribute("slice-count")) or 0) == 0 then
    ns.Print(ring.names.display .. " is empty. Add items with /cc ring add.")
  end
end

local function Register(ring)
  local button, close, frame = ring.button, ring.closeButton, ring.frame
  SecureHandlerSetFrameRef(button, "ring-frame", frame)
  SecureHandlerSetFrameRef(button, "ring-close", close)
  SecureHandlerSetFrameRef(close, "ring-button", button)
  ringCount = ringCount + 1
  ring.index = ringCount
  button:SetAttribute("ring-index", ringCount)
  close:SetAttribute("ring-index", ringCount)
  SecureHandlerSetFrameRef(header, "ring-" .. ringCount, button)
  header:SetAttribute("ring-count", ringCount)
  SecureHandlerWrapScript(button, "OnClick", header, Ring.PRE_CLICK_SNIPPET)
  SecureHandlerWrapScript(close, "OnClick", header, Ring.CLOSE_CLICK_SNIPPET)
end

--- Creates a ring from a usable saved record ({ id, slices }). Out of combat only: returns nil in
-- combat, for an invalid record, or when its button or close-button global already exists (a
-- second ring with the same ID). The slices aren't applied here; call ring:SetSlices.
function Ring.New(record)
  if InCombatLockdown() then
    return nil
  end
  if type(record) ~= "table" or not RingData.IsValidID(record.id) then
    return nil
  end
  local names = RingData.Names(record.id)
  if _G[names.button] ~= nil or _G[names.close] ~= nil then
    return nil
  end
  EnsureHeader()
  EnsureHoldFrame()
  local ring = setmetatable({
    id = record.id, key = RingData.Key(record.id), names = names, record = record,
  }, RingMeta)

  ring.button = NewSecureButton(names.button, "AnyUp")
  ring.button:SetAttribute("useOnKeyDown", false)
  ring.button:SetAttribute("slice-count", 0)
  ring.button:SetAttribute("open", false)
  ring.closeButton = NewSecureButton(names.close, "AnyDown")

  local frame = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
  frame:SetSize(Ring.FRAME_SIZE, Ring.FRAME_SIZE)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(false)
  frame:Hide()
  frame:SetScript("OnGamePadStick", Ring.OnGamePadStick)
  -- Insecure show/hide watchers (set once, out of combat), like RingDisplay's overlay OnShow: the
  -- secure snippets show and hide the frame; these only start or end the camera hold.
  frame:SetScript("OnShow", Ring.EndCameraHold)
  frame:SetScript("OnHide", Ring.StartCameraHold)
  ring.frame = frame
  -- Unprotected display children (RingDisplay.lua): textures and font strings only in combat.
  local display = ns.RingDisplay
  if display then
    display.Attach(ring)
  end

  Register(ring)
  ring.button:SetScript("PostClick", function(_, mouseButton, down)
    OnPostClick(ring, mouseButton, down)
  end)
  return ring
end

---------------------------------------------------------------------------
-- Module-level switches (out of combat only; false in combat)
---------------------------------------------------------------------------
--- One switch for all rings: off makes a tap refuse to open. Doesn't close an open ring.
function Ring.SetEnabled(enabled)
  if InCombatLockdown() then
    return false
  end
  wantEnabled = enabled and true or false
  if header then
    header:SetAttribute("rings-enabled", wantEnabled)
  end
  return true
end

--- Closes every ring.
function Ring.CloseAll()
  if InCombatLockdown() then
    return false
  end
  if header then
    SecureHandlerExecute(header, 'self:RunAttribute("_ring-closeall")')
  end
  return true
end

-- 1-based index of the stick named "Camera", or nil.
local function FindCameraStick()
  local pad = C_GamePad
  if type(pad) ~= "table" or type(pad.StickIndexToConfigName) ~= "function" then
    return nil
  end
  local count = Ring.MAX_STICKS
  if type(pad.GetDeviceMappedState) == "function" then
    local state = pad.GetDeviceMappedState()
    if type(state) == "table" and type(state.stickCount) == "number" and state.stickCount > 0 then
      count = state.stickCount
    end
  end
  for i = 1, count do
    if pad.StickIndexToConfigName(i - 1) == Ring.CAMERA_STICK_NAME then
      return i
    end
  end
  return nil
end

--- Picks the camera stick's index (fallback 2) and stores it on the header. Returns the index,
-- or false in combat.
function Ring.RefreshStickIndex()
  if InCombatLockdown() then
    return false
  end
  local ok, found = pcall(FindCameraStick)
  stickIndex = (ok and found) or Ring.FALLBACK_STICK_INDEX
  if header then
    header:SetAttribute("stick-index", stickIndex)
  end
  return stickIndex
end
