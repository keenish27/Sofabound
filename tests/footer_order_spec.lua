-- Every footer in the addon lists its keys in ControllerUI.KEY_ORDER (spec 038 AC15). Footers are
-- found by their NewFooter( calls, so a new one is checked without changing this file. The rows of dialog
-- buttons are found by their key icons, in the open windows.
local wow = require("tests.wow_stubs")

local function Read(path)
  local handle = assert(io.open(path, "r"))
  local text = handle:read("*a"):gsub("\r\n", "\n")
  handle:close()
  return text
end

local function StripComments(text)
  return (text:gsub("%-%-%[%[.-%]%]", " "):gsub("%-%-[^\n]*", ""))
end

-- The third argument of the call whose "(" is at `open`.
local function ThirdArgument(code, open)
  local args = code:match("^%b()", open)
  if not args then return nil end
  local parts, depth, current = {}, 0, ""
  for char in args:sub(2, -2):gmatch(".") do
    if char:find("[%(%{%[]") then depth = depth + 1 end
    if char:find("[%)%}%]]") then depth = depth - 1 end
    if char == "," and depth == 0 then
      parts[#parts + 1], current = current, ""
    else
      current = current .. char
    end
  end
  parts[#parts + 1] = current
  return parts[3] and parts[3]:match("^%s*(.-)%s*$")
end

-- The string a `local` line gives `name`, alone or in a list (`local A, B = "x", "y"`), or nil.
local function LocalString(code, name)
  for names, values in code:gmatch("local%s+([%a_][%w_ ,]*)=([^\n]*)") do
    local index, i = nil, 0
    for each in names:gmatch("[%a_][%w_]*") do
      i = i + 1
      if each == name then index = i end
    end
    if index then
      local n = 0
      for value in values:gmatch("[^,]+") do
        n = n + 1
        if n == index then return value:match('^%s*"([^"]*)"%s*$') end
      end
    end
  end
  return nil
end

-- The binding keys of the table constructor `body`, in order; nil when one can't be read.
local function TableKeys(code, body)
  local keys, entries = {}, 0
  for _ in body:sub(2, -2):gmatch("%b{}") do entries = entries + 1 end
  local primary = 0
  for second, value in body:gmatch("bindingKey(2?)%s*=%s*([^,}%s]+)") do
    local key = value:match('^"([^"]*)"$') or LocalString(code, value)
    if not key then return nil end
    keys[#keys + 1] = key
    if second == "" then primary = primary + 1 end
  end
  if entries == 0 or primary ~= entries then return nil end
  return keys
end

-- One entry per footer made in `text`: { keys = {...} }, or { keys = nil } when its table isn't found.
local function Footers(text)
  local code = StripComments(text)
  local wrapper = code:find("local%s+function%s+NewFooter%s*%(") ~= nil
  local found = {}
  for at, open in code:gmatch("()NewFooter%s*()%(") do
    local before = code:sub(1, at - 1)
    local definition = before:find("function%s+[%w_%.:]*$") ~= nil
    local ownWrapper = wrapper and before:find("[%.:]$") == nil
    if not definition and not ownWrapper then
      local arg, keys = ThirdArgument(code, open), nil
      if arg and arg:find("^{") then
        keys = TableKeys(code, arg)
      elseif arg and arg:find("^[%a_][%w_]*$") then
        local body = code:match("local%s+" .. arg .. "%s*=%s*(%b{})")
        keys = body and TableKeys(code, body)
      end
      found[#found + 1] = { keys = keys }
    end
  end
  return found
end

-- What's wrong with the footers of `text`, or nil.
local function Problem(text, order)
  local rank = {}
  for i, key in ipairs(order) do rank[key] = i end
  for n, footer in ipairs(Footers(text)) do
    if not footer.keys then return "footer " .. n .. ": keys table not found" end
    local last = 0
    for _, key in ipairs(footer.keys) do
      if not rank[key] then return "footer " .. n .. ": unknown key " .. key end
      if rank[key] < last then return "footer " .. n .. ": " .. key .. " is out of order" end
      last = rank[key]
    end
  end
  return nil
end

describe("footer key order (spec 038 AC15)", function()
  local order

  before_each(function()
    order = wow.LoadAddon().ControllerUI.KEY_ORDER
  end)

  it("every footer in the TOC's Lua files follows KEY_ORDER", function()
    local count = 0
    for _, file in ipairs(wow.TocFiles()) do
      if file:find("%.lua$") then
        local text = Read("Sofabound/" .. file)
        assert.is_nil(Problem(text, order), file)
        count = count + #Footers(text)
      end
    end
    assert.is_true(count >= 3, "found only " .. count) -- the editor, its place panel and the AH's
  end)

  it("fails on a wrong order, an unknown key and a table it can't find", function()
    local call = 'ui.NewFooter("Name", parent, KEYS)'
    local function Planted(entries) return "local KEYS = { " .. entries .. " }\n" .. call end
    local a, b = '{ bindingKey = "PAD1" }', '{ bindingKey = "PAD2" }'
    assert.is_nil(Problem(Planted(a .. ", " .. b), order))
    assert.is_nil(Problem('local K, N = "PAD1", "x"\n' .. Planted("{ bindingKey = K }, " .. b), order))
    assert.matches("out of order", Problem('local N, K = "x", "PAD2"\n' .. Planted("{ bindingKey = K }, " .. a), order))
    assert.matches("PAD1 is out of order", Problem(Planted(b .. ", " .. a), order))
    assert.matches("PADLSHOULDER is out of order",
      Problem(Planted(b .. ', { bindingKey = "PADLSHOULDER", bindingKey2 = "PADRSHOULDER" }'), order))
    assert.matches("unknown key PAD6", Problem(Planted('{ bindingKey = "PAD6" }'), order))
    assert.matches("not found", Problem(call, order))
    assert.matches("not found", Problem('ControllerUI.NewFooter("Name", parent, ns.keys)', order))
    assert.matches("not found", Problem(Planted("{ bindingKey = SOMEWHERE_ELSE }"), order))
    assert.matches("not found", Problem(Planted(a .. ", SHARED_ENTRY, { fallbackText = \"B\" }"), order))
  end)

  it("doesn't count the definition or a local wrapper as a footer", function()
    assert.equal(0, #Footers("function ControllerUI.NewFooter(name, parent, keys) end"))
    assert.equal(0, #Footers("local function NewFooter(ah) end\nlocal f = NewFooter(ah)"))
  end)

  it("every row of dialog buttons follows KEY_ORDER, left to right", function()
    local ns = wow.LoadAndInit()
    order = ns.ControllerUI.KEY_ORDER
    local rank, rows = {}, {}
    for i, key in ipairs(order) do rank[key] = i end
    local add = ns.WindowParts.AddKeyIcon
    ns.WindowParts.AddKeyIcon = function(button, key, ...)
      local parent = button:GetParent()
      rows[parent] = rows[parent] or {}
      table.insert(rows[parent], { x = select(4, button:GetPoint(1)), key = key })
      return add(button, key, ...)
    end
    ns.RingEditor.Open()
    ns.SettingsWindow.Open()
    ns.SettingsWindowInternal.Widgets().defaults:Click()
    local found = {}
    for _, row in pairs(rows) do
      table.sort(row, function(a, b) return a.x < b.x end)
      local keys = {}
      for i, button in ipairs(row) do
        keys[i] = button.key
        assert.is_true(i == 1 or rank[button.key] > rank[keys[i - 1]], table.concat(keys, " "))
      end
      found[#found + 1] = table.concat(keys, " ")
    end
    table.sort(found)
    -- The editor's Rename and Delete dialogs, and the Settings window's Defaults.
    assert.same({ "PAD1 PAD2", "PAD1 PAD2", "PAD1 PAD3 PAD2" }, found)
  end)

  it("KEY_ORDER follows Blizzard's KEYS_IN_SORT_ORDER", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local path = wow.BlizzardUIPath()
    local values = {}
    for name, value in Read(path .. "/Blizzard_SharedXML/Shared/GamepadConstants.lua")
        :gmatch('(GAMEPAD_[%w_]+)%s*=%s*"([^"]*)"') do
      values[name] = value
    end
    local list = Read(path .. "/Blizzard_GamepadSharedUtility/PromptedBindings/PromptedBindingFooter.lua")
      :match("local KEYS_IN_SORT_ORDER%s*=%s*(%b{})")
    local position, n = {}, 0
    for name in StripComments(list):gmatch("GAMEPAD_[%w_]+") do
      n = n + 1
      if values[name] then position[values[name]] = n end
    end
    local last = 0
    for _, key in ipairs(order) do
      assert.is_true((position[key] or 0) > last, key)
      last = position[key]
    end
    assert.equal(n, position[order[#order]]) -- B is last in Blizzard's list too
  end)
end)
