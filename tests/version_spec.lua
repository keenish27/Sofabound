local wow = require("tests.wow_stubs")

describe("Version", function()
  local function Expected()
    return "|cff33ccffCouchcraft|r v" .. wow.TocMetadata("Version") .. " loaded."
  end

  before_each(function() wow.LoadAndInit() end)

  it("prints the exact line once on initial login", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    assert.same({ Expected() }, wow.chat)
  end)

  it("prints nothing on reload or zoning", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    assert.same({}, wow.chat)
  end)

  it("prints once when the initial login event fires twice", function()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    assert.equal(1, #wow.chat)
  end)

  it("/couchcraft version prints the line, also after the login line", function()
    _G.SlashCmdList.COUCHCRAFT("version")
    assert.same({ Expected() }, wow.chat)
    wow.chat = {}
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    _G.SlashCmdList.COUCHCRAFT("version")
    assert.same({ Expected(), Expected() }, wow.chat)
  end)

  it("help lists version", function()
    _G.SlashCmdList.COUCHCRAFT("help")
    assert.truthy(table.concat(wow.chat, "\n"):find("/couchcraft version - Show the addon version", 1, true))
  end)

  describe("falls back to vunknown", function()
    local unknown = "|cff33ccffCouchcraft|r vunknown loaded."

    local function Check()
      assert.has_no.errors(function() _G.SlashCmdList.COUCHCRAFT("version") end)
      assert.same({ unknown }, wow.chat)
    end

    it("when C_AddOns is nil", function()
      _G.C_AddOns = nil
      Check()
    end)

    it("when GetAddOnMetadata is nil", function()
      _G.C_AddOns.GetAddOnMetadata = nil
      Check()
    end)

    it("when GetAddOnMetadata returns nil", function()
      _G.C_AddOns.GetAddOnMetadata = function() return nil end
      Check()
    end)
  end)

  it("no Lua file contains the 0.2.0 version string", function()
    for _, file in ipairs(wow.TocFiles()) do
      local handle = assert(io.open("Couchcraft/" .. file, "r"))
      local text = handle:read("*a")
      handle:close()
      assert.is_nil(text:find("0.2.0", 1, true), file .. " contains 0.2.0")
    end
  end)
end)
