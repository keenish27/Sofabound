-- Reads which storage slot Blizzard's gamepad bar shows for a button, the bar page, and whether the
-- Shortcuts bar is the active one (spec 033).
-- Read only: the four methods named below are the only ones called, each under pcall. No Blizzard
-- frame is kept or leaves this file, only plain numbers and booleans (tests/static_spec.lua checks this).
local _, ns = ...

local type, pcall = type, pcall

local RingBarReader = {}
ns.RingBarReader = RingBarReader

local BUTTONS = 8

local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end

local function ReadKey(owner, key) return owner[key] end

-- A field of `owner`, or nil when it can't be read or is secret.
local function Field(owner, key)
  if IsSecret(owner) or type(owner) ~= "table" then return nil end
  local ok, value = pcall(ReadKey, owner, key)
  if not ok or IsSecret(value) then return nil end
  return value
end

-- What the method answers, or nil when it's missing, raises or the answer is secret.
local function Call(owner, key, arg)
  local method = Field(owner, key)
  if type(method) ~= "function" then return nil end
  local ok, value = pcall(method, owner, arg)
  if not ok or IsSecret(value) then return nil end
  return value
end

local function Number(value)
  if type(value) ~= "number" then return nil end
  return value
end

--- The storage slot of button `index` (1-8: D-pad left, up, right, down, then X, Y, B, A) on the bar
--  that's active now. 0 is a locked button. nil when it can't be read.
function RingBarReader.ActiveSlot(index)
  if type(index) ~= "number" or index < 1 or index > BUTTONS or index % 1 ~= 0 then return nil end
  local unit = Field(GamepadMainActionBarFrame, "PageUnit")
  local bar = Call(unit, "GetActiveBar")
  local button = Call(bar, "GetActionButtonByIndex", index)
  return Number(Call(button, "GetID"))
end

--- The page the bar shows (4 is Blizzard's special page), or nil when it can't be read.
function RingBarReader.Page()
  local unit = Field(GamepadMainActionBarFrame, "PageUnit")
  return Number(Call(unit, "GetCurrentPage"))
end

--- True while Blizzard's Shortcuts bar (LB+RB) is the active bar. False when that can't be read.
function RingBarReader.IsShortcutsActive()
  local unit = Field(GamepadMainActionBarFrame, "PageUnit")
  local bar = Field(unit, "ShortcutsActionBar")
  return type(bar) == "table" and Call(unit, "GetActiveBar") == bar
end
