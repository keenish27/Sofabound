-- The What's New window and /sofa new (spec 041): a smaller Settings window with the notes of WhatsNewNotes.lua.
-- It follows the ring editor's combat and taint rules (RingEditor.lua's header). Never use the list's right-stick
-- scrolling here: its handler stops the player walking.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
-- UIParent is read at call time.

local ControllerUI, ScrollList, Art = ns.ControllerUI, ns.ScrollList, ns.RingEditorArt
local WindowParts = ns.WindowParts

local WhatsNew = {}
ns.WhatsNew = WhatsNew

local NAME = "SofaboundWhatsNewWindow"
local TITLE = "What's New in Sofabound"
local COMBAT_TEXT = "What's New can be opened after combat."
local PORTRAIT = "Interface\\AddOns\\Sofabound\\Media\\Icon"

-- UI units from the window's top left, y down.
local WIDTH, HEIGHT = 460, 380
local VERSION = { x = 66, y = 34, w = 380, h = 16 }
local LIST = { x = 24, y = 72, w = 420, h = 264 }
local CLOSE = { x = 170, y = 353, w = 120, h = 22 }
local TEXT_GAP, NOTE_GAP = 4, 14 -- from a heading to its text, and from that to the next heading
local TEXT_SPACING = 2
local SCROLL_STEP = 60
local SOUNDS = { open = "IG_CHARACTER_INFO_OPEN", close = "IG_CHARACTER_INFO_CLOSE" }

-- LB, RB, Left and Right do nothing, but are taken so they don't reach the action bar.
local BINDINGS = {
  { key = "PAD1", input = "A", suffix = "A" },
  { key = "PAD2", input = "B", suffix = "B" },
  { key = "PADLSHOULDER", input = "LB", suffix = "LB" },
  { key = "PADRSHOULDER", input = "RB", suffix = "RB" },
  { key = "PADDUP", input = "UP", suffix = "Up" },
  { key = "PADDDOWN", input = "DOWN", suffix = "Down" },
  { key = "PADDLEFT", input = "LEFT", suffix = "Left" },
  { key = "PADDRIGHT", input = "RIGHT", suffix = "Right" },
}

local frame, keys, list, content
local notes = {} -- { heading, text } font strings, made when first needed, then reused

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
--- The glow and the A icon.
local function DrawFocus(focused)
  if frame.glow then Art.ShowGlow(frame.glow, focused) end
  WindowParts.DrawButtonIcon(frame.bottomClose, focused)
end

--- Takes the keys back and redraws the looks. Does nothing while hidden.
local function Redraw()
  if not WhatsNew.IsShown() then return end
  if frame:IsVisible() then keys.Bind() end -- does nothing without focus
  DrawFocus(frame:IsVisible() and ControllerUI.IsGamepadStyle() and ns.WindowFocus.HasFocus(frame))
end

local function NewNoteText(font)
  local text = content:CreateFontString(nil, "ARTWORK", font)
  text:SetJustifyH("LEFT")
  text:SetWidth(list:GetRowWidth()) -- before any GetStringHeight, which needs it to wrap
  return text
end

local function NewNote()
  local note = { heading = NewNoteText("GameFontNormalLarge"), text = NewNoteText("GameFontHighlight") }
  note.text:SetSpacing(TEXT_SPACING)
  return note
end

--- Puts `text` in `region` at `y` below the content's top. Returns where it ends.
local function PlaceText(region, text, y)
  region:SetText(text)
  region:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
  region:Show()
  return y + region:GetStringHeight()
end

--- Writes the notes and measures them. Call with the window shown.
local function DrawNotes()
  local source, height = ns.WhatsNewNotes.NOTES, 0
  frame.version:SetText("Version " .. source.version)
  for i, data in ipairs(source) do
    notes[i] = notes[i] or NewNote()
    height = PlaceText(notes[i].heading, data.heading, i == 1 and 0 or height + NOTE_GAP)
    height = PlaceText(notes[i].text, data.text, height + TEXT_GAP)
  end
  for i = #source + 1, #notes do
    notes[i].heading:Hide()
    notes[i].text:Hide()
  end
  content:SetHeight(height)
  list:SetContentHeight(height)
end

---------------------------------------------------------------------------
-- Input
---------------------------------------------------------------------------
--- A controller key, or the Close button. Keys bound in lockdown still arrive, also after the window hid.
local function OnInput(input)
  if not WhatsNew.IsShown() or InCombatLockdown() then return end
  if input == "A" or input == "B" then
    WhatsNew.Close()
  elseif input == "UP" then
    list:StepRows(-1)
  elseif input == "DOWN" then
    list:StepRows(1)
  end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function OnShow()
  Art.PlaySound(SOUNDS.open)
  ns.WindowFocus.Join(frame) -- before the keys, so ours are set last
  keys.ClearPressed()
  Redraw()
end

--- Every close ends here, also when only the parent hides (Alt-Z).
local function OnHide()
  Art.PlaySound(SOUNDS.close)
  keys.ClearPressed()
  keys.Unbind()
  ns.WindowFocus.Leave(frame)
  DrawFocus(false)
