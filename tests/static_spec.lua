-- Static checks over every addon file in the TOC (spec 008 T8: AC7, AC15, AC18, AC20).
local wow = require("tests.wow_stubs")

local function Read(file)
  local handle = assert(io.open("Couchcraft/" .. file, "r"))
  local text = handle:read("*a")
  handle:close()
  return text
end

local function IsRingFile(file)
  return file:find("^Ring") ~= nil
end

-- Blizzard atlas names ("gamepad-radial-...") are the one allowed use of those words.
local ATLAS_LITERAL = "\"gamepad%-radial[^\"]*\""

local function StripAtlasNames(text)
  return (text:gsub(ATLAS_LITERAL, "\"\""))
end

-- Lua long strings ([[...]]): Ring.lua's restricted snippets.
local function StripLongStrings(text)
  return (text:gsub("%[%[.-%]%]", ""))
end

-- Blizzard's gamepad action bar edit frame (spec 011 T10) and the only forms Couchcraft may use it
-- in: the pcall'd BindMacro call, type checks of the frame and of its BindMacro, the read-only OnHide
-- hook and IsShown. A bare `.BindMacro` (which could be an assignment) isn't one of them.
local EDIT_FRAME = "GamepadActionBarEditFrame"
local EDIT_FRAME_FORMS = {
  "pcall(" .. EDIT_FRAME .. ".BindMacro, " .. EDIT_FRAME .. ", ",
  "type(" .. EDIT_FRAME .. ".BindMacro)",
  "type(" .. EDIT_FRAME .. ")",
  EDIT_FRAME .. ':HookScript("OnHide"',
  EDIT_FRAME .. ":IsShown()",
}

local function StripEditFrameForms(text)
  for _, form in ipairs(EDIT_FRAME_FORMS) do
    local escaped = form:gsub("%p", "%%%0")
    text = text:gsub(escaped, "")
  end
  return text
end

