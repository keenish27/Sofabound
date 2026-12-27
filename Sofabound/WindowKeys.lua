-- Controller keys for a Sofabound window: override bindings on a private owner frame, out of combat only.
-- Never Blizzard's binding manager, binding groups or saved bindings. In lockdown bound keys can't be freed and
-- still reach `onInput`, so it must do nothing in combat or while its window is hidden.
local _, ns = ...

local type, ipairs, pairs, next, error = type, ipairs, pairs, next, error
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame

local WindowKeys = {}
ns.WindowKeys = WindowKeys

-- Seconds between checks that a key set still owns its keys while bound.
local POLL_INTERVAL = 0.2
WindowKeys.POLL_INTERVAL = POLL_INTERVAL

-- The keys a window takes, for `bindings`. The ring editor has its own list, with X and Y.
WindowKeys.STANDARD_BINDINGS = {
  { key = "PAD1", input = "A", suffix = "A" },
  { key = "PAD2", input = "B", suffix = "B" },
  { key = "PADLSHOULDER", input = "LB", suffix = "LB" },
  { key = "PADRSHOULDER", input = "RB", suffix = "RB" },
  { key = "PADDUP", input = "UP", suffix = "Up" },
  { key = "PADDDOWN", input = "DOWN", suffix = "Down" },
  { key = "PADDLEFT", input = "LEFT", suffix = "Left" },
  { key = "PADDRIGHT", input = "RIGHT", suffix = "Right" },
}

local sets = {} -- owner frame -> its key set

--- The button a key clicks. `onRelease` inputs act on the release, so a key that closes the window doesn't
-- leave its release to Blizzard, and only if this set got the press (it may have gone to another window).
local function NewKeyButton(owner, name, input, onRelease, pressed, onInput, onTouch)
  local button = CreateFrame("Button", name, owner)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  if onRelease then
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetScript("OnClick", function(_, _, down)
      local began = pressed[input]
      pressed[input] = down and true or nil
      if onTouch then onTouch() end
      if began and not down then onInput(input) end
    end)
  else
    button:RegisterForClicks("AnyDown")
    button:SetScript("OnClick", function() onInput(input) end)
  end
end

--- Whether every key still runs this set's button. Other UI (Blizzard's binding manager on a focus change,
-- TabSwitch, popups) sets the same keys on its own owner while the window stays up, and the last one set
-- wins. Without GetBindingAction, assume yes.
local function OwnsKeys(keys)
  local getAction = GetBindingAction
  if type(getAction) ~= "function" then return true end
  for _, entry in ipairs(keys) do
    if getAction(entry.key, true) ~= entry.action then return false end
  end
  return true
end

--- Makes one independent set of keys (its buttons too, so out of combat). `options`:
--  * owner: a plain child frame of the window, used by this set only (clearing frees everything on it).
--  * prefix: each button's global name is this plus the binding's suffix.
--  * bindings: a list of { key, input, suffix }. Only read.
--  * release: a set of the inputs that act on the key's release, e.g. { B = true }.
--  * onInput(input): runs for each input.
--  * onTouch(): optional. Runs at each press and release of a `release` input, before onInput, also when the press
--    went elsewhere, and when ClearPressed forgets a press.
--  * window: optional, the window registered with WindowFocus.lua. The set never takes keys while it has no focus.
--  * mayTake(): optional. The set never takes keys while it's false.
-- Returns { Bind, Unbind, ClearPressed, IsPressed }, called without self.
function WindowKeys.New(options)
  local owner, onInput, onTouch = options.owner, options.onInput, options.onTouch
  if sets[owner] then error("WindowKeys.New: this owner already has a key set", 2) end

  local set, keys, pressed = {}, {}, {}
  local bound = false         -- the keys are bound on `owner`
  local unbindPending = false -- the window hid in lockdown; free the keys at PLAYER_REGEN_ENABLED
  local release = options.release or {}

  local function MayHold()
    return not InCombatLockdown() and (options.window == nil or ns.WindowFocus.HasFocus(options.window))
      and (options.mayTake == nil or options.mayTake())
  end

  local pollFrame = CreateFrame("Frame", nil, owner)
  pollFrame:EnableMouse(false)
  for i, binding in ipairs(options.bindings) do
    local name = options.prefix .. binding.suffix
    -- `action` is what GetBindingAction gives while this set owns the key; built once so the poll allocates nothing.
    keys[i] = { key = binding.key, name = name, action = "CLICK " .. name .. ":LeftButton" }
    NewKeyButton(owner, name, binding.input, release[binding.input], pressed, onInput, onTouch)
  end

  local function Poll(self, elapsed)
    self.since = self.since + (type(elapsed) == "number" and elapsed or 0)
    if self.since < POLL_INTERVAL then return end
    self.since = 0
    if not bound or not MayHold() or not owner:IsVisible() then return end
    if not OwnsKeys(keys) then set.Bind() end
  end

  --- Takes the keys and starts the poll. Does nothing in lockdown, or while the window has no focus or mayTake
  -- is false.
  function set.Bind()
    if not MayHold() then return end
    ClearOverrideBindings(owner)
    for _, entry in ipairs(keys) do
      SetOverrideBindingClick(owner, true, entry.key, entry.name, "LeftButton")
    end
    if not bound or unbindPending then -- a pending unbind stopped the poll
      pollFrame.since = 0
      pollFrame:SetScript("OnUpdate", Poll)
    end
    bound = true
    unbindPending = false
  end

  --- Stops the poll and frees the keys, in lockdown at PLAYER_REGEN_ENABLED instead.
  function set.Unbind()
    pollFrame:SetScript("OnUpdate", nil)
    if InCombatLockdown() then
      unbindPending = bound
      return
    end
    ClearOverrideBindings(owner)
    bound = false
    unbindPending = false
  end

  --- Forgets every press, so its release does nothing. Call when the window shows and hides.
  function set.ClearPressed()
    local any = next(pressed) ~= nil
    for input in pairs(pressed) do pressed[input] = nil end
    if any and onTouch then onTouch() end
  end

  --- Whether a `release` input's press arrived and its release hasn't. A lost release leaves this true.
  function set.IsPressed(input) return pressed[input] == true end

  function set.FreePending()
    if unbindPending and not InCombatLockdown() and not owner:IsVisible() then set.Unbind() end
  end

  sets[owner] = set
  return set
end

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  for _, set in pairs(sets) do set.FreePending() end
end)
