-- The flyout display of a ring (spec 023): icons only, close together around a center icon, in the
-- look of Blizzard's controller flyout. RingDisplay.lua builds it for every ring, whatever its
-- style, and chooses which display is in use. Aiming and using don't change: the stick picks one
-- of 8 fixed slots, and the secure snippets alone decide what a flick or A uses.
--
-- Rules for this file (combat and taint; tests/static_spec.lua checks some of them):
--  * Every frame is a plain, unprotected, unnamed child of the ring's protected frame, with the
--    mouse off and no click scripts. The root is anchored to UIParent, and only its own children
--    are anchored or parented to it. Nothing here touches the ring frame after creating the root.
--  * In combat only Place moves the root: ClearAllPoints, then one SetPoint to UIParent using numbers.
--    The root's parent, level, strata and scale never change, and its children move with it. The only
--    child moved by itself is the button hint, by RingHint.lua, when it changes sides (spec 043).
--  * Attach creates every frame, texture, mask, font string and cooldown, out of combat. Layout
--    (called only by RingDisplay.Layout) also runs out of combat only. SetShape, Update,
--    UpdateSelection and Clear run any time. They change only what's already built, so they work
--    in combat and while the flyout is shown.
--  * No attributes, secure handlers, bindings or hooks. The only template here is
--    CooldownFrameTemplate; the button hint's frames come from ControllerUI, through RingHint.lua.
--    Blizzard's flyout, its buttons and their templates are never used, only their atlas names.
--  * Entry data, drawing rules, the aimed slot and the stick timer are RingDisplay's, so both
--    displays follow the same rules. `aimed` (the slot, empty ones included) is kept apart from
--    `selected` (the entry there, or nil), because the direction indicator needs both. While a flick
--    holds a right-stick direction (spec 026), RingDisplay.AimedSlot gives the slot the release will
--    use, so the highlight, indicator and tooltip show that instead of the live stick.
--  * Secret values are only ever passed to widgets. The center icon and the readings used to place
--    the flyout are checked with issecretvalue before they're tested or used.
--
-- Placement (T6): the root's OnShow calls Place once, before anything is drawn. Nothing else moves the
-- root, so it stays put until the flyout opens again. (Hiding and showing the whole UI while it's open
-- also fires OnShow.) RingFlyoutButton.Find gives the tapped button, as plain values and never a
-- frame. RingFlyoutLayout.Position turns that into a place on screen, and SetShape matches the
-- button's shape. If either case below happens, the flyout opens at the center of the screen with
-- circular art. Clear and Update always run afterwards.
--  * FindPlace finds no place: there's no button, a module is missing, the root's or UIParent's scale,
--    size or rectangle is missing, invalid or secret, or any of this raises. Nothing is reported, even
--    for an error, because the spec says not finding a button isn't an error. FindPlace only reads.
--  * Moving the root or SetShape raises. That's a bug in our own drawing, so it goes to the error
--    handler. Centering and circular art are then tried separately, so one can work if the other
--    fails. Their errors are reported too.
--
-- Art: Attach checks each shape's five atlases and the two shared ones once. SetShape uses the
-- shape it's given, else circular, else a flat version made of color textures with no masks. The
-- same widgets draw all three, so each change resets everything the others set.
--
-- Tooltip (spec 023 T6): ns.RingFlyoutTooltip is told about the flyout, but only through
-- TellTooltip. It's looked up at call time, and nothing happens if the module or the function is
-- missing. An error there is reported and doesn't stop the flyout. Each call comes last, once the
-- state and the widgets are up to date. `info` is RingDisplay.EntryInfo's table (nil if unreadable).
--  * SelectionChanged(root, info): only when the selected entry changes, from a stick read
--    (UpdateSelection) or a Clear by Layout, SetStyle or OnShow. `info` is nil when nothing is
--    selected. Moving between empty slots and the dead zone isn't a change.
--  * DataUpdated(root, info): after each Update while the flyout is visible with an entry selected.
--  * Hidden(root): once per OnHide, whatever closed the flyout, after the selection is cleared.
--    That clear sends no SelectionChanged. If it raises, the error is reported and Hidden still comes.
--  Opening makes none of these calls until the first stick read selects an entry. SetShape never
--  makes any. The root is the tooltip's owner.
--
-- Where the look comes from (Blizzard UI export; read, not copied). Blizzard_GamepadActionBars
-- holds Blizzard's controller flyout: sizes, offsets, layers, rotations and atlas names. Its icons
-- and arrow also use whole-pixel offsets. Its buttons inherit Blizzard_ActionBar/Mainline/
-- ActionButtonTemplate.xml: the mask's wrap mode (:24), the count above the swipe (:82, :92) and
-- no cooldown edge or bling (:111). Small buttons move the count and cooldown
-- (Blizzard_ActionBar/Shared/ActionButton.lua:1743, :1765-1767).
--
-- To check in game (RingFlyoutTooltip.lua lists the tooltip checks):
--  * AC19: with the macro on a D-pad slot and then a face button slot of each of the four bars, the
--    flyout opens centered on the tapped button with its shape, and stays there when the trigger is
--    released. Also check another page, other bar and UI scales, the compact layout and a bar near
--    each screen edge.
--  * AC20, in combat: open flyouts at different buttons in the same fight, at the center of the screen
--    and one over another. If moving the root is blocked, stop and ask the user. Don't change the
--    secure code or the position. Aiming, using and B work, the camera stays still and doesn't
--    jump, and there are no Lua errors or blocked-action messages.
--  * AC21: the art and sizes beside Blizzard's flyout. In both shapes, also check the mask edges (how
--    CLAMPTOBLACKADDITIVE looks), the swipe's shape and color, and the count.
--  * AC22: with the macro on two visible slots, the tapped one is used (ActionButtonUseKeyDown = 1).
--    On a keyboard or hidden bar, the flyout opens at the center of the screen.
--  * AC23: both style choices (Settings window and ring editor) take effect and survive /reload.
--  * AC24: a change to the main style in combat takes effect afterwards. (Spec 025 removed paging
--    between rings, so LB and RB are never bound by a ring or a flyout.)
--  * AC25: afterwards, Blizzard's bars (paging, trigger bars, Edit Mode), flyouts and Escape still work.
local _, ns = ...

