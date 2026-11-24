-- Shows "Welcome to Couchcraft!" near the top of the screen once per session, on the
-- initial login only, then fades it out. Plain non-secure frame; no Blizzard frames used.
local _, ns = ...

local CreateFrame, UIParent = CreateFrame, UIParent

local WELCOME_TEXT = "Welcome to Couchcraft!"
local FONT_TEMPLATE = "GameFontNormalHuge" -- unverified on Forever; checked in game
local TOP_OFFSET = -120  -- roughly where zone-change text appears
local HOLD_SECONDS = 5
local FADE_SECONDS = 1

ns.Welcome = { frame = nil }

local shownThisSession = false

local function CreateWelcomeFrame()
  local frame = CreateFrame("Frame", nil, UIParent)
  frame:SetPoint("TOP", UIParent, "TOP", 0, TOP_OFFSET)
  frame:SetSize(512, 64)
  frame:EnableMouse(false)

  local text = frame:CreateFontString(nil, "OVERLAY", FONT_TEMPLATE)
  text:SetPoint("CENTER", frame, "CENTER", 0, 0)
  text:SetJustifyH("CENTER")
  text:SetText(WELCOME_TEXT)
  frame.text = text

  local fadeOut = frame:CreateAnimationGroup()
  local fade = fadeOut:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  fade:SetStartDelay(HOLD_SECONDS)
  fade:SetDuration(FADE_SECONDS)
  fade:SetOrder(1)
  fadeOut:SetToFinalAlpha(true)
  fadeOut:SetScript("OnFinished", function() frame:Hide() end)
  frame.fadeOut = fadeOut

  frame:Hide()
  return frame
end

local function ShowWelcome()
  local frame = ns.Welcome.frame
  if not frame then
    frame = CreateWelcomeFrame()
    ns.Welcome.frame = frame
  end
  frame.fadeOut:Stop()
  frame:SetAlpha(1)
  frame:Show()
  frame.fadeOut:Play()
end

ns.RegisterEvent("PLAYER_ENTERING_WORLD", function(isInitialLogin)
  if isInitialLogin ~= true or shownThisSession then
    return
  end
  shownThisSession = true
  ShowWelcome()
end)
