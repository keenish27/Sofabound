-- The ring editor's and the Settings window's only use of Blizzard's shared GameTooltip. RingFlyoutTooltip.lua's
-- header has the background. The rules here (tests/static_spec.lua checks them):
--  * Only the tooltip's public methods, each looked up when it's called, under pcall. One that's
--    missing or raises means no tooltip. No hooks, scripts or fields.
--  * A secret text, kind or ID is never passed on. A tooltip that isn't `owner`'s is never shown or hidden.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type

local IsSecret = ns.RingDisplay.IsSecret

local RingEditorTooltip = {}
ns.RingEditorTooltip = RingEditorTooltip

-- Each kind's method. It shows the tooltip itself and returns true.
local ACTION_METHODS = { spell = "SetSpellByID", item = "SetItemByID" }
-- An action's tooltip: its TOPLEFT at the owner's TOPRIGHT (Blizzard's ActionBarEditFrame.lua:183-187).
local ACTION_X, ACTION_Y = 5, -15

-- Raises when the tooltip or the method is missing, so it's always called under pcall.
local function CallTooltip(name, ...)
  return GameTooltip[name](GameTooltip, ...)
end

local function IsOurs(owner)
  local ok, current = pcall(CallTooltip, "GetOwner")
  return ok and not IsSecret(current) and current ~= nil and current == owner
end

-- Takes the tooltip and places it. Other addons' hooks can take or hide it during a call, so the owner
-- is read again before anything is shown.
local function Anchor(owner, point, relativeTo, relativePoint, x, y)
  return pcall(CallTooltip, "SetOwner", owner, "ANCHOR_NONE") and pcall(CallTooltip, "ClearAllPoints")
    and pcall(CallTooltip, "SetPoint", point, relativeTo, relativePoint, x, y) and IsOurs(owner)
end

local function ShowMethod(method, id)
  local ok, shown = pcall(CallTooltip, method, id)
  return ok and not IsSecret(shown) and shown == true
end

--- Hides the tooltip, only while `owner` has it.
function RingEditorTooltip.Hide(owner)
  if IsOurs(owner) then pcall(CallTooltip, "Hide") end
end

--- Shows `text`, with the tooltip's `point` at the owner's `relativePoint`. Returns whether it shows. If
--  it can't, the owner's old tooltip is hidden.
function RingEditorTooltip.ShowText(owner, point, relativePoint, x, y, text)
  local shown = not IsSecret(text) and type(text) == "string" and text ~= ""
    and Anchor(owner, point, owner, relativePoint, x, y) and pcall(CallTooltip, "SetText", text) and IsOurs(owner)
    and pcall(CallTooltip, "Show")
  if not shown then RingEditorTooltip.Hide(owner) end
  return shown
end

local function GetRGB(color) return color.GetRGB(color) end

local function Gold()
  local ok, r, g, b = pcall(GetRGB, NORMAL_FONT_COLOR)
  if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
  return 1, 0.82, 0
end

local function AddGoldLines(lines)
  local r, g, b = Gold()
  for _, line in ipairs(lines) do
    if IsSecret(line) or not pcall(CallTooltip, "AddLine", line, r, g, b, true) then return false end
  end
  return true
end

--- Shows `title` in white, then each of `lines` in gold, wrapped, with the tooltip's TOPLEFT at `relativeTo`'s
--  TOPRIGHT. Returns whether it shows. If it can't, the owner's old tooltip is hidden.
function RingEditorTooltip.ShowDescription(owner, relativeTo, x, y, title, lines)
  local shown = not IsSecret(title) and type(title) == "string" and title ~= ""
    and Anchor(owner, "TOPLEFT", relativeTo, "TOPRIGHT", x, y) and pcall(CallTooltip, "SetText", title, 1, 1, 1)
    and IsOurs(owner) and AddGoldLines(lines) and IsOurs(owner) and pcall(CallTooltip, "Show")
  if not shown then RingEditorTooltip.Hide(owner) end
  return shown
end

--- Shows a "spell" or "item" by its ID, to the right of the owner. Returns whether it shows. If it
--  can't (any other kind too), the owner's old tooltip is hidden.
function RingEditorTooltip.ShowAction(owner, kind, id)
  local method = not IsSecret(kind) and kind ~= nil and ACTION_METHODS[kind]
  local shown = method and not IsSecret(id) and type(id) == "number"
    and Anchor(owner, "TOPLEFT", owner, "TOPRIGHT", ACTION_X, ACTION_Y) and ShowMethod(method, id) or false
  if not shown then RingEditorTooltip.Hide(owner) end
  return shown
end