local type, ipairs, pcall, xpcall = type, ipairs, pcall, xpcall
local math_floor, math_pi = math.floor, math.pi
local CreateFrame, UIParent = CreateFrame, UIParent

local RingMath, RingDisplay = ns.RingMath, ns.RingDisplay

local RingFlyout = {}
ns.RingFlyout = RingFlyout

RingFlyout.SIZE = 200          -- the root
RingFlyout.ICON_SIZE = 36      -- entry icons, the center icon and the indicator's width
RingFlyout.ICON_DISTANCE = 60  -- from the center to each icon's center
RingFlyout.ARROW_WIDTH, RingFlyout.ARROW_HEIGHT = 21, 35
-- The arrow's distance from the center, for the straight directions and the diagonals.
RingFlyout.ARROW_DISTANCE = {
  circular = { straight = 38, diagonal = 38 },
  square = { straight = 40, diagonal = 36 },
}
RingFlyout.CIRCULAR_SWIPE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
RingFlyout.MASK_WRAP = "CLAMPTOBLACKADDITIVE" -- both ways: hides the icon outside the mask's art

-- The flat version. The marker sits between the center icon and the entries.
RingFlyout.FLAT = {
  base = { 0, 0, 0, 0.6 },
  empty = { 1, 1, 1, 0.15 },
  gold = { 1, 0.82, 0, 1 },   -- the selected entry's border, and the marker for an entry
  grey = { 0.5, 0.5, 0.5, 1 }, -- the marker for an empty slot
  border = 2,                 -- how far the border sticks out around the icon
  marker = 8,
  markerDistance = 30,
}

