-- QuantityPicker (spec 027 Part A): a reusable number picker for the controller. A caller gives an
-- anchor frame, a start value, a maximum and callbacks; the picker shows Sofabound's own popup with
-- the stack split popup's look (amount, arrows, Okay, Cancel) above the anchor, and a footer under it:
-- (D-pad left/right) Amount, (LB/RB) +-10, (A) Okay, (B) Cancel. D-pad left/right step by 1 (held:
-- the first repeat after 0.4 s, then every 0.1 s, by 10 once held 1.5 s), LB/RB by 10, all within
-- 1...max with no wrap. The mouse can use the arrows and Okay/Cancel. Only one picker is open at a
-- time. Callers own everything about what the number means (what to apply, what to pause, when the
-- picker must close); this file knows nothing about them.
--
-- API:
--  * QuantityPicker.Open(opts) -> true when opened. opts = { anchor, value, max, onConfirm, onCancel,
--    onOpen, onClose, holdKeys }. The popup's BOTTOMLEFT goes to anchor's TOPLEFT (clamped to screen);
--    the start value is `value` clamped to 1...max; `max` is normalized (NormalizeMax). Refused
--    (false, nothing changes) in combat, while already open, without a usable max or an anchor.
--  * Close() closes as Cancel (works in combat too). Confirm() is Okay. StepBy(delta), SetMax(n),
--    Refresh(fromPoll), IsOpen(), GetValue(), GetMax(), GetFrame().
--  * SetMax(n), while open and out of combat: a lower max clamps the value down, a higher one keeps
--    it; an unusable max (below 1, nil, a secret, not a number) closes as Cancel.
--  * Refresh(fromPoll) re-applies the keys and the footer: event-driven it re-sets the keys, from a
--    poll only when another owner took one. The picker polls itself every 0.2 s while open.
--  * holdKeys() (optional): while it returns true the picker drops its keys and hides its footer (and
--    stops a held D-pad); Refresh takes them back once it returns false.
--  * Pure maths: Clamp, Step, StartValue, ArrowStates, HoldStep, NormalizeMax, IsValidQuantity, GlowColor,
--    GlowAlpha.
--
-- Callbacks and their order. Okay calls onConfirm(value) while the picker is still open (IsOpen()
-- true). If it returns false, everything stays as it was (value, max, keys, a held D-pad; no other
-- callback). If it closed the picker itself (or replaced it), that close already sent its own
-- callbacks and Okay adds none. Otherwise the picker closes, then onClose() follows; an onConfirm
-- that raised counts as not confirmed, so onCancel runs before onClose(). Every close finishes the
-- picker's own state first: the frame is hidden, a held D-pad stopped, the poll stopped, the keys
-- cleared and the footer hidden, and the callbacks of the call that opened it are dropped. Only then
-- do onCancel/onClose run. Every close other than a confirmed Okay (B, the mouse Cancel, Close(),
-- combat, SetMax below 1, the popup hidden by anything else) calls onCancel then onClose().
-- onOpen() runs after the picker opened and bound its keys. Each callback runs protected (an error
-- goes to the error handler), so a caller's error can't leave keys bound.
--
-- Rules for this file:
--  * The popup is Sofabound's own unnamed, insecure frame. It copies only the stack split popup's
--    look (Blizzard_FrameXML/Camelot/StackSplitFrame.xml) by texture file, font object, size and
--    anchor, plus Blizzard's OKAY / CANCEL strings; it never opens, calls, hooks or writes Blizzard's
--    stack split popup. Its buttons run through their own OnClick scripts.
--  * Never touches the gamepad mode manager or the binding manager. Blizzard's smart navigation only
--    through one read and its two SecureHelper-wrapped cursor calls (spec 027 F1;
--    Blizzard_GamepadSmartNavigation/SmartNavigation.lua: GetActiveFrame, HideCursor, ShowCursor), each
--    under pcall. In gamepad style, once the picker opened, HideCursor(true) (keeping the selected
--    button), and only while Blizzard has an active frame, which is remembered. At the close,
--    ShowCursor(false) only when this open hid it and Blizzard's active frame is still that same frame:
--    if focus moved (a popup, the AH closing), Blizzard's own SetActiveFrame shows the cursor when
--    focus comes back, and our call would re-show smart navigation with no active frame. Both calls
--    check, right where they're made, that it isn't combat (PLAYER_REGEN_DISABLED, InCombatLockdown()
--    or the Combat addon restriction, the wrapper's own check); a skipped restore is fine, a D-pad
--    press brings the cursor back.
--  * The focus glow (spec 027 F1) is Sofabound's own texture with Blizzard's stack split glow atlas,
--    tinted and faded at each open from two gamepad CVars (read only), shown only in gamepad style.
--    Blizzard's glow template isn't used (it registers callbacks on a Blizzard registry).
--  * Bindings: SetOverrideBindingClick on a private owner frame, separate from every other
--    feature's, only while open: A, B, D-pad left/right, LB/RB, and D-pad up/down to buttons that do
--    nothing (so smart navigation can't move the cursor behind the picker). The bound buttons
--    (SofaboundQuantityPicker_A / _B / _Left / _Right / _LB / _RB / _Up / _Down) are plain insecure 1x1 buttons,
--    created once out of combat, that press no Blizzard button. A and B act on the key's release,
--    and only when they also got that key's press; the stepping keys act on the press. A held D-pad
--    repeats from a private OnUpdate until its release, a close, combat, or the key no longer running
--    our button (GetBindingAction, read at call time).
--  * Close with Close(). If anything else hides the popup (or its parent, UIParent), its OnHide
--    closes it as Cancel the same way, so no key stays bound behind a hidden popup.
--  * Out of combat only: nothing opens, binds, steps by key or confirms in combat.
--    PLAYER_REGEN_DISABLED closes the picker as Cancel and clears its keys before lockdown; if
--    lockdown has already started, the keys stay until PLAYER_REGEN_ENABLED (their buttons then do
--    nothing).
local _, ns = ...

local floor, ipairs, min, pcall, tonumber, tostring, type, xpcall = math.floor, ipairs, math.min, pcall, tonumber,
  tostring, type, xpcall
local InCombatLockdown = InCombatLockdown
-- The binding functions, GetBindingAction, CreateFrame, GetCVar, the smart-navigation object and
-- geterrorhandler are read at call time, so tests can swap them and a missing one refuses quietly.

local ControllerUI = ns.ControllerUI -- stateless; loaded before this file (TOC order)

local QuantityPicker = {}
ns.QuantityPicker = QuantityPicker

-- The cap: an 8-digit quantity box holds at most this.
local MAX_QUANTITY = 99999999
QuantityPicker.MAX_QUANTITY = MAX_QUANTITY

local KEY_NAME_PREFIX = "SofaboundQuantityPicker_"
local FOOTER_NAME = "SofaboundQuantityPickerFooter"
-- Seconds between re-checks while open: other owners' bindings can change without an event.
local POLL_INTERVAL = 0.2
-- What the open picker binds: key -> the suffix of the button it clicks.
local KEYS = {
  { key = "PAD1", suffix = "A" }, { key = "PAD2", suffix = "B" },
  { key = "PADDLEFT", suffix = "Left" }, { key = "PADDRIGHT", suffix = "Right" },
  { key = "PADLSHOULDER", suffix = "LB" }, { key = "PADRSHOULDER", suffix = "RB" },
  -- Blocked (no-op buttons): smart navigation would move the cursor behind the picker (spec 027 F1).
  { key = "PADDUP", suffix = "Up" }, { key = "PADDDOWN", suffix = "Down" },
}
-- The footer. The D-pad prompt prefers Blizzard's combined left/right icon key (GAMEPAD_DPAD_HORIZONTAL
-- in Blizzard_SharedXML/Shared/GamepadConstants.lua, which the stack split footer uses); without an
-- atlas for it, left and right are drawn as a pair.
local DPAD_COMBINED_KEY = "DIRPADHORIZONTAL"
local DPAD_COMBINED = { bindingKey = DPAD_COMBINED_KEY, fallbackText = "<>" }
local DPAD_PAIR = { bindingKey = "PADDLEFT", fallbackText = "<", bindingKey2 = "PADDRIGHT", fallbackText2 = ">" }
local BUMPER_PAIR = {
  bindingKey = "PADLSHOULDER", fallbackText = "LB", bindingKey2 = "PADRSHOULDER", fallbackText2 = "RB",
}
local KEY_A = { bindingKey = "PAD1", fallbackText = "A" }
local KEY_B = { bindingKey = "PAD2", fallbackText = "B" }
local TENS_LABEL = "\194\177" .. "10" -- "plus-minus 10" (UTF-8), Sofabound's own text

local combat = false  -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local picker          -- the popup, built on the first Open
local value, top      -- the amount shown and the range top, while open
local callbacks       -- the open call's callbacks (functions only), while open
local owner, pollFrame, holdFrame, footer
local bound = false   -- our keys are set on `owner`
local leftover = false -- keys left set because lockdown had started; PLAYER_REGEN_ENABLED clears them
local pressed = {}    -- key button suffix -> its press reached us (A and B act on the release)
local cursorFrame = nil -- Blizzard's active frame when this open hid its gamepad cursor (else nil)

local function InCombat()
  return combat or InCombatLockdown()
end

local function IsFunction(v) return type(v) == "function" end

local function IsSecret(v)
  local check = issecretvalue
  return IsFunction(check) and check(v) == true
end

local function IsPlainNumber(n)
  return not IsSecret(n) and type(n) == "number" and n == n -- n == n: not NaN
end

--- Blizzard's global string `name` when it is a non-empty string, else `fallback`.
local function GlobalText(name, fallback)
  local text = _G[name]
  if type(text) == "string" and text ~= "" then return text end
  return fallback
end

---------------------------------------------------------------------------
-- Maths (pure: no WoW API)
---------------------------------------------------------------------------
-- Hold repeat: the first repeat 0.4 s after the press, then one every 0.1 s; once held 1.5 s each
-- repeat steps by 10 instead of 1.
local HOLD_FIRST, HOLD_EVERY, HOLD_FAST_AFTER = 0.4, 0.1, 1.5
local HOLD_STEP, HOLD_FAST_STEP = 1, 10
local HOLD_MAX_REPEATS = 100 -- per call, so a long frame hitch can't loop for ever
local EPSILON = 1e-6         -- frame times add up to e.g. 0.39999 for 0.4

--- A plain whole number from 1 to MAX_QUANTITY.
function QuantityPicker.IsValidQuantity(n)
  if IsSecret(n) or type(n) ~= "number" then return false end
  return n >= 1 and n <= MAX_QUANTITY and floor(n) == n
end

--- A usable range top: `max` rounded down and capped at MAX_QUANTITY, or nil when `max` isn't a
--  plain number of at least 1.
function QuantityPicker.NormalizeMax(max)
  if not IsPlainNumber(max) or max < 1 then return nil end
  return min(floor(max), MAX_QUANTITY)
end

--- `n` as a whole number in 1...max (an unusable max counts as 1, a non-number value as 1).
function QuantityPicker.Clamp(n, max)
  local range = QuantityPicker.NormalizeMax(max) or 1
  if not IsPlainNumber(n) then return 1 end
  n = floor(n)
  if n < 1 then return 1 end
  if n > range then return range end
  return n
end

--- `n` moved by `delta`, clamped to 1...max with no wrap.
function QuantityPicker.Step(n, delta, max)
  if not IsPlainNumber(delta) then delta = 0 end
  return QuantityPicker.Clamp(QuantityPicker.Clamp(n, max) + delta, max)
end

--- The first amount: the caller's value clamped to 1...max (0, nil or junk give 1).
function QuantityPicker.StartValue(start, max)
  return QuantityPicker.Clamp(start, max)
end

--- Whether the left (down) and right (up) arrows are enabled: left is off at 1, right at the max, so
--  both are off when max is 1.
function QuantityPicker.ArrowStates(n, max)
  local range = QuantityPicker.NormalizeMax(max) or 1
  local current = QuantityPicker.Clamp(n, range)
  return current > 1, current < range
end

--- The hold repeat schedule. `heldTime` is the seconds since the press; `sinceRepeat` the seconds
--  since the last repeat, or nil before the first one. Returns how many repeats are due now, their
--  step size (1, or 10 once held 1.5 s), and the `sinceRepeat` to pass next time (nil while no
--  repeat has happened yet).
function QuantityPicker.HoldStep(heldTime, sinceRepeat)
  if not IsPlainNumber(heldTime) or heldTime < 0 then return 0, HOLD_STEP, nil end
  local step = heldTime + EPSILON >= HOLD_FAST_AFTER and HOLD_FAST_STEP or HOLD_STEP
  local last = IsPlainNumber(sinceRepeat) and sinceRepeat >= 0 and sinceRepeat or nil
  local since, interval = last, HOLD_EVERY
  if since == nil then since, interval = heldTime, HOLD_FIRST end
  local count = 0
  while since + EPSILON >= interval and count < HOLD_MAX_REPEATS do
    count = count + 1
    since = since - interval
    interval = HOLD_EVERY
  end
  if count == 0 then return 0, step, last end
  if since < 0 then since = 0 end
  return count, step, since
end

--- The focus glow's tint for CVar GamepadFocusStateColor's value `setting` (a number or nil), as
--  Blizzard's glow reads it (Blizzard_SharedXMLBase/FocusEffects.lua): 1 gold, 2 black, 3 blue,
--  anything else untinted (white).
local GLOW_COLORS = { { 1, 0.9, 0.4 }, { 0, 0, 0 }, { 0.3, 0.5, 1 } }
function QuantityPicker.GlowColor(setting)
  local color = IsPlainNumber(setting) and GLOW_COLORS[setting]
  if not color then return 1, 1, 1 end
  return color[1], color[2], color[3]
end

--- The focus glow's alpha for CVar GamepadFocusStateOpacity's value `setting`: the number within
--  0...1, or 1 when it isn't a plain number.
function QuantityPicker.GlowAlpha(setting)
  if not IsPlainNumber(setting) then return 1 end
  if setting < 0 then return 0 end
  if setting > 1 then return 1 end
  return setting
end

---------------------------------------------------------------------------
-- Callbacks (protected)
---------------------------------------------------------------------------
-- Looks the handler up when an error happens, so one installed later still gets it.
local function ReportError(err)
  local get = geterrorhandler
  local handler = IsFunction(get) and get()
  if IsFunction(handler) then handler(err) end
  return err
end

--- Runs `fn(...)` protected. Returns ok and its first result; a missing callback is ok with nil.
local function Call(fn, ...)
  if not IsFunction(fn) then return true, nil end
  return xpcall(fn, ReportError, ...)
end

--- The functions among `opts`' callbacks, in a table of our own.
local function TakeCallbacks(opts)
  local taken = {}
  for _, name in ipairs({ "onConfirm", "onCancel", "onOpen", "onClose", "holdKeys" }) do
    if IsFunction(opts[name]) then taken[name] = opts[name] end
  end
  return taken
end

---------------------------------------------------------------------------
-- The popup (Sofabound's own, with the stack split popup's look)
---------------------------------------------------------------------------
-- Values from Blizzard_FrameXML/Camelot/StackSplitFrame.xml (the single-item layout, which
-- Blizzard_FrameXML/Mainline/StackSplitFrame.lua re-applies for one-item splits). The background
-- has a size but no anchors there; an unanchored XML texture fills its parent, and the texture
-- coordinates cut 172 x 96 pixels out of the 256 x 128 file, the frame's own size, so it fills the
-- frame here too.
local PICKER_W, PICKER_H = 172, 96
local PICKER_STRATA = "HIGH"
local BACKGROUND_FILE = "Interface\\MoneyFrame\\UI-MoneyFrame"
local BACKGROUND_COORDS = { 0, 0.671875, 0, 0.75 } -- left, right, top, bottom
local AMOUNT_FONT = "GameFontHighlight"
local AMOUNT_X, AMOUNT_Y = -50, 18                 -- RIGHT to the frame's RIGHT
local ARROW_SIZE, ARROW_Y = 16, 18
local ARROWS = {
  -- side = { own point, x from the frame's CENTER, art }
  left = { "RIGHT", -59, "Interface\\MoneyFrame\\Arrow-Left-" },
  right = { "LEFT", 64, "Interface\\MoneyFrame\\Arrow-Right-" },
}
local BUTTON_TEMPLATE = "UIPanelButtonTemplate"
local BUTTON_W, BUTTON_H, BUTTONS_Y = 64, 24, 32  -- anchored to the frame's BOTTOM
local OKAY_POINT, OKAY_X = "RIGHT", -3
local CANCEL_POINT, CANCEL_X = "LEFT", 5
local FALLBACK_BUTTON_FONT = "GameFontNormal"     -- label of a plain button (template missing)
-- The focus glow: Blizzard's StackSplitTemplate entry (Blizzard_SharedXMLBase/FocusEffects.lua) is this
-- atlas over the whole frame with no offsets, on a BACKGROUND texture at scale 0.5
-- (FocusEffectTemplates.xml), in a child frame above the popup's buttons.
local GLOW_ATLAS = "gamepad-uiframemetal-focus"
local GLOW_SCALE = 0.5
local GLOW_LEVEL_OFFSET = 10
local COLOR_CVAR, OPACITY_CVAR = "GamepadFocusStateColor", "GamepadFocusStateOpacity"

local OnPickerHide -- defined with Open and Close below

local function NewArrow(frame, side, onClick)
  local point, x, art = ARROWS[side][1], ARROWS[side][2], ARROWS[side][3]
  local button = CreateFrame("Button", nil, frame)
  button:SetSize(ARROW_SIZE, ARROW_SIZE)
  button:SetPoint(point, frame, "CENTER", x, ARROW_Y)
  button:SetNormalTexture(art .. "Up")
  button:SetPushedTexture(art .. "Down")
  button:SetDisabledTexture(art .. "Disabled")
  button:SetScript("OnClick", onClick)
  return button
end

--- An Okay/Cancel button: UIPanelButtonTemplate with `text`, or (template missing) a plain button
--  with its own label.
local function NewTextButton(frame, point, x, text, onClick)
  local button, templated = ControllerUI.TryCreateFrame("Button", nil, frame, BUTTON_TEMPLATE, nil)
  button:SetSize(BUTTON_W, BUTTON_H)
  button:SetPoint(point, frame, "BOTTOM", x, BUTTONS_Y)
  local label = templated and IsFunction(button.GetFontString) and button:GetFontString()
  if label then
    button:SetText(text)
  else
    label = button:CreateFontString(nil, "ARTWORK", FALLBACK_BUTTON_FONT)
    label:SetPoint("CENTER", button, "CENTER", 0, 0)
    label:SetText(text)
  end
  button.label = label
  button.templated = templated and true or false
  button:SetScript("OnClick", onClick)
  return button
end

--- The focus glow: a hidden, mouse-off child frame above the popup's buttons, covering the popup.
local function NewGlow(frame)
  local glow = CreateFrame("Frame", nil, frame)
  glow:Hide()
  glow:EnableMouse(false)
  glow:SetAllPoints(frame)
  glow:SetFrameLevel((frame:GetFrameLevel() or 0) + GLOW_LEVEL_OFFSET)
  local texture = glow:CreateTexture(nil, "BACKGROUND")
  texture:SetAtlas(GLOW_ATLAS)
  texture:SetScale(GLOW_SCALE)
  texture:SetAllPoints(glow)
  glow.texture = texture
  return glow
end

local function BuildPicker()
  local frame = CreateFrame("Frame", nil, UIParent)
  frame:Hide()
  frame:SetSize(PICKER_W, PICKER_H)
  frame:SetFrameStrata(PICKER_STRATA)
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true) -- clicks on the picker don't reach the frame under it

  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetTexture(BACKGROUND_FILE)
  background:SetTexCoord(BACKGROUND_COORDS[1], BACKGROUND_COORDS[2], BACKGROUND_COORDS[3], BACKGROUND_COORDS[4])
  background:SetAllPoints(frame)
  frame.background = background

  local amount = frame:CreateFontString(nil, "BACKGROUND", AMOUNT_FONT)
  amount:SetJustifyH("RIGHT")
  amount:SetPoint("RIGHT", frame, "RIGHT", AMOUNT_X, AMOUNT_Y)
  frame.amount = amount

  frame.leftArrow = NewArrow(frame, "left", function() QuantityPicker.StepBy(-1) end)
  frame.rightArrow = NewArrow(frame, "right", function() QuantityPicker.StepBy(1) end)
  frame.okayButton = NewTextButton(frame, OKAY_POINT, OKAY_X, GlobalText("OKAY", "Okay"),
    function() QuantityPicker.Confirm() end)
  frame.cancelButton = NewTextButton(frame, CANCEL_POINT, CANCEL_X, GlobalText("CANCEL", "Cancel"),
    function() QuantityPicker.Close() end)
  frame:SetScript("OnHide", function() OnPickerHide() end)
  frame.glow = NewGlow(frame)
  return frame
end

--- A gamepad CVar's value as a number, or nil (never written; a missing reader, an error, a secret or
--  a non-number gives nil).
local function ReadSetting(name)
  local read = GetCVar
  if not IsFunction(read) then return nil end
  local ok, setting = pcall(read, name)
  if not ok or IsSecret(setting) or type(setting) ~= "string" then return nil end
  return tonumber(setting)
