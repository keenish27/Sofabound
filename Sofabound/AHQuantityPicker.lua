-- Auction House quantity picker (spec 020 Part B). This task (T1) holds only the part the in-game
-- spike tests: finding Blizzard's commodity buy panel and setting its quantity. The picker frame,
-- bindings and footer come in later tasks.
--
-- Rules for this file (the purchase must stay untainted as far as possible):
--  * Never opens, calls, hooks or writes Blizzard's stack split frame. The picker will be
--    Sofabound's own frame.
--  * No purchase calls of any kind: buying happens only through Blizzard's own Buy button and Buy
--    dialog (spec 006). No Auction House API function is called in this task.
--  * One known write into a Blizzard panel: ApplyQuantity sets the buy panel's quantity box and
--    then runs the box's own input-changed callback, out of combat only. Nothing is assigned on
--    Blizzard frames, and the AH frame's callback registry is never called directly.
--  * Bindings (later tasks) use a private owner frame, separate from TabSwitch's, AHBuyConfirm's
--    and the ring editor's.
--
-- How the quantity is applied (spec 020 T1, "Candidate A"). In Blizzard's code
-- (Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseSharedTemplates.lua, the quantity box's
-- OnTextChanged), typing runs the box's input-changed callback only for user input. The buy display
-- set that callback (Blizzard_AuctionHouseCommoditiesBuyFrame.lua, OnLoad) to announce the box's
-- quantity on the AH frame, which updates both the display (price, total, Buy button, capped at the
-- supply) and the commodities list selection. So ApplyQuantity does what typing does:
-- QuantityInput:SetQuantity(n), then the callback from InputBox:GetInputChangedCallback().
-- Rejected "Candidate B" (BuyDisplay:SetQuantitySelected(n)) updates the display only, not the list,
-- so it isn't "exactly as typed". Whether either taints the buy path is what the AC1 spike checks.
--
-- TEMPORARY: `/sofa ahqty <n>` (spec 020 spike) calls ApplyQuantity from chat. Removed in T7.
--
-- Settings: SofaboundDB.ahQuantityPicker = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced.
local _, ns = ...

local floor, pcall, tonumber, tostring, type = math.floor, pcall, tonumber, tostring, type
local InCombatLockdown = InCombatLockdown

local AHQuantityPicker = {}
ns.AHQuantityPicker = AHQuantityPicker

ns.DB_DEFAULTS.ahQuantityPicker = { enabled = true }

local AH_FRAME_NAME = "AuctionHouseFrame"
-- The quantity box takes at most 8 digits (its template's letters="8").
local MAX_QUANTITY = 99999999

local combat = false -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED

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

--- What the quantity box shows now, or nil when it can't be read.
local function ReadQuantity()
  local _, _, input = AHQuantityPicker.Resolve()
  if not input then return nil end
  local ok, quantity = pcall(input.GetQuantity, input)
  if ok and not IsSecret(quantity) and type(quantity) == "number" then return quantity end
  return nil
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
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() combat = true end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() combat = false end)
