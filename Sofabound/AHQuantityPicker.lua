-- Auction House quantity picker glue (spec 020 Part B; moved onto QuantityPicker in spec 027 T2).
-- On a commodity's buy panel, with a controller, an "(X) Quantity" footer prompt; X opens the shared
-- number picker (QuantityPicker.lua, ns.QuantityPicker) above Blizzard's quantity box, starting at the
-- box's amount, with the supply as the maximum. Its Okay applies the amount to the box as if typed;
-- Cancel leaves the box alone. While the picker is open for the AH, the AH's bumper tab switching
-- (spec 004) is paused. The picker itself (popup, maths, its keys, hold-repeat, its footer) lives in
-- QuantityPicker.lua; this file is only the AH glue: finding the buy panel, reading the maximum, the
-- prompt and its X binding, the conditions, the bumper pause, applying the amount and the ring-editor
-- rule.
--
-- Rules for this file (the purchase must stay untainted as far as possible):
--  * Never opens, calls, hooks or writes Blizzard's stack split popup.
--  * No purchase calls of any kind: buying happens only through Blizzard's own Buy button and Buy
--    dialog (spec 006). The only Auction House API reads are the three the spec allows
--    (MakeItemKey, HasSearchResults, GetCommoditySearchResultsQuantity), at call time under pcall,
--    and only while the buy panel is up with every other prompt condition met.
--  * One known write into a Blizzard panel: ApplyQuantity sets the buy panel's quantity box and
--    then runs the box's own input-changed callback, out of combat only. Nothing is assigned on
--    Blizzard frames, and the AH frame's callback registry is never called directly.
--  * Blizzard frames are otherwise only read and post-hooked: HookScript("OnShow"/"OnHide") on the
--    commodity buy panel and on the Buy dialog, each just re-evaluating. The prompt footer is a
--    plain, mouse-disabled ControllerUI footer inside the buy panel, below its Buy button.
--  * Bindings, two owners. This file binds only X: SetOverrideBindingClick on its private owner
--    frame (separate from TabSwitch's, AHBuyConfirm's, the ring editor's and QuantityPicker's) to
--    SofaboundAHQuantity_X, a plain insecure 1x1 button that presses no Blizzard button and acts on
--    the key's release, only when it also got that key's press. The open picker's keys belong to
--    QuantityPicker, on its own owner. While the picker is open for the AH this file binds nothing
--    and hides the prompt, but keeps its poll running for the close conditions and the supply.
--    Blizzard's shared controller state (the gamepad frame manager, the binding manager) is never
--    read or written; focus is read through TabSwitch.IsControllerFocused.
--  * Bumper pause: TabSwitch.SetPaused("AuctionHouse", "AHQuantityPicker", open) once per open and
--    once per close of the picker for the AH (in combat TabSwitch only records it).
--  * Out of combat only: in combat nothing binds or shows. PLAYER_REGEN_DISABLED unbinds X before
--    lockdown; QuantityPicker closes the picker (as Cancel) and clears its own keys itself.
--  * Ring editor (spec 027 Behavior 4): while Sofabound's ring editor is shown (it binds X, A, B and
--    the bumpers too), the prompt is hidden and X isn't (re)taken; the poll takes X back once the
--    editor has closed. The editor shown while the picker is open for the AH closes it as Cancel.
--  * Supply updates while open: the maximum follows the AH's supply (QuantityPicker.SetMax clamps the
--    amount down), and a supply of 0 closes the picker (as Cancel).
--  * ns.QuantityPicker is looked up at call time; without it the prompt stays hidden, X does nothing
--    and ApplyQuantity refuses.
--  * Only the picker this file opened counts: IsOpen() is false while another caller has it open,
--    and this file never closes another caller's picker.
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
-- Settings: SofaboundDB.ahQuantityPicker = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced (the Settings page holds a reference to it).
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, the binding functions, GetBindingAction, C_AddOns, EventRegistry,
-- the Auction House API) are read at call time, not cached, so a missing one skips quietly and tests
-- can swap them.