-- Blizzard's controller flyout art, by atlas name only. This table is the one place these names
-- may appear, and every name in it is drawn.
local ART = {
  indicator = "gamepad-flyout-selection-indicator",
  arrow = "gamepad-largecursor",
  circular = {
    base = "gamepad-flyout-circular-base",
    empty = "gamepad-flyout-circular-slot-backdrop",
    frame = "gamepad-flyout-circular-slot-normal",
    highlight = "gamepad-flyout-circular-slot-over-border",
    mask = "gamepad-flyout-circular-slot-mask",
  },
  square = {
    base = "gamepad-flyout-square-base",
    empty = "gamepad-flyout-square-slot-backdrop",
    frame = "gamepad-flyout-square-slot-normal",
    highlight = "gamepad-flyout-square-slot-over-border",
    mask = "gamepad-flyout-square-slot-mask",
  },
}
local SET_PARTS = { "base", "empty", "frame", "highlight", "mask" }

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
-- The only way the tooltip module is called (see the header).
local function TellTooltip(name, ...)
  local tooltip = ns.RingFlyoutTooltip
  local fn = type(tooltip) == "table" and tooltip[name]
  if type(fn) == "function" then
    xpcall(fn, RingDisplay.ReportError, ...)
  end
end

local function FlyoutOf(ring)
  return ring.display and ring.display.flyout
end

-- A slot's offset from the center, in whole pixels.
local function SlotOffset(slot, radius)
  local x, y = RingMath.SlicePosition(slot, RingMath.MAX_SLICES, radius)
  return math_floor(x + 0.5), math_floor(y + 0.5)
end

local function SetColor(texture, color)
  texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

-- A shape's art can be used when all five of its atlases and both shared ones exist.
local function HasSet(shape)
  local ui = ns.ControllerUI
  if not ui or not ui.HasAtlas(ART.indicator) or not ui.HasAtlas(ART.arrow) then
    return false
  end
  for _, part in ipairs(SET_PARTS) do
    if not ui.HasAtlas(ART[shape][part]) then
      return false
    end
  end
  return true
end

---------------------------------------------------------------------------
-- Building (Attach only, out of combat)
---------------------------------------------------------------------------
-- An icon with its frame art underneath and its own mask: the center icon, or the start of an entry.
local function NewIcon(root)
  local widget = CreateFrame("Frame", nil, root)
  widget:EnableMouse(false)
  widget:SetSize(RingFlyout.ICON_SIZE, RingFlyout.ICON_SIZE)
  widget.frame = widget:CreateTexture(nil, "BACKGROUND")
  widget.frame:SetPoint("CENTER", widget, "CENTER", 0, 0)
  widget.icon = widget:CreateTexture(nil, "BORDER")
  widget.icon:SetPoint("CENTER", widget, "CENTER", 0, 0)
  widget.icon:SetSize(RingFlyout.ICON_SIZE, RingFlyout.ICON_SIZE)
  widget.icon:SetTexture(RingDisplay.QUESTION_MARK)
  widget.mask = widget:CreateMaskTexture()
  widget.mask:SetPoint("CENTER", widget.icon, "CENTER", 0, 0)
  widget.icon:AddMaskTexture(widget.mask)
  widget.masked = true
  return widget
end

local function NewCooldown(entry)
  local cooldown = CreateFrame("Cooldown", nil, entry, "CooldownFrameTemplate")
  cooldown:EnableMouse(false)
  cooldown:ClearAllPoints()
  cooldown:SetPoint("TOPLEFT", entry.icon, "TOPLEFT", 1.7, -1.7)
  cooldown:SetPoint("BOTTOMRIGHT", entry.icon, "BOTTOMRIGHT", -1, 1)
  cooldown:SetDrawEdge(false)
  cooldown:SetDrawBling(false)
  return cooldown
