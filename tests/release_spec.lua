local wow = require("tests.wow_stubs")

describe("release / CHANGELOG.md", function()
  local entries -- { { version = {maj,min,pat}, text = "x.y.z", bullets = n }, ... }

  setup(function()
    entries = {}
    local current
    for line in io.lines("CHANGELOG.md") do
      local a, b, c = line:match("^## (%d+)%.(%d+)%.(%d+)")
      if a then
        current = {
          version = { tonumber(a), tonumber(b), tonumber(c) },
          text = a .. "." .. b .. "." .. c,
          bullets = 0,
        }
        entries[#entries + 1] = current
      elseif current and line:match("^%- ") then
        current.bullets = current.bullets + 1
      end
    end
  end)

  local function Compare(x, y)
    for i = 1, 3 do
      if x[i] ~= y[i] then return x[i] < y[i] and -1 or 1 end
    end
    return 0
  end

  it("has at least one version heading", function()
    assert.is_true(#entries > 0)
  end)

  it("newest changelog heading equals the TOC version", function()
    assert.equal(wow.TocMetadata("Version"), entries[1].text)
  end)

  it("lists versions strictly descending (newest first)", function()
    for i = 2, #entries do
      assert.equal(1, Compare(entries[i - 1].version, entries[i].version),
        entries[i - 1].text .. " should be newer than " .. entries[i].text)
    end
  end)

  it("gives every version at least one bullet", function()
    for _, e in ipairs(entries) do
      assert.is_true(e.bullets >= 1, e.text .. " has no bullets")
    end
  end)
end)
