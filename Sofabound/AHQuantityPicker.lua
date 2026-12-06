-- Auction House quantity picker glue (spec 020 Part B; moved onto QuantityPicker in spec 027 T2; the
-- Sell tab in spec 027 T3). With a controller, an "(X) Quantity" footer prompt on a commodity's buy
-- panel and on both sell panels (commodities and items); X opens the shared number picker
-- (QuantityPicker.lua, ns.QuantityPicker) above that panel's quantity box, starting at the box's
-- amount. The maximum is the supply on the buy panel and the number the bags allow on a sell panel.
-- Its Okay applies the amount to the box as if typed; Cancel leaves the box alone. While the picker
-- is open for the AH, the AH's bumper tab switching (spec 004) is paused. The picker itself (popup,
-- maths, its keys, hold-repeat, its footer) lives in QuantityPicker.lua; this file is only the AH
-- glue: finding the panels, reading the maximum, the prompts and their X binding, the conditions,
-- the bumper pause, applying the amount and the ring-editor rule.
--
-- Rules for this file (buying and posting must stay untainted as far as possible):
--  * Never opens, calls, hooks or writes Blizzard's stack split popup.
--  * No purchase calls of any kind: buying happens only through Blizzard's own Buy button and Buy
--    dialog (spec 006).
--  * Posting stays Blizzard's (spec 027 Behavior 10): no post or confirm call of any kind, never the
--    sell panels' own post, confirm or max methods, never a click on their Post or Max buttons, and
--    nothing done to Blizzard's AH popups but reading whether one is shown. The player posts with
--    Blizzard's Post button (and its post warning).
--  * Auction House API: only the four reads the specs allow, at call time under pcall. The buy
--    panel's three (MakeItemKey, HasSearchResults, GetCommoditySearchResultsQuantity), only while
--    the buy panel is up with every other prompt condition met; and the sell panels' maximum,
--    GetAvailablePostCount(panel:GetItem()) (the number Blizzard's own Max uses), only while a sell
--    panel is up with every other prompt condition met (or the picker is open for it).
--  * The one kind of write into a Blizzard panel: applying sets the quantity box of the panel that
--    opened the picker and then runs the box's own input-changed callback, out of combat only, with
--    that panel still the only one shown (and, on a sell panel, the same item). On a sell panel that
--    callback clamps to the maximum and updates Blizzard's deposit, total and buttons, as typing
--    does (spec 027 R1, passed in game). Nothing is assigned on Blizzard frames, and the AH frame's
--    callback registry is never called directly.
--  * Blizzard frames are otherwise only read and post-hooked: HookScript("OnShow"/"OnHide") on the
--    commodity buy panel, the Buy dialog and both sell panels, each just re-evaluating. Read only:
--    each name in AUCTION_HOUSE_STATIC_POPUPS through StaticPopup_Visible, and whether
--    AuctionHouseMultisellProgressFrame is shown. Each prompt footer is a plain, mouse-disabled
--    ControllerUI footer inside its panel, below the panel's Buy or Post button (the Post button is
--    only read, as the anchor).
--  * Bindings, two owners. This file binds only X: SetOverrideBindingClick on its private owner
--    frame (separate from TabSwitch's, AHBuyConfirm's, the ring editor's and QuantityPicker's) to
--    SofaboundAHQuantity_X, a plain insecure 1x1 button that presses no Blizzard button and acts on
--    the key's release, only when it also got that key's press. The open picker's keys belong to
--    QuantityPicker, on its own owner. While the picker is open (for the AH or for another caller)
--    this file binds nothing and hides the prompts, but keeps its poll running.
--    Blizzard's shared controller state (the gamepad frame manager, the binding manager) is never
--    read or written; focus is read through TabSwitch.IsControllerFocused.
--  * One panel at a time: the buy panel and the two sell panels each count only while no other of
--    them is shown. With more than one shown there is no prompt and an open picker closes.
--  * Bumper pause: TabSwitch.SetPaused("AuctionHouse", "AHQuantityPicker", open) once per open and
--    once per close of the picker for the AH (in combat TabSwitch only records it).
--  * Out of combat only: in combat nothing binds or shows. PLAYER_REGEN_DISABLED unbinds X before
--    lockdown; QuantityPicker closes the picker (as Cancel) and clears its own keys itself.
--  * Ring editor (spec 027 Behavior 4): while Sofabound's ring editor is shown (it binds X, A, B and
--    the bumpers too), the prompts are hidden and X isn't (re)taken; the poll takes X back once the
--    editor has closed. The editor shown while the picker is open for the AH closes it as Cancel.
--  * Maximum updates while open: the maximum follows the buy panel's supply or the sell panel's
--    count (QuantityPicker.SetMax clamps the amount down); a supply of 0, or a sell count below 1,
--    closes the picker (as Cancel).
--  * ns.QuantityPicker is looked up at call time; without it the prompts stay hidden, X does nothing
--    and applying refuses.
--  * Only the picker this file opened counts as open for the AH: IsOpen() is false while another
--    caller has it open, and this file never closes or follows another caller's picker. It only
--    hides its prompts meanwhile (and polls, so they come back once that picker has closed).
--  * The sell part is optional: if a sell panel or one of its pieces is missing, that panel is
--    skipped; if the sell reads are missing (the API's post count, the popup list or reader, the
--    multisell frame), the whole sell part stays off. The buy part works either way.
--
-- How the quantity is applied (spec 020 T1, "Candidate A"). In Blizzard's code
-- (Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseSharedTemplates.lua, the quantity box's
-- OnTextChanged), typing runs the box's input-changed callback only for user input. The buy display
-- set that callback (Blizzard_AuctionHouseCommoditiesBuyFrame.lua, OnLoad) to announce the box's
-- quantity on the AH frame, which updates both the display (price, total, Buy button, capped at the
-- supply) and the commodities list selection. Each sell panel set it (Blizzard_AuctionHouseSellFrame.lua,
-- OnLoad) to clamp to its maximum and update its post state. So applying does what typing does:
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
-- The sell panels (spec 027 Part B). The maximum comes from the bags, so there is no greyed state:
-- nil, a secret, a non-number or a raising read hides the prompt, and so does a maximum below 2.
-- The prompt also needs the panel's item and its quantity input shown (Blizzard hides the input when
-- the item can be posted only once). The picker remembers the panel's item (GetItem()) at the open;
-- Blizzard's SetItem stores a new item location object, so a different object closes it as Cancel.
-- While a sell panel is the one shown, with the setting on and controller focus, the poll keeps
-- running even without a prompt, to notice an item, the input, a popup or the count changing.
-- BAG_UPDATE_DELAYED (ContainerDocumentation.lua) re-checks too.
--
-- Settings: SofaboundDB.ahQuantityPicker = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced (the Settings page holds a reference to it). It covers every panel.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, the binding functions, GetBindingAction, C_AddOns, EventRegistry,
-- the Auction House API, the popup reader and list, the multisell frame) are read at call time, not
-- cached, so a missing one skips quietly and tests can swap them.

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
-- The sell panels (Blizzard_AuctionHouseFrame.xml: both from AuctionHouseSellFrameTemplate), each
-- with its own prompt footer.
local SELL_PANELS = {
  { key = "CommoditiesSellFrame", footer = "SofaboundAHQuantityCommoditiesSellPromptFooter" },
  { key = "ItemSellFrame", footer = "SofaboundAHQuantityItemSellPromptFooter" },
}
-- The quantity box's label on every panel (Blizzard_AuctionHouseCommoditiesBuyFrame.xml,
-- Blizzard_AuctionHouseSellFrame.xml).
local PROMPT_LABEL_GLOBAL, PROMPT_LABEL_FALLBACK = "AUCTION_HOUSE_QUANTITY_LABEL", "Quantity"
-- The buy prompt footer sits inside the buy panel, in the empty area of BuyDisplay below its Buy
-- button (Blizzard_AuctionHouseCommoditiesBuyFrame.xml: BuyButton is BuyDisplay's last layout child
-- and BuyDisplay reaches the panel's bottom). Its TOP goes to the Buy button's BOTTOM, centred, with
-- a small gap. Without a Buy button it falls back to BuyDisplay's BOTTOM, raised, so it stays inside.
-- A sell prompt footer goes below the panel's Post button the same way
-- (Blizzard_AuctionHouseSellFrame.xml: the Post button is the panel's last layout child).
local FOOTER_X, FOOTER_Y = 0, -16
local FOOTER_FALLBACK_X, FOOTER_FALLBACK_Y = 0, 16
-- Seconds between re-checks while X is bound, the picker is open, or a sell panel is watched: the
-- results state, the supply, the bags, popups and other owners' bindings can change without an event.
local POLL_INTERVAL = 0.2
-- What ns.QuantityPicker must have for this file to use it.
local PICKER_FUNCTIONS = { "Open", "Close", "IsOpen", "SetMax", "Refresh", "IsValidQuantity" }

local combat = false       -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local status = nil         -- setup: nil (not tried yet), "done" or "skipped"
local pending = false      -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local bound = false        -- X is meant to be bound on bindingOwner (a prompt is up)
local polling = false      -- the poll runs (X bound, the picker open, or a sell panel watched)
local openForAH = false    -- between this file's onOpen and onClose of the picker
local closing = false      -- Evaluate is closing the picker (its onClose then skips re-evaluating)
local buyPanel, buyDisplay, buyDialog -- Blizzard's frames (read only), once set up
local bindingOwner, pollFrame, promptFooter
-- The panels, once set up. Each is { kind, frame, footer } plus, for a sell panel, its quantity
-- input, the input's box and its Post button (all Blizzard's, read only).
local buyRecord = nil
local sellPanels = {}
local openPanel = nil      -- the panel record whose X opened the picker (set just before the open)
local openItem = nil       -- a sell panel's GetItem() value at that open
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
--- Blizzard's AH frame when it's a table, else nil.
local function AuctionHouse()
  local ah = _G[AH_FRAME_NAME]
  if type(ah) ~= "table" then return nil end
  return ah
end

local function ResolveUnprotected()
  local ah = AuctionHouse()
  if not ah then return nil end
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
-- Reading Blizzard's panels (read only, at call time)
---------------------------------------------------------------------------
local function IsVisibleFrame(frame)
  if not HasMethods(frame, "IsVisible") then return false end
  local ok, visible = pcall(frame.IsVisible, frame)
  return ok and visible == true
end

local function IsShownFrame(frame)
  if not HasMethods(frame, "IsShown") then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown == true
end

--- The one panel record shown now (buy or sell), or nil when none is, or more than one.
local function ActivePanel()
  local active, count = nil, 0
  if buyRecord and IsVisibleFrame(buyRecord.frame) then active, count = buyRecord, 1 end
  for _, record in ipairs(sellPanels) do
    if IsVisibleFrame(record.frame) then active, count = record, count + 1 end
  end
  if count ~= 1 then return nil end
  return active
end

--- A sell panel's item (its GetItem() value), or nil when it has none or the read fails.
local function ReadItem(record)
  local ok, item = pcall(record.frame.GetItem, record.frame)
  if ok then return item end
  return nil
end

--- The allowed sell read. May raise (missing API); the caller pcalls.
local function ReadPostCountUnprotected(item)
  return C_AuctionHouse.GetAvailablePostCount(item)
end

--- How many of `item` can be posted (a plain number), or nil when unknown.
local function ReadPostCount(item)
  local ok, count = pcall(ReadPostCountUnprotected, item)
  if ok and IsPlainNumber(count) then return count end
  return nil
end

--- Whether one of Blizzard's AH popups or the multisell progress frame is shown. Read only. A
--  missing or failing read counts as shown (no prompt, and an open picker closes).
local function PopupShown()
  local names, visible = AUCTION_HOUSE_STATIC_POPUPS, StaticPopup_Visible
  if type(names) ~= "table" or not IsFunction(visible) then return true end
  for _, name in ipairs(names) do
    if type(name) == "string" then
      local ok, shown = pcall(visible, name)
      if not ok or shown then return true end
    end
  end
  local multisell = AuctionHouseMultisellProgressFrame
  if not HasMethods(multisell, "IsShown") then return true end
  local ok, shown = pcall(multisell.IsShown, multisell)
  return not ok or shown == true
end

---------------------------------------------------------------------------
-- Applying the amount (the one kind of write into Blizzard's panels)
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

--- Sets Blizzard's buy panel quantity box to `n` as if typed (see the header). Out of combat only,
--  with the buy panel visible. Returns true when applied, false otherwise (bad `n`, combat, panel or
--  input missing, no QuantityPicker). Never raises.
function AHQuantityPicker.ApplyQuantity(n)
  if not IsValidQuantity(n) or InCombat() then return false end
  local ok, applied = pcall(Apply, n)
  return ok and applied == true
end

--- Sets `record`'s (a sell panel's) quantity box to `n` as if typed, when it's still the only panel
--  shown and still holds the item the picker opened with. May raise; the caller pcalls.
local function ApplySell(record, n)
  if ActivePanel() ~= record or openItem == nil or ReadItem(record) ~= openItem then return false end
  local callback = record.box:GetInputChangedCallback()
  if not IsFunction(callback) then return false end
  record.input:SetQuantity(n)
  callback()
  return true
end

--- The sell panel version of ApplyQuantity: out of combat only. Never raises.
local function ApplySellQuantity(record, n)
  if type(record) ~= "table" or not IsValidQuantity(n) or InCombat() then return false end
  local ok, applied = pcall(ApplySell, record, n)
  return ok and applied == true
end

--- What `input` (a panel's quantity input) shows now, or nil when it can't be read.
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

--- Whether another caller has the shared picker open (`ownOpen`: whether it's open for the AH).
local function OtherPickerOpen(ownOpen)
  if ownOpen then return false end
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

-- The picker's callbacks for an open from any panel. Each runs protected inside QuantityPicker.
local function OnPickerConfirm(n)
  -- False keeps the picker open (spec 020: an Okay that can't apply waits for a close path).
  if openPanel == buyRecord then return AHQuantityPicker.ApplyQuantity(n) end
  return ApplySellQuantity(openPanel, n)
end

local function OnPickerOpen()
  openForAH = true
  SyncPause()
  if status == "done" then Evaluate() end
end

local function OnPickerClose()
  openForAH = false
  openPanel, openItem = nil, nil
  SyncPause()
  -- Never reopens the picker from here (Evaluate only binds X and shows a prompt).
  if status == "done" and not closing then Evaluate() end
end

---------------------------------------------------------------------------
-- The (X) Quantity prompts (pure)
---------------------------------------------------------------------------
--- Whether `n` is a plain number of at least 1 (a usable maximum).
local function HasSupply(n)
  return IsPlainNumber(n) and n >= 1
end

--- What the buy prompt shows, from `s` = { panelVisible, enabled, focused, inCombat, dialogShown,
--  pickerOpen, loaded (booleans), supply (number or nil) }: "hidden", "grey" or "ready".
--  Hidden unless the buy panel is visible (and the only AH panel shown), the setting is on and the
--  AH has controller focus, out of combat, with spec 006's Buy dialog and the picker both closed.
--  Then: results not loaded, or the supply unknown (not a plain number) -> "grey"; a supply below 1
--  -> "hidden"; else "ready".
function AHQuantityPicker.PromptState(s)
  if type(s) ~= "table" then return "hidden" end
  if s.panelVisible ~= true or s.enabled ~= true or s.focused ~= true then return "hidden" end
  if s.inCombat or s.dialogShown or s.pickerOpen then return "hidden" end
  if s.loaded ~= true or not IsPlainNumber(s.supply) then return "grey" end
  if not HasSupply(s.supply) then return "hidden" end
  return "ready"
end

--- What a sell prompt shows, from `t` = { panelVisible, hasItem, inputShown, enabled, focused,
--  inCombat, popupShown, pickerOpen (booleans), max (number or nil) }: "hidden" or "ready" (no
--  greyed state). Ready only when the sell panel is the only AH panel shown, with an item and its
--  quantity input shown, the setting on, controller focus, out of combat, no AH popup or multisell
--  progress shown, the picker closed and a maximum that's a plain number of at least 2.
function AHQuantityPicker.SellPromptState(t)
  if type(t) ~= "table" then return "hidden" end
  if t.panelVisible ~= true or t.hasItem ~= true or t.inputShown ~= true then return "hidden" end
  if t.enabled ~= true or t.focused ~= true then return "hidden" end
  if t.inCombat or t.popupShown or t.pickerOpen then return "hidden" end
  if not IsPlainNumber(t.max) or t.max < 2 then return "hidden" end
  return "ready"
end

--- Whether the results are loaded and show no supply left (a plain number below 1).
local function SupplyGone(s)
  return s.loaded == true and not HasSupply(s.supply)
end

--- Whether a picker opened from the buy panel may stay open: the buy panel is the only panel shown,
--  the setting is on, the AH has controller focus, out of combat, the Buy dialog isn't shown, and
--  the supply hasn't dropped to 0 (results not loaded or unknown keep it open at its maximum).
local function BuyMayStayOpen(s)
  return s.panelVisible == true and s.enabled == true and s.focused == true and not s.inCombat
    and not s.dialogShown and not SupplyGone(s)
end

--- Whether a picker opened from a sell panel may stay open: that panel is the only one shown, with
--  the same item and its input shown, the setting on, focus, out of combat, no popup or multisell
--  progress, and a maximum of at least 1.
local function SellMayStayOpen(s)
  local t = s.sell
  return t ~= nil and s.active == openPanel and t.hasItem and openItem ~= nil and t.item == openItem
    and t.inputShown and t.enabled and t.focused and not t.inCombat and not t.popupShown and HasSupply(t.max)
end

local function MayStayOpen(s)
  if openPanel == nil then return false end
  if openPanel == buyRecord then return BuyMayStayOpen(s) end
  return SellMayStayOpen(s)
end

---------------------------------------------------------------------------
-- Reading the state (read only, at call time)
---------------------------------------------------------------------------
local function IsFocused()
  local tabSwitch = ns.TabSwitch
  if type(tabSwitch) ~= "table" or not IsFunction(tabSwitch.IsControllerFocused) then return false end
  local ok, focused = pcall(tabSwitch.IsControllerFocused, TABSWITCH_KEY)
  return ok and focused == true
end

local function EditorShown()
  local editor = ns.RingEditor
  return type(editor) == "table" and IsFunction(editor.IsShown) and editor.IsShown() == true
end

--- The three allowed buy panel reads. May raise (missing API); the caller pcalls.
local function ReadResultsUnprotected(itemID)
  local itemKey = C_AuctionHouse.MakeItemKey(itemID)
  if C_AuctionHouse.HasSearchResults(itemKey) ~= true then return false, nil end
  return true, C_AuctionHouse.GetCommoditySearchResultsQuantity(itemID)
end

--- loaded, supply for the buy panel's item. Loaded needs Blizzard's own two checks (see the header)
--  and a readable supply; a nil, secret or non-number supply counts as not loaded.
local function ReadResults()
  if buyDisplay.resultsLoaded ~= true then return false, nil end
  local ok, itemID = pcall(buyDisplay.GetItemID, buyDisplay)
  if not ok or not IsPlainNumber(itemID) then return false, nil end
  local read, hasResults, supply = pcall(ReadResultsUnprotected, itemID)
  if not (read and hasResults == true) or not IsPlainNumber(supply) then return false, nil end
  return true, supply
end

local state = {}     -- reused by ReadState, so the poll doesn't allocate
local sellState = {} -- the same for the shown sell panel

--- SellPromptState's inputs for `record` (the only panel shown), read now. The popups are read only
--  once the item, input, setting, focus and combat allow a prompt, and the maximum only once nothing
--  else (popups, the ring editor) stops one.
local function ReadSell(record, s)
  local t = sellState
  t.panelVisible = true
  t.enabled, t.focused, t.inCombat, t.pickerOpen = s.enabled, s.focused, s.inCombat, s.pickerOpen
  t.item = ReadItem(record)
  t.hasItem = t.item ~= nil
  t.inputShown = IsShownFrame(record.input)
  t.popupShown, t.max = false, nil
  if not (t.hasItem and t.inputShown and t.enabled and t.focused and not t.inCombat) then return t end
  t.popupShown = PopupShown()
  if t.popupShown or EditorShown() then return t end
  t.max = ReadPostCount(t.item)
  return t
end

--- Every prompt input, read now: `s` holds the buy prompt's (PromptState), `s.active` the one panel
--  shown, and `s.sell` the sell prompt's (SellPromptState) when that panel is a sell panel. The
--  Auction House API is read only when everything else already allows that panel's prompt or the
--  open picker (whose maximum follows it).
local function ReadState()
  local s = state
  s.active = ActivePanel()
  s.panelVisible = buyRecord ~= nil and s.active == buyRecord
  s.enabled = AHQuantityPicker.IsEnabled()
  s.focused = s.active ~= nil and IsFocused() or false
  s.inCombat = InCombat() and true or false
  s.dialogShown = IsVisibleFrame(buyDialog)
  s.pickerOpen = AHQuantityPicker.IsOpen()
  s.otherPickerOpen = OtherPickerOpen(s.pickerOpen)
  s.loaded, s.supply = false, nil
  if s.panelVisible and s.enabled and s.focused and not s.inCombat and not s.dialogShown then
    s.loaded, s.supply = ReadResults()
  end
  s.sell = nil
  if s.active and s.active.kind == "sell" then s.sell = ReadSell(s.active, s) end
  return s
end

--- The shown panel's prompt: "hidden", "grey" (buy only) or "ready".
local function PromptOf(s)
  if s.sell then return AHQuantityPicker.SellPromptState(s.sell) end
  return AHQuantityPicker.PromptState(s)
end

---------------------------------------------------------------------------
-- X binding and the poll (out of combat only)
---------------------------------------------------------------------------
--- Hides every prompt footer but `keep`'s.
local function HideFooters(keep)
  if buyRecord and buyRecord ~= keep then ControllerUI.HideFooter(buyRecord.footer) end
  for _, record in ipairs(sellPanels) do
    if record ~= keep then ControllerUI.HideFooter(record.footer) end
  end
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

--- Drops X and hides the prompts, but keeps the poll running (the picker is open, or a sell panel
--  or another caller's picker is being watched).
local function ReleaseX()
  if bound then ClearOverrideBindings(bindingOwner) end
  bound, pressedX = false, false
  HideFooters(nil)
  StartPoll()
end

--- Removes X, hides the prompts and stops the poll.
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  HideFooters(nil)
  pollFrame:SetScript("OnUpdate", nil)
  bound, polling, pressedX = false, false, false
end

local promptItem = { label = nil, enabled = false }
local promptItems = { promptItem }

--- `record`'s prompt footer for "ready" (enabled) or "grey"; the other footers hidden. ControllerUI
--  skips an unchanged redraw from the poll; event-driven updates redraw, so a controller change shows.
local function ShowPrompt(record, promptState, fromPoll)
  HideFooters(record)
  promptItem.label = GlobalText(PROMPT_LABEL_GLOBAL, PROMPT_LABEL_FALLBACK)
  promptItem.enabled = promptState == "ready"
  ControllerUI.SetFooterPrompts(record.footer, promptItems, not fromPoll)
end

--- While the picker is open for the AH: its maximum follows a known supply or sell count (the amount
--  clamps down); an event-driven evaluate re-applies its keys and footer (it polls itself otherwise).
local function KeepPicker(s, fromPoll)
  local picker = Picker()
  if not picker then return end
  if openPanel == buyRecord then
    if s.loaded then pcall(picker.SetMax, s.supply) end
  elseif s.sell then
    pcall(picker.SetMax, s.sell.max)
  end
  if not fromPoll then pcall(picker.Refresh, false) end
end

--- Whether to keep polling with no prompt: a sell panel is the one shown, with the setting on and
--  controller focus (an item, the input, a popup or the count may change without an event).
local function WatchSell(s)
  return s.sell ~= nil and s.enabled == true and s.focused == true
end

--- The only function that binds. Closes the picker (as Cancel) when it may no longer stay open or
--  the ring editor is shown, also in combat. Then, out of combat: picker open for the AH -> X
--  unbound, the prompts hidden, the picker kept up to date; a prompt ready or grey -> X bound and
--  that prompt shown (hidden while the ring editor holds the keys, or while another caller's picker
--  is open); otherwise unbound (still polling while a sell panel is watched).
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
  local promptState = PromptOf(s)
  if promptState ~= "hidden" and not Picker() then promptState = "hidden" end
  if promptState == "hidden" then
    if WatchSell(s) then
      ReleaseX()
    elseif bound or polling then
      Unbind()
    else
      HideFooters(nil)
    end
    return
  end
  -- Another caller's picker: no prompt and no X (Open would refuse), but keep polling so they come
  -- back once it has closed. It's never closed or followed from here.
  if s.otherPickerOpen then
    ReleaseX()
    return
  end
  if EditorShown() then HideFooters(nil) else ShowPrompt(s.active, promptState, fromPoll) end
  BindX(fromPoll)
end

local function OnChange()
  Evaluate()
end

--- The anchor, start value, maximum and (sell) item for an open from the shown panel when its
--  prompt is ready, else nil.
local function OpenArgs(s)
  if PromptOf(s) ~= "ready" or s.otherPickerOpen or EditorShown() then return nil end
  if s.active == buyRecord then
    local _, _, input, box = AHQuantityPicker.Resolve()
    if not box then return nil end
    return box, ReadInput(input), s.supply, nil
  end
  local record = s.active
  return record.box, ReadInput(record.input), s.sell.max, s.sell.item
end

--- X: opens the picker above the shown panel's box when its prompt is ready, at most its maximum.
--  Greyed, hidden or without QuantityPicker: nothing.
local function OnXPressed()
  if status ~= "done" or InCombat() then return end
  local picker = Picker()
  if not picker then return end
  local s = ReadState()
  local anchor, value, max, item = OpenArgs(s)
  if not anchor then return end
  -- Recorded before the open: onOpen runs inside it and re-evaluates against this panel.
  openPanel, openItem = s.active, item
  local ok, opened = pcall(picker.Open, {
    anchor = anchor, value = value, max = max,
    onConfirm = OnPickerConfirm, onOpen = OnPickerOpen, onClose = OnPickerClose,
  })
  if not (ok and opened) and not openForAH then openPanel, openItem = nil, nil end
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
--  (also in combat); out of combat the prompts and X follow at once, in combat
--  PLAYER_REGEN_ENABLED catches up. Safe before setup.
function AHQuantityPicker.SettingsChanged()
  if not AHQuantityPicker.IsEnabled() then ClosePicker() end
  if InCombat() then return end
  Evaluate()
end

--- nil (not tried yet), "done" or "skipped" (the buy part; the sell part is optional, see the header).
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

--- Puts the footer above `area` and its `button`, so their art doesn't cover it.
local function RaiseAbove(footer, area, button)
  local level = LevelOf(footer) or 0
  local areaLevel, buttonLevel = LevelOf(area), LevelOf(button)
  if areaLevel and areaLevel >= level then level = areaLevel + 1 end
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

--- Whether the three allowed buy panel reads exist. Raises when the API table is missing; the caller
--  pcalls.
local function HasAuctionHouseReads()
  return IsFunction(C_AuctionHouse.MakeItemKey) and IsFunction(C_AuctionHouse.HasSearchResults)
    and IsFunction(C_AuctionHouse.GetCommoditySearchResultsQuantity)
end

--- Everything Blizzard-side the buy part needs, checked before anything is created or hooked:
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

--- Returns true when the buy part is set up, false when something Blizzard-side is missing. May
--  raise; the caller treats that as missing too. Frames are created before any hook is installed.
local function SetUp()
  local panel, display, dialog = ResolveSetup()
  if not panel then return false end
  buyPanel, buyDisplay, buyDialog = panel, display, dialog
  bindingOwner = CreateFrame("Frame")
  bindingOwner:EnableMouse(false)
  pollFrame = CreateFrame("Frame")
  NewXButton()
  promptFooter = NewPromptFooter()
  buyRecord = { kind = "buy", frame = panel, footer = promptFooter }
  -- Post-hooks only: each just re-evaluates; the originals run first and untouched.
  panel:HookScript("OnShow", OnChange)
  panel:HookScript("OnHide", OnChange)
  dialog:HookScript("OnShow", OnChange)
  dialog:HookScript("OnHide", OnChange)
  return true
end

--- Whether the sell reads exist: the API's post count, the popup list and reader, and the
--  multisell frame. Raises when the API table is missing; the caller pcalls.
local function HasSellReads()
  return IsFunction(C_AuctionHouse.GetAvailablePostCount) and type(AUCTION_HOUSE_STATIC_POPUPS) == "table"
    and IsFunction(StaticPopup_Visible) and HasMethods(AuctionHouseMultisellProgressFrame, "IsShown")
end

--- `ah`'s sell panel `key` as a record, or nil when it or a piece this file uses is missing: the
--  panel (visibility, item, post-hooks, a readable frame level for its footer), its quantity input
--  (shown, get, set), the input's box (its input-changed callback) and its Post button (a frame, the
--  footer's anchor; only read). May raise.
local function ResolveSellPanel(ah, key)
  local panel = ah[key]
  if not HasMethods(panel, "IsVisible", "GetItem", "HookScript") or not LevelOf(panel) then return nil end
  local input = panel.QuantityInput
  if not HasMethods(input, "IsShown", "GetQuantity", "SetQuantity") then return nil end
  local box = input.InputBox
  if not HasMethods(box, "GetInputChangedCallback") then return nil end
  local button = panel.PostButton
  if not HasMethods(button, "GetFrameLevel", "SetFrameLevel") then return nil end
  return { kind = "sell", frame = panel, input = input, box = box, button = button }
end

--- Sets up one sell panel: its footer (inside the panel, centred below the Post button, raised above
--  the panel and the button), then its post-hooks. Returns the record or nil. May raise.
local function SetUpSellPanel(ah, entry)
  local record = ResolveSellPanel(ah, entry.key)
  if not record then return nil end
  local footer = ControllerUI.NewFooter(entry.footer, record.frame, PROMPT_FOOTER_KEYS)
  footer:ClearAllPoints()
  footer:SetPoint("TOP", record.button, "BOTTOM", FOOTER_X, FOOTER_Y)
  RaiseAbove(footer, record.frame, record.button)
  record.footer = footer
  record.frame:HookScript("OnShow", OnChange)
  record.frame:HookScript("OnHide", OnChange)
  return record
end

--- The sell part, after the buy part: each sell panel on its own, so a broken one leaves the other.
--  May raise (the sell reads); the caller pcalls and the sell part then stays off.
local function SetUpSell()
  local ah = AuctionHouse()
  if not ah or not HasSellReads() then return end
  for _, entry in ipairs(SELL_PANELS) do
    local ok, record = pcall(SetUpSellPanel, ah, entry)
    if ok and record then sellPanels[#sellPanels + 1] = record end
  end
end

local function RegisterListeners()
  ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", OnChange)
  -- Unverified on Forever (COMMODITY_SEARCH_RESULTS_UPDATED is in the export's generated docs and
  -- used by Blizzard's commodities list); an unknown event must not break the rest of the module.
  pcall(ns.RegisterEvent, "COMMODITY_SEARCH_RESULTS_RECEIVED", OnChange)
  pcall(ns.RegisterEvent, "COMMODITY_SEARCH_RESULTS_UPDATED", OnChange)
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnChange)
  -- The bags changed (ContainerDocumentation.lua; unverified on Forever): a sell panel's maximum may
  -- have too. The poll catches it anyway.
  if sellPanels[1] then pcall(ns.RegisterEvent, "BAG_UPDATE_DELAYED", OnChange) end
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
    if promptFooter then ControllerUI.HideFooter(promptFooter) end
    buyPanel, buyDisplay, buyDialog, buyRecord = nil, nil, nil, nil
    return
  end
  status = "done"
  if not pcall(SetUpSell) then sellPanels = {} end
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
-- calls are still allowed in this handler: unbind X (which also hides the prompts) before lockdown
-- starts. If lockdown has already started, X and the prompts stay until PLAYER_REGEN_ENABLED; X then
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