end

local function NewEntry(root, slot)
  local entry = NewIcon(root)
  local x, y = SlotOffset(slot, RingFlyout.ICON_DISTANCE)
  entry:SetPoint("CENTER", root, "CENTER", x, y)
  entry.highlight = entry:CreateTexture(nil, "ARTWORK")
  entry.highlight:SetPoint("CENTER", entry, "CENTER", 0, 0)
  entry.highlight:Hide()
  entry.cooldown = NewCooldown(entry)
  -- The count's own frame, above the swipe.
  entry.text = CreateFrame("Frame", nil, entry)
  entry.text:EnableMouse(false)
  entry.text:SetAllPoints(entry)
  entry.text:SetFrameLevel(entry.cooldown:GetFrameLevel() + 1)
  entry.count = entry.text:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  entry.count:SetPoint("BOTTOMRIGHT", entry, "BOTTOMRIGHT", -3, 1)
  entry.count:SetJustifyH("RIGHT")
  entry.count:Hide()
  entry:Hide()
  return entry
end

local function NewEmpty(root, slot)
  local empty = root:CreateTexture(nil, "BACKGROUND", nil, 1)
  local x, y = SlotOffset(slot, RingFlyout.ICON_DISTANCE)
  empty:SetPoint("CENTER", root, "CENTER", x, y)
  return empty
end

-- The selection arrow's frame, above every entry.
local function NewArrow(root, above)
  local arrow = CreateFrame("Frame", nil, root)
  arrow:EnableMouse(false)
  arrow:SetSize(RingFlyout.ARROW_WIDTH, RingFlyout.ARROW_HEIGHT)
  arrow:SetFrameLevel(above:GetFrameLevel() + 1)
  arrow.texture = arrow:CreateTexture(nil, "OVERLAY")
  arrow.texture:SetAllPoints(arrow)
  arrow:Hide()
  return arrow
end

---------------------------------------------------------------------------
-- Selection
---------------------------------------------------------------------------
local function DrawIndicator(flyout)
  local indicator, slot = flyout.indicator, flyout.aimed
  if flyout.look ~= "flat" then
    indicator:SetRotation(math_pi - RingDisplay.SlotAngle(slot))
    indicator:SetDesaturated(flyout.selected == nil)
    return
  end
  local x, y = SlotOffset(slot, RingFlyout.FLAT.markerDistance)
  indicator:ClearAllPoints()
  indicator:SetPoint("CENTER", flyout.root, "CENTER", x, y)
  SetColor(indicator, flyout.selected and RingFlyout.FLAT.gold or RingFlyout.FLAT.grey)
end

local function DrawArrow(flyout)
  local slot, distance = flyout.selected, RingFlyout.ARROW_DISTANCE[flyout.look]
  local x, y = SlotOffset(slot, slot % 2 == 1 and distance.straight or distance.diagonal)
  flyout.arrow:ClearAllPoints()
  flyout.arrow:SetPoint("CENTER", flyout.root, "CENTER", x, y)
  flyout.arrow.texture:SetRotation(math_pi / 2 - RingDisplay.SlotAngle(slot))
end

-- Draws `aimed` and `selected`. The flat version has no arrow: its marker shows the direction.
local function DrawSelection(flyout)
  local selected = flyout.selected
  local hasArrow = selected ~= nil and flyout.look ~= "flat"
  for i, entry in ipairs(flyout.entries) do
    entry.highlight:SetShown(i == selected)
  end
  if flyout.aimed then
    DrawIndicator(flyout)
  end
  if hasArrow then
    DrawArrow(flyout)
  end
  flyout.indicator:SetShown(flyout.aimed ~= nil)
  flyout.arrow:SetShown(hasArrow)
end