local ControllerUI = ns.ControllerUI -- stateless; loaded before this file (TOC order)

local AHQuantityPicker = {}
ns.AHQuantityPicker = AHQuantityPicker

ns.DB_DEFAULTS.ahQuantityPicker = { enabled = true }

local AH_FRAME_NAME = "AuctionHouseFrame"
local BLIZZARD_ADDON = "Blizzard_AuctionHouseUI"
local TABSWITCH_KEY = "AuctionHouse"   -- the Auction House entry in TabSwitchWindows.lua
local PAUSE_SOURCE = "AHQuantityPicker" -- this module's TabSwitch.SetPaused source
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local X_KEY, X_BUTTON_NAME = "PAD3", "SofaboundAHQuantity_X"
local X_ACTION = "CLICK " .. X_BUTTON_NAME .. ":LeftButton"
local PROMPT_FOOTER_NAME = "SofaboundAHQuantityPromptFooter"
local PROMPT_FOOTER_KEYS = { { bindingKey = X_KEY, fallbackText = "X" } }
-- The buy panel's own label for its quantity box (Blizzard_AuctionHouseCommoditiesBuyFrame.xml).
local PROMPT_LABEL_GLOBAL, PROMPT_LABEL_FALLBACK = "AUCTION_HOUSE_QUANTITY_LABEL", "Quantity"
-- The prompt footer sits inside the buy panel, in the empty area of BuyDisplay below its Buy button
-- (Blizzard_AuctionHouseCommoditiesBuyFrame.xml: BuyButton is BuyDisplay's last layout child and
-- BuyDisplay reaches the panel's bottom). Its TOP goes to the Buy button's BOTTOM, centred, with a
-- small gap. Without a Buy button it falls back to BuyDisplay's BOTTOM, raised, so it stays inside.
local FOOTER_X, FOOTER_Y = 0, -16
local FOOTER_FALLBACK_X, FOOTER_FALLBACK_Y = 0, 16
-- Seconds between re-checks while X is bound or the picker is open for the AH: the results state,
-- the supply and other owners' bindings can change without an event.
local POLL_INTERVAL = 0.2
-- What ns.QuantityPicker must have for this file to use it.
local PICKER_FUNCTIONS = { "Open", "Close", "IsOpen", "SetMax", "Refresh", "IsValidQuantity" }

local combat = false       -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local status = nil         -- setup: nil (not tried yet), "done" or "skipped"
local pending = false      -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local bound = false        -- X is meant to be bound on bindingOwner (the prompt is up)
local polling = false      -- the poll runs (X bound or the picker open for the AH)
local openForAH = false    -- between this file's onOpen and onClose of the picker
local closing = false      -- Evaluate is closing the picker (its onClose then skips re-evaluating)
local buyPanel, buyDisplay, buyDialog -- Blizzard's frames (read only), once set up
local bindingOwner, pollFrame, promptFooter
local paused = false       -- what this module last told TabSwitch.SetPaused
local pressedX = false     -- X's press reached us (X acts on the release)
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

local function IsPlainNumber(n)
  return not IsSecret(n) and type(n) == "number" and n == n -- n == n: not NaN
end

--- Blizzard's global string `name` when it is a non-empty string, else `fallback`.
local function GlobalText(name, fallback)
  local text = _G[name]
  if type(text) == "string" and text ~= "" then return text end
  return fallback
end

--- ns.QuantityPicker when it has everything this file calls, else nil. Read at call time.
local function Picker()
  local picker = ns.QuantityPicker
  if type(picker) ~= "table" then return nil end
  for _, name in ipairs(PICKER_FUNCTIONS) do
    if not IsFunction(picker[name]) then return nil end
  end
  return picker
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
local function Apply(n)
  local panel, _, input, box = ResolveUnprotected()
  if not (panel and panel:IsVisible()) then return false end
  local callback = box:GetInputChangedCallback()
  if not IsFunction(callback) then return false end
  input:SetQuantity(n)
  callback()
  return true
end

--- Whether `n` is a quantity the box takes (QuantityPicker.IsValidQuantity; false without it).
local function IsValidQuantity(n)
  local picker = Picker()
  if not picker then return false end
  local ok, valid = pcall(picker.IsValidQuantity, n)
  return ok and valid == true
end

--- Sets Blizzard's quantity box to `n` as if typed (see the header). Out of combat only, with the
--  buy panel visible. Returns true when applied, false otherwise (bad `n`, combat, panel or input
--  missing, no QuantityPicker). Never raises.
function AHQuantityPicker.ApplyQuantity(n)
  if not IsValidQuantity(n) or InCombat() then return false end
  local ok, applied = pcall(Apply, n)
  return ok and applied == true
end

--- What `input` (the buy panel's quantity input) shows now, or nil when it can't be read.
local function ReadInput(input)
  if not HasMethods(input, "GetQuantity") then return nil end
  local ok, quantity = pcall(input.GetQuantity, input)
  if ok and IsPlainNumber(quantity) then return quantity end
  return nil
end

---------------------------------------------------------------------------
-- The picker, for the AH
---------------------------------------------------------------------------
--- Whether the shared picker is open for the AH (opened by this file's X; false while another
--  caller has it open). Read at call time.
function AHQuantityPicker.IsOpen()
  if not openForAH then return false end
  local picker = Picker()
  if not picker then return false end
  local ok, open = pcall(picker.IsOpen)
  return ok and open == true
end

--- Tells TabSwitch to pause the AH's bumper tab switching while the picker is open for the AH, and
--  to resume once it's closed; only on a change. In combat TabSwitch only records it.
local function SyncPause()
  local open = AHQuantityPicker.IsOpen()
  if open == paused then return end
  paused = open
  local tabSwitch = ns.TabSwitch
  if type(tabSwitch) == "table" and IsFunction(tabSwitch.SetPaused) then
    pcall(tabSwitch.SetPaused, TABSWITCH_KEY, PAUSE_SOURCE, open)
  end
end

--- Closes the picker as Cancel when it's open for the AH (also in combat: an insecure frame).
--  Returns true when it was.
local function ClosePicker()
  if not AHQuantityPicker.IsOpen() then return false end
  pcall(Picker().Close)
  return true
end

-- The picker's callbacks for an open from the buy panel. Each runs protected inside QuantityPicker.
local function OnPickerConfirm(n)
  -- False keeps the picker open (spec 020: an Okay that can't apply waits for a close path).
  return AHQuantityPicker.ApplyQuantity(n)
end

local function OnPickerOpen()
  openForAH = true
  SyncPause()
  if status == "done" then Evaluate() end
end

local function OnPickerClose()
  openForAH = false
  SyncPause()
  -- Never reopens the picker from here (Evaluate only binds X and shows the prompt).
  if status == "done" and not closing then Evaluate() end
end

---------------------------------------------------------------------------
-- The (X) Quantity prompt (pure)
---------------------------------------------------------------------------
--- Whether `n` is a plain number of at least 1 (a usable maximum).
local function HasSupply(n)
  return IsPlainNumber(n) and n >= 1
end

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
  if not HasSupply(s.supply) then return "hidden" end
  return "ready"
end

--- Whether the results are loaded and show no supply left (a plain number below 1).
local function SupplyGone(s)
  return s.loaded == true and not HasSupply(s.supply)
end

--- Whether an open picker may stay open: the buy panel is visible, the setting is on, the AH has
--  controller focus, out of combat, the Buy dialog isn't shown, and the supply hasn't dropped to 0
--  (results not loaded or unknown keep it open at its current maximum).
local function MayStayOpen(s)
  return s.panelVisible == true and s.enabled == true and s.focused == true and not s.inCombat
    and not s.dialogShown and not SupplyGone(s)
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
--  already allows the prompt or the open picker (whose maximum follows the supply).
local function ReadState()
  local s = state
  s.panelVisible = IsVisibleFrame(buyPanel)
  s.enabled = AHQuantityPicker.IsEnabled()
  s.focused = s.panelVisible and IsFocused() or false
  s.inCombat = InCombat() and true or false
  s.dialogShown = IsVisibleFrame(buyDialog)
  s.pickerOpen = AHQuantityPicker.IsOpen()
  s.loaded, s.supply = false, nil
  if s.panelVisible and s.enabled and s.focused and not s.inCombat and not s.dialogShown then
    s.loaded, s.supply = ReadResults()
  end
  return s
end

---------------------------------------------------------------------------
-- X binding and the poll (out of combat only)
---------------------------------------------------------------------------
local function HideFooter()
  if promptFooter then ControllerUI.HideFooter(promptFooter) end
end

local function EditorShown()
  local editor = ns.RingEditor
  return type(editor) == "table" and IsFunction(editor.IsShown) and editor.IsShown() == true
end

--- Whether X still runs our button. Other UI sets the same key on its own owner and the last one
--  set wins. Without GetBindingAction, assume yes (X is re-set on events).
local function OwnsX()
  local getAction = GetBindingAction
  if not IsFunction(getAction) then return true end
  return getAction(X_KEY, true) == X_ACTION
end

local function SetX()
  ClearOverrideBindings(bindingOwner)
  SetOverrideBindingClick(bindingOwner, true, X_KEY, X_BUTTON_NAME, "LeftButton")
end

local sincePoll = 0
local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < POLL_INTERVAL then return end
  sincePoll = 0
  Evaluate(true)
end

local function StartPoll()
  if polling then return end
  polling = true
  sincePoll = 0
  pollFrame:SetScript("OnUpdate", Poll)
end

--- Binds X. Re-sets it on every event-driven evaluate and when it wasn't bound, and from the poll
--  only when another owner took it. Never while the ring editor is shown: the poll takes X once
--  the editor has closed.
local function BindX(fromPoll)
  local changed = not bound
  if not EditorShown() and (changed or not fromPoll or not OwnsX()) then SetX() end
  if changed then pressedX = false end
  bound = true
  StartPoll()
end

--- Drops X and hides the prompt while the picker is open for the AH; the poll keeps running.
local function ReleaseX()
  if bound then ClearOverrideBindings(bindingOwner) end
  bound, pressedX = false, false
  HideFooter()
  StartPoll()
end

--- Removes X, hides the prompt and stops the poll.
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  HideFooter()
  pollFrame:SetScript("OnUpdate", nil)
  bound, polling, pressedX = false, false, false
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

--- While the picker is open for the AH: its maximum follows a known supply (the amount clamps
--  down); an event-driven evaluate re-applies its keys and footer (it polls itself otherwise).
local function KeepPicker(s, fromPoll)
  local picker = Picker()
  if not picker then return end
  if s.loaded then pcall(picker.SetMax, s.supply) end
  if not fromPoll then pcall(picker.Refresh, false) end
end

--- The only function that binds. Closes the picker (as Cancel) when it may no longer stay open or
--  the ring editor is shown, also in combat. Then, out of combat: picker open for the AH -> X
--  unbound, the prompt hidden, the picker kept up to date; prompt ready or grey -> X bound and the
--  prompt shown (hidden while the ring editor holds the keys); otherwise unbound.
Evaluate = function(fromPoll)
  if status ~= "done" then return end
  local s = ReadState()
  if s.pickerOpen and (not MayStayOpen(s) or EditorShown()) then
    closing = true
    ClosePicker()
    closing = false
    s = ReadState()
  end
  if InCombat() then return end
  if s.pickerOpen then
    ReleaseX()
    KeepPicker(s, fromPoll)
    return
  end
  local promptState = AHQuantityPicker.PromptState(s)
  if promptState ~= "hidden" and not Picker() then promptState = "hidden" end
  if promptState == "hidden" then
    if bound or polling then Unbind() else HideFooter() end
    return
  end
  if EditorShown() then HideFooter() else ShowPrompt(promptState, fromPoll) end
  BindX(fromPoll)
end

local function OnChange()
  Evaluate()
end

--- X: opens the picker above the box when the prompt is ready, at most the supply. Greyed, hidden
--  or without QuantityPicker: nothing.
local function OnXPressed()
  if status ~= "done" or InCombat() then return end
  local picker = Picker()
  if not picker then return end
  local s = ReadState()
  if AHQuantityPicker.PromptState(s) ~= "ready" or EditorShown() then return end
  local _, _, input, box = AHQuantityPicker.Resolve()
  if not box then return end
  pcall(picker.Open, {
    anchor = box, value = ReadInput(input), max = s.supply,
    onConfirm = OnPickerConfirm, onOpen = OnPickerOpen, onClose = OnPickerClose,
  })
end

--- X's OnClick: it acts on the key's release, and only when it also got the key's press (a press
--  that went elsewhere, before the binding changed, does nothing).
local function OnXClick(_, _, down)
  if down then
    pressedX = true
  elseif pressedX then
    pressedX = false
    OnXPressed()
  end
end

--- Called after the setting changed (the value is already saved). Off closes the picker at once
--  (also in combat); out of combat the prompt and X follow at once, in combat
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
--- The plain insecure 1x1 X button, registered for both press and release.
local function NewXButton()
  local button = CreateFrame("Button", X_BUTTON_NAME, bindingOwner)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:RegisterForClicks("AnyDown", "AnyUp")
  button:SetScript("OnClick", OnXClick)
  return button
end

--- The buy display's Buy button (read only), or nil when it's missing or not a frame.
local function BuyButtonOf(display)
  local button = display.BuyButton
  if HasMethods(button, "GetFrameLevel") then return button end
  return nil
end

--- A frame's level read under pcall: a plain number, or nil.
local function LevelOf(frame)
  if not HasMethods(frame, "GetFrameLevel") then return nil end
  local ok, level = pcall(frame.GetFrameLevel, frame)
  if ok and IsPlainNumber(level) then return level end
  return nil
end

--- Puts the footer above BuyDisplay and its Buy button, so their art doesn't cover it.
local function RaiseAbove(footer, display, button)
  local level = LevelOf(footer) or 0
  local displayLevel, buttonLevel = LevelOf(display), LevelOf(button)
  if displayLevel and displayLevel >= level then level = displayLevel + 1 end
  if buttonLevel and buttonLevel >= level then level = buttonLevel + 1 end
  footer:SetFrameLevel(level)
end

local function NewPromptFooter()
  local footer = ControllerUI.NewFooter(PROMPT_FOOTER_NAME, buyPanel, PROMPT_FOOTER_KEYS)
  local button = BuyButtonOf(buyDisplay)
  footer:ClearAllPoints()
  if button then
    footer:SetPoint("TOP", button, "BOTTOM", FOOTER_X, FOOTER_Y)
  else
    footer:SetPoint("BOTTOM", buyDisplay, "BOTTOM", FOOTER_FALLBACK_X, FOOTER_FALLBACK_Y)
  end
  RaiseAbove(footer, buyDisplay, button)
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
  NewXButton()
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
-- Events
---------------------------------------------------------------------------
ns.OnInitialize(function()
  if status == nil and IsAddOnLoaded(BLIZZARD_ADDON) then TrySetup() end
end)

ns.RegisterEvent("ADDON_LOADED", function(name)
  if name == BLIZZARD_ADDON and status == nil then TrySetup() end
end)

-- QuantityPicker closes the picker (as Cancel) and clears its own keys on this event; closing it
-- here too, if it's still open for the AH, keeps that independent of the handlers' order. Protected
-- calls are still allowed in this handler: unbind X (which also hides the prompt) before lockdown
-- starts. If lockdown has already started, X and the prompt stay until PLAYER_REGEN_ENABLED; X then
-- does nothing (OnXPressed refuses in combat).
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  ClosePicker()
  if InCombatLockdown() then return end
  if bound or polling then Unbind() end
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  Evaluate()
end)
