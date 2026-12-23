-- The minimap button: the ring editor (spec 037) and Settings (spec 038).
-- It's our own unprotected child of Minimap, so it can be moved and hidden in combat. Minimap itself is only
-- read: calling a setter on it or hooking it could taint Blizzard's minimap.
local _, ns = ...

local CreateFrame, GetCursorPosition = CreateFrame, GetCursorPosition
local type = type
local atan2, cos, deg, fmod, huge, rad, sin = math.atan2, math.cos, math.deg, math.fmod, math.huge, math.rad, math.sin

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local DEFAULT_ANGLE = 155 -- degrees: 0 is right, counter-clockwise
ns.DB_DEFAULTS.minimapButton = { enabled = true, angle = DEFAULT_ANGLE }

local SIZE, LEVEL = 31, 8
local EDGE_GAP = 5 -- from the minimap's edge to the button's centre
local BACKGROUND = 136467 -- Interface\Minimap\UI-Minimap-Background
local BORDER = 136430 -- Interface\Minimap\MiniMap-TrackingBorder
local HIGHLIGHT = 136477 -- Interface\Minimap\UI-Minimap-ZoomButton-Highlight
local ICON = "Interface\\AddOns\\Sofabound\\Media\\Icon"
local TOOLTIP = "Sofabound\nClick to open the ring editor.\nRight-click to open settings.\nDrag to move this button."

local button -- nil without a usable Minimap

---------------------------------------------------------------------------
-- Angles (pure)
---------------------------------------------------------------------------
--- A saved angle as degrees in 0-360; the default for anything that isn't a finite number.
function MinimapButton.CleanAngle(angle)
  if type(angle) ~= "number" or angle ~= angle or angle == huge or angle == -huge then return DEFAULT_ANGLE end
  angle = fmod(angle, 360)
  return angle < 0 and angle + 360 or angle
end

--- The x, y offset from the centre at `angle` degrees and `radius`.
function MinimapButton.AngleToOffset(angle, radius)
  return cos(rad(angle)) * radius, sin(rad(angle)) * radius
end

--- The angle of an offset in degrees, or nil at the centre, which has no direction.
function MinimapButton.OffsetToAngle(x, y)
  if x == 0 and y == 0 then return nil end
  return MinimapButton.CleanAngle(deg(atan2(y, x)))
end

---------------------------------------------------------------------------
-- Looks and position
---------------------------------------------------------------------------
local function Place()
  local x, y = MinimapButton.AngleToOffset(MinimapButton.CleanAngle(ns.db.minimapButton.angle),
    Minimap:GetWidth() / 2 + EDGE_GAP)
  button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- The icon sits 1 px above the centre, and moves 1 px right and down while pressed.
local function SetPressed(pressed)
  button.icon:SetPoint("CENTER", button, "CENTER", pressed and 1 or 0, pressed and 0 or 1)
end

local function AddTexture(layer, texture, size, point)
  local region = button:CreateTexture(nil, layer)
  region:SetTexture(texture)
  region:SetSize(size, size)
  if point then region:SetPoint(point, button, point, 0, 0) end
  return region
end

---------------------------------------------------------------------------
-- Scripts
---------------------------------------------------------------------------
local function IsDragging() return button:GetScript("OnUpdate") ~= nil end

local function FollowCursor()
  local centerX, centerY = Minimap:GetCenter()
  if not centerX then return end
  local scale = Minimap:GetEffectiveScale()
  local x, y = GetCursorPosition()
  local angle = MinimapButton.OffsetToAngle(x / scale - centerX, y / scale - centerY)
  if not angle then return end
  ns.db.minimapButton.angle = angle
  Place()
end

-- Red text; chat without RingBarActions.
local function ShowRefusal(why)
  local actions = ns.RingBarActions
  if actions then actions.ShowError(why) else ns.Print(why) end
end

local function ToggleEditor()
  local editor = ns.RingEditor
  if editor.IsShown() then
    editor.Close()
    return
  end
  local why = editor.Refusal() -- first, because Open prints its refusal to chat
  if why then ShowRefusal(why) else editor.Open() end
end

local function ToggleSettings()
  local window = ns.SettingsWindow
  local why = not window.IsShown() and window.Refusal()
  if why then ShowRefusal(why) else window.Toggle() end
end

local function OnClick(_, mouseButton)
  if mouseButton == "LeftButton" then
    ToggleEditor()
  elseif mouseButton == "RightButton" then
    ToggleSettings()
  end
end

--- Blizzard's addon menu on the minimap calls this by the name in the TOC. A controller's A may pass no button.
-- The menu still has window focus during the call, so the window opens a frame later, once it has closed.
function Sofabound_OnAddonCompartmentClick(_, mouseButton)
  C_Timer.After(0, mouseButton == "RightButton" and ToggleSettings or ToggleEditor)
end

-- The pointer can cross the button during a drag.
local function OnEnter(self)
  if IsDragging() then return end
  ns.RingEditorTooltip.ShowText(self, "TOPRIGHT", "BOTTOMLEFT", 0, 0, TOOLTIP)
end

local function OnLeave(self) ns.RingEditorTooltip.Hide(self) end

local function IsClickButton(mouseButton) return mouseButton == "LeftButton" or mouseButton == "RightButton" end

local function OnMouseDown(_, mouseButton)
  if IsClickButton(mouseButton) then SetPressed(true) end
end

-- During a drag, only its end clears the pressed look: the right button can be released first.
local function OnMouseUp(_, mouseButton)
  if IsClickButton(mouseButton) and not IsDragging() then SetPressed(false) end
end

local function OnDragStart(self)
  ns.RingEditorTooltip.Hide(self)
  self:LockHighlight()
  SetPressed(true)
  self:SetScript("OnUpdate", FollowCursor)
end

local function OnDragStop(self)
  self:SetScript("OnUpdate", nil)
  SetPressed(false)
  self:UnlockHighlight()
end

local function OnHide(self)
  OnDragStop(self)
  ns.RingEditorTooltip.Hide(self)
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
--- Called after the setting changed (the value is already saved), in combat too.
function MinimapButton.SettingsChanged()
  if button then button:SetShown(ns.db.minimapButton.enabled) end
end

--- Test helper: the button, or nil without a usable Minimap.
function MinimapButton.GetButton() return button end

local function Create()
  button = CreateFrame("Button", nil, Minimap)
  button:SetSize(SIZE, SIZE)
  button:SetFrameStrata("MEDIUM")
  button:SetFixedFrameStrata(true)
  button:SetFrameLevel(LEVEL)
  button:SetFixedFrameLevel(true)
  button:EnableMouse(true)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture(HIGHLIGHT)
  AddTexture("BACKGROUND", BACKGROUND, 24, "CENTER")
  button.icon = AddTexture("ARTWORK", ICON, 18)
  AddTexture("OVERLAY", BORDER, 50, "TOPLEFT")
  SetPressed(false)
  Place()
  button:SetScript("OnClick", OnClick)
  button:SetScript("OnEnter", OnEnter)
  button:SetScript("OnLeave", OnLeave)
  button:SetScript("OnMouseDown", OnMouseDown)
  button:SetScript("OnMouseUp", OnMouseUp)
  button:SetScript("OnDragStart", OnDragStart)
  button:SetScript("OnDragStop", OnDragStop)
  button:SetScript("OnHide", OnHide)
end

ns.OnInitialize(function()
  local map = Minimap
  if type(map) ~= "table" or type(map.GetWidth) ~= "function" then return end
  Create()
  MinimapButton.SettingsChanged()
end)
