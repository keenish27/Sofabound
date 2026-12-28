-- The What's New window and /sofa new (spec 041): a smaller Settings window with the notes of WhatsNewNotes.lua.
-- It follows the ring editor's combat and taint rules (RingEditor.lua's header). Never use the list's right-stick
-- scrolling here: its handler stops the player walking.
local _, ns = ...

local ipairs, pairs, pcall = ipairs, pairs, pcall
local min = math.min
local InCombatLockdown, CreateFrame, GetTime = InCombatLockdown, CreateFrame, GetTime
-- UIParent, C_Timer, IsKeyDown and ns.SettingsData (it loads later) are read at call time.

local ControllerUI, ScrollList, Art = ns.ControllerUI, ns.ScrollList, ns.RingEditorArt
local WindowParts = ns.WindowParts

local WhatsNew = {}
ns.WhatsNew = WhatsNew

local NAME = "SofaboundWhatsNewWindow"
local TITLE = "What's New in Sofabound"
local COMBAT_TEXT = "What's New can be opened after combat."

-- UI units from the window's top left, y down.
local WIDTH, HEIGHT = 460, 380
local VERSION = { x = 66, y = 34, w = 380, h = 16 }
local LIST = { x = 24, y = 72, w = 420, h = 264 }
local CLOSE = { x = 324, y = 353, w = 120, h = 22 }
local X_ICON = { x = 14, y = 355.5, w = ControllerUI.BUTTON_ICON_SIZE, h = ControllerUI.BUTTON_ICON_SIZE }
-- The checkbox's mouse area, as wide as its text needs. boxX and textX are from its left edge.
local CHECK = { x = 32, y = 352, h = 24, boxX = 2, boxW = 24, boxH = 23, textX = 29, maxTextW = 251, padRight = 4 }
local CHECK_TEXT, CHECK_FONT = "Don't Show After Updates", "GameFontNormal"
local BAND_COLOR = { 1, 1, 1, 0.1 } -- as Settings' rows
local TEXT_GAP, NOTE_GAP = 4, 14 -- from a heading to its text, and from that to the next heading
local TEXT_SPACING = 2
local SCROLL_STEP = 60
local SETTINGS_ROW = "whatsNew" -- the button row in SettingsData.lua that opens this window
local SHOW_SETTING = "whatsNew.enabled" -- the setting's row there. The checkbox shows its opposite.
-- Seconds A, B and X must be left alone before they, Close and the checkbox work, when it opens by itself.
local GUARD = 1
local GUARD_KEYS = { A = "PAD1", B = "PAD2", X = "PAD3" }
local SOUNDS = { open = "IG_CHARACTER_INFO_OPEN", close = "IG_CHARACTER_INFO_CLOSE",
  on = "IG_MAINMENU_OPTION_CHECKBOX_ON", off = "IG_MAINMENU_OPTION_CHECKBOX_OFF" }

