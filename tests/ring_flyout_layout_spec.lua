-- RingFlyoutLayout: choosing the tapped button and placing the flyout (spec 023 T2: AC14, AC15).
local wow = require("tests.wow_stubs")

describe("RingFlyoutLayout (spec 023 T2)", function()
  local L
  local NAN, INF = 0 / 0, math.huge

  before_each(function()
    L = wow.LoadAddon().RingFlyoutLayout
  end)

  it("loads right after RingBarLayout.lua and makes no WoW API calls", function()
    local pos = {}
    for i, file in ipairs(wow.TocFiles()) do pos[file] = i end
    assert.equal(pos["RingBarLayout.lua"] + 1, pos["RingFlyoutLayout.lua"])
    local chunk = assert(loadfile("Sofabound/RingFlyoutLayout.lua"))
    local allowed = { type = type, ipairs = ipairs, math = math }
    setfenv(chunk, setmetatable({}, {
      __index = function(_, key) return allowed[key] or error("global read: " .. key) end,
      __newindex = function(_, key) error("global write: " .. key) end,
    }))
    local ns = {}
    chunk("Sofabound", ns)
    local module = ns.RingFlyoutLayout
    assert.equal(5, module.Choose({ { n = 5 } }).n)
    assert.equal(50, (module.Position({ x = 50, y = 50, scale = 1 },
      { left = 0, bottom = 0, width = 100, height = 100, scale = 1 }, { width = 10, height = 10, scale = 1 })))
  end)

  describe("IsNumber and IsPositive", function()
    it("accept only finite numbers", function()
      for _, good in ipairs({ 1, 0.5, 1e300 }) do
        assert.is_true(L.IsNumber(good))
        assert.is_true(L.IsPositive(good))
      end
      for _, value in ipairs({ 0, -1 }) do
        assert.is_true(L.IsNumber(value))
        assert.is_false(L.IsPositive(value))
      end
      for _, bad in ipairs({ NAN, INF, -INF, "1", true, {} }) do
        assert.is_false(L.IsNumber(bad))
        assert.is_false(L.IsPositive(bad))
      end
      assert.is_false(L.IsNumber(nil))
      assert.is_false(L.IsPositive(nil))
    end)
  end)

  describe("Choose (AC14)", function()
    -- Each letter string is one match: p = pushed, a = active. Returns the chosen match's position.
    local function Choose(...)
      local matches = {}
      for i, flags in ipairs({ ... }) do
        matches[i] = { n = i, pushed = flags:find("p") ~= nil, active = flags:find("a") ~= nil }
      end
      local chosen = L.Choose(matches)
      return chosen and chosen.n
    end

    it("none, one, and the first of several with no flags", function()
      assert.is_nil(Choose())
      assert.equal(1, Choose("-"))
      assert.equal(1, Choose("pa"))
      assert.equal(1, Choose("-", "-", "-"))
    end)

    it("pushed wins over active, even on a bar that isn't active", function()
      assert.equal(3, Choose("-", "a", "p"))
      assert.equal(1, Choose("p", "a", "a"))
    end)

    it("active breaks a tie between pushed buttons, then order does", function()
      assert.equal(3, Choose("p", "a", "pa", "p"))
      assert.equal(2, Choose("a", "p", "p"))
      assert.equal(2, Choose("p", "pa", "pa"))
    end)

    it("with none pushed, active wins, then order", function()
      assert.equal(2, Choose("-", "a", "-"))
      assert.equal(2, Choose("-", "a", "a"))
    end)

    it("only true counts as a flag, the list is unchanged, and bad input is nil", function()
      -- If the second entry's flags counted, it would be chosen.
      local first, second = {}, { pushed = 1, active = "yes" }
      local list = { first, second }
      assert.equal(first, L.Choose(list))
      assert.equal(first, L.Choose({ first, { pushed = 1 } }))
      assert.equal(first, L.Choose({ first, { active = "yes" } }))
      assert.equal(2, #list)
      for _, bad in ipairs({ 1, "x", true }) do assert.is_nil(L.Choose(bad)) end
      assert.is_nil(L.Choose(nil))
    end)
  end)

  describe("Position (AC15)", function()
    local function Button(x, y, scale) return { x = x, y = y, scale = scale or 1 } end
    local function Screen(left, bottom, width, height, scale)
      return { left = left, bottom = bottom, width = width, height = height, scale = scale or 1 }
    end
    local function Flyout(scale, width, height)
      return { width = width or 200, height = height or width or 200, scale = scale or 1 }
    end
    local SCREEN = { left = 0, bottom = 0, width = 1000, height = 800, scale = 1 }

    local function At(x, y, ...)
      local gotX, gotY = L.Position(...)
      assert.is_number(gotX)
      assert.is_true(math.abs(x - gotX) < 1e-6, "x: expected " .. x .. ", got " .. gotX)
      assert.is_true(math.abs(y - gotY) < 1e-6, "y: expected " .. y .. ", got " .. gotY)
    end

    it("a point already inside doesn't move, right up to each limit", function()
      for _, p in ipairs({ { 500, 400 }, { 100, 100 }, { 900, 700 }, { 100, 700 }, { 900, 100 }, { 321.5, 222.25 } }) do
        local x, y = L.Position(Button(p[1], p[2]), SCREEN, Flyout())
        assert.equal(p[1], x)
        assert.equal(p[2], y)
      end
    end)

    it("each edge and corner moves it only as far as needed, on that axis only", function()
      for _, c in ipairs({
        { 30, 400, 100, 400 }, { 980, 400, 900, 400 }, { 500, 20, 500, 100 }, { 500, 790, 500, 700 },
        { 30, 20, 100, 100 }, { 980, 20, 900, 100 }, { 30, 790, 100, 700 }, { 980, 790, 900, 700 },
        { 99.5, 400, 100, 400 }, { -50, 900, 100, 700 }, { 5000, -5000, 900, 100 },
      }) do
        At(c[3], c[4], Button(c[1], c[2]), SCREEN, Flyout())
      end
    end)

    it("uses the width on x and the height on y", function()
      At(150, 50, Button(0, 0), SCREEN, Flyout(1, 300, 100))
      At(850, 750, Button(1000, 800), SCREEN, Flyout(1, 300, 100))
    end)

    it("converts the button's center from its scale to the flyout's", function()
      -- The same place on screen (400, 300) at every button scale.
      for _, scale in ipairs({ 0.5, 0.8, 1, 1.25, 2 }) do
        At(400, 300, Button(400 / scale, 300 / scale, scale), SCREEN, Flyout())
        At(800, 600, Button(400 / scale, 300 / scale, scale), SCREEN, Flyout(0.5))
      end
      At(400, 300, Button(500, 375, 0.8), Screen(0, 0, 1000, 800, 1), Flyout(1))
    end)

    it("uses UIParent's scale and the flyout's scale for the limits", function()
      -- UIParent covers 0..1200 by 0..600 screen units at scale 0.6 (2000 x 1000 of its own).
      local screen = Screen(0, 0, 2000, 1000, 0.6)
      for _, scale in ipairs({ 0.3, 0.6, 1.2 }) do
        local half = 100
        local width, height = 1200 / scale, 600 / scale
        At(half, half, Button(0, 0, 0.9), screen, Flyout(scale))
        At(width - half, height - half, Button(1200, 600, 1), screen, Flyout(scale))
        At(width / 2, height / 2, Button(600, 300, 1), screen, Flyout(scale))
      end
    end)

    it("UIParent with a lowered top: the limit is its own top, not the screen's", function()
      local screen = Screen(0, 0, 1000, 740) -- 60 lower than an 800 high screen
      At(500, 640, Button(500, 690), screen, Flyout())
      At(500, 640, Button(500, 640), screen, Flyout())
    end)

    it("UIParent that doesn't start at 0, 0: offsets are from its corner", function()
      local screen = Screen(50, 30, 1000, 800)
      At(450, 370, Button(500, 400), screen, Flyout())
      At(100, 100, Button(60, 40), screen, Flyout())
      At(900, 700, Button(1040, 820), screen, Flyout())
      -- And at another scale: the corner is at 100, 60 and the button at 600, 400 on screen.
      At(1000, 680, Button(600, 400, 1), Screen(50, 30, 500, 400, 2), Flyout(0.5))
      At(150, 170, Button(100, 100), Screen(-50, -70, 1000, 800), Flyout())
    end)

    it("a flyout bigger than the screen is centered on that axis only", function()
      local small = Screen(20, 10, 150, 800)
      At(75, 300, Button(140, 310), small, Flyout())
      At(75, 100, Button(5000, 0), small, Flyout())
      At(75, 60, Button(0, 0), Screen(0, 0, 150, 120), Flyout())
      At(100, 400, Button(0, 400), Screen(0, 0, 200, 800), Flyout()) -- exactly the same width
      -- It's the size at the flyout's scale that counts.
      At(125, 200, Button(0, 0), Screen(0, 0, 500, 800), Flyout(2, 300, 400))
    end)

    it("any missing, invalid, infinite or NaN number, or a scale or size of 0 or less, is nil", function()
      local function Copy(source, key, value)
        local out = {}
        for k, v in pairs(source) do out[k] = v end
        if key then out[key] = value end
        return out
      end
      local args = { Button(500, 400), Copy(SCREEN), Flyout() }
      local signed = { x = true, y = true, left = true, bottom = true }
      for i, source in ipairs(args) do
        for key in pairs(source) do
          local bads = { NAN, INF, -INF, "5", {}, false }
          if not signed[key] then bads[#bads + 1], bads[#bads + 2] = 0, -1 end
          for _, bad in ipairs(bads) do
            local call = { args[1], args[2], args[3] }
            call[i] = Copy(source, key, bad)
            assert.is_nil((L.Position(call[1], call[2], call[3])), key .. " = " .. tostring(bad))
          end
          local call = { args[1], args[2], args[3] }
          call[i] = Copy(source)
          call[i][key] = nil
          assert.is_nil((L.Position(call[1], call[2], call[3])), key .. " missing")
        end
      end
      for _, bad in ipairs({ 5, "x", true }) do
        assert.is_nil((L.Position(bad, args[2], args[3])))
        assert.is_nil((L.Position(args[1], bad, args[3])))
        assert.is_nil((L.Position(args[1], args[2], bad)))
      end
      assert.is_nil((L.Position()))
    end)

    it("an answer that overflows is nil", function()
      assert.is_nil((L.Position(Button(0, 0), Screen(0, 0, 1e308, 1e308, 1e308), Flyout(1e-300, 1e308))))
      assert.is_nil((L.Position(Button(1e308, 0, 1e308), Screen(1e308, 0, 100, 100, 1e308), Flyout())))
    end)
  end)

  describe("HintFitsAbove (spec 043 AC11)", function()
    local function Fits(y, height, parentScale, flyoutScale, size)
      return L.HintFitsAbove(y, { height = height, scale = parentScale or 1 },
        { height = size or 200, scale = flyoutScale or 1 }, 48)
    end

    it("needs 148 px from the center to UIParent's top", function()
      for _, case in ipairs({ { 400, true }, { 652, true }, { 652.5, false }, { 700, false } }) do
        assert.equal(case[2], Fits(case[1], 800), case[1])
      end
      assert.is_false(Fits(652, 740)) -- a lowered top
      assert.is_true(Fits(592, 740))
      assert.is_false(Fits(652, 800, 1, 1, 210))
    end)

    it("counts in the flyout's units at other scales", function()
      for _, scale in ipairs({ 0.5, 2 }) do -- 800 px at 1 is 800 / scale of the flyout's
        assert.is_true(Fits(800 / scale - 148, 800, 1, scale))
        assert.is_false(Fits(800 / scale - 147, 800, 1, scale))
      end
      assert.is_true(Fits(452, 1200, 0.5, 1))
      assert.is_false(Fits(453, 1200, 0.5, 1))
    end)

    it("is above for missing or bad input", function()
      local parent, flyout = { height = 800, scale = 1 }, { height = 200, scale = 1 }
      assert.is_false(L.HintFitsAbove(700, parent, flyout, 48))
      assert.is_true(L.HintFitsAbove())
      for _, bad in ipairs({ NAN, INF, -INF, "5", {}, false }) do
        assert.is_true(L.HintFitsAbove(bad, parent, flyout, 48))
        assert.is_true(L.HintFitsAbove(700, bad, flyout, 48))
        assert.is_true(L.HintFitsAbove(700, parent, bad, 48))
        assert.is_true(L.HintFitsAbove(700, parent, flyout, bad))
        for _, key in ipairs({ "height", "scale" }) do
          assert.is_true(L.HintFitsAbove(700, { height = 800, scale = 1, [key] = bad }, flyout, 48))
          assert.is_true(L.HintFitsAbove(700, parent, { height = 200, scale = 1, [key] = bad }, 48))
        end
      end
    end)
  end)
end)