-- Sets and draws the selection. Returns whether the selected entry changed.
local function Select(flyout, aimed, selected)
  local changed = selected ~= flyout.selected
  flyout.aimed, flyout.selected = aimed, selected
  DrawSelection(flyout)
  return changed
end

--- Clears the selection: no highlight, arrow or indicator. Safe in combat.
function RingFlyout.Clear(ring)
  local flyout = FlyoutOf(ring)
  if flyout and Select(flyout, nil, nil) then
    TellTooltip("SelectionChanged", flyout.root, nil)
  end
end

--- Reads the aimed slot (RingDisplay.AimedSlot) and updates the selection. An entry gets its
-- highlight, the arrow and a colored indicator. An empty slot gets only a greyed indicator. The dead
-- zone or no readable stick shows nothing. Safe in combat.
function RingFlyout.UpdateSelection(ring)
  local flyout = FlyoutOf(ring)
  if not flyout then
    return
  end
  local display = ring.display
  local aimed = RingDisplay.AimedSlot()
  local selected = aimed and aimed <= display.count and aimed or nil
  if aimed == flyout.aimed and selected == flyout.selected then
    return
  end
  if Select(flyout, aimed, selected) then
    TellTooltip("SelectionChanged", flyout.root, selected and display.infos[selected])
  end
end

---------------------------------------------------------------------------
-- Art
---------------------------------------------------------------------------
local function SetMasked(widget, masked)
  if widget.masked == masked then
    return
  end
  if masked then
    widget.icon:AddMaskTexture(widget.mask)
  else
    widget.icon:RemoveMaskTexture(widget.mask)
  end
  widget.masked = masked
end

-- The parts the center icon and the entries share. `set` is nil for the flat version.
local function SetIconArt(widget, set)
  if set then
    widget.frame:SetAtlas(set.frame, true)
    -- The wrap modes are passed every time, so a new atlas can't drop them.
    widget.mask:SetAtlas(set.mask, true, nil, nil, RingFlyout.MASK_WRAP, RingFlyout.MASK_WRAP)
  end
  widget.frame:SetShown(set ~= nil)
  SetMasked(widget, set ~= nil)
end

local function SetEntryArt(entry, set, look)
  SetIconArt(entry, set)
  if set then
    entry.highlight:SetDrawLayer("ARTWORK")
    entry.highlight:SetAtlas(set.highlight, true)
  else
    local size = RingFlyout.ICON_SIZE + 2 * RingFlyout.FLAT.border
    entry.highlight:SetDrawLayer("BACKGROUND") -- behind the icon, so only its border shows
    entry.highlight:SetSize(size, size)
    SetColor(entry.highlight, RingFlyout.FLAT.gold)
  end
  if type(entry.cooldown.SetSwipeTexture) == "function" then
    entry.cooldown:SetSwipeTexture(look == "circular" and RingFlyout.CIRCULAR_SWIPE or nil)
  end
end

local function SetBackArt(texture, atlas, size, color)
  if atlas then
    texture:SetAtlas(atlas, true)
  else
    texture:SetSize(size, size)
    SetColor(texture, color)
  end
end

local function SetPointerArt(flyout, set)
  local indicator = flyout.indicator
  if set then
    indicator:ClearAllPoints()
    indicator:SetPoint("CENTER", flyout.root, "CENTER", 0, 0)
    indicator:SetAtlas(ART.indicator, true)
    indicator:SetWidth(RingFlyout.ICON_SIZE) -- after SetAtlas, which sets the atlas's own size
    flyout.arrow.texture:SetAtlas(ART.arrow)
  else
    indicator:SetRotation(0)
    indicator:SetDesaturated(false)
    indicator:SetSize(RingFlyout.FLAT.marker, RingFlyout.FLAT.marker)
  end
end

-- "square", "circular" or "flat": the requested shape if its art is complete, else circular, else flat.
local function ChooseLook(flyout, shape)
  if shape == "square" and flyout.sets.square then
    return "square"
  end
  return flyout.sets.circular and "circular" or "flat"