-- LB, RB, Left and Right do nothing, but are taken so they don't reach the action bar.
-- X is added to a copy: Settings uses the shared list too.
local BINDINGS = { { key = "PAD3", input = "X", suffix = "X" } }
for _, binding in ipairs(ns.WindowKeys.STANDARD_BINDINGS) do BINDINGS[#BINDINGS + 1] = binding end

local frame, keys, list, content
local notes = {} -- { heading, text } font strings, made when first needed, then reused
-- { byItself, guarded, touchedAt, fromSettings, fromEditor } from an opening until its close is reported, else nil.
-- A new table each time, so a late timer can tell its own opening. The last two are the way back.
local opening

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function IsGuarded() return opening ~= nil and opening.guarded end

--- Whether Show What's New is off.
local function IsTicked()
  local data = ns.SettingsData
  return not data.Get(data.Row(SHOW_SETTING))
end

--- The checkbox and its X icon. The icon isn't part of the checkbox, so hiding it moves nothing.
local function DrawCheckbox(enabled, iconShown)
  local checkbox, icon = frame.checkbox, frame.checkIcon
  WindowParts.DrawCheck(checkbox.check, IsTicked(), enabled)
  WindowParts.DrawLabel(checkbox.label, CHECK_FONT, enabled)
  checkbox:SetWidth(CHECK.textX + min(checkbox.label:GetStringWidth(), CHECK.maxTextW) + CHECK.padRight)
  icon:SetShown(iconShown)
  if iconShown then ControllerUI.SetIconLook(icon, true) end -- re-read: the controller may have changed
end

--- The glow, and Close and the checkbox with their key icons.
local function DrawFocus(focused)
  if frame.glow then Art.ShowGlow(frame.glow, focused) end
  local button, enabled = frame.bottomClose, not IsGuarded()
  button:SetEnabled(enabled)
  if not button.templated then button.label:SetAlpha(enabled and 1 or 0.4) end
  WindowParts.DrawButtonIcon(button, focused and enabled)
  DrawCheckbox(enabled, focused and enabled)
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
--- A, B and Close: the only closes that go back to Settings, when its button opened this window.
local function CloseAndGoBack()
  local from = opening -- closing forgets it
  WhatsNew.Close()
  if from and from.fromSettings then ns.SettingsWindow.Open(from.fromEditor, SETTINGS_ROW) end
end

--- Turns Show What's New off or on. The window stays open.
local function Toggle()
  local data = ns.SettingsData
  local row = data.Row(SHOW_SETTING)
  if data.Set(row, not data.Get(row)) then Art.PlaySound(IsTicked() and SOUNDS.on or SOUNDS.off) end
  Redraw()
end

--- A controller key, Close or the checkbox. Keys bound in lockdown still arrive, also after the window hid.
local function OnInput(input)
  if not WhatsNew.IsShown() or InCombatLockdown() then return end
  if input == "A" or input == "B" then
    if not IsGuarded() then CloseAndGoBack() end
  elseif input == "X" then
    if not IsGuarded() then Toggle() end
  elseif input == "UP" then
    list:StepRows(-1)
  elseif input == "DOWN" then
    list:StepRows(1)
  end
end

local function OnTouch()
  if opening then opening.touchedAt = GetTime() end
end

--- Whether A, B or X is down. The key itself is read too: a release can go elsewhere, and Close would stay grey.
local function IsHeld()
  for input, key in pairs(GUARD_KEYS) do
    if keys.IsPressed(input) then
      local ok, down = pcall(IsKeyDown, key)
      if not (ok and down == false) then return true end
    end
  end
  return false
end

--- Greys Close and the checkbox until A, B and X have been left alone for GUARD seconds, so mashing can't close the
-- window unread or change the setting.
-- Called again while it's grey, it only starts that time over: one timer per opening.
local function StartGuard()
  local mine = opening
  OnTouch()
  if mine.guarded then return end
  mine.guarded = true
  local function Check()
    if opening ~= mine then return end
    if IsHeld() then OnTouch() end
    local left = mine.touchedAt + GUARD - GetTime()
    if left > 0.001 then return C_Timer.After(left, Check) end -- not 0: rounding
    mine.guarded = false
    keys.ClearPressed() -- one whose release was lost
    Redraw()
  end
  C_Timer.After(GUARD, Check)
end

--- The login's loading screen ended after the window opened by itself, so the player sees it only now.
function WhatsNew.RestartGuard()
  if not (opening and opening.byItself and WhatsNew.IsShown()) then return end
  StartGuard()
  Redraw()
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
--- Tells WhatsNewLogin.lua about a close, once per opening. `reason` is "combat", "loading" or nil for the player.
local function ReportClose(reason)
  if not opening then return end
  local byItself = opening.byItself
  opening = nil
  WhatsNew.OnClosed(reason, byItself)
end

--- Alt-Z hides the parent before the window, a movie only the parent: a frame later they can be told apart.
local function ReportIfClosedToo()
  local mine = opening
  C_Timer.After(0, function()
    if opening == mine and not WhatsNew.IsShown() then ReportClose() end
  end)
end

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
  if WhatsNew.IsShown() then ReportIfClosedToo() else ReportClose() end
end

local function Place(region, at)
  region:SetSize(at.w, at.h)
  region:SetPoint("TOPLEFT", frame, "TOPLEFT", at.x, -at.y)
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
  local text = ns.Util.Text(_G, "CLOSE", "Close")
  frame.bottomClose = WindowParts.NewRedButton(frame, CLOSE.w, CLOSE.h, text)
  Place(frame.bottomClose, CLOSE)
  WindowParts.AddKeyIcon(frame.bottomClose, "PAD1", "A")
  frame.bottomClose:SetScript("OnClick", function() OnInput("A") end)
end

local function NewCheckbox()
  local checkbox = CreateFrame("Button", nil, frame)
  checkbox:SetHeight(CHECK.h) -- its width follows the text, in DrawCheckbox
  checkbox:SetPoint("TOPLEFT", frame, "TOPLEFT", CHECK.x, -CHECK.y)
  checkbox.band = checkbox:CreateTexture(nil, "BACKGROUND")
  checkbox.band:SetAllPoints()
  WindowParts.SetColor(checkbox.band, BAND_COLOR)
  checkbox.band:Hide()
  checkbox.check = WindowParts.NewCheck(checkbox, CHECK.boxW, CHECK.boxH)
  checkbox.check:SetPoint("LEFT", checkbox, "LEFT", CHECK.boxX, 0)
  checkbox.label = checkbox:CreateFontString(nil, "ARTWORK", CHECK_FONT)
  checkbox.label:SetPoint("LEFT", checkbox, "LEFT", CHECK.textX, 0)
  checkbox.label:SetJustifyH("LEFT")
  checkbox.label:SetMaxLines(1)
  checkbox.label:SetWidth(CHECK.maxTextW)
  checkbox.label:SetText(CHECK_TEXT)
  WindowParts.AddHover(checkbox, WindowParts.DrawBand)
  checkbox:SetScript("OnClick", function() OnInput("X") end)
  frame.checkbox = checkbox
  frame.checkIcon = ControllerUI.NewKeyIcon(nil, frame, "PAD3", "X", ControllerUI.BUTTON_ICON_SIZE, true)
  Place(frame.checkIcon, X_ICON)
end

local function NewKeys()
  local owner = CreateFrame("Frame", nil, frame)
  owner:EnableMouse(false)
  frame.keyOwner = owner
  keys = ns.WindowKeys.New({
    owner = owner, prefix = "SofaboundWhatsNew_Key", bindings = BINDINGS,
    release = { A = true, B = true, X = true }, onInput = OnInput, onTouch = OnTouch, window = frame,
  })
  ns.WindowFocus.Register(frame, function(focused)
    keys.ClearPressed()
    if not focused then keys.Unbind() end
    Redraw() -- binds the keys while focused
  end)
end

local function CreateWindow()
  frame = WindowParts.NewWindow(NAME, WIDTH, HEIGHT, TITLE, function() WhatsNew.Close() end)
  WindowParts.DrawAddonPortrait(frame)
  frame.notesInset = WindowParts.NewInset(frame, 8, -60, 444, 288)
  NewVersionLine()
  NewList()
  NewBottomClose()
  NewCheckbox()
  NewKeys()
  frame:SetScript("OnShow", OnShow)
  frame:SetScript("OnHide", OnHide)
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
-- `byItself`: not opened by the player, so A, B, X, Close and the checkbox wait (StartGuard).
function WhatsNew.Open(byItself)
  if WhatsNew.Refusal() then return false end
  if WhatsNew.IsShown() then return true end
  ns.OwnWindows.CloseOthers("WhatsNew")
  ns.Ring.CloseAll()
  if not frame then CreateWindow() end
  opening = { byItself = byItself == true, guarded = false } -- before OnShow, which draws the button
  if byItself then StartGuard() end
  frame:Show()
  DrawNotes()
  list:SetOffset(0) -- not in OnShow: a window that comes back with its parent keeps its place
  return true
end

--- Settings' button. A, B and Close then go back to it, and B there to the ring editor if it came from that.
function WhatsNew.OpenFromSettings()
  local fromEditor = ns.SettingsWindow.CameFromEditor() -- opening closes Settings, which forgets it
  if WhatsNew.Open() then opening.fromSettings, opening.fromEditor = true, fromEditor end
end

function WhatsNew.Close()
  if not WhatsNew.IsShown() then return end
  frame:Hide()
  ReportClose() -- OnHide doesn't run when the parent was already hidden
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
--- Combat and loading screens, the only closes that don't count as the player's.
local function CloseForGame(reason)
  if not WhatsNew.IsShown() then return end
  ReportClose(reason) -- before OnHide, which reports the player's
  WhatsNew.Close()
end

ns.OnCombatStart(function() CloseForGame("combat") end)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", Redraw)
-- Unverified on Forever: an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "LOADING_SCREEN_ENABLED", function() CloseForGame("loading") end)
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", Redraw)

ns.RegisterSlashCommand("new", function()
  local why = WhatsNew.Refusal()
  if why then ns.Print(why) else WhatsNew.Open() end
end, "Open the What's New window")
