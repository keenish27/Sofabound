-- The selected entry's tooltip while a flyout is open (spec 023 T6): Blizzard's shared GameTooltip, in
-- its normal place and always in full. RingFlyout.lua calls these functions (its header says when).
-- `root` is the flyout's root frame, and `info` is RingDisplay.EntryInfo's table, or nil. The
-- UberTooltips setting isn't used, and Ring-style rings never show a tooltip.
--
-- Rules for this file (tests/static_spec.lua checks some of them). They apply in combat too:
--  * GameTooltip is shared. This file calls only its public methods (GetOwner, SetText, Show, Hide and
--    the five in ENTRY_CALLS) and GameTooltip_SetDefaultAnchor. It sets no hooks, scripts or fields.
--  * Both globals and every method are looked up when they're called, under pcall. One that's missing
--    or raises counts as failed, with no error or message.
--  * Secrets: each value from a tooltip method or from `info` is checked with issecretvalue before
--    anything else is done with it. Secret IDs are never passed on, and secret names only to SetText.
--    Each secret is stored in the key as the same marker. `info` is shared, so it's never changed.
--
-- The tooltip is ours while its owner is the root. If the owner is secret or can't be read, the
-- tooltip is left alone and never shown.
--  * SelectionChanged with info always shows the new entry, even if its key is the same as before (two
--    slots can hold the same entry) and even if something else has the tooltip.
--  * DataUpdated can come often (with each cooldown or bag event). It rebuilds the tooltip only when
--    the key changes and the tooltip is still ours. So if something else takes or hides the tooltip,
--    it isn't taken back until the selection changes.
--  * No info (nothing selected, or an entry that couldn't be read) and Hidden hide the tooltip only
--    while it's ours. Both always forget the selection and its key.
--
-- What it shows: the entry's method from ENTRY_CALLS, if it returns true. Anything else (including an
-- ID that's missing or secret) shows just the name, after anchoring again: with no data, the method
-- hides the tooltip, which clears its owner. So it anchors again only if the owner can be read and is
-- nil or the root. If the name can't be shown either, it hides the tooltip while it's ours.
--
-- Changes during a call: any tooltip call can run other code (hooks, tooltip callbacks), which can take
-- or hide the tooltip, or call this file again.
--  * Each selection gets its own token, even if the root or entry is the same as before. A close or a
--    newer selection makes a draw's token out of date. After each call, the draw checks its token
--    before making another, and makes no more if it's out of date. The owner is checked too, before
--    each call that isn't a selection's first anchor.
--  * Calls that come in while Settle is working only save what they were told. Settle handles that
--    once the current draw or Hide returns, so draws never overlap. It hides our tooltip if it was left
--    by a closed flyout or by one that isn't selected now, then draws the newest selection or data.
--    This also covers calls from inside our own Hide, and an anchor or Hide that takes effect late.
--  * Settle stops after MAX_ROUNDS, so code that always calls back can't loop without end. It still
--    hides a closed flyout's tooltip. A selection can be left waiting by this limit, by an error, or
--    if it's made during that last hide. Once Settle ends, it counts as handled, so a later update
--    draws it only while the tooltip is ours. Until then, old content can stay up.
-- Limits:
--  * A nil owner doesn't show whether the entry's method or something else hid the tooltip. After a
--    failed method, the name is shown in either case.
--  * If something takes the tooltip during one of our calls, before that call takes effect, the call
--    still acts on the new owner's tooltip. SetText and an entry's method can change its text, Show can
--    show it, and Hide can hide it. An anchor call can take it back, and the draw then goes on. An
--    entry's method with no data can hide it, and the name is then shown as ours.
--  * If a call brings a new selection and then something else takes the tooltip before it returns, the
--    new selection still takes it.
--  * If the owner can't be read, our tooltip can stay up. A later call hides or redraws it once the
--    owner can be read, if it's still ours.
--  * anchoredRoot is saved before the anchor call, so if that call fails, an older root can still own
--    the tooltip and Settle won't hide it. For example, flyout 1's tooltip is up, and flyout 2 is
--    selected. The first owner read fails and later ones work, but the anchor function is missing or
--    raises before SetOwner. Flyout 1's tooltip then stays up, even after both close.
--
-- Where this comes from (Blizzard UI export; read, not copied):
--  * GameTooltip_SetDefaultAnchor: Blizzard_SharedXML/SharedTooltipTemplates.lua:87-114. It calls
--    SetOwner(parent, "ANCHOR_NONE"), then one SetPoint to the HUD tooltip's Edit Mode frame.
--    Blizzard's controller flyout uses it too, with itself as the owner. Owner check:
--    Blizzard_ActionBar/Shared/ActionButton.lua:655.
--  * The entry methods: Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua. The five are listed at
--    :522-604. Each is a secure delegate (:488-519) that returns false if the caller isn't allowed to
--    use the tooltip, and otherwise ProcessInfo's result. That is true when shown, false with no data
--    (which also hides the tooltip, :264-269) or when a callback stopped it (:283-286), and nil on an
--    error (:241-243). Secret arguments: the item, toy and pet getters refuse them from addon code
--    (SecretArguments in TooltipInfoDocumentation.lua).
--  * SetText accepts a secret text from addon code (FrameAPITooltipDocumentation.lua:120-137).
--    Blizzard also calls it with only the text.
--  * Nothing protected is anchored or parented to GameTooltip, a plain child of UIParent
--    (Blizzard_GameTooltip/Mainline/GameTooltip.xml:249), so showing it in combat should be allowed.
--    Showing and hiding it also fire Tooltip.OnShown and OnHidden, which only text narration uses.
--
-- To check in game (the stubs can't show taint or real secrets). Watch for Lua errors, blocked-action
-- messages and leftover tooltips throughout, especially in combat:
--  * AC20, in combat: aiming shows the right tooltip. A second tap, B and opening another ring hide it.
--  * AC21: its place matches Blizzard's flyout. Item, spell, toy, pet and mount tooltips are right, or
--    show just the name.
--  * AC25: afterwards, Blizzard's tooltips, action bars and flyouts, Edit Mode and Escape still work.
--  * Turn on Blizzard's narration with a flyout tooltip open, in and out of combat, and watch for
--    secret-value errors (it can read a name that's secret).
local _, ns = ...

local pcall, xpcall, type = pcall, xpcall, type

local RingDisplay = ns.RingDisplay
local IsSecret = RingDisplay.IsSecret

local RingFlyoutTooltip = {}
ns.RingFlyoutTooltip = RingFlyoutTooltip

-- The current selection, kept even if something else has the tooltip: its token, { root = root }, and
-- its newest info. Both are nil when nothing is selected. A token never changes.
local selected, newestInfo
-- The last token Settle handled. A selection with another token is new and may take the tooltip.
-- When Settle ends, `handled` is always `selected`, so one left waiting can't take the tooltip later. A
-- later update draws it only while the tooltip is ours, and old content can stay up until then.
local handled
-- The key of the last draw's info. NO_KEY until the selection is drawn (the owner may not be readable
-- yet), so the next update draws it if the tooltip is ours.
local drawnKey
-- The root of the last anchor call, saved before the call. Normally it's the only one of our roots that
-- can own the tooltip. If the call failed, an older one still can (see the limits).
local anchoredRoot
-- Whether Settle is working, and whether this file was called since its current round began.
local busy, changed = false, false
local MAX_ROUNDS = 5

---------------------------------------------------------------------------
-- The tooltip
---------------------------------------------------------------------------
-- Raises when the tooltip or the method is missing, so it's always called under pcall.
local function CallTooltip(name, ...)
  return GameTooltip[name](GameTooltip, ...)
end

-- Whether the owner can be read, and the owner (nil when the tooltip has none).
local function ReadOwner()
  local ok, owner = pcall(CallTooltip, "GetOwner")
  if not ok or IsSecret(owner) then
    return false
  end
  return true, owner
end

local function IsOurs(root)
  local readable, owner = ReadOwner()
  return readable and owner == root
end

-- Whether a draw may go on: the tooltip is ours and the token is current. GetOwner can run other code
-- too, so every check of both reads the owner first.
local function Holds(token)
  return IsOurs(token.root) and selected == token
end

local function SetAnchor(root)
  GameTooltip_SetDefaultAnchor(GameTooltip, root)
end

-- Puts the tooltip in its normal place, owned by the token's root. Returns whether that worked and the
-- draw may go on. Nothing is shown unless the tooltip is then ours, because we couldn't hide it later.
local function Anchor(token)
  anchoredRoot = token.root
  return (pcall(SetAnchor, token.root)) and Holds(token)
end

-- Like Anchor, but for a draw that has already tried to show something. It never takes the tooltip
-- from something else.
local function AnchorAgain(token)
  local readable, owner = ReadOwner()
  return readable and (owner == nil or owner == token.root) and selected == token and Anchor(token)
end

---------------------------------------------------------------------------
-- What it shows
---------------------------------------------------------------------------
-- Each kind's tooltip method and its arguments.
local ENTRY_CALLS = {
  item = function(info) return "SetItemByID", info.id end,
  spell = function(info) return "SetSpellByID", info.id, false, true end,
  mount = function(info) return "SetMountBySpellID", info.spellID end,
  toy = function(info) return "SetToyByItemID", info.id end,
  pet = function(info) return "SetCompanionPet", info.guid end,
}

local function CallEntry(name, id, ...)
  if IsSecret(id) or id == nil then
    return false
  end
  local ok, shown = pcall(CallTooltip, name, id, ...)
  return ok and not IsSecret(shown) and shown == true
end

local function ShowEntry(info)
  local build = not IsSecret(info.kind) and ENTRY_CALLS[info.kind]
  return build and CallEntry(build(info)) or false
end

-- A secret counts as text: only SetText can tell.
local function HasText(text)
  return IsSecret(text) or (type(text) == "string" and text ~= "")
end

-- Shows only the name: displayName (with a spell's rank) if there is one, otherwise name.
local function ShowName(token, info)
  local text = info.displayName
  if not HasText(text) then
    text = info.name
  end
  return HasText(text) and AnchorAgain(token) and (pcall(CallTooltip, "SetText", text))
    and Holds(token) and (pcall(CallTooltip, "Show"))
end

-- If the token goes out of date, whatever that leaves is for Settle to handle.
local function Draw(token, info)
  local shown = Anchor(token) and ShowEntry(info) or ShowName(token, info)
  if not shown and Holds(token) then
    pcall(CallTooltip, "Hide")
  end
end

---------------------------------------------------------------------------
-- The key
---------------------------------------------------------------------------
local KEY_PARTS = 6 -- the parts KeyOf returns
local SECRET = {} -- what every secret value becomes in a key
local NO_KEY = { {} } -- matches no other key

local function KeyPart(value)
  if IsSecret(value) then
    return SECRET
  end
  return value
end

-- KEY_PARTS parts, which can be nil.
local function KeyOf(info)
  return {
    KeyPart(info.kind), KeyPart(info.id), KeyPart(info.name), KeyPart(info.displayName),
    KeyPart(info.spellID), KeyPart(info.guid),
  }
end

local function SameKey(a, b)
  for i = 1, KEY_PARTS do
    if a[i] ~= b[i] then
      return false
    end
  end
  return true
end

---------------------------------------------------------------------------
-- Settling (see the header)
---------------------------------------------------------------------------
-- Hides our tooltip if its flyout has closed or isn't the one selected now.
local function HideLeftover()
  if anchoredRoot and IsOurs(anchoredRoot) and not (selected and selected.root == anchoredRoot) then
    pcall(CallTooltip, "Hide")
  end
end

-- Draws a new selection, which may take the tooltip, or new data while the tooltip is ours.
local function DrawNewest()
  local token = selected
  if not token then
    return
  end
  if token ~= handled then
    handled = token
    if not ReadOwner() then
      return
    end
  elseif SameKey(KeyOf(newestInfo), drawnKey) or not IsOurs(token.root) then
    return
  end
  if selected == token then
    drawnKey = KeyOf(newestInfo)
    Draw(token, newestInfo)
  end
end

local function RunRounds()
  for _ = 1, MAX_ROUNDS do
    changed = false
    HideLeftover()
    DrawNewest()
    if not changed then
      return
    end
  end
  HideLeftover()
end

-- Brings the tooltip up to date, or tells the Settle that's already working to go around again. An
-- unexpected error is reported and can't leave `busy` set. Whatever happens, the last step marks the
-- selection as handled: after the final HideLeftover, whose Hide can bring a new one, and outside
-- xpcall, so an error can't skip it.
local function Settle()
  changed = true
  if not busy then
    busy = true
    xpcall(RunRounds, RingDisplay.ReportError)
    handled = selected
    busy = false
  end
end

---------------------------------------------------------------------------
-- What RingFlyout calls
---------------------------------------------------------------------------
local function Close(root)
  if selected and selected.root == root then
    selected, newestInfo, drawnKey = nil, nil, nil
  end
  Settle()
end

--- The selected entry changed. Shows its tooltip, or hides ours when there's no info.
function RingFlyoutTooltip.SelectionChanged(root, info)
  if type(info) ~= "table" then
    Close(root)
    return
  end
  selected, newestInfo, drawnKey = { root = root }, info, NO_KEY
  Settle()
end

--- The selected entry's data was read again. Rebuilds our tooltip only if the key changed, or hides
-- it when there's no info. While the tooltip isn't ours, its key isn't updated.
function RingFlyoutTooltip.DataUpdated(root, info)
  if type(info) ~= "table" then
    Close(root)
  elseif selected and selected.root == root then
    newestInfo = info
    Settle()
  end
end

--- The flyout was hidden, whatever closed it.
function RingFlyoutTooltip.Hidden(root)
  Close(root)
end
