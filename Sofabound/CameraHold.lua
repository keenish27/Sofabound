-- The camera hold (spec 023, AC28): one shared, unnamed, unprotected frame. While it's on (shown, with
-- stick input enabled) the right stick doesn't turn the camera, but the left stick still moves the
-- character. Ring.lua decides when it's on. This file makes it and turns it on and off.
--
-- Why it uses a Blizzard template (in-game tests, 2026-11-30):
--  * On plain frames, out of combat: stick input with no handler blocked nothing, and any handler
--    set by an addon blocked both sticks, whatever it returned. A protected ring frame with no
--    handler still needs its in-game check (AC29).
--  * A frame from the Blizzard template named in CameraHold.xml, with its own stick handler, blocked
--    only the camera, in and out of combat. That test ran Blizzard's OnLoad. Ours doesn't (below),
--    which hasn't been tested in game yet.
--
-- Rules:
--  * The stick handler must stay Blizzard's. Never set, hook, wrap or replace it or the method it runs,
--    here or in the XML, and never call the template's methods. If anything fails, there's no camera
--    hold: never fall back to an addon stick handler. GetScript isn't used, because the export doesn't
--    show that reading the script is safe. A plain frame with no handler blocked nothing out of combat.
--    This frame hasn't been tested that way.
--  * CameraHold.xml replaces Blizzard's OnLoad, which would add the frame to a shared list for input
--    device changes. IsUsable refuses the frame if that OnLoad ran anyway. By then the frame would
--    already be on the list, so a camera that isn't held in game may mean the OnLoad wasn't replaced.
--  * The handler passes "Left" and "Movement" before it reads the frame. For any other stick it returns
--    nothing, also inside its own dead zone. `cooldownInfo` never ends, so it stops before its
--    selection code, which needs fields that only OnLoad and its other features set. The method it
--    would call on release doesn't exist here, but the flag for that is only set in the selection code.
--  * The template also has a gamepad button handler. UI.xsd says scripts turn on their input by default,
--    so button and stick input are turned off as soon as the frame exists. Button input stays off.
--  * The frame has no parent, so hiding the UI doesn't hide it, and no anchors, as in the in-game test.
--    The mouse is off and its art and children are hidden. With the children hidden, the cancel button's
--    OnHide doesn't run when the frame hides. Only the hidden cooldown's OnLoad runs, once. It changes
--    two fields on the cooldown.
--  * The frame is made from Lua, as in the in-game test: that can be checked, wait until after combat
--    and fail with no error. Loading CameraHold.xml makes no frame, so a login in combat is safe.
--  * In combat this only calls Show, Hide and EnableGamePadStick on this unprotected frame.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local math_huge = math.huge
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local _G = _G

local CameraHold = {}
ns.CameraHold = CameraHold

local TEMPLATE = "SofaboundCameraHoldTemplate"

local frame        -- the camera hold frame, only once it's fully set up
local tried = false

-- True when the client says our template, or the one it inherits, doesn't exist. This avoids making a
-- frame from a missing template, which could log a warning. If it can't tell, returns false: Create's
-- own checks still apply.
local function IsTemplateMissing()
  local util = C_XMLUtil
  if type(util) ~= "table" or type(util.GetTemplateInfo) ~= "function" then
    return false
  end
  local ok, info = pcall(util.GetTemplateInfo, TEMPLATE)
  if not ok then
    return false
  end
  if type(info) ~= "table" then
    return true
  end
  local parent = info.inherits
  if type(parent) ~= "string" or not parent:find("^[%w_]+$") then
    return false
  end
  ok, info = pcall(util.GetTemplateInfo, parent)
  return ok and type(info) ~= "table"
end

-- Turns a frame off. Each call has its own pcall, so one failing doesn't stop the other.
local function SwitchOff(target)
  pcall(function() target:EnableGamePadStick(false) end)
  pcall(function() target:Hide() end)
end

local function HideAll(...)
  for _, part in ipairs({ ... }) do
    part:Hide()
  end
end

-- True when Blizzard's OnLoad didn't run, the frame is unprotected, and everything its stick handler
-- uses is there. Only reads.
local function IsUsable(made)
  local cancel, pointer = made.CancelButton, made.Pointer
  return made.wedgeAngleOffsetInitial == nil -- the first field Blizzard's OnLoad sets
    and not made:IsProtected()
    and type(made.IsOnCooldown) == "function"
    and type(cancel) == "table" and type(cancel.SetSelected) == "function"
    and type(cancel.SelectedTexture) == "table"
    and type(pointer) == "table" and type(pointer.Hide) == "function"
    and type(_G.Square) == "function"
end

-- Sets up a new frame with its input off. Returns whether it can be used.
local function Setup(made, onUpdate)
  made:EnableGamePadButton(false)
  made:EnableGamePadStick(false)
  made:Hide()
  made:EnableMouse(false)
  if not IsUsable(made) then
    return false
  end
  HideAll(made:GetRegions())
  HideAll(made:GetChildren())
  made.cooldownInfo = { endTimeMs = math_huge }
  made:SetScript("OnUpdate", onUpdate)
  return true
end

--- Makes the frame, turned off. `onUpdate` runs each frame while it's on, and must turn it off when it's
-- no longer needed. Out of combat only, and tried once: after a failure there's no camera hold until the
-- next reload. Never raises. Returns whether the frame exists.
function CameraHold.Create(onUpdate)
  if tried or InCombatLockdown() then
    return frame ~= nil
  end
  tried = true
  if IsTemplateMissing() then
    return false
  end
  local ok, made = pcall(CreateFrame, "Frame", nil, nil, TEMPLATE)
  if not ok or type(made) ~= "table" then
    return false
  end
  local done, usable = pcall(Setup, made, onUpdate)
  if not (done and usable) then
    SwitchOff(made)
    return false
  end
  frame = made
  return true
end

local function SwitchOn()
  frame:Show()
  frame:EnableGamePadStick(true)
end

--- Holds the camera (does nothing if it's already held, or with no frame). Safe in combat, never raises.
-- Returns whether the camera is held.
function CameraHold.TurnOn()
  if not frame then
    return false
  end
  if not pcall(SwitchOn) then
    SwitchOff(frame)
    return false
  end
  return true
end

--- Lets the camera move again. Safe in combat, never raises.
function CameraHold.TurnOff()
  if frame then
    SwitchOff(frame)
  end
end

--- True while the camera is held.
function CameraHold.IsOn()
  return frame ~= nil and frame:IsShown() and true or false
end

--- The frame, or nil (read only; for tests).
function CameraHold.GetFrame()
  return frame
end
