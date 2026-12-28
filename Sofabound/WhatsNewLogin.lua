-- Opens the What's New window by itself, once after an update (spec 041), and saves which notes were seen.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown
-- UIParent, SplashFrame, StaticPopup_IsAnyDialogShown and C_Timer are read at call time.

local WhatsNew, WhatsNewNotes = ns.WhatsNew, ns.WhatsNewNotes

local FIRST_TRY = 2 -- seconds after entering the world, or after the login's loading screen if that ends later
local RETRY = 0.5

ns.DB_DEFAULTS.whatsNew = { enabled = true } -- no `seen`: a missing one means the player updated

local updated = false  -- there was saved data, so this isn't a first install
local inCombat = false -- set before lockdown starts
local waiting          -- the current wait's own table, or nil. An older wait's timer sees that it isn't its own.
local loading = false   -- a loading screen is up
local entered = false   -- the login or reload has entered the world
local loginDone = false -- the login's own loading screen is over

---------------------------------------------------------------------------
-- Which notes were seen
---------------------------------------------------------------------------
local function IsUnseen() return WhatsNewNotes.IsUnseen(ns.db.whatsNew.seen) end

--- Never replaces a newer version, from before the player went back to an older release.
local function MarkSeen()
  if IsUnseen() then ns.db.whatsNew.seen = WhatsNewNotes.NOTES.version end
end

---------------------------------------------------------------------------
-- Waiting for a good moment
---------------------------------------------------------------------------
-- Blizzard's frames, only read. One that's missing or raises blocks nothing.
local BLIZZARD_CHECKS = {
  function() return type(UIParent) == "table" and not UIParent:IsVisible() end, -- a cinematic, a movie or Alt-Z
  function() return type(StaticPopup_IsAnyDialogShown) == "function" and StaticPopup_IsAnyDialogShown() end,
  function() return type(SplashFrame) == "table" and SplashFrame:IsShown() end,
}

local function BlizzardBlocks()
  for _, check in ipairs(BLIZZARD_CHECKS) do
    local ok, blocks = pcall(check)
    if ok and blocks then return true end
  end
  return ns.WindowFocus.HasPopup() -- taking the focus from a pop-up can dismiss it
end

local function CanOpen()
  if loading or inCombat or WhatsNew.Refusal() or BlizzardBlocks() then return false end
  if ns.Ring.IsSessionOpen() then return false end -- opening would close the ring
  return not ns.OwnWindows.AnyShown()
end

--- Opens the window after `seconds`, or as soon after that as it can.
local function Wait(seconds)
  local mine = {}
  waiting = mine
  local function Try()
    if waiting ~= mine then return end
    if not CanOpen() then return C_Timer.After(RETRY, Try) end
    waiting = nil
    WhatsNew.Open(true)
  end
  C_Timer.After(seconds, Try)
end

--- WhatsNew.lua calls it once for each close. `reason` is "combat", "loading" or nil, `byItself` how it had opened.
function WhatsNew.OnClosed(reason, byItself)
  if reason == nil then
    MarkSeen()
    waiting = nil
  elseif reason == "combat" and byItself and ns.db.whatsNew.enabled then -- its checkbox can turn it off
    Wait(RETRY)
  end
end

--- Turned off, the notes count as seen, so turning it on again doesn't bring them up.
function WhatsNew.SettingsChanged()
  if ns.db.whatsNew.enabled then return end
  MarkSeen()
  waiting = nil
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.OnBeforeMerge(function() updated = true end)
ns.OnInitialize(function()
  if not updated then MarkSeen() end
  WhatsNew.SettingsChanged()
end)

ns.RegisterEvent("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReloadingUi)
  waiting, loading = nil, false -- zoning never opens it
  if isInitialLogin or isReloadingUi then entered = true else loginDone = true end
  if (isInitialLogin or isReloadingUi) and ns.db.whatsNew.enabled and IsUnseen() then Wait(FIRST_TRY) end
end)
-- Whether these come at login, and on which side of PLAYER_ENTERING_WORLD, is unverified, so the login's own start only
-- holds the wait back. A later one ends it. Under pcall: an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "LOADING_SCREEN_ENABLED", function()
  loading = true
  if loginDone then waiting = nil end
end)
pcall(ns.RegisterEvent, "LOADING_SCREEN_DISABLED", function()
  local loginEnds = entered and not loginDone
  loading, loginDone = false, true
  if not loginEnds then return end
  if waiting then Wait(FIRST_TRY) else WhatsNew.RestartGuard() end
end)

ns.OnCombatStart(function() inCombat = true end)
ns.OnCombatEnd(function()
  if not InCombatLockdown() then inCombat = false end
end)