end

--- Shows the focus glow, tinted and faded from the CVars, in gamepad style only.
local function ShowGlow()
  local glow = picker.glow
  if not ControllerUI.IsGamepadStyle() then
    glow:Hide()
    return
  end
  glow.texture:SetVertexColor(QuantityPicker.GlowColor(ReadSetting(COLOR_CVAR)))
  glow:SetAlpha(QuantityPicker.GlowAlpha(ReadSetting(OPACITY_CVAR)))
  glow:Show()
end

---------------------------------------------------------------------------
-- Blizzard's gamepad cursor (one read, two SecureHelper-wrapped calls; out of combat only)
---------------------------------------------------------------------------
--- Blizzard's active smart-navigation frame (a table), or nil when there is none or it can't be read.
local function ReadActiveFrame()
  return SmartNavigation:GetActiveFrame()
end

local function ActiveFrame()
  local ok, frame = pcall(ReadActiveFrame)
  if ok and type(frame) == "table" then return frame end
  return nil
end

--- True when the Combat addon restriction (the check SecureHelper's validator makes) is exactly true.
--  False when the API or the enum value is missing.
local function ReadCombatRestriction()
  local api = C_RestrictedActions
  local types = type(Enum) == "table" and Enum.AddOnRestrictionType
  local combatType = type(types) == "table" and types.Combat
  if type(api) ~= "table" or not IsFunction(api.IsAddOnRestrictionActive) or combatType == nil
    or combatType == false then
    return false
  end
  return api.IsAddOnRestrictionActive(combatType) == true
end

--- No cursor call may be made now: combat, lockdown, the Combat restriction, or a restriction read
--  that raised (skipping a cursor call is always safe).
local function CursorBlocked()
  if InCombat() then return true end
  local ok, active = pcall(ReadCombatRestriction)
  return not ok or active == true
end

--- Hides the cursor, keeping its button, unless blocked. Returns whether it made the call.
local function HideCursorCall()
  if CursorBlocked() then return false end
  SmartNavigation:HideCursor(true)
  return true
end

--- Shows the cursor (without selecting a button), only when not blocked and Blizzard's active frame
--  is still `frame` (non-nil).
local function ShowCursorCall(frame)
  if frame == nil or CursorBlocked() or ActiveFrame() ~= frame then return end
  SmartNavigation:ShowCursor(false)
end

--- In gamepad style and with an active frame, hides the cursor and remembers that frame. With no
--  active frame (or an unreadable one) nothing is hidden, so nothing needs restoring. A missing
--  object or method raises inside pcall and hides nothing.
local function HideCursor()
  if cursorFrame or not ControllerUI.IsGamepadStyle() then return end
  local frame = ActiveFrame()
  if not frame then return end
  local ok, hid = pcall(HideCursorCall)
  if ok and hid == true then cursorFrame = frame end
end

--- Brings the cursor back when this open hid it (see ShowCursorCall). The remembered frame clears
--  either way.
local function RestoreCursor()
  local frame = cursorFrame
  cursorFrame = nil
  if frame then pcall(ShowCursorCall, frame) end
end

--- Shows `value` and enables the arrows for it.
local function ShowValue()
  picker.amount:SetText(tostring(value))
  local left, right = QuantityPicker.ArrowStates(value, top)
  picker.leftArrow:SetEnabled(left)
  picker.rightArrow:SetEnabled(right)
end

--- Whether the picker is on screen.
function QuantityPicker.IsOpen()
  return picker ~= nil and picker:IsShown() == true
end

--- The amount shown and the range top while open, else nil.
function QuantityPicker.GetValue()
  if QuantityPicker.IsOpen() then return value end
  return nil
end
function QuantityPicker.GetMax()
  if QuantityPicker.IsOpen() then return top end
  return nil
end

--- The popup once built (for callers' tests), else nil.
function QuantityPicker.GetFrame()
  return picker
end

---------------------------------------------------------------------------
-- Keys (out of combat only)
---------------------------------------------------------------------------
local function KeyButtonName(suffix)
  return KEY_NAME_PREFIX .. suffix
end

--- Whether `key` still runs the key button `suffix`. Other UI sets the same keys on its own owner
--  and the last one set wins. Without GetBindingAction, assume yes (keys are re-set on events).
local function OwnsKey(key, suffix)
  local getAction = GetBindingAction
  if not IsFunction(getAction) then return true end
  return getAction(key, true) == "CLICK " .. KeyButtonName(suffix) .. ":LeftButton"
end

local function OwnsKeys()
  for _, binding in ipairs(KEYS) do
    if not OwnsKey(binding.key, binding.suffix) then return false end
  end
  return true
end

local function SetKeys()
  if not bound then pressed = {} end
  ClearOverrideBindings(owner)
  for _, binding in ipairs(KEYS) do
    SetOverrideBindingClick(owner, true, binding.key, KeyButtonName(binding.suffix), "LeftButton")
  end
  bound, leftover = true, false
end

--- Removes our keys; in lockdown they stay (the buttons then do nothing) until PLAYER_REGEN_ENABLED.
local function ClearKeys()
  if not (bound or leftover) then return end
  bound, pressed = false, {}
  if InCombatLockdown() then
    leftover = true
    return
  end
  leftover = false
  ClearOverrideBindings(owner)
end

-- A held D-pad key: its button suffix and key, the step direction, the seconds held and the
-- seconds since its last repeat (nil before the first; see HoldStep).
local hold = { suffix = nil, key = nil, direction = 0, held = 0, since = nil }

local function StopHold()
  hold.suffix, hold.key, hold.since = nil, nil, nil
  if holdFrame then holdFrame:SetScript("OnUpdate", nil) end
end

local function HideFooter()
  if footer then ControllerUI.HideFooter(footer) end
end

--- The footer, built on first use under the picker: the D-pad prompt uses the combined left/right
--  icon when the icon lookup has one, else the left / right pair.
local function NewFooter()
  local dpad = ControllerUI.LookupAtlas(DPAD_COMBINED_KEY, true) and DPAD_COMBINED or DPAD_PAIR
  local made = ControllerUI.NewFooter(FOOTER_NAME, picker, { dpad, BUMPER_PAIR, KEY_A, KEY_B })
  made:ClearAllPoints()
  made:SetPoint("TOP", picker, "BOTTOM", 0, 0)
  return made
end

local footerItems = {
  { label = nil, enabled = true }, { label = TENS_LABEL, enabled = true },
  { label = nil, enabled = true }, { label = nil, enabled = true },
}

--- Amount, +-10, Okay, Cancel (Blizzard's strings, English fallbacks). ControllerUI skips an
--  unchanged redraw from the poll; event-driven updates redraw, so a controller change shows.
local function ShowFooter(fromPoll)
  if not footer then footer = NewFooter() end
  footerItems[1].label = GlobalText("FRAME_ACTION_AMOUNT", "Amount")
  footerItems[3].label = GlobalText("OKAY", "Okay")
  footerItems[4].label = GlobalText("CANCEL", "Cancel")
  ControllerUI.SetFooterPrompts(footer, footerItems, not fromPoll)
end

--- Whether the caller asks the picker to let go of its keys now. A holdKeys that raises counts as
--  no. It runs under a silent pcall, unlike the other callbacks: the 0.2 s poll calls it, so a
--  broken holdKeys would report the same error five times a second.
local function KeysHeld()
  local fn = callbacks and callbacks.holdKeys
  if not fn then return false end
  local ok, held = pcall(fn)
  return ok and held == true
end

--- Re-applies the keys and the footer while open and out of combat (see the header). Returns true
--  when it ran.
function QuantityPicker.Refresh(fromPoll)
  if not QuantityPicker.IsOpen() or InCombat() then return false end
  local held = callbacks
  local keysHeld = KeysHeld()
  -- holdKeys is the caller's code: it may have closed (or replaced) the picker, or combat started.
  if not QuantityPicker.IsOpen() or InCombat() or callbacks ~= held then return false end
  if keysHeld then
    StopHold()
    ClearKeys()
    HideFooter()
    return true
  end
  if not bound or not fromPoll or not OwnsKeys() then SetKeys() end
  ShowFooter(fromPoll)
  return true
end

local sincePoll = 0
local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < POLL_INTERVAL then return end
  sincePoll = 0
  QuantityPicker.Refresh(true)
end

local function StartPoll()
  sincePoll = 0
  pollFrame:SetScript("OnUpdate", Poll)
end

---------------------------------------------------------------------------
-- Open and close
---------------------------------------------------------------------------
--- Hides the picker and drops everything it holds (hold, poll, keys, footer, callbacks). Returns
--  the callbacks it held. The caller makes sure it was open.
local function TearDown()
  local held = callbacks
  callbacks = nil
  StopHold()
  picker:Hide()
  value, top = nil, nil
  pollFrame:SetScript("OnUpdate", nil)
  pcall(ClearKeys)
  HideFooter()
  picker.glow:Hide()
  RestoreCursor()
  return held or {}
end

--- Shows the built picker at `n` in 1...max with `held`'s callbacks, starts its poll and binds.
local function ShowPicker(n, max, held)
  callbacks = held
  top = max
  value = n
  ShowValue()
  ShowGlow()
  picker:Show()
  StartPoll()
  QuantityPicker.Refresh(false)
end

--- Whether `anchor` looks like a frame or region (an anchor that isn't one would make SetPoint raise).
local function IsRegion(anchor)
  return type(anchor) == "table" and IsFunction(anchor.GetObjectType)
end

local function HasBindingAPI()
  return IsFunction(SetOverrideBindingClick) and IsFunction(ClearOverrideBindings) and IsFunction(CreateFrame)
end

local KEY_ACTIONS -- defined below the step functions
local NewKeyButton

--- The private owner, its 1x1 key buttons and the poll and hold frames, once.
local function BuildKeys()
  if owner then return end
  local made = CreateFrame("Frame")
  made:EnableMouse(false)
  local poll, holder = CreateFrame("Frame"), CreateFrame("Frame")
  for _, binding in ipairs(KEYS) do NewKeyButton(made, binding.suffix) end
  owner, pollFrame, holdFrame = made, poll, holder
end

local function OpenUnprotected(opts, max)
  BuildKeys()
  if not picker then picker = BuildPicker() end
  picker:ClearAllPoints()
  picker:SetPoint("BOTTOMLEFT", opts.anchor, "TOPLEFT", 0, 0)
  ShowPicker(QuantityPicker.StartValue(opts.value, max), max, TakeCallbacks(opts))
  -- Only once it's still open: a holdKeys that closed it from the opening Refresh restored nothing.
  if QuantityPicker.IsOpen() and callbacks then HideCursor() end
  return true
end

--- Opens the picker (see the header). Never raises.
function QuantityPicker.Open(opts)
  if InCombat() or QuantityPicker.IsOpen() or type(opts) ~= "table" then return false end
  local max = QuantityPicker.NormalizeMax(opts.max)
  if not max or not IsRegion(opts.anchor) or not HasBindingAPI() then return false end
  local ok = pcall(OpenUnprotected, opts, max)
  if not ok then
    if QuantityPicker.IsOpen() then pcall(TearDown) end
    callbacks = nil
    return false
  end
  -- A holdKeys that called Close() from inside the opening Refresh closed it again (that Close sent
  -- onCancel and onClose): no onOpen.
  if not (QuantityPicker.IsOpen() and callbacks) then return false end
  Call(callbacks.onOpen)
  return true
end

--- Tears down and calls onCancel, then onClose.
local function CloseCancelled()
  local held = TearDown()
  Call(held.onCancel)
  Call(held.onClose)
end

--- Closes as Cancel: onCancel, then onClose. Works in combat too (an insecure frame; closing must
--  never be refused). Returns true when it was open.
function QuantityPicker.Close()
  if not QuantityPicker.IsOpen() then return false end
  CloseCancelled()
  return true
end

--- The popup's OnHide. Close and Confirm drop the callbacks before hiding it, so this only acts when
--  something else hid it (or its parent) while it was open: then it closes as Cancel.
OnPickerHide = function()
  if callbacks then CloseCancelled() end
end

local confirming = false -- an onConfirm is running (a re-entrant Okay is refused)

--- Okay: onConfirm(value) while still open (see the header). Out of combat only. Returns true when
--  the Okay went through and closed the picker.
function QuantityPicker.Confirm()
  if confirming or not QuantityPicker.IsOpen() or InCombat() then return false end
  local held, n = callbacks, value
  if not held then return false end
  confirming = true
  local ok, result = Call(held.onConfirm, n)
  confirming = false
  -- onConfirm closed the picker (or closed it and opened another): that close sent its own callbacks.
  if not QuantityPicker.IsOpen() or callbacks ~= held then return false end
  if ok and result == false then return false end -- refused: everything stays as it was
  TearDown()
  if not ok then Call(held.onCancel) end -- a raising onConfirm didn't confirm
  Call(held.onClose)
  return ok
end

--- Moves the amount by `delta` within 1...max (no wrap) and updates the arrows. Returns the new
--  amount, or nil when closed.
function QuantityPicker.StepBy(delta)
  if not QuantityPicker.IsOpen() then return nil end
  value = QuantityPicker.Step(value, delta, top)
  ShowValue()
  return value
end

--- A new range top while open, out of combat: the amount clamps down to it; an unusable max closes
--  as Cancel. Returns true when the max changed or the picker closed.
function QuantityPicker.SetMax(n)
  if not QuantityPicker.IsOpen() or InCombat() then return false end
  local max = QuantityPicker.NormalizeMax(n)
  if not max then return QuantityPicker.Close() end
  if max == top then return false end
  top = max
  value = QuantityPicker.Clamp(value, top)
  ShowValue()
  return true
end

---------------------------------------------------------------------------
-- Key buttons
---------------------------------------------------------------------------
--- The held D-pad's repeats (HoldStep's schedule). Stops when the picker closed, in combat, or when
--  the key no longer runs our button (its release may then never reach us).
local function HoldUpdate(_, elapsed)
  if not hold.suffix or not QuantityPicker.IsOpen() or InCombat() or not OwnsKey(hold.key, hold.suffix) then
    StopHold()
    return
  end
  if not IsPlainNumber(elapsed) or elapsed < 0 then elapsed = 0 end
  hold.held = hold.held + elapsed
  if hold.since then hold.since = hold.since + elapsed end
  local count, step, since = QuantityPicker.HoldStep(hold.held, hold.since)
  hold.since = since
  if count > 0 then QuantityPicker.StepBy(hold.direction * step * count) end
end

--- A D-pad press: one step now, then repeats while held.
local function StartHold(suffix, key, direction)
  if not QuantityPicker.IsOpen() or InCombat() then return end
  QuantityPicker.StepBy(direction)
  hold.suffix, hold.key, hold.direction, hold.held, hold.since = suffix, key, direction, 0, nil
  holdFrame:SetScript("OnUpdate", HoldUpdate)
end

--- What each key button does. `release`: runs on the release of a press it got (A, B). `press`: a
--  step on the press (LB, RB). `hold`: a step on the press, repeating until the release (D-pad
--  left/right, with its key for the lost-binding check).
KEY_ACTIONS = {
  A = { release = function() QuantityPicker.Confirm() end },
  B = { release = function() QuantityPicker.Close() end },
  Left = { hold = -1, key = "PADDLEFT" },
  Right = { hold = 1, key = "PADDRIGHT" },
  LB = { press = -10 },
  RB = { press = 10 },
  Up = { block = true },
  Down = { block = true },
}

--- The OnClick of a release key: it acts on the key's release, and only when it also got the key's
--  press (a press that went elsewhere, before the binding changed, does nothing).
local function ReleaseHandler(suffix, action)
  return function(_, _, down)
    if down then
      pressed[suffix] = true
    elseif pressed[suffix] then
      pressed[suffix] = nil
      action()
    end
  end
end

--- The OnClick of a D-pad key: the press steps and starts the repeat, the release stops it.
local function HoldHandler(suffix, key, direction)
  return function(_, _, down)
    if down then
      StartHold(suffix, key, direction)
    elseif hold.suffix == suffix then
      StopHold()
    end
  end
end

--- The OnClick of a bumper: a step on the press (closed picker or combat: nothing).
local function PressHandler(delta)
  return function(_, _, down)
    if down and not InCombat() then QuantityPicker.StepBy(delta) end
  end
end

--- A plain insecure 1x1 button for one key, registered for both press and release.
NewKeyButton = function(parent, suffix)
  local button = CreateFrame("Button", KeyButtonName(suffix), parent)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:RegisterForClicks("AnyDown", "AnyUp")
  local action = KEY_ACTIONS[suffix]
  if action.block then
    button:SetScript("OnClick", function() end) -- takes D-pad up/down from smart navigation
  elseif action.release then
    button:SetScript("OnClick", ReleaseHandler(suffix, action.release))
  elseif action.hold then
    button:SetScript("OnClick", HoldHandler(suffix, action.key, action.hold))
  else
    button:SetScript("OnClick", PressHandler(action.press))
  end
  return button
end

---------------------------------------------------------------------------
-- Combat
---------------------------------------------------------------------------
-- Closing is always allowed (an insecure frame). Protected calls are still allowed in this handler
-- before lockdown, so the keys go now; if lockdown has already started they stay until
-- PLAYER_REGEN_ENABLED, and their buttons do nothing (Confirm and the steps refuse in combat).
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  QuantityPicker.Close()
  -- Defence in depth: whatever the close path did, no key of ours stays bound into combat.
  if bound then ClearKeys() end
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if leftover then ClearKeys() end
end)
