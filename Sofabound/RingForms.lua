-- Macro texts that turn Stealth and forms off, and leave a form before mounting (spec 044). Reads the
-- game only. Names come from the game, never from saved data, so nothing saved can get into a text.
local _, ns = ...

local type, pcall, select = type, pcall, select

local RingForms = {}
ns.RingForms = RingForms

local PROWL, BEAR, DIRE_BEAR = 5215, 5487, 9634
-- Per class: the ability that comes off by name, and the condition that's true while it's off. Druid forms
-- are found among the known ones.
local ABILITIES = {
  ROGUE = { id = 1784, off = "noform" }, -- Stealth
  SHAMAN = { id = 2645, off = "noform" }, -- Ghost Wolf
  PRIEST = { id = 15473, off = "noform" }, -- Shadowform
  DRUID = { id = PROWL, off = "nostealth" }, -- not a form to the game
}

local waiting = {} -- spell IDs whose name was missing

-- Result `n` of api(...) when it has type `kind` and isn't secret, else nil.
local function Read(kind, n, api, ...)
  if type(api) ~= "function" then
    return nil
  end
  local ok, value = pcall(function(...) return (select(n, api(...))) end, ...)
  if not ok or (type(issecretvalue) == "function" and issecretvalue(value)) then
    return nil
  end
  return type(value) == kind and value or nil
end

local function PlayerClass()
  return Read("string", 2, UnitClass, "player")
end

-- The spell's name, or nil. A missing one is asked for, once per ID.
local function SpellName(id)
  local name = Read("string", 1, type(C_Spell) == "table" and C_Spell.GetSpellName, id)
  if name and name ~= "" then
    return name
  end
  if not waiting[id] then
    waiting[id] = true
    ns.RingDisplay.RequestSpellData(id)
  end
  return nil
end

-- The number of the known druid form with this name, or nil.
local function FormNumber(name)
  for i = 1, Read("number", 1, GetNumShapeshiftForms) or 0 do
    local id = Read("number", 4, GetShapeshiftFormInfo, i)
    if id and SpellName(id) == name then
      return i
    end
  end
  return nil
end

-- Cast first, cancel last: a cancel works at once, so a cast after it would turn the ability on again.
local function ToggleText(name, off, cancel)
  return "/cast [" .. off .. "] " .. name .. "\n/stopmacro [" .. off .. "]\n" .. cancel
end

-- Dire Bear Form acts as a rank of Bear Form but has its own name.
local function DruidFormText(name)
  if name == SpellName(BEAR) then
    local direBear = SpellName(DIRE_BEAR)
    local number = direBear and FormNumber(direBear)
    if number then
      return ToggleText(direBear, "noform:" .. number, "/cancelform")
    end
  end
  local number = FormNumber(name)
  return number and ToggleText(name, "noform:" .. number, "/cancelform")
end

--- The macro text for a spell slice, or nil to cast it by its ID.
function RingForms.MacroText(spellID)
  local class = PlayerClass()
  local ability = class and ABILITIES[class]
  local name = ability and SpellName(spellID)
  if not name then
    return nil
  end
  if name == SpellName(ability.id) then
    return ToggleText(name, ability.off, "/cancelaura " .. name)
  end
  return class == "DRUID" and DruidFormText(name) or nil
end

--- The text a mount pick runs first, or nil for a class that needn't leave a form. The shaman's has both
-- ways out: which one ends Ghost Wolf is untested (spec 044).
function RingForms.LeaveText()
  local class = PlayerClass()
  if class ~= "DRUID" and class ~= "SHAMAN" then
    return nil
  end
  local text = "/cancelform [form,nocombat]"
  local ghostWolf = class == "SHAMAN" and SpellName(ABILITIES.SHAMAN.id)
  return ghostWolf and text .. "\n/cancelaura [nocombat] " .. ghostWolf or text
end

--- Whether the player's class has any ability here.
function RingForms.HasForms()
  local class = PlayerClass()
  return class ~= nil and ABILITIES[class] ~= nil
end

--- Whether a loaded spell is one whose name was missing.
function RingForms.IsWaitingFor(spellID)
  return type(spellID) == "number" and waiting[spellID] == true
end
