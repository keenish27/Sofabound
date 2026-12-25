-- The "A Use, B Close" line on an open ring or flyout in Press A mode (spec 043): one plain, mouse-free
-- footer per display, a child of it and anchored only to its art.
--  * Text and icons are drawn out of combat only. In combat only visibility and the flyout hint's side change.
--  * Nothing here raises: this runs from the displays' OnShow, inside the secure snippet's show.
local _, ns = ...

local type, pcall, xpcall = type, pcall, xpcall
local InCombatLockdown, geterrorhandler = InCombatLockdown, geterrorhandler
local _G = _G

local RingHint = {}
ns.RingHint = RingHint

local KEYS = { { bindingKey = "PAD1", fallbackText = "A" }, { bindingKey = "PAD2", fallbackText = "B" } }
local RING_GAP, FLYOUT_GAP = 6, 4
local HEIGHT = 44 -- ControllerUI's footer height
RingHint.FLYOUT_ROOM = FLYOUT_GAP + HEIGHT -- what the flyout's hint needs above the flyout

ns.DB_DEFAULTS.ringFlyoutHints = true

ns.OnBeforeMerge(function(db)
  if type(db.ringFlyoutHints) ~= "boolean" then db.ringFlyoutHints = nil end
end)

--- Called by SettingsData.lua. The setting is read at each opening, so there's nothing to apply.
function RingHint.SettingsChanged() end

local function ReportError(err)
  return geterrorhandler()(err)
end

local function Draw(hint)
  local Text = ns.RingBarLayout.Text
  local close = Text(_G, "FRAME_ACTION_CLOSE", Text(_G, "CLOSE", "Close"))
  ns.ControllerUI.SetFooterPrompts(hint, {
    { label = Text(_G, "CONTEXT_ACTION_LABEL_USE", "Use"), enabled = true },
    { label = close, enabled = true },
  }, true)
end

-- `anchor(hint)` places it. Built hidden, and nil after an error, which is reported.
local function Attach(parent, anchor)
  if not ns.ControllerUI then return nil end
  local hint
  local ok = xpcall(function()
    hint = ns.ControllerUI.NewFooter(nil, parent, KEYS)
    anchor(hint)
    Draw(hint)
    hint:Hide()
  end, ReportError)
  if ok then return hint end
  if hint then pcall(hint.Hide, hint) end
  return nil
end

-- Moves the flyout's hint only when its side changes.
local function SetSide(hint, root, above)
  if hint.above == above then return end
  hint.above = nil -- if a call below raises, the next opening tries again
  hint:ClearAllPoints()
  if above then
    hint:SetPoint("BOTTOM", root, "TOP", 0, FLYOUT_GAP)
  else
    hint:SetPoint("TOP", root, "BOTTOM", 0, -FLYOUT_GAP)
  end
  hint.above = above
end

--- Builds the Ring display's hint, below the art. Without art the background is smaller than the
--  labels, so it goes as far below the center as the title is above it.
function RingHint.AttachRing(display)
  return Attach(display.overlay, function(hint)
    if display.usesArt then
      hint:SetPoint("TOP", display.background, "BOTTOM", 0, -RING_GAP)
    else
      hint:SetPoint("TOP", display.overlay, "CENTER", 0, -ns.RingDisplay.TitleHeight())
    end
  end)
end

--- Builds the flyout's hint, above it.
function RingHint.AttachFlyout(root)
  return Attach(root, function(hint) SetSide(hint, root, true) end)
end

local function FlyoutHintsOn()
  local db = ns.db
  return not (type(db) == "table" and db.ringFlyoutHints == false)
end

-- Drawn even when it isn't wanted, because the next opening could be in combat. Drawing also shows it,
-- so the visibility comes last.
local function Update(hint, wanted)
  if not InCombatLockdown() then Draw(hint) end
  hint:SetShown(wanted)
end

-- Runs `show(hint, ...)`. After an error, which is reported, the hint stays hidden for this opening.
local function Protected(show, hint, ...)
  if not hint then return end
  if not xpcall(show, ReportError, hint, ...) then pcall(hint.Hide, hint) end
end

local function ShowRing(hint)
  Update(hint, ns.Ring.IsPressOpen())
end

local function ShowFlyout(hint, root, above)
  SetSide(hint, root, above)
  Update(hint, ns.Ring.IsPressOpen() and FlyoutHintsOn())
end

--- For the Ring display's OnShow: shows its hint, or hides it in a Flick session. Safe in combat.
function RingHint.ShowRing(display)
  Protected(ShowRing, display.hint)
end

--- For the flyout's OnShow: the same, also by the setting, on the side given. Safe in combat.
function RingHint.ShowFlyout(flyout, above)
  Protected(ShowFlyout, flyout.hint, flyout.root, above)
end
