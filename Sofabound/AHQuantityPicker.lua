-- Auction House quantity picker (spec 020 Part B). So far: finding Blizzard's commodity buy panel and
-- setting its quantity (T1), the picker frame with its stepping maths and mouse controls (T5), and
-- the setting, the (X) Quantity prompt, the X/A/B bindings and the auto-close paths (T6). D-pad and
-- LB/RB stepping, the bumper pause and the picker footer come in T7.
--
-- Rules for this file (the purchase must stay untainted as far as possible):
--  * Never opens, calls, hooks or writes Blizzard's stack split popup. The picker is Sofabound's
--    own frame.
--  * No purchase calls of any kind: buying happens only through Blizzard's own Buy button and Buy
--    dialog (spec 006). The only Auction House API reads are the three the spec allows
--    (MakeItemKey, HasSearchResults, GetCommoditySearchResultsQuantity), at call time under pcall,
--    and only while the buy panel is up with every other prompt condition met.
--  * One known write into a Blizzard panel: ApplyQuantity sets the buy panel's quantity box and
--    then runs the box's own input-changed callback, out of combat only. Nothing is assigned on
--    Blizzard frames, and the AH frame's callback registry is never called directly.
--  * Blizzard frames are otherwise only read and post-hooked: HookScript("OnShow"/"OnHide") on the
--    commodity buy panel and on the Buy dialog, each just re-evaluating. The prompt footer is a
--    plain, mouse-disabled ControllerUI footer under the buy panel.
--  * Bindings: SetOverrideBindingClick on a private owner frame, separate from TabSwitch's,
--    AHBuyConfirm's and the ring editor's, so no feature clears another's keys. The bound buttons
--    (SofaboundAHQuantity_X / _A / _B) are plain insecure 1x1 buttons that press no Blizzard button;
--    each acts on the key's release, and only when it also got that key's press. Blizzard's shared
--    controller state (the gamepad frame manager, the binding manager) is never read or written;
--    focus is read through TabSwitch.IsControllerFocused.
--  * Out of combat only: in combat nothing binds or shows. PLAYER_REGEN_DISABLED closes the picker
--    and unbinds before lockdown; if lockdown has already started, the keys stay until
--    PLAYER_REGEN_ENABLED (their buttons then do nothing).
--  * While Sofabound's ring editor is shown (it binds X, A and B too), this module never (re)takes
--    keys; the poll takes them back once the editor has closed.
--  * The picker frame is Sofabound's own, unnamed, insecure frame. It copies only the look of
--    Blizzard's stack split popup (Blizzard_FrameXML/Camelot/StackSplitFrame.xml) by texture file,
--    font object, size and anchor, plus Blizzard's OKAY / CANCEL strings. No Blizzard code is used.
--    Its buttons run through their own OnClick scripts; nothing calls a button's click method.
--
-- How the quantity is applied (spec 020 T1, "Candidate A"). In Blizzard's code
-- (Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseSharedTemplates.lua, the quantity box's
-- OnTextChanged), typing runs the box's input-changed callback only for user input. The buy display
-- set that callback (Blizzard_AuctionHouseCommoditiesBuyFrame.lua, OnLoad) to announce the box's
-- quantity on the AH frame, which updates both the display (price, total, Buy button, capped at the
-- supply) and the commodities list selection. So ApplyQuantity does what typing does:
-- QuantityInput:SetQuantity(n), then the callback from InputBox:GetInputChangedCallback().
-- Rejected "Candidate B" (BuyDisplay:SetQuantitySelected(n)) updates the display only, not the list,
-- so it isn't "exactly as typed". The AC1 spike showed no taint on the buy path.
--
-- When the results count as loaded (spec 020 T6). Blizzard's buy display caps the quantity at the
-- supply only when both its own resultsLoaded field is set and HasSearchResults(MakeItemKey(itemID))
-- is true (Blizzard_AuctionHouseCommoditiesBuyFrame.lua, SetQuantitySelected). The prompt uses the
-- same two checks (the field is only read), so "ready" means the box is capped just as the picker's
-- maximum is. The maximum is GetCommoditySearchResultsQuantity(itemID); its no-results value isn't
-- confirmed on Forever, so nil, a secret or a non-number counts as not loaded (greyed prompt), and a
-- plain number below 1 as no supply (prompt hidden).
--
-- TEMPORARY: `/sofa ahqty <n>` (spec 020 spike) calls ApplyQuantity from chat. Removed in T7.
--
-- Settings: SofaboundDB.ahQuantityPicker = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced (the Settings page holds a reference to it).
local _, ns = ...