end

local function Place(region, at)
  region:SetSize(at.w, at.h)
  region:SetPoint("TOPLEFT", frame, "TOPLEFT", at.x, -at.y)
end

local function DrawPortrait()
  if not frame.templated then return end
  if not pcall(frame.SetPortraitToAsset, frame, PORTRAIT) then
    frame:SetPortraitToAsset(ns.RingEditor.FALLBACK_PORTRAIT_ICON)
  end
end

local function NewVersionLine()
  frame.version = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  frame.version:SetJustifyH("LEFT")
  Place(frame.version, VERSION)
end

local function PlaceContent(offset)
  content:SetPoint("TOPLEFT", list:GetClip(), "TOPLEFT", 0, offset)
end

local function NewList()
  list = ScrollList.New(frame, { x = LIST.x, y = -LIST.y, width = LIST.w, height = LIST.h, rowHeight = SCROLL_STEP })
  content = CreateFrame("Frame", nil, list:GetClip())
  content:SetSize(list:GetRowWidth(), 1)
  PlaceContent(0)
  list:SetOnScroll(PlaceContent)
  frame.list, frame.notes = list, notes
end

local function NewBottomClose()
  local text = ns.RingBarLayout.Text(_G, "CLOSE", "Close")
  frame.bottomClose = WindowParts.NewRedButton(frame, CLOSE.w, CLOSE.h, text)
  Place(frame.bottomClose, CLOSE)
  WindowParts.AddKeyIcon(frame.bottomClose, "PAD1", "A")
  frame.bottomClose:SetScript("OnClick", function() OnInput("A") end)
end

local function NewKeys()
  local owner = CreateFrame("Frame", nil, frame)
  owner:EnableMouse(false)
  frame.keyOwner = owner
  keys = ns.WindowKeys.New({
    owner = owner, prefix = "SofaboundWhatsNew_Key", bindings = BINDINGS, release = { A = true, B = true },
    onInput = OnInput, window = frame,
  })
  ns.WindowFocus.Register(frame, function(focused)
    keys.ClearPressed()
    if not focused then keys.Unbind() end
    Redraw() -- binds the keys while focused
  end)
end

local function CreateWindow()
  local parent = type(UIParent) == "table" and UIParent or nil
  frame = WindowParts.NewFromTemplate("Frame", NAME, parent, WindowParts.WINDOW_TEMPLATE)
  frame:Hide()
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
  WindowParts.RaiseWindow(frame)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  WindowParts.DrawWindow(frame, TITLE, function() WhatsNew.Close() end)
  DrawPortrait()
  WindowParts.AddFocusGlow(frame)
  frame.notesInset = WindowParts.NewInset(frame, 8, -60, 444, 288)
  NewVersionLine()
  NewList()
  NewBottomClose()
  NewKeys()
  frame:SetScript("OnShow", OnShow)
  frame:SetScript("OnHide", OnHide)
  WindowParts.AddToSpecialFrames(NAME)
end

---------------------------------------------------------------------------
-- Open / close
---------------------------------------------------------------------------
--- Why the window can't open now, or nil. Open doesn't show it: the caller does.
function WhatsNew.Refusal()
  if ns.WindowFocus.InCombat() then return COMBAT_TEXT end
  return nil
end

--- Opens at the top of the notes, or leaves an open window as it is. Returns true when the window is shown.
function WhatsNew.Open()
  if WhatsNew.Refusal() then return false end
  if WhatsNew.IsShown() then return true end
  -- Before this window shows: two visible key sets would take the keys from each other.
  if ns.RingEditor then ns.RingEditor.Close() end
  if ns.SettingsWindow then ns.SettingsWindow.Close() end
  ns.Ring.CloseAll()
  if not frame then CreateWindow() end
  frame:Show()
  DrawNotes()
  list:SetOffset(0) -- not in OnShow: a window that comes back with its parent keeps its place
  return true
end

function WhatsNew.Close()
  if WhatsNew.IsShown() then frame:Hide() end
end

function WhatsNew.IsShown()
  return frame ~= nil and frame:IsShown() and true or false
end

--- Whether the window has the controller keys: shown and focused. Other modules leave the keys alone then.
function WhatsNew.HoldsKeys()
  return WhatsNew.IsShown() and ns.WindowFocus.HasFocus(frame)
end

---------------------------------------------------------------------------
-- Events and /sofa new
---------------------------------------------------------------------------
--- Combat and loading screens, the only closes that aren't the player's.
local function CloseForGame() WhatsNew.Close() end

ns.OnCombatStart(CloseForGame)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", Redraw)
-- Unverified on Forever: an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "LOADING_SCREEN_ENABLED", CloseForGame)
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", Redraw)

ns.RegisterSlashCommand("new", function()
  local why = WhatsNew.Refusal()
  if why then ns.Print(why) else WhatsNew.Open() end
end, "Open the What's New window")