end

local function ApplyShape(flyout, shape)
  local look = ChooseLook(flyout, shape)
  if look == flyout.look and flyout.artSet then
    return
  end
  local set = ART[look] -- nil for "flat"
  -- If a step below raises, artSet stays false, so the next call tries again.
  flyout.look, flyout.artSet = look, false
  SetBackArt(flyout.background, set and set.base, RingFlyout.SIZE, RingFlyout.FLAT.base)
  for _, empty in ipairs(flyout.empties) do
    SetBackArt(empty, set and set.empty, RingFlyout.ICON_SIZE, RingFlyout.FLAT.empty)
  end
  for _, entry in ipairs(flyout.entries) do
    SetEntryArt(entry, set, look)
  end
  SetIconArt(flyout.center, set)
  SetPointerArt(flyout, set)
  DrawSelection(flyout)
  flyout.artSet = true
end

--- Sets the art for `shape`: "square", or circular for anything else. Missing art falls back (see
-- the header). Keeps and redraws the selection, so it's safe while the flyout is shown. It only
-- changes what's already built, so it's safe in combat.
function RingFlyout.SetShape(ring, shape)
  local flyout = FlyoutOf(ring)
  if flyout then
    ApplyShape(flyout, shape)
  end
end

---------------------------------------------------------------------------
-- Entries and scripts
---------------------------------------------------------------------------
--- Shows the first display.count entries and the empty-slot art of the other slots, and clears the
-- selection. Out of combat only (RingDisplay.Layout checks that).
function RingFlyout.Layout(ring)
  local flyout = FlyoutOf(ring)
  if not flyout then
    return
  end
  for i, entry in ipairs(flyout.entries) do
    local used = i <= ring.display.count
    entry:SetShown(used)
    flyout.empties[i]:SetShown(not used)
  end
  RingFlyout.Clear(ring)
end

-- The ring's icon (Rings.WantedIcon, looked up at call time), or the question mark. The macro is
-- never read or changed for it.
local function CenterIcon(ring)
  local rings = ns.Rings
  local wanted = type(rings) == "table" and rings.WantedIcon
  if type(wanted) == "function" then
    local ok, icon = xpcall(wanted, RingDisplay.ReportError, ring.record)
    if ok and not RingDisplay.IsSecret(icon) and icon then
      return icon
    end
  end
  return RingDisplay.QUESTION_MARK
end

--- Redraws the entries and the center icon from display.infos, which RingDisplay.Update has just
-- read. Safe in combat.
function RingFlyout.Update(ring)
  local flyout = FlyoutOf(ring)
  if not flyout then
    return
  end
  local display = ring.display
  for i = 1, display.count do
    RingDisplay.DrawEntry(flyout.entries[i], display.infos[i])
  end
  flyout.center.icon:SetTexture(CenterIcon(ring))
  if flyout.selected and flyout.root:IsVisible() then
    TellTooltip("DataUpdated", flyout.root, display.infos[flyout.selected])
  end
end

---------------------------------------------------------------------------
-- Placement (see the header)
---------------------------------------------------------------------------
-- Up to four values, or nothing if any of them is secret.
local function PlainValues(a, b, c, d)
  local IsSecret = RingDisplay.IsSecret
  if IsSecret(a) or IsSecret(b) or IsSecret(c) or IsSecret(d) then
    return nil
  end
  return a, b, c, d
end