describe("static checks (spec 008)", function()
  local files

  before_each(function()
    files = wow.TocFiles()
  end)

  it("there are Ring files to check", function()
    local count = 0
    for _, file in ipairs(files) do
      if IsRingFile(file) then count = count + 1 end
    end
    -- RingMath, RingData, RingCommands, RingEditorState, RingDisplay, Ring, Rings, RingPicker, RingEditor
    assert.equal(9, count)
  end)

  it("AC15: no file touches Blizzard's controller menu or binding groups", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      for _, word in ipairs({ "GamepadRadial", "CreateBindingGroup", "AddAxisBinding", "ActivateBindingGroup" }) do
        assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
      end
      if IsRingFile(file) then
        assert.is_nil(text:find("GamepadMode", 1, true), file .. " contains GamepadMode")
      end
    end
  end)

  it("AC20: no wheel/radial wording in Ring files outside the atlas-name literals", function()
    for _, file in ipairs(files) do
      if IsRingFile(file) then
        local text = StripAtlasNames(Read(file))
        assert.is_nil(text:find("[Ww]heel"), file .. " says wheel")
        assert.is_nil(text:find("[Rr]adial"), file .. " says radial")
      end
    end
  end)

  it("AC20: the atlas-name literals live only in RingDisplay.lua's ART table", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == "RingDisplay.lua" then
        local art = text:match("local ART = (%b{})")
        assert.is_truthy(art, "RingDisplay.lua has no ART table")
        local outside = text:gsub("local ART = %b{}", "")
        assert.is_nil(outside:find("gamepad-radial", 1, true), "atlas name outside the ART table")
        assert.is_truthy(art:find("gamepad-radial", 1, true))
      elseif IsRingFile(file) then
        assert.is_nil(text:find("gamepad-radial", 1, true), file .. " names a Blizzard atlas")
      end
    end
  end)

  it("AC20: player text, frame names and saved keys say ring", function()
    local ns = wow.LoadAndInit()
    local names = ns.RingData.Names("1")
    for _, key in ipairs({ "button", "frame", "close", "macro", "display" }) do
      assert.truthy(names[key]:find("Ring", 1, true), key)
    end
    for _, text in ipairs({ ns.Rings.UNAVAILABLE_TEXT, ns.Rings.COMBAT_TEXT, ns.Rings.NO_RINGS_TEXT,
      ns.RingData.ID_RULES_TEXT, ns.RingCommands.SPACES_NOTE }) do
      assert.truthy(text:lower():find("ring", 1, true), text)
    end
    assert.is_table(CouchcraftCharDB.rings)
    assert.is_table(CouchcraftDB.rings)
    for _, line in ipairs(ns.RingCommands.UsageLines()) do
      assert.is_nil(line:find("[Ww]heel"))
      assert.is_nil(line:find("[Rr]adial"))
    end
  end)

  it("AC7: Ring.lua builds its snippet from RingMath.SnippetFragment() and never retypes the math", function()
    local text = Read("Ring.lua")
    assert.truthy(text:find("RingMath.SnippetFragment()", 1, true))
    assert.is_nil(text:find("atan2", 1, true))
  end)

  it("AC18: no hard-coded ring 1 names; they come from RingData.Names", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      assert.is_nil(text:find("CouchcraftRing1", 1, true), file .. " hard-codes CouchcraftRing1")
      assert.is_nil(text:find("CC Ring 1", 1, true), file .. " hard-codes CC Ring 1")
    end
  end)

  -- Spec 011 T10, AC21. Ring.lua's restricted snippets (long strings) may bind PAD2/LB/RB with the
  -- handle method SetBindingClick; nothing else in Couchcraft may set, click-bind or save bindings.
  it("AC21: no file saves or sets bindings outside Ring.lua's snippets", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == "Ring.lua" then text = StripLongStrings(text) end
      for _, word in ipairs({ "SaveBindings", "SetBinding(", "SetBindingClick(" }) do
        assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
      end
    end
  end)

  it("AC21: Ring.lua's snippets are where its SetBindingClick calls are", function()
    local text = Read("Ring.lua")
    assert.truthy(text:find("SetBindingClick(", 1, true))
    assert.is_nil(StripLongStrings(text):find("SetBindingClick(", 1, true))
  end)

  it("AC21: Blizzard's gamepad edit frame is named only in RingEditor.lua, only in the allowed forms", function()
    for _, file in ipairs(files) do
      local text = Read(file)
      if file == "RingEditor.lua" then
        assert.truthy(text:find(EDIT_FRAME .. ".BindMacro", 1, true))
        assert.truthy(text:find(EDIT_FRAME .. ':HookScript("OnHide"', 1, true))
        assert.is_nil(text:find(EDIT_FRAME .. "%.[%w_]+%s*="), "RingEditor.lua assigns into the edit frame")
        assert.is_nil(text:find(EDIT_FRAME .. "%s*%["), "RingEditor.lua indexes the edit frame")
        local rest = StripEditFrameForms(text)
        assert.is_nil(rest:find(EDIT_FRAME, 1, true), "RingEditor.lua uses the edit frame another way")
      else
        assert.is_nil(text:find(EDIT_FRAME, 1, true), file .. " names " .. EDIT_FRAME)
      end
    end
  end)

  it("the edit-frame stripping removes only the allowed forms", function()
    assert.equal("x", StripEditFrameForms("x"))
    local other = EDIT_FRAME .. ":Show()"
    assert.equal(other, StripEditFrameForms(other))
    local write = EDIT_FRAME .. ".BindMacro = nil"
    assert.equal(write, StripEditFrameForms(write))
    assert.equal(" == f", StripEditFrameForms("type(" .. EDIT_FRAME .. ".BindMacro) == f"))
    assert.equal(" = ", StripEditFrameForms("type(" .. EDIT_FRAME .. ") = " .. EDIT_FRAME .. ":IsShown()"))
    local call = "pcall(" .. EDIT_FRAME .. ".BindMacro, " .. EDIT_FRAME .. ", i)"
    assert.equal("i)", StripEditFrameForms(call))
    assert.truthy(StripEditFrameForms(call .. " f(" .. EDIT_FRAME .. ")"):find(EDIT_FRAME, 1, true))
  end)

  it("the Options window and UI panel calls appear only in Settings.lua", function()
    for _, file in ipairs(files) do
      if file ~= "Settings.lua" then
        local text = Read(file)
        for _, word in ipairs({ "SettingsPanel", "HideUIPanel", "ShowUIPanel" }) do
          assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
        end
      end
    end
    assert.is_nil(Read("Settings.lua"):find("ShowUIPanel", 1, true))
  end)

  it("the atlas stripping keeps everything else", function()
    assert.equal('x = "" -- wheel', StripAtlasNames('x = "gamepad-radial-menu-wheelbg" -- wheel'))
  end)
end)
