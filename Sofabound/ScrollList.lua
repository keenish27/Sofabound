-- ScrollList (spec 020): a reusable scrolling list piece. Pure scroll maths (no WoW API, all
-- numbers in pixels) plus a small widget: a clipping frame the caller puts its rows in, and a
-- scroll bar drawn in Blizzard's MinimalScrollBar look, plus an optional right-stick driver
-- (AttachStick / DetachStick) that scrolls it smoothly, pixel by pixel.
--
-- Rules for this module:
--   * Insecure, unprotected frames only, all unnamed and created on demand (never at load). No
--     bindings, no secure code, nothing here runs in or reacts to combat (a stick step is skipped
--     in lockdown; the owner detaches the stick before combat anyway).
--   * It never names, hooks or writes a Blizzard ScrollBox, ScrollBar, smart navigation or stack
--     split frame. Blizzard's files are read for reference only; no code is copied.
--   * The bar is drawn on Sofabound textures with Blizzard's own atlas names. Blizzard's
--     `MinimalScrollBar` template was not used: it inherits `ScrollBarMixin` (ScrollBar.lua), which
--     builds on `CallbackRegistryMixin`, `ScrollControllerMixin` and `EventFrameMixin`, expects a
--     ScrollBox to feed it percentages and extents, and sets its own `OnUpdate` / `OnMouseWheel`
--     scripts. Running that on our own frame would tie us to Blizzard-owned mixins and state.
--     Reference: Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml / .lua, ScrollBar.lua.
--   * Atlases (all taken from MinimalScrollBar.xml) are each checked with ControllerUI.HasAtlas.
--     If any is missing, the bar falls back to plain colours.
--
--
-- Right stick (spec 020 T4; shared since spec 021 T1), modelled on Blizzard's gamepad smart
-- navigation (Blizzard_GamepadSmartNavigation/SmartNavigation.lua: OnGamepadRightStick and the
-- OnUpdate scroll block). The driver is ScrollList.NewStickDriver(opts), not tied to a List; it is
-- the only stick handler, speed read and OnUpdate in this file. Its Attach(frame) turns on stick
-- input on the owner's frame and sets its OnGamePadStick. The handler keeps the "Camera" stick's y
-- (the mapped right stick, InputAxisBinding.lua). It returns false for the camera stick and the
-- raw right stick, to keep the camera still (spec 008 AC17), and true for any other. That may not
-- let the other sticks reach the game: in game (2026-11-30, plain frames, out of combat), an addon
-- OnGamePadStick handler blocked both sticks whatever it returned. The picker hasn't been tested
-- for this. While y is not 0, an
-- OnUpdate (on opts.updateFrame, else the attached frame) calls opts.onStep(y, speed, elapsed),
-- never in combat lockdown. Max speed: the Attach argument, else opts.maxSpeed, else the CVar
-- SmartNavigationScrollSpeed (read when attached), else DEFAULT_STICK_SPEED. Detach turns stick
-- input off, clears both scripts and forgets y.
-- Users: the List (AttachStick / DetachStick, OnUpdate on the clip frame, each step moves the
-- offset by y x max speed x elapsed, stick up scrolls up, reported with source "stick"; the Ring
-- editor's Add picker uses this) and spec 021's StickScroll (the Auction House lists).
--
-- Right-stick hint (spec 020 follow-up; shared since spec 021 T1), modelled on Blizzard's scroll
-- bar hint (Blizzard_GamepadSharedUtility/InputPrompts/ScrollBarHint.xml / .lua): a 32 x 32 frame
-- whose ARTWORK (sublevel 1) texture reaches 8 px past each edge (48 x 48 drawn). Built only by
-- ScrollList.NewStickHint(parent): a plain, unnamed, mouse-disabled frame; the caller anchors it.
-- The List parents its hint to our own thumb, so it follows the thumb and draws above the thumb's
-- art; StickScroll anchors its own to Blizzard's thumb. Blizzard's shared hint frame and its
-- template are never used (the template registers with Blizzard's shared input state). The atlas
-- (ScrollList.ApplyStickHintAtlas / ResolveHintAtlas) is the active controller icon set's flat
-- ("NoShadow" variant) right-stick up/down icon, read through ControllerUI.LookupAtlas each time
-- the stick attaches; when that lookup gives nothing the client knows, Blizzard's own xbox1 flat
-- atlas name; when neither exists, no hint. The List shows it only while a stick is attached and
-- the bar is shown.
--
-- Offsets are pixels from the top of the content (0 = scrolled to the top, MaxOffset = the end).
-- Rows are children of the clip frame, placed by the caller at `-(i - 1) * rowHeight + offset`
-- below the clip's top (the clip frame cuts off what is outside it).
local _, ns = ...

local type, pairs, ipairs, setmetatable = type, pairs, ipairs, setmetatable
local math_max, math_min, math_abs = math.max, math.min, math.abs
local CreateFrame, IsMouseButtonDown, GetCursorPosition = CreateFrame, IsMouseButtonDown, GetCursorPosition
local InCombatLockdown, pcall, tonumber = InCombatLockdown, pcall, tonumber

local ScrollList = {}
ns.ScrollList = ScrollList

ScrollList.BAR_WIDTH = 8     -- the track and thumb width (MinimalScrollBar.xml: Size x="8")
ScrollList.BAR_GAP = 5       -- space between the rows and the bar
ScrollList.RESERVED = ScrollList.BAR_WIDTH + ScrollList.BAR_GAP -- width a list gives up for its bar
ScrollList.MIN_THUMB = 23    -- minThumbExtent (the XML says the real minimum is 16, inflated for use)
local ARROW_W, ARROW_H = 17, 11  -- the Back / Forward steppers (Size x="17" y="11")
local TRACK_INSET = 19           -- the track's Anchor y="-19" / y="19"
local EPSILON = 1e-6

-- The right stick (T4). The CVar Blizzard's smart navigation and character create read for the
-- right stick's top speed, in pixels per second.
ScrollList.SCROLL_SPEED_CVAR = "SmartNavigationScrollSpeed"
-- Used when the CVar can't be read. The client's own default isn't in the export (it's engine
-- side), so this is a pick: 800 px/s at full tilt is about 3.5 views of the Add slice picker a
-- second, quick for a long list, and a light tilt still moves slowly enough to follow.
ScrollList.DEFAULT_STICK_SPEED = 800
ScrollList.STICK_NAME = "Camera" -- the stick whose y scrolls (the mapped right stick)
-- The sticks the handler returns false for: the camera stick and the raw right stick.
ScrollList.CONSUMED_STICKS = { Camera = true, Right = true }

-- The right-stick hint on the thumb (ScrollBarHint.xml: Size 32, texture anchors -8,8 / 8,-8).
ScrollList.HINT_SIZE = 32
ScrollList.HINT_OUTSET = 8
-- GAMEPAD_STICK_RIGHT_VERTICAL's value (Blizzard_SharedXML/Shared/GamepadConstants.lua), used when
-- the global is missing.
ScrollList.HINT_KEY = "<right-stick-vertical>"
-- The atlas Blizzard's hint template draws, used when the icon set lookup has nothing.
ScrollList.HINT_FALLBACK_ATLAS = "gamepad-xbox1-stick-updown-flat-normal"
-- InputDeviceIconVariant.NoShadow (InputIconTexture.lua), used when the global is missing.
local NO_SHADOW_VARIANT = 2

---------------------------------------------------------------------------
-- Pure maths
---------------------------------------------------------------------------

--- True for a finite number (not NaN, not infinite).
local function IsNumber(value)
  return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end
local function Num(value) return IsNumber(value) and value or 0 end

--- How far the content can scroll: content height minus view height, never below 0.
function ScrollList.MaxOffset(contentH, viewH)
  return math_max(0, Num(contentH) - Num(viewH))
end

--- `offset` limited to 0..maxOffset. A bad offset (nil, NaN, not a number) counts as 0, and a bad
--  or negative maxOffset as 0.
function ScrollList.Clamp(offset, maxOffset)
  local max = math_max(0, Num(maxOffset))
  return math_min(math_max(Num(offset), 0), max)
end
local Clamp = ScrollList.Clamp

--- The thumb for a scroll position: (size, position) in pixels along a track `trackH` long. The
--  size is the visible share of the track (view / content), never below `minThumb` and never above
--  the track; the position moves from 0 to trackH - size as the offset goes 0 to the maximum.
--  Content that fits gives a thumb as long as the track at position 0.
function ScrollList.Thumb(offset, contentH, viewH, trackH, minThumb)
  trackH = math_max(0, Num(trackH))
  local maxOffset = ScrollList.MaxOffset(contentH, viewH)
  if maxOffset <= 0 then return trackH, 0 end
  local size = trackH * Num(viewH) / Num(contentH)
  size = math_min(math_max(size, Num(minThumb)), trackH)
  local pos = (trackH - size) * Clamp(offset, maxOffset) / maxOffset
  return size, pos
end

--- The offset a thumb at `thumbPos` stands for (the inverse of Thumb's position).
function ScrollList.OffsetFromThumb(thumbPos, trackH, thumbH, maxOffset)
  local range = Num(trackH) - Num(thumbH)
  if range <= 0 or Num(maxOffset) <= 0 then return 0 end
  return Clamp(Num(thumbPos) / range * maxOffset, maxOffset)
end

--- One stick step: offset - y * maxSpeed * elapsed, clamped. Stick up (y > 0) scrolls up, towards
--  offset 0 (Blizzard's smart navigation does the same: scroll speed = stick y x max speed).
function ScrollList.StickStep(offset, y, maxSpeed, elapsed, maxOffset)
  return Clamp(Num(offset) - Num(y) * Num(maxSpeed) * Num(elapsed), maxOffset)
end

--- The scroll speed: `cvarValue` when it is a number above 0, else `default`.
function ScrollList.ScrollSpeed(cvarValue, default)
  if IsNumber(cvarValue) and cvarValue > 0 then return cvarValue end
  return default
end

--- The fully visible row nearest the middle of the view, or nil when no row is fully visible.
--  Row i (1-based) fills pixels (i - 1) * rowH to i * rowH of the content; the view shows
--  offset to offset + viewH. A row cut off at either edge is never returned. On a tie (two rows
--  equally near the middle) the upper row, the lower index, wins.
function ScrollList.ClosestToCentre(rowCount, rowH, offset, viewH)
  if not (IsNumber(rowCount) and IsNumber(rowH) and rowH > 0 and IsNumber(viewH)) then return nil end
  offset = Num(offset)
  local centre, best, bestDistance = offset + viewH / 2, nil, nil
  for i = 1, rowCount do
    local top, bottom = (i - 1) * rowH, i * rowH
    if top >= offset - EPSILON and bottom <= offset + viewH + EPSILON then
      local distance = math_abs((top + bottom) / 2 - centre)
      if bestDistance == nil or distance < bestDistance - EPSILON then best, bestDistance = i, distance end
    end
  end
  return best
end

--- The smallest scroll that shows row `index` fully (the offset when it already is). A row taller
--  than the view shows its top. The result is clamped.
function ScrollList.OffsetToShow(index, rowH, offset, viewH, maxOffset)
  if not (IsNumber(index) and IsNumber(rowH) and IsNumber(viewH)) then return Clamp(offset, maxOffset) end
  offset = Num(offset)
  local top, bottom = (index - 1) * rowH, index * rowH
  if top < offset or rowH > viewH then
    offset = top
  elseif bottom > offset + viewH then
    offset = bottom - viewH
  end
  return Clamp(offset, maxOffset)
end

--- `delta` rows towards the end of the list (negative: towards the top), clamped. One row per
--  mouse notch or arrow press.
function ScrollList.StepOffset(offset, delta, rowH, maxOffset)
  return Clamp(Num(offset) + Num(delta) * Num(rowH), maxOffset)
end

---------------------------------------------------------------------------
-- Atlases (MinimalScrollBar.xml)
---------------------------------------------------------------------------
local TRACK_ATLASES = {
  begin = "minimal-scrollbar-track-top",
  finish = "minimal-scrollbar-track-bottom",
  middle = "!minimal-scrollbar-track-middle",
}
-- Thumb pieces by state: the key values of the Thumb button (up / over / down, Begin / Middle / End).
local THUMB_ATLASES = {
  up = { begin = "minimal-scrollbar-small-thumb-top", middle = "minimal-scrollbar-small-thumb-middle",
    finish = "minimal-scrollbar-small-thumb-bottom" },
  over = { begin = "minimal-scrollbar-small-thumb-top-over", middle = "minimal-scrollbar-small-thumb-middle-over",
    finish = "minimal-scrollbar-small-thumb-bottom-over" },
  down = { begin = "minimal-scrollbar-small-thumb-top-down", middle = "minimal-scrollbar-small-thumb-middle-down",
    finish = "minimal-scrollbar-small-thumb-bottom-down" },
}
-- The steppers' normalTexture / overTexture / downTexture key values. (The Forward stepper's
-- disabled texture is a different, odd name in the XML; a disabled stepper here is just the
-- normal one, greyed.)
local ARROW_ATLASES = {
  back = { up = "minimal-scrollbar-arrow-top", over = "minimal-scrollbar-arrow-top-over",
    down = "minimal-scrollbar-arrow-top-down" },
  forward = { up = "minimal-scrollbar-arrow-bottom", over = "minimal-scrollbar-arrow-bottom-over",
    down = "minimal-scrollbar-arrow-bottom-down" },
}

local FALLBACK_TRACK = { 0, 0, 0, 0.5 }
local FALLBACK_THUMB = { up = { 0.6, 0.6, 0.6, 0.8 }, over = { 0.8, 0.8, 0.8, 0.9 }, down = { 1, 0.82, 0, 0.9 } }

--- Every atlas the bar draws with, listed once.
function ScrollList.AtlasNames()
  local names = {}
  for _, atlas in pairs(TRACK_ATLASES) do names[#names + 1] = atlas end
  for _, set in pairs(THUMB_ATLASES) do
    for _, atlas in pairs(set) do names[#names + 1] = atlas end
  end
  for _, set in pairs(ARROW_ATLASES) do
    for _, atlas in pairs(set) do names[#names + 1] = atlas end
  end
  table.sort(names)
  return names
end

--- True when ControllerUI can confirm every bar atlas exists (checked on each call).
local function AllAtlasesKnown()
  local ui = ns.ControllerUI
  if type(ui) ~= "table" or type(ui.HasAtlas) ~= "function" then return false end
  for _, atlas in ipairs(ScrollList.AtlasNames()) do
    if not ui.HasAtlas(atlas) then return false end
  end
  return true
end

---------------------------------------------------------------------------
-- Widget
---------------------------------------------------------------------------
local List = {}
List.__index = List

local function Texture(frame, layer)
  return frame:CreateTexture(nil, layer or "ARTWORK")
end

--- Draws one three-part texture (Begin / Middle / End) with atlases, or one colour block.
local function SetParts(parts, atlases, colour, useAtlas)
  if useAtlas then
    parts.begin:SetAtlas(atlases.begin, true)
    parts.finish:SetAtlas(atlases.finish, true)
    parts.middle:SetAtlas(atlases.middle, true)
  else
    parts.fill:SetColorTexture(colour[1], colour[2], colour[3], colour[4])
  end
end

--- Three stacked textures like the XML's Begin / Middle / End, or one filled block for the colour
--  fallback. Middle is anchored between the ends and stretches.
local function NewParts(frame, useAtlas)
  local parts = {}
  if useAtlas then
    parts.begin, parts.finish, parts.middle = Texture(frame), Texture(frame), Texture(frame)
    parts.begin:SetPoint("TOPLEFT")
    parts.finish:SetPoint("BOTTOMLEFT")
    parts.middle:SetPoint("TOPLEFT", parts.begin, "BOTTOMLEFT")
    parts.middle:SetPoint("BOTTOMRIGHT", parts.finish, "TOPRIGHT")
  else
    parts.fill = Texture(frame)
    parts.fill:SetAllPoints()
  end
  return parts
end

local function ThumbState(list)
  if list.thumbDown then return "down" end
  if list.thumbOver then return "over" end
  return "up"
end

local function DrawThumb(list)
  local state = ThumbState(list)
  SetParts(list.thumbParts, THUMB_ATLASES[state], FALLBACK_THUMB[state], list.useAtlas)
end

local function DrawArrow(list, which)
  local arrow = list[which .. "Arrow"]
  local state = "up"
  if arrow:IsEnabled() then
    if arrow.pressed then state = "down" elseif arrow.hovered then state = "over" end
  end
  if list.useAtlas then
    arrow.tex:SetAtlas(ARROW_ATLASES[which][state], true)
  else
    local c = FALLBACK_THUMB[state]
    arrow.tex:SetColorTexture(c[1], c[2], c[3], c[4])
  end
  arrow.tex:SetDesaturated(not arrow:IsEnabled())
end

local function TrackHeight(list)
  return math_max(0, list.viewH - 2 * TRACK_INSET)
end

--- The right-stick hint shows only while a stick is attached, an atlas was found and the bar shows.
local function UpdateHint(list)
  list.hint:SetShown(list:IsStickAttached() and list.hintAtlas ~= nil and list.bar:IsShown())
end

--- Redraws the bar from the current offset and sizes: shown only when the content overflows.
local function Refresh(list)
  local maxOffset = ScrollList.MaxOffset(list.contentH, list.viewH)
  local overflow = maxOffset > 0
  list.bar:SetShown(overflow and not list.hidden)
  UpdateHint(list)
  if not overflow or list.hidden then return end
  local trackH = TrackHeight(list)
  local size, pos = ScrollList.Thumb(list.offset, list.contentH, list.viewH, trackH, ScrollList.MIN_THUMB)
  list.thumbSize, list.thumbPos = size, pos
  list.thumb:SetHeight(size)
  list.thumb:ClearAllPoints()
  list.thumb:SetPoint("TOP", list.track, "TOP", 0, -pos)
  list.backArrow:SetEnabled(list.offset > 0)
  list.forwardArrow:SetEnabled(list.offset < maxOffset)
  DrawArrow(list, "back")
  DrawArrow(list, "forward")
end

--- Sets the offset (clamped), redraws and tells the owner when it changed.
local function Apply(list, offset, source)
  offset = Clamp(offset, ScrollList.MaxOffset(list.contentH, list.viewH))
  if offset == list.offset then
    Refresh(list)
    return
  end
  list.offset = offset
  Refresh(list)
  if list.onScroll then list.onScroll(offset, source or "code") end
end

local function Layout(list)
  local view = math_max(0, list.height - list.topInset)
  list.viewH = view
  list.clip:ClearAllPoints()
  list.clip:SetPoint("TOPLEFT", list.parent, "TOPLEFT", list.x, list.y - list.topInset)
  list.clip:SetSize(math_max(0, list.width - ScrollList.RESERVED), view)
  list.bar:SetHeight(view)
  Apply(list, list.offset, "code")
end

local function OnWheel(list, delta)
  if not IsNumber(delta) or delta == 0 then return end
  list:StepRows(delta > 0 and -1 or 1, "mouse") -- wheel up (positive) scrolls towards the top
end

local function StopDrag(list)
  list.thumbDown, list.drag = false, nil
  list.thumb:SetScript("OnUpdate", nil)
  DrawThumb(list)
end

local function CursorY(thumb)
  local _, y = GetCursorPosition()
  return (IsNumber(y) and y or 0) / (thumb:GetEffectiveScale() or 1)
end

--- While the thumb is held: follow the pointer along the track (left button only).
local function DragUpdate(list)
  local drag = list.drag
  if not drag then return end
  if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
    StopDrag(list)
    return
  end
  local pos = drag.startPos + (drag.startY - CursorY(list.thumb)) -- the pointer moves down: y falls
  local maxOffset = ScrollList.MaxOffset(list.contentH, list.viewH)
  Apply(list, ScrollList.OffsetFromThumb(pos, TrackHeight(list), list.thumbSize, maxOffset), "mouse")
end

local function StartDrag(list, button)
  if button ~= "LeftButton" then return end
  list.thumbDown = true
  list.drag = { startY = CursorY(list.thumb), startPos = list.thumbPos or 0 }
  list.thumb:SetScript("OnUpdate", function() DragUpdate(list) end)
  DrawThumb(list)
end

local function NewArrow(list, which, point)
  local arrow = CreateFrame("Button", nil, list.bar)
  arrow:SetSize(ARROW_W, ARROW_H)
  arrow:SetPoint(point)
  arrow.tex = arrow:CreateTexture(nil, "BACKGROUND")
  arrow.tex:SetPoint("CENTER")
  arrow.tex:SetSize(ARROW_W, ARROW_H)
  arrow:SetScript("OnClick", function() list:StepRows(which == "back" and -1 or 1, "mouse") end)
  arrow:SetScript("OnEnter", function() arrow.hovered = true; DrawArrow(list, which) end)
  arrow:SetScript("OnLeave", function() arrow.hovered, arrow.pressed = false, false; DrawArrow(list, which) end)
  arrow:SetScript("OnMouseDown", function() arrow.pressed = true; DrawArrow(list, which) end)
  arrow:SetScript("OnMouseUp", function() arrow.pressed = false; DrawArrow(list, which) end)
  list[which .. "Arrow"] = arrow
end

--- The list's right-stick hint (ScrollList.NewStickHint): parented to our own thumb and centred on
--  it (so it moves with it), one level above it. Hidden until UpdateHint shows it.
local function BuildHint(list)
  local hint = ScrollList.NewStickHint(list.thumb)
  list.hint = hint
  hint:SetPoint("CENTER", list.thumb, "CENTER", 0, 0)
  hint:SetFrameLevel((list.thumb:GetFrameLevel() or 0) + 1)
end

local function BuildBar(list)
  local bar = CreateFrame("Frame", nil, list.parent)
  list.bar = bar
  bar:SetWidth(ScrollList.BAR_WIDTH)
  bar:SetPoint("TOPLEFT", list.clip, "TOPRIGHT", ScrollList.BAR_GAP, 0)
  bar:EnableMouseWheel(true)
  bar:SetScript("OnMouseWheel", function(_, delta) OnWheel(list, delta) end)
  bar:Hide()

  local track = CreateFrame("Frame", nil, bar)
  list.track = track
  track:SetWidth(ScrollList.BAR_WIDTH)
  track:SetPoint("TOP", bar, "TOP", 0, -TRACK_INSET)
  track:SetPoint("BOTTOM", bar, "BOTTOM", 0, TRACK_INSET)
  track:EnableMouse(true)
  SetParts(NewParts(track, list.useAtlas), TRACK_ATLASES, FALLBACK_TRACK, list.useAtlas)

  local thumb = CreateFrame("Button", nil, track)
  list.thumb = thumb
  thumb:SetWidth(ScrollList.BAR_WIDTH)
  thumb:SetHitRectInsets(-4, -4, -4, -4)
  thumb:EnableMouse(true)
  list.thumbParts = NewParts(thumb, list.useAtlas)
  thumb:SetScript("OnEnter", function() list.thumbOver = true; DrawThumb(list) end)
  thumb:SetScript("OnLeave", function() list.thumbOver = false; DrawThumb(list) end)
  thumb:SetScript("OnMouseDown", function(_, button) StartDrag(list, button) end)
  thumb:SetScript("OnMouseUp", function() StopDrag(list) end)
  thumb:SetScript("OnHide", function() StopDrag(list) end)
  DrawThumb(list)

  NewArrow(list, "back", "TOP")
  NewArrow(list, "forward", "BOTTOM")
  BuildHint(list)
end

--- Creates a list under `parent`. opts: x, y (the list's top left from the parent's top left, y
--  usually negative), width (rows plus the bar's reserved room, see ScrollList.RESERVED), height
--  (the whole list area), rowHeight. Nothing is shown until content overflows.
function ScrollList.New(parent, opts)
  opts = opts or {}
  local list = setmetatable({
    parent = parent, x = opts.x or 0, y = opts.y or 0, width = opts.width or 0, height = opts.height or 0,
    rowHeight = opts.rowHeight or 1, topInset = 0, contentH = 0, offset = 0, viewH = 0,
    useAtlas = AllAtlasesKnown(),
  }, List)
  local clip = CreateFrame("Frame", nil, parent)
  list.clip = clip
  clip:SetClipsChildren(true)
  clip:EnableMouseWheel(true)
  clip:SetScript("OnMouseWheel", function(_, delta) OnWheel(list, delta) end)
  BuildBar(list)
  Layout(list)
  return list
end

--- The frame the caller puts its rows in (cuts off what is outside the view).
function List:GetClip() return self.clip end
--- Width the rows have: the list's width minus the bar's reserved room.
function List:GetRowWidth() return math_max(0, self.width - ScrollList.RESERVED) end
function List:GetViewHeight() return self.viewH end
function List:GetOffset() return self.offset end
function List:GetMaxOffset() return ScrollList.MaxOffset(self.contentH, self.viewH) end
function List:GetRowHeight() return self.rowHeight end
function List:IsBarShown() return self.bar:IsShown() end
--- The right-stick hint frame (its texture is `.tex`).
function List:GetStickHint() return self.hint end
--- True when the bar draws with colours because an atlas was missing.
function List:UsesColourFallback() return not self.useAtlas end

--- Calls fn(offset, source) when the offset changes; source is "mouse", "stick" or "code".
function List:SetOnScroll(fn) self.onScroll = fn end

--- The pixel height of one row (used for mouse steps). Ignores anything not above 0.
function List:SetRowHeight(h)
  if IsNumber(h) and h > 0 then self.rowHeight = h end
end

--- Sets the content height; the offset clamps to the new range.
function List:SetContentHeight(h)
  self.contentH = math_max(0, Num(h))
  Apply(self, self.offset, "code")
end

--- Sets the offset (clamped). Redraws the bar and calls the scroll callback when it changed.
function List:SetOffset(px, source) Apply(self, px, source or "code") end

--- Scrolls `rows` rows towards the end (negative: towards the top).
function List:StepRows(rows, source)
  Apply(self, ScrollList.StepOffset(self.offset, rows, self.rowHeight, self:GetMaxOffset()), source or "code")
end

--- Space above the list (the note row): the view starts `px` lower and the bar with it.
function List:SetTopInset(px)
  self.topInset = math_max(0, Num(px))
  Layout(self)
end

--- Resizes the list: total width (including the bar's room) and whole height.
function List:SetSize(width, height)
  self.width, self.height = math_max(0, Num(width)), math_max(0, Num(height))
  Layout(self)
end

--- Shows or hides the whole list (clip frame and bar).
function List:SetShown(shown)
  self.hidden = not shown
  self.clip:SetShown(shown)
  Refresh(self)
end

---------------------------------------------------------------------------
-- Right stick (T4)
---------------------------------------------------------------------------
--- The right stick's top speed from the CVar: GetCVarNumberOrDefault (Blizzard_SharedXMLBase
--  CvarUtil.lua) when it exists, else GetCVar + tonumber, else the default. Each read is under
--  pcall (GetCVarDefault may raise for a CVar it doesn't know); anything not above 0 is ignored.
function ScrollList.ReadStickSpeed()
  local name, value = ScrollList.SCROLL_SPEED_CVAR, nil
  if type(GetCVarNumberOrDefault) == "function" then
    local ok, result = pcall(GetCVarNumberOrDefault, name)
    if ok then value = result end
  end
  if not IsNumber(value) and type(GetCVar) == "function" then
    local ok, result = pcall(GetCVar, name)
    if ok and type(result) == "string" then value = tonumber(result) end
  end
  return ScrollList.ScrollSpeed(value, ScrollList.DEFAULT_STICK_SPEED)
end

--- The right-stick hint's atlas for the active controller icon set: the flat right-stick up/down
--  icon from ControllerUI.LookupAtlas when the client knows it, else HINT_FALLBACK_ATLAS when the
--  client knows that, else nil. Blizzard's globals are read on each call.
function ScrollList.ResolveHintAtlas()
  local ui = ns.ControllerUI
  if type(ui) ~= "table" or type(ui.HasAtlas) ~= "function" then return nil end
  local key = type(GAMEPAD_STICK_RIGHT_VERTICAL) == "string" and GAMEPAD_STICK_RIGHT_VERTICAL
    or ScrollList.HINT_KEY
  local variants = InputDeviceIconVariant
  local flat = type(variants) == "table" and variants.NoShadow or NO_SHADOW_VARIANT
  local atlas = type(ui.LookupAtlas) == "function" and ui.LookupAtlas(key, true, flat) or nil
  if type(atlas) == "string" and ui.HasAtlas(atlas) then return atlas end
  if ui.HasAtlas(ScrollList.HINT_FALLBACK_ATLAS) then return ScrollList.HINT_FALLBACK_ATLAS end
  return nil
end

---------------------------------------------------------------------------
-- Shared right-stick pieces (the List below and spec 021's StickScroll)
---------------------------------------------------------------------------
--- A new right-stick hint under `parent`: an unnamed, template-free, mouse-disabled 32 x 32 frame
--  whose ARTWORK (sublevel 1) texture (`.tex`) reaches HINT_OUTSET px past each edge (48 x 48
--  drawn). Hidden. The caller anchors it, sets its strata / level and decides when it shows.
function ScrollList.NewStickHint(parent)
  local hint = CreateFrame("Frame", nil, parent)
  hint:SetSize(ScrollList.HINT_SIZE, ScrollList.HINT_SIZE)
  hint:EnableMouse(false)
  local out = ScrollList.HINT_OUTSET
  hint.tex = hint:CreateTexture(nil, "ARTWORK", nil, 1)
  hint.tex:SetPoint("TOPLEFT", hint, "TOPLEFT", -out, out)
  hint.tex:SetPoint("BOTTOMRIGHT", hint, "BOTTOMRIGHT", out, -out)
  hint:Hide()
  return hint
end

--- Re-reads the hint atlas (ResolveHintAtlas; the controller may have changed) and puts it on a
--  hint made by NewStickHint. Returns the atlas, or nil when there is none (the texture is then
--  left as it was and the caller keeps the hint hidden).
function ScrollList.ApplyStickHintAtlas(hint)
  local atlas = ScrollList.ResolveHintAtlas()
  if atlas and type(hint) == "table" and hint.tex then hint.tex:SetAtlas(atlas) end
  return atlas
end

local Driver = {}
Driver.__index = Driver

--- One frame of stick input: hands y, speed and elapsed to the owner, never in combat lockdown.
local function DriverUpdate(driver, elapsed)
  local y = driver.y
  if not IsNumber(y) or y == 0 or InCombatLockdown() then return end
  if type(driver.onStep) == "function" then driver.onStep(y, driver.speed, elapsed) end
end

--- The frame whose OnUpdate drives the steps: opts.updateFrame, else the attached frame.
local function UpdateFrame(driver)
  return driver.updateFrame or driver.frame
end

--- Stores the scroll stick's y; the OnUpdate runs only while it is off centre. The script is set
--  or cleared only when y moves between 0 and off centre; the closure is made once per driver.
local function SetDriverY(driver, y)
  local wasMoving = IsNumber(driver.y) and driver.y ~= 0
  driver.y = IsNumber(y) and y or 0
  local moving = driver.y ~= 0
  if moving == wasMoving then return end
  local frame = UpdateFrame(driver)
  if frame then frame:SetScript("OnUpdate", moving and driver.onUpdate or nil) end
end

--- A right-stick driver not tied to a List. opts:
--    onStep(y, speed, elapsed)  called each frame while the camera stick is off centre (not in
--                               combat lockdown); the owner moves its content.
--    updateFrame                the frame whose OnUpdate runs the steps (the List passes its clip
--                               frame). Without it the attached frame's OnUpdate is used, so the
--                               owner must not use that frame's OnUpdate itself.
--    maxSpeed                   overrides the CVar (an Attach argument overrides this).
--  Creates no frame.
function ScrollList.NewStickDriver(opts)
  opts = opts or {}
  local driver = setmetatable({
    onStep = opts.onStep, updateFrame = opts.updateFrame, maxSpeed = opts.maxSpeed, y = 0,
  }, Driver)
  -- The OnGamePadStick handler: returns false for the camera stick and the raw right stick, and
  -- true for any other (which may not let it reach the game: see the top of this file).
  driver.handler = function(_, stick, _, y)
    if stick == ScrollList.STICK_NAME then SetDriverY(driver, y) end
    if ScrollList.CONSUMED_STICKS[stick] then return false end
    return true
  end
  driver.onUpdate = function(_, elapsed) DriverUpdate(driver, elapsed) end
  return driver
end

--- Takes the right stick through `frame` (the owner's shown, unprotected frame; its OnGamePadStick
--  is replaced while attached). The speed is read on every attach: `maxSpeed`, else opts.maxSpeed,
--  else ReadStickSpeed. Attaching again to the same frame keeps the held y; another frame releases
--  the first. Returns false (and does nothing) when `frame` isn't a table.
function Driver:Attach(frame, maxSpeed)
  if type(frame) ~= "table" then return false end
  if self.frame and self.frame ~= frame then self:Detach() end
  self.speed = ScrollList.ScrollSpeed(maxSpeed, nil) or ScrollList.ScrollSpeed(self.maxSpeed, nil)
    or ScrollList.ReadStickSpeed()
  if self.frame ~= frame then
    self.frame, self.y = frame, 0
    frame:SetScript("OnGamePadStick", self.handler)
    frame:EnableGamePadStick(true)
  end
  return true
end

--- Releases the stick: y forgotten, the OnUpdate cleared (always, whatever y was), stick input off
--  on the frame and its handler cleared.
function Driver:Detach()
  local frame, updateFrame = self.frame, UpdateFrame(self)
  self.y = 0
  if updateFrame then updateFrame:SetScript("OnUpdate", nil) end
  self.frame = nil
  if frame then
    frame:EnableGamePadStick(false)
    frame:SetScript("OnGamePadStick", nil)
  end
end

function Driver:IsAttached() return self.frame ~= nil end
--- The camera stick's latest y (0 when centred or released).
function Driver:GetY() return self.y end
--- The top speed read on the last attach (nil before the first).
function Driver:GetSpeed() return self.speed end

---------------------------------------------------------------------------
-- The List's stick
---------------------------------------------------------------------------
--- Re-reads the hint atlas (the controller may have changed) and redraws the hint.
local function ResolveHint(list)
  list.hintAtlas = ScrollList.ApplyStickHintAtlas(list.hint)
  UpdateHint(list)
end

--- One stick step on the list: moves the offset when it can scroll and reports "stick".
local function ListStickStep(list, y, speed, elapsed)
  local maxOffset = list:GetMaxOffset()
  if maxOffset <= 0 then return end
  Apply(list, ScrollList.StickStep(list.offset, y, speed, elapsed, maxOffset), "stick")
end

--- The list's driver, made on first use (its OnUpdate runs on the clip frame).
local function ListDriver(list)
  if not list.stick then
    list.stick = ScrollList.NewStickDriver({
      updateFrame = list.clip,
      onStep = function(y, speed, elapsed) ListStickStep(list, y, speed, elapsed) end,
    })
  end
  return list.stick
end

--- Scrolls the list with the right stick through `frame` (see Driver:Attach). opts.maxSpeed
--  overrides the CVar. Every attach re-reads the right-stick hint's atlas.
function List:AttachStick(frame, opts)
  if type(frame) ~= "table" then return end
  ListDriver(self):Attach(frame, opts and opts.maxSpeed)
  ResolveHint(self)
end

--- Releases the stick (see Driver:Detach), then hides the hint.
function List:DetachStick()
  ListDriver(self):Detach()
  UpdateHint(self)
end

--- True while the right stick is attached.
function List:IsStickAttached() return self.stick ~= nil and self.stick:IsAttached() end
