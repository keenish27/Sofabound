local wow = require("tests.wow_stubs")

local function ReadFile(path)
  local f = assert(io.open(path, "r"))
  local text = f:read("*a")
  f:close()
  return text
end

local OLD_NAME = "couch" .. "craft"

describe("LICENSE", function()
  local text = ReadFile("LICENSE")

  it("is the MIT license", function()
    assert.equal("MIT License", text:match("^[^\n]*"))
  end)

  it("has the copyright line", function()
    assert.truthy(text:find("Copyright (c) 2026 KeeganStudios", 1, true))
  end)

  it("has the no-warranty clause", function()
    assert.truthy(text:find('THE SOFTWARE IS PROVIDED "AS IS"', 1, true))
  end)
end)

describe("README", function()
  local text = ReadFile("README.md")

  it("names the addon and the long command", function()
    assert.truthy(text:find("Sofabound", 1, true))
    assert.truthy(text:find("/sofabound", 1, true))
  end)

  it("documents every command the help list prints", function()
    wow.LoadAndInit()
    wow.chat = {}
    _G.SlashCmdList.SOFABOUND("help")
    local found = 0
    for _, line in ipairs(wow.chat) do
      local name = line:match("/sofa (%S+) %- ")
      -- ahqty is the temporary spec 020 spike command (removed in T7, with this exception); it
      -- isn't documented in the README.
      if name and name ~= "ahqty" then
        found = found + 1
        assert.truthy(text:find("`/sofa " .. name .. "`", 1, true), "README lacks /sofa " .. name)
      end
    end
    assert.truthy(found > 0)
  end)

  it("has no personal info, old name or GitHub link", function()
    assert.is_nil(text:find("/Users/", 1, true))
    assert.is_nil(text:find("[%w._-]+@[%w.-]+%.%a+"))
    assert.is_nil(text:lower():find(OLD_NAME, 1, true))
    assert.is_nil(text:lower():find("github.com", 1, true))
  end)

  it("links the CurseForge page", function()
    assert.truthy(text:find("https://www.curseforge.com/wow/addons/sofabound", 1, true))
  end)
end)