-- The tapped button's place: the root's center as x, y from UIParent's bottom left, the button's shape,
-- and whether the button hint fits above. x is nil when there's no place. Bad data can make
-- this raise, so it's called under pcall.
local function FindPlace(ring, root)
  local button = ns.RingFlyoutButton.Find(ring.id)
  local left, bottom, width, height = PlainValues(UIParent:GetRect())
  local parentScale = PlainValues(UIParent:GetEffectiveScale())
  local rootWidth, rootHeight = PlainValues(root:GetSize())
  local rootScale = PlainValues(root:GetEffectiveScale())
  local parent = { left = left, bottom = bottom, width = width, height = height, scale = parentScale }
  local flyout = { width = rootWidth, height = rootHeight, scale = rootScale }
  local x, y = ns.RingFlyoutLayout.Position(button, parent, flyout)
  local above = ns.RingFlyoutLayout.HintFitsAbove(y, parent, flyout, ns.RingHint.FLYOUT_ROOM)
  return x, y, x and button.shape, above
end

local function MoveTo(root, x, y)
  root:ClearAllPoints()
  root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end

local function MoveToCenter(root)
  root:ClearAllPoints()
  root:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end

local function OpenAt(ring, root, x, y, shape)
  MoveTo(root, x, y)
  RingFlyout.SetShape(ring, shape)
end

-- Puts the root at the tapped button, or at the center of the screen. Returns whether the
-- button hint goes above it. Never raises.
local function Place(ring)
  local root, report = ring.display.flyout.root, RingDisplay.ReportError
  local found, x, y, shape, above = pcall(FindPlace, ring, root)
  if found and x and xpcall(OpenAt, report, ring, root, x, y, shape) then
    return above
  end
  xpcall(MoveToCenter, report, root)
  xpcall(RingFlyout.SetShape, report, ring, "circular")
  return true
end

local function OnShow(ring)
  local above = Place(ring)
  ring.display.flyout.sincePoll = RingDisplay.HIGHLIGHT_POLL -- read the stick on the first frame
  ring.display.sinceCooldowns = 0
  RingFlyout.Clear(ring)
  RingDisplay.Update(ring)
  ns.RingHint.ShowFlyout(ring.display.flyout, above)
end

-- An error in the drawing can't stop the tooltip from being told.
local function OnHide(flyout)
  xpcall(Select, RingDisplay.ReportError, flyout, nil, nil)
  TellTooltip("Hidden", flyout.root)
end

--- Builds the flyout of ring.frame, hidden (once, from RingDisplay.Attach, out of combat). Returns
-- it, and RingDisplay keeps it as ring.display.flyout. The root is hidden before anything is added
-- and gets its scripts last, so if this raises, what was built stays hidden and does nothing.
function RingFlyout.Attach(ring)
  local root = CreateFrame("Frame", nil, ring.frame)
  root:Hide()
  root:EnableMouse(false)
  root:SetSize(RingFlyout.SIZE, RingFlyout.SIZE)
  root:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  local flyout = {
    root = root, empties = {}, entries = {},
    sets = { circular = HasSet("circular"), square = HasSet("square") },
  }
  flyout.background = root:CreateTexture(nil, "BACKGROUND", nil, 0)
  flyout.background:SetPoint("CENTER", root, "CENTER", 0, 0)
  for i = 1, RingMath.MAX_SLICES do
    flyout.empties[i] = NewEmpty(root, i)
    flyout.entries[i] = NewEntry(root, i)
  end
  flyout.indicator = root:CreateTexture(nil, "BACKGROUND", nil, 2)
  flyout.indicator:Hide()
  flyout.center = NewIcon(root)
  flyout.center:SetPoint("CENTER", root, "CENTER", 0, 0)
  flyout.arrow = NewArrow(root, flyout.entries[1].text)
  ApplyShape(flyout, "circular")
  flyout.hint = ns.RingHint.AttachFlyout(root)
  root:SetScript("OnShow", function() OnShow(ring) end)
  root:SetScript("OnHide", function() OnHide(flyout) end)
  root:SetScript("OnUpdate", function(_, elapsed)
    if RingDisplay.PollDue(flyout, elapsed) then
      RingFlyout.UpdateSelection(ring)
    end
    RingDisplay.CheckCooldowns(ring, elapsed)
  end)
  return flyout
end
