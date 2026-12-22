-- `/sofa settings`, and the page in Options > AddOns whose one button opens the Settings window (spec 038).
-- The only file that names Blizzard's Options window or hides a UI panel. No Settings dropdowns: they gave
-- blocked-action messages (docs/client-facts.md).
local _, ns = ...

local pcall, type = pcall, type
local InCombatLockdown = InCombatLockdown
-- Blizzard's Settings API and Options window are read at call time.

local CATEGORY_NAME = "Sofabound"
local ROW_NAME, ROW_BUTTON = "Sofabound Settings", "Open Settings"
local UNAPPLIED_TEXT = "Apply or cancel your Options changes first."

---------------------------------------------------------------------------
-- The Options page
---------------------------------------------------------------------------
--- Red text; chat without RingBarActions.
local function ShowError(text)
  local actions = ns.RingBarActions
  if type(actions) == "table" and type(actions.ShowError) == "function" then
    actions.ShowError(text)
  else
    ns.Print(text)
  end
end

--- The button's click, called by Blizzard's Options window. In combat it only shows the refusal; every
-- refusal leaves Options open.
local function OnOpenSettings()
  local window = ns.SettingsWindow
  if InCombatLockdown() then
    ShowError(window.Refusal())
    return
  end
  local panel = SettingsPanel
  local shown = type(panel) == "table" and type(HideUIPanel) == "function" and type(panel.IsShown) == "function"
    and panel:IsShown()
  -- Blizzard's own Close asks about unapplied changes; hiding the panel would drop them silently.
  if shown and type(panel.HasUnappliedSettings) == "function" and panel:HasUnappliedSettings() then
    ShowError(UNAPPLIED_TEXT)
    return
  end
  local why = window.Refusal()
  if why then
    ShowError(why)
    return
  end
  -- Out of combat only: Blizzard's own OnHide, which flushes the panel and saves key bindings, runs
  -- inside this call, so it could spread taint.
  if shown then HideUIPanel(panel) end
  window.Open()
end

--- Raises on any problem. RegisterAddOnCategory comes last, so a page never shows half built.
local function BuildPage()
  -- The last argument, addSearchTags, must not be nil: Blizzard asserts it.
  local row = CreateSettingsButtonInitializer(ROW_NAME, ROW_BUTTON, OnOpenSettings, nil, false)
  local category, layout = Settings.RegisterVerticalLayoutCategory(CATEGORY_NAME)
  -- A failed call can hand back the previous call's result, another addon's category, instead of raising.
  if type(row) ~= "table" or category:GetName() ~= CATEGORY_NAME then error("page not created") end
  layout:AddInitializer(row)
  Settings.RegisterAddOnCategory(category)
end

ns.OnInitialize(function()
  pcall(BuildPage) -- without Blizzard's API there's no page, and the other ways in still work
  -- Applies the saved values to windows that were already loaded.
  ns.TabSwitch.SettingsChanged()
end)

---------------------------------------------------------------------------
-- /sofa settings
---------------------------------------------------------------------------
ns.RegisterSlashCommand("settings", function()
  local why = ns.SettingsWindow.Refusal()
  if why then
    ns.Print(why)
  else
    ns.SettingsWindow.Open()
  end
end, "Open the Sofabound settings window")