local floor, ipairs, min, pairs, pcall, tonumber, tostring, type = math.floor, ipairs, math.min, pairs, pcall,
  tonumber, tostring, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, the binding functions, GetBindingAction, C_AddOns, EventRegistry,
-- the Auction House API) are read at call time, not cached, so a missing one skips quietly and tests
-- can swap them.

local ControllerUI = ns.ControllerUI -- stateless; loaded before this file (TOC order)

local AHQuantityPicker = {}
ns.AHQuantityPicker = AHQuantityPicker

ns.DB_DEFAULTS.ahQuantityPicker = { enabled = true }

local AH_FRAME_NAME = "AuctionHouseFrame"
-- The quantity box takes at most 8 digits (its template's letters="8").
local MAX_QUANTITY = 99999999

local BLIZZARD_ADDON = "Blizzard_AuctionHouseUI"
local TABSWITCH_KEY = "AuctionHouse"   -- the Auction House entry in TabSwitchWindows.lua
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local KEY_NAME_PREFIX = "SofaboundAHQuantity_"
local PROMPT_FOOTER_NAME = "SofaboundAHQuantityPromptFooter"
local PROMPT_FOOTER_KEYS = { { bindingKey = "PAD3", fallbackText = "X" } }
-- The buy panel's own label for its quantity box (Blizzard_AuctionHouseCommoditiesBuyFrame.xml).
local PROMPT_LABEL_GLOBAL, PROMPT_LABEL_FALLBACK = "AUCTION_HOUSE_QUANTITY_LABEL", "Quantity"
-- The prompt footer's TOPLEFT offset from the buy panel's BOTTOMLEFT. Start values; tuned in game.
local FOOTER_X, FOOTER_Y = 0, 0
-- Seconds between re-checks while bound: the results state and other owners' bindings can change
-- without an event.
local POLL_INTERVAL = 0.2
-- What each binding mode binds: key -> the suffix of the button it clicks.
local MODE_KEYS = {
  prompt = { { key = "PAD3", suffix = "X" } },
  picker = { { key = "PAD1", suffix = "A" }, { key = "PAD2", suffix = "B" } },
}

local combat = false       -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local status = nil         -- setup: nil (not tried yet), "done" or "skipped"
local pending = false      -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local bound = nil          -- the binding mode in place on bindingOwner: nil, "prompt" or "picker"
local buyPanel, buyDisplay, buyDialog -- Blizzard's frames (read only), once set up
local bindingOwner, pollFrame, promptFooter
local pressed = {}         -- key button suffix -> its press reached us (acts on the release)
local callbackOwner = {}   -- private owner for the EventRegistry callback
local Evaluate             -- forward declaration: the only function that binds (see below)

local function InCombat()
  return combat or InCombatLockdown()
end

local function IsFunction(value) return type(value) == "function" end

local function HasMethods(object, a, b, c)
  return type(object) == "table" and IsFunction(object[a]) and (b == nil or IsFunction(object[b]))
    and (c == nil or IsFunction(object[c]))
end

local function IsSecret(value)
  local check = issecretvalue
  return IsFunction(check) and check(value) == true
end

---------------------------------------------------------------------------
-- Settings (read at call time)
---------------------------------------------------------------------------
--- The setting. True before SavedVariables are loaded or when the table is missing.
function AHQuantityPicker.IsEnabled()
  local db = ns.db
  local settings = type(db) == "table" and db.ahQuantityPicker
  if type(settings) ~= "table" then return true end
  return settings.enabled ~= false
end

---------------------------------------------------------------------------
-- Blizzard's buy panel (read only, type-checked)
---------------------------------------------------------------------------
local function ResolveUnprotected()
  local ah = _G[AH_FRAME_NAME]
  if type(ah) ~= "table" then return nil end
  local panel = ah.CommoditiesBuyFrame
  if not HasMethods(panel, "IsVisible") then return nil end
  local display = panel.BuyDisplay
  if type(display) ~= "table" then return nil end
  local input = display.QuantityInput
  if not HasMethods(input, "GetQuantity", "SetQuantity") then return nil end
  local box = input.InputBox
  if not HasMethods(box, "GetInputChangedCallback") then return nil end
  return panel, display, input, box
end

--- The commodity buy panel, its BuyDisplay, the display's QuantityInput and that input's InputBox,
--  each checked to have what this module uses. nil when anything is missing (quietly, AC17).
function AHQuantityPicker.Resolve()
  local ok, panel, display, input, box = pcall(ResolveUnprotected)
  if not (ok and panel) then return nil end
  return panel, display, input, box
end

--- Whether the commodity buy panel exists and is on screen.
function AHQuantityPicker.IsPanelVisible()
  local panel = AHQuantityPicker.Resolve()
  if not panel then return false end
  local ok, visible = pcall(panel.IsVisible, panel)
  return ok and visible == true
end

---------------------------------------------------------------------------
-- Applying the amount (the one write into Blizzard's panel)
---------------------------------------------------------------------------
--- A plain whole number from 1 to MAX_QUANTITY.
function AHQuantityPicker.IsValidQuantity(n)
  if IsSecret(n) or type(n) ~= "number" then return false end
  return n >= 1 and n <= MAX_QUANTITY and floor(n) == n
end

local function Apply(n)
  local panel, _, input, box = ResolveUnprotected()
  if not (panel and panel:IsVisible()) then return false end
  local callback = box:GetInputChangedCallback()
  if not IsFunction(callback) then return false end
  input:SetQuantity(n)
  callback()
  return true
end

--- Sets Blizzard's quantity box to `n` as if typed (see the header). Out of combat only, with the
--  buy panel visible. Returns true when applied, false otherwise (bad `n`, combat, panel or input
--  missing). Never raises.
function AHQuantityPicker.ApplyQuantity(n)
  if not AHQuantityPicker.IsValidQuantity(n) or InCombat() then return false end
  local ok, applied = pcall(Apply, n)
  return ok and applied == true
end

--- What `input` (the buy panel's quantity input) shows now, or nil when it can't be read.
local function ReadInput(input)
  if not HasMethods(input, "GetQuantity") then return nil end
  local ok, quantity = pcall(input.GetQuantity, input)
  if ok and not IsSecret(quantity) and type(quantity) == "number" then return quantity end
  return nil
end

--- What the quantity box shows now, or nil when it can't be read.
local function ReadQuantity()
  local _, _, input = AHQuantityPicker.Resolve()
  return ReadInput(input)
end

---------------------------------------------------------------------------
-- Stepping maths (pure: no WoW API)
---------------------------------------------------------------------------
-- Hold repeat (spec 020 Part B, controls): the first repeat 0.4 s after the press, then one every
-- 0.1 s; once held 1.5 s each repeat steps by 10 instead of 1.
local HOLD_FIRST, HOLD_EVERY, HOLD_FAST_AFTER = 0.4, 0.1, 1.5
local HOLD_STEP, HOLD_FAST_STEP = 1, 10
local HOLD_MAX_REPEATS = 100 -- per call, so a long frame hitch can't loop for ever
local EPSILON = 1e-6         -- frame times add up to e.g. 0.39999 for 0.4

local function IsPlainNumber(n)
  return not IsSecret(n) and type(n) == "number" and n == n -- n == n: not NaN
end

--- A usable range top: `max` rounded down and capped at the box's 8 digits, or nil when `max` isn't
--  a plain number of at least 1.
function AHQuantityPicker.NormalizeMax(max)
  if not IsPlainNumber(max) or max < 1 then return nil end
  return min(floor(max), MAX_QUANTITY)
end

--- `value` as a whole number in 1...max (an unusable max counts as 1, a non-number value as 1).
function AHQuantityPicker.Clamp(value, max)
  local top = AHQuantityPicker.NormalizeMax(max) or 1
  if not IsPlainNumber(value) then return 1 end
  value = floor(value)
  if value < 1 then return 1 end
  if value > top then return top end
  return value
end

--- `value` moved by `delta`, clamped to 1...max with no wrap.
function AHQuantityPicker.Step(value, delta, max)
  if not IsPlainNumber(delta) then delta = 0 end
  return AHQuantityPicker.Clamp(AHQuantityPicker.Clamp(value, max) + delta, max)
end

--- The picker's first amount: what the box shows, clamped to 1...max (0, nil or junk give 1).
function AHQuantityPicker.StartValue(boxValue, max)
  return AHQuantityPicker.Clamp(boxValue, max)
end

--- Whether the left (down) and right (up) arrows are enabled: left is off at 1, right at the max, so
--  both are off when max is 1.
function AHQuantityPicker.ArrowStates(value, max)
  local top = AHQuantityPicker.NormalizeMax(max) or 1
  local current = AHQuantityPicker.Clamp(value, top)
  return current > 1, current < top
end

--- The hold repeat schedule (T7 drives it from an OnUpdate). `heldTime` is the seconds since the
--  press; `sinceRepeat` the seconds since the last repeat, or nil before the first one. Returns how
--  many repeats are due now, their step size (1, or 10 once held 1.5 s), and the `sinceRepeat` to
--  pass next time (nil while no repeat has happened yet).
function AHQuantityPicker.HoldStep(heldTime, sinceRepeat)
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

---------------------------------------------------------------------------
-- The picker frame (Sofabound's own, with the stack split popup's look)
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

local picker          -- the frame, built on the first Open
local value, top      -- the amount shown and the range top, while open

--- Blizzard's global string `name` when it is a non-empty string, else `fallback`.
local function GlobalText(name, fallback)
  local text = _G[name]
  if type(text) == "string" and text ~= "" then return text end
  return fallback
end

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

local function BuildPicker()
  local frame = CreateFrame("Frame", nil, UIParent)
  frame:Hide()
  frame:SetSize(PICKER_W, PICKER_H)
  frame:SetFrameStrata(PICKER_STRATA)
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true) -- clicks on the picker don't reach the panel under it

  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetTexture(BACKGROUND_FILE)
  background:SetTexCoord(BACKGROUND_COORDS[1], BACKGROUND_COORDS[2], BACKGROUND_COORDS[3], BACKGROUND_COORDS[4])
  background:SetAllPoints(frame)
  frame.background = background

  local amount = frame:CreateFontString(nil, "BACKGROUND", AMOUNT_FONT)
  amount:SetJustifyH("RIGHT")
  amount:SetPoint("RIGHT", frame, "RIGHT", AMOUNT_X, AMOUNT_Y)
  frame.amount = amount

  frame.leftArrow = NewArrow(frame, "left", function() AHQuantityPicker.StepBy(-1) end)
  frame.rightArrow = NewArrow(frame, "right", function() AHQuantityPicker.StepBy(1) end)
  frame.okayButton = NewTextButton(frame, OKAY_POINT, OKAY_X, GlobalText("OKAY", "Okay"),
    function() AHQuantityPicker.Confirm() end)
  frame.cancelButton = NewTextButton(frame, CANCEL_POINT, CANCEL_X, GlobalText("CANCEL", "Cancel"),
    function() AHQuantityPicker.Close() end)
  return frame
end

--- Shows `value` and enables the arrows for it.
local function Refresh()
  picker.amount:SetText(tostring(value))
  local left, right = AHQuantityPicker.ArrowStates(value, top)
  picker.leftArrow:SetEnabled(left)
  picker.rightArrow:SetEnabled(right)
end

--- Whether the picker is on screen.
function AHQuantityPicker.IsOpen()
  return picker ~= nil and picker:IsShown() == true
end

--- The amount shown and the range top while open, else nil.
function AHQuantityPicker.GetValue()
  if AHQuantityPicker.IsOpen() then return value end
  return nil
end
function AHQuantityPicker.GetMax()
  if AHQuantityPicker.IsOpen() then return top end
  return nil
end

--- The picker frame once built (for tests and later tasks), else nil.
function AHQuantityPicker.GetFrame()
  return picker
end

local function OpenUnprotected(maxQuantity)
  local panel, _, input, box = ResolveUnprotected()
  if not (panel and panel:IsVisible()) or type(box) ~= "table" then return false end
  if not picker then picker = BuildPicker() end
  top = maxQuantity
  value = AHQuantityPicker.StartValue(ReadInput(input), top)
  picker:ClearAllPoints()
  picker:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 0)
  Refresh()
  picker:Show()
  return true
end

--- After the picker opened or closed: re-evaluate the prompt and the bindings (once set up).
local function PickerChanged()
  if status == "done" then Evaluate() end
end

--- Opens the picker above the buy panel's quantity box with range 1...maxQuantity, starting at the
--  box's amount clamped to that range. Out of combat only, with the buy panel visible and a usable
--  max; does nothing while already open. Returns true when opened. Never raises.
function AHQuantityPicker.Open(maxQuantity)
  if InCombat() or AHQuantityPicker.IsOpen() then return false end
  local usable = AHQuantityPicker.NormalizeMax(maxQuantity)
  if not usable then return false end
  local ok, opened = pcall(OpenUnprotected, usable)
  if not (ok and opened == true) then return false end
  PickerChanged()
  return true
end

--- Hides the picker; no re-evaluation (Evaluate calls this itself).
local function ClosePicker()
  if not AHQuantityPicker.IsOpen() then return false end
  picker:Hide()
  value, top = nil, nil
  return true
end

--- Hides the picker without changing Blizzard's box. Works in combat too: the picker is Sofabound's
--  own insecure frame, and closing must never be refused. Returns true when it was open.
function AHQuantityPicker.Close()
  if not ClosePicker() then return false end
  PickerChanged()
  return true
end

--- Applies the amount to Blizzard's box (as typed, see ApplyQuantity), then closes. Out of combat
--  only; does nothing (picker stays open) when the amount can't be applied. Returns true when applied.
function AHQuantityPicker.Confirm()
  if not AHQuantityPicker.IsOpen() or InCombat() then return false end
  if not AHQuantityPicker.ApplyQuantity(value) then return false end
  AHQuantityPicker.Close()
  return true
end

--- Moves the amount by `delta` within 1...max (no wrap) and updates the arrows. Only touches the
--  picker. Returns the new amount, or nil when closed.
function AHQuantityPicker.StepBy(delta)
  if not AHQuantityPicker.IsOpen() then return nil end
  value = AHQuantityPicker.Step(value, delta, top)
  Refresh()
  return value
end

--- A new range top while open (T7: supply updates); the amount clamps down to it. Out of combat
--  only. Returns true when changed; false for an unusable max (T7 closes on supply 0).
function AHQuantityPicker.SetMax(maxQuantity)
  if not AHQuantityPicker.IsOpen() or InCombat() then return false end
  local usable = AHQuantityPicker.NormalizeMax(maxQuantity)
  if not usable then return false end
  top = usable
  value = AHQuantityPicker.Clamp(value, top)
  Refresh()
  return true
end

---------------------------------------------------------------------------
-- The (X) Quantity prompt (pure)
---------------------------------------------------------------------------
--- What the prompt shows, from `s` = { panelVisible, enabled, focused, inCombat, dialogShown,
--  pickerOpen, loaded (booleans), supply (number or nil) }: "hidden", "grey" or "ready".
--  Hidden unless the buy panel is visible, the setting is on and the AH has controller focus, out
--  of combat, with spec 006's Buy dialog and the picker both closed. Then: results not loaded, or
--  the supply unknown (not a plain number) -> "grey"; a supply below 1 -> "hidden"; else "ready".
function AHQuantityPicker.PromptState(s)
  if type(s) ~= "table" then return "hidden" end
  if s.panelVisible ~= true or s.enabled ~= true or s.focused ~= true then return "hidden" end
  if s.inCombat or s.dialogShown or s.pickerOpen then return "hidden" end
  if s.loaded ~= true or not IsPlainNumber(s.supply) then return "grey" end
  if not AHQuantityPicker.NormalizeMax(s.supply) then return "hidden" end
  return "ready"
end

--- Whether an open picker may stay open: the buy panel is visible, the setting is on, the AH has
--  controller focus, out of combat, and the Buy dialog isn't shown. (Supply changes come in T7.)
local function MayStayOpen(s)
  return s.panelVisible == true and s.enabled == true and s.focused == true and not s.inCombat
    and not s.dialogShown
end

---------------------------------------------------------------------------
-- Reading the buy panel's state (read only, at call time)
---------------------------------------------------------------------------
local function IsVisibleFrame(frame)
  local ok, visible = pcall(frame.IsVisible, frame)
  return ok and visible == true
end

local function IsFocused()
  local tabSwitch = ns.TabSwitch
  if type(tabSwitch) ~= "table" or not IsFunction(tabSwitch.IsControllerFocused) then return false end
  local ok, focused = pcall(tabSwitch.IsControllerFocused, TABSWITCH_KEY)
  return ok and focused == true
end

--- The three allowed Auction House API reads. May raise (missing API); the caller pcalls.
local function ReadResultsUnprotected(itemID)
  local itemKey = C_AuctionHouse.MakeItemKey(itemID)
  if C_AuctionHouse.HasSearchResults(itemKey) ~= true then return false, nil end
  return true, C_AuctionHouse.GetCommoditySearchResultsQuantity(itemID)
end

--- loaded, supply for the panel's item. Loaded needs Blizzard's own two checks (see the header)
--  and a readable supply; a nil, secret or non-number supply counts as not loaded.
local function ReadResults()
  if buyDisplay.resultsLoaded ~= true then return false, nil end
  local ok, itemID = pcall(buyDisplay.GetItemID, buyDisplay)
  if not ok or not IsPlainNumber(itemID) then return false, nil end
  local read, hasResults, supply = pcall(ReadResultsUnprotected, itemID)
  if not (read and hasResults == true) or not IsPlainNumber(supply) then return false, nil end
  return true, supply
end

local state = {} -- reused by ReadState, so the poll doesn't allocate

--- Every PromptState input, read now. The Auction House API is read only when everything else
--  already allows the prompt.
local function ReadState()
  local s = state
  s.panelVisible = IsVisibleFrame(buyPanel)
  s.enabled = AHQuantityPicker.IsEnabled()
  s.focused = s.panelVisible and IsFocused() or false
  s.inCombat = InCombat() and true or false
  s.dialogShown = IsVisibleFrame(buyDialog)
  s.pickerOpen = AHQuantityPicker.IsOpen()
  s.loaded, s.supply = false, nil
  if s.panelVisible and s.enabled and s.focused and not s.inCombat and not s.dialogShown
    and not s.pickerOpen then
    s.loaded, s.supply = ReadResults()
  end
  return s
end

---------------------------------------------------------------------------
-- Binding (out of combat only)
---------------------------------------------------------------------------
local function KeyButtonName(suffix)
  return KEY_NAME_PREFIX .. suffix
end

local function HideFooter()
  if promptFooter then ControllerUI.HideFooter(promptFooter) end
end

local function EditorShown()
  local editor = ns.RingEditor
  return type(editor) == "table" and IsFunction(editor.IsShown) and editor.IsShown() == true
end

--- Whether every key of `mode` still runs our button. Other UI sets the same keys on its own owner
--  and the last one set wins. Without GetBindingAction, assume yes (keys are re-set on events).
local function OwnsKeys(mode)
  local getAction = GetBindingAction
  if not IsFunction(getAction) then return true end
  for _, binding in ipairs(MODE_KEYS[mode]) do
    if getAction(binding.key, true) ~= "CLICK " .. KeyButtonName(binding.suffix) .. ":LeftButton" then
      return false
    end
  end
  return true
end

local function SetKeys(mode)
  ClearOverrideBindings(bindingOwner)
  for _, binding in ipairs(MODE_KEYS[mode]) do
    SetOverrideBindingClick(bindingOwner, true, binding.key, KeyButtonName(binding.suffix), "LeftButton")
  end
end

local sincePoll = 0
local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < POLL_INTERVAL then return end
  sincePoll = 0
  Evaluate(true)
end

local promptItem = { label = nil, enabled = false }
local promptItems = { promptItem }

--- The prompt footer for "ready" (enabled) or "grey". ControllerUI skips an unchanged redraw from
--  the poll; event-driven updates redraw, so a controller change shows.
local function ShowPrompt(promptState, fromPoll)
  promptItem.label = GlobalText(PROMPT_LABEL_GLOBAL, PROMPT_LABEL_FALLBACK)
  promptItem.enabled = promptState == "ready"
  ControllerUI.SetFooterPrompts(promptFooter, promptItems, not fromPoll)
end

--- Binds `mode`'s keys ("prompt": X; "picker": A and B). Re-sets them on every event-driven
--  evaluate and on a mode change, and from the poll only when another owner took one. Never while
--  the ring editor is shown: then a mode change only drops the old keys, and the poll takes the
--  new ones once the editor has closed.
local function Bind(mode, fromPoll)
  local changed = bound ~= mode
  if EditorShown() then
    if changed then ClearOverrideBindings(bindingOwner) end
  elseif changed or not fromPoll or not OwnsKeys(mode) then
    SetKeys(mode)
  end
  if changed then pressed = {} end
  if not bound then
    sincePoll = 0
    pollFrame:SetScript("OnUpdate", Poll)
  end
  bound = mode
end

--- Removes the keys, hides the prompt and stops the poll.
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  HideFooter()
  pollFrame:SetScript("OnUpdate", nil)
  bound = nil
  pressed = {}
end

--- The only function that binds. Closes the picker (as Cancel) when it may no longer stay open,
--  also in combat. Then, out of combat: picker open -> A/B bound, prompt hidden; prompt ready or
--  grey -> X bound and the prompt shown; otherwise unbound.
Evaluate = function(fromPoll)
  if status ~= "done" then return end
  local s = ReadState()
  if s.pickerOpen and not MayStayOpen(s) then
    ClosePicker()
    s = ReadState()
  end
  if InCombat() then return end
  if s.pickerOpen then
    HideFooter()
    Bind("picker", fromPoll)
    return
  end
  local promptState = AHQuantityPicker.PromptState(s)
  if promptState == "hidden" then
    if bound then Unbind() else HideFooter() end
    return
  end
  ShowPrompt(promptState, fromPoll)
  Bind("prompt", fromPoll)
end

local function OnChange()
  Evaluate()
end

--- X: opens the picker when the prompt is ready, at most the supply. Greyed or hidden: nothing.
local function OnXPressed()
  if status ~= "done" or InCombat() then return end
  local s = ReadState()
  if AHQuantityPicker.PromptState(s) == "ready" then AHQuantityPicker.Open(s.supply) end
end

local KEY_ACTIONS = {
  X = OnXPressed,
  A = function() AHQuantityPicker.Confirm() end,
  B = function() AHQuantityPicker.Close() end,
}

--- Called after the setting changed (the value is already saved). Off closes the picker at once
--  (also in combat); out of combat the prompt and keys follow at once, in combat
--  PLAYER_REGEN_ENABLED catches up. Safe before setup.
function AHQuantityPicker.SettingsChanged()
  if not AHQuantityPicker.IsEnabled() then ClosePicker() end
  if InCombat() then return end
  Evaluate()
end

--- nil (not tried yet), "done" or "skipped".
function AHQuantityPicker.GetStatus()
  return status
end

---------------------------------------------------------------------------
-- Setup (once, out of combat)
---------------------------------------------------------------------------
--- A plain insecure 1x1 button for one key: it acts on the key's release, and only when it also
--  got the key's press (a press that went elsewhere, before the binding changed, does nothing).
local function NewKeyButton(suffix)
  local button = CreateFrame("Button", KeyButtonName(suffix), bindingOwner)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:RegisterForClicks("AnyDown", "AnyUp")
  local action = KEY_ACTIONS[suffix]
  button:SetScript("OnClick", function(_, _, down)
    if down then
      pressed[suffix] = true
    elseif pressed[suffix] then
      pressed[suffix] = nil
      action()
    end
  end)
  return button
end

local function NewPromptFooter()
  local footer = ControllerUI.NewFooter(PROMPT_FOOTER_NAME, buyPanel, PROMPT_FOOTER_KEYS)
  footer:ClearAllPoints()
  footer:SetPoint("TOPLEFT", buyPanel, "BOTTOMLEFT", FOOTER_X, FOOTER_Y)
  return footer
end

--- Whether the three allowed Auction House API reads exist. Raises when the API table is missing;
--  the caller pcalls.
local function HasAuctionHouseReads()
  return IsFunction(C_AuctionHouse.MakeItemKey) and IsFunction(C_AuctionHouse.HasSearchResults)
    and IsFunction(C_AuctionHouse.GetCommoditySearchResultsQuantity)
end

--- Everything Blizzard-side the module needs, checked before anything is created or hooked:
--  the binding functions, the buy panel with its quantity input and box, the display's item, the
--  Buy dialog and (last, so nothing is read from it without a buy panel) the Auction House API's
--  three reads. Returns the panel, display and dialog, or nil. May raise.
local function ResolveSetup()
  if not (IsFunction(SetOverrideBindingClick) and IsFunction(ClearOverrideBindings) and IsFunction(CreateFrame)) then
    return nil
  end
  local panel, display = ResolveUnprotected()
  if not panel or not HasMethods(panel, "HookScript") or not HasMethods(display, "GetItemID") then return nil end
  local dialog = _G[AH_FRAME_NAME].BuyDialog
  if not HasMethods(dialog, "HookScript", "IsVisible") then return nil end
  if not HasAuctionHouseReads() then return nil end
  return panel, display, dialog
end

--- Returns true when set up, false when something Blizzard-side is missing. May raise; the caller
--  treats that as missing too. Frames are created before any hook is installed.
local function SetUp()
  local panel, display, dialog = ResolveSetup()
  if not panel then return false end
  buyPanel, buyDisplay, buyDialog = panel, display, dialog
  bindingOwner = CreateFrame("Frame")
  bindingOwner:EnableMouse(false)
  pollFrame = CreateFrame("Frame")
  for suffix in pairs(KEY_ACTIONS) do NewKeyButton(suffix) end
  promptFooter = NewPromptFooter()
  -- Post-hooks only: each just re-evaluates; the originals run first and untouched.
  panel:HookScript("OnShow", OnChange)
  panel:HookScript("OnHide", OnChange)
  dialog:HookScript("OnShow", OnChange)
  dialog:HookScript("OnHide", OnChange)
  return true
end

local function RegisterListeners()
  ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", OnChange)
  -- Unverified on Forever (COMMODITY_SEARCH_RESULTS_UPDATED is in the export's generated docs and
  -- used by Blizzard's commodities list); an unknown event must not break the rest of the module.
  pcall(ns.RegisterEvent, "COMMODITY_SEARCH_RESULTS_RECEIVED", OnChange)
  pcall(ns.RegisterEvent, "COMMODITY_SEARCH_RESULTS_UPDATED", OnChange)
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnChange)
  local registry = EventRegistry
  local register = type(registry) == "table" and registry.RegisterCallback
  if IsFunction(register) then
    pcall(register, registry, FOCUS_EVENT, OnChange, callbackOwner)
  end
end

local function TrySetup()
  if status then return end
  if InCombat() then
    pending = true
    return
  end
  pending = false
  local ok, result = pcall(SetUp)
  if not (ok and result) then
    status = "skipped"
    HideFooter()
    buyPanel, buyDisplay, buyDialog = nil, nil, nil
    return
  end
  status = "done"
  RegisterListeners()
  Evaluate()
end

local function IsAddOnLoaded(name)
  local api = C_AddOns
  if type(api) ~= "table" or not IsFunction(api.IsAddOnLoaded) then return false end
  return api.IsAddOnLoaded(name) and true or false
end

---------------------------------------------------------------------------
-- TEMPORARY spike command (spec 020 AC1). Removed in T7.
---------------------------------------------------------------------------
local USAGE = "Usage: /sofa ahqty <n>, a whole number from 1 to " .. MAX_QUANTITY .. "."

--- `/sofa ahqty <n>`: prints one line saying what happened.
function AHQuantityPicker.SpikeCommand(args)
  local text = type(args) == "string" and args:match("^%s*(%d+)%s*$") or nil
  local n = text and #text <= 8 and tonumber(text) or nil
  if not AHQuantityPicker.IsValidQuantity(n) then
    ns.Print(USAGE)
  elseif InCombat() then
    ns.Print("Not in combat: try again after combat.")
  elseif not AHQuantityPicker.IsPanelVisible() then
    ns.Print("Open a commodity's buy panel in the Auction House first.")
  elseif not AHQuantityPicker.ApplyQuantity(n) then
    ns.Print("Couldn't set the quantity: the buy panel's quantity box isn't available.")
  else
    local shown = ReadQuantity()
    ns.Print("Quantity set to " .. n .. "; the box shows " .. tostring(shown or "?") .. ".")
  end
end

ns.RegisterSlashCommand("ahqty", AHQuantityPicker.SpikeCommand,
  "Set the Auction House buy quantity (temporary, spec 020 spike, removed in T7)")

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.OnInitialize(function()
  if status == nil and IsAddOnLoaded(BLIZZARD_ADDON) then TrySetup() end
end)

ns.RegisterEvent("ADDON_LOADED", function(name)
  if name == BLIZZARD_ADDON and status == nil then TrySetup() end
end)

-- Closing the picker is always allowed (an insecure frame). Protected calls are still allowed in
-- this handler: unbind (which also hides the prompt) before lockdown starts. If lockdown has
-- already started, the keys and the prompt stay until PLAYER_REGEN_ENABLED; the buttons then do
-- nothing (X, Open and Confirm refuse in combat).
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  ClosePicker()
  if InCombatLockdown() then return end
  if bound then Unbind() end
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  Evaluate()
end)
