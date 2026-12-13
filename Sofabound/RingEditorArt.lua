-- Drawing and sound helpers the ring editor's windows share (spec 033, "Art table" and "Focus glow"). No state:
-- the caller passes the atlas names, and only plain Sofabound frames and textures are made.
-- Needs ControllerUI.lua and ChoiceBox.lua.
local _, ns = ...

local pairs, type, pcall, max = pairs, type, pcall, math.max
local CreateFrame = CreateFrame

local ControllerUI, ChoiceBox = ns.ControllerUI, ns.ChoiceBox

local RingEditorArt = {}
ns.RingEditorArt = RingEditorArt

--- What a window shows when its border atlases are missing: Blizzard's inset panel over black.
RingEditorArt.FALLBACK = { template = "InsetFrameTemplate", color = { 0, 0, 0, 0.8 } }

-- Below Blizzard's lowest background (-5), so a glow at a frame's own level never covers its art.
local GLOW_SUBLEVEL, BLACK_SUBLEVEL = -8, -7

local CORNERS = {
  topLeft = "TOPLEFT", topRight = "TOPRIGHT", bottomLeft = "BOTTOMLEFT", bottomRight = "BOTTOMRIGHT",
}
-- Each edge fills the gap between two corners.
local EDGES = {
  top = { from = "topLeft", to = "topRight", across = true },
  bottom = { from = "bottomLeft", to = "bottomRight", across = true },
  left = { from = "topLeft", to = "bottomLeft" },
  right = { from = "topRight", to = "bottomRight" },
}

local function HasAll(atlases)
  for key in pairs(CORNERS) do
    if not ControllerUI.HasAtlas(atlases[key]) then return false end
  end
  for key in pairs(EDGES) do
    if not ControllerUI.HasAtlas(atlases[key]) then return false end
  end
  return true
end

local function LevelBelow(frame) return max(0, (frame:GetFrameLevel() or 0) - 1) end

--- A border on `frame` from eight atlases: `topLeft`, `topRight`, `bottomLeft`, `bottomRight`, `top`,
--  `bottom`, `left`, `right`. Returns its textures by those keys. If any atlas is missing, it makes
--  nothing and returns false, and the caller draws NewFallback instead.
function RingEditorArt.NewBorder(frame, atlases)
  if not HasAll(atlases) then return false end
  local pieces = {}
  for key, point in pairs(CORNERS) do
    local corner = frame:CreateTexture(nil, "BORDER")
    corner:SetPoint(point, frame, point, 0, 0)
    corner:SetAtlas(atlases[key], true)
    pieces[key] = corner
  end
  for key, edge in pairs(EDGES) do
    local from, to = CORNERS[edge.from], CORNERS[edge.to]
    local piece = frame:CreateTexture(nil, "BORDER")
    piece:SetPoint(from, pieces[edge.from], to, 0, 0)
    piece:SetPoint(to, pieces[edge.to], from, 0, 0)
    piece:SetHorizTile(edge.across == true)
    piece:SetVertTile(not edge.across)
    piece:SetAtlas(atlases[key], true) -- the atlas size gives the thickness, the two points the length
    pieces[key] = piece
  end
  return pieces
end

--- Fills `frame` with FALLBACK, one level below it so the frame's own text shows on top.
function RingEditorArt.NewFallback(frame)
  local fallback = RingEditorArt.FALLBACK
  local art = ControllerUI.TryCreateFrame("Frame", nil, frame, fallback.template, nil)
  art:SetAllPoints()
  art:SetFrameLevel(LevelBelow(frame))
  art.black = art:CreateTexture(nil, "BACKGROUND", nil, BLACK_SUBLEVEL)
  art.black:SetAllPoints()
  local color = fallback.color
  art.black:SetColorTexture(color[1], color[2], color[3], color[4])
  return art
end

--- A hidden, mouse-off focus glow under `parent`, placed around `anchor`. `spec` has `atlas`, `scale`
--  (the texture's), the offsets `left`, `top`, `right`, `bottom`, and optionally `level` (default: one
--  below the anchor). With the atlas missing it has no texture and never shows.
function RingEditorArt.NewFocusGlow(parent, anchor, spec)
  local glow = CreateFrame("Frame", nil, parent)
  glow:Hide()
  glow:EnableMouse(false)
  glow:SetFrameLevel(spec.level or LevelBelow(anchor))
  glow:SetPoint("TOPLEFT", anchor, "TOPLEFT", spec.left, spec.top)
  glow:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", spec.right, spec.bottom)
  if ControllerUI.HasAtlas(spec.atlas) then
    glow.texture = glow:CreateTexture(nil, "BACKGROUND", nil, GLOW_SUBLEVEL)
    glow.texture:SetScale(spec.scale)
    glow.texture:SetAllPoints()
    glow.texture:SetAtlas(spec.atlas)
  end
  return glow
end

--- Shows or hides a glow. The player's focus color is read at every show. Callers pass
--  ControllerUI.IsGamepadStyle(), asked at every draw.
function RingEditorArt.ShowGlow(glow, shown)
  if not (shown and glow.texture) then
    glow:Hide()
    return
  end
  glow.texture:SetVertexColor(ChoiceBox.FocusColor())
  glow:Show()
end

--- A bottom-strip button's width: its text plus 40, at least 80 (Blizzard's fit rule).
function RingEditorArt.ButtonWidth(textWidth)
  return max(80, (type(textWidth) == "number" and textWidth or 0) + 40)
end

--- Plays the SOUNDKIT sound called `name`. Does nothing without PlaySound or that sound, and never raises.
function RingEditorArt.PlaySound(name)
  local play, kit = PlaySound, SOUNDKIT
  local id = type(kit) == "table" and kit[name] or nil
  if type(play) == "function" and id ~= nil then pcall(play, id) end
end
