local function ReadFile(path)
  local f = assert(io.open(path, "r"))
  local text = f:read("*a")
  f:close()
  return text
end

local function HasLine(text, line)
  for l in text:gmatch("[^\r\n]+") do
    if l:gsub("%s+$", "") == line then return true end
  end
  return false
end

describe("release / .pkgmeta", function()
  local pkg
  setup(function() pkg = ReadFile(".pkgmeta") end)

  it("packages as Sofabound and moves the subfolder to the zip root", function()
    assert.is_true(HasLine(pkg, "package-as: Sofabound"))
    assert.is_true(HasLine(pkg, "move-folders:"))
    assert.is_true(HasLine(pkg, "  Sofabound/Sofabound: Sofabound"))
  end)

  it("ignores every non-addon path", function()
    for _, p in ipairs({ "tests", "docs", ".claude", ".github", "CLAUDE.md",
      ".luacheckrc", ".busted", "README.md" }) do
      assert.is_true(HasLine(pkg, "  - " .. p), p)
    end
  end)

  it("does not ignore the changelog and uses it as manual-changelog", function()
    assert.is_false(HasLine(pkg, "  - CHANGELOG.md"))
    assert.is_true(HasLine(pkg, "manual-changelog:"))
    assert.is_true(HasLine(pkg, "  filename: CHANGELOG.md"))
    assert.is_true(HasLine(pkg, "  markup-type: markdown"))
  end)
end)

describe("release / workflow", function()
  local wf
  setup(function() wf = ReadFile(".github/workflows/release.yml") end)

  it("triggers only on v* tags", function()
    assert.is_truthy(wf:find("tags:", 1, true))
    assert.is_truthy(wf:find('- "v*"', 1, true))
    assert.is_nil(wf:find("branches:", 1, true))
    assert.is_nil(wf:find("pull_request", 1, true))
    assert.is_nil(wf:find("workflow_dispatch", 1, true))
  end)

  it("has only contents: write permission", function()
    assert.is_truthy(wf:find("permissions:%s*\n%s+contents: write"))
    local _, count = wf:gsub(": write", "")
    assert.are.equal(1, count)
  end)

  it("pins the packager to an exact version >= 2.7.0 or a SHA", function()
    local ref = wf:match("BigWigsMods/packager@([%w%.%-_]+)")
    assert.is_truthy(ref)
    if #ref == 40 and ref:match("^%x+$") then return end
    local a, b, c = ref:match("^v(%d+)%.(%d+)%.(%d+)$")
    assert.is_truthy(a, "not an exact vX.Y.Z tag: " .. ref)
    a, b, c = tonumber(a), tonumber(b), tonumber(c)
    local ok = a > 2 or (a == 2 and (b > 7 or (b == 7 and c >= 0)))
    assert.is_true(ok, ref)
  end)

  it("reads the secrets from the secrets context", function()
    assert.is_truthy(wf:find("CF_API_KEY: ${{ secrets.CF_API_KEY }}", 1, true))
    assert.is_truthy(wf:find("GITHUB_OAUTH: ${{ secrets.GITHUB_TOKEN }}", 1, true))
  end)

  it("contains no literal tokens", function()
    assert.is_nil(wf:find("ghp_", 1, true))
    local stripped = wf:gsub("@%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x", "")
    assert.is_nil(stripped:find("[%w+/=]" .. string.rep("[%w+/=]", 31)))
  end)
end)
