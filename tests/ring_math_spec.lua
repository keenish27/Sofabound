local wow = require("tests.wow_stubs")

describe("RingMath", function()
  local RM
  local TWO_PI = 2 * math.pi

  -- Stick at clockwise-from-top angle `a` (radians), length `len`.
  local function Stick(a, len)
    len = len or 1
    return len * math.sin(a), len * math.cos(a)
  end

  before_each(function()
    RM = wow.LoadAddon().RingMath
  end)

  describe("PickSlice", function()
    it("returns each slice for its own center angle, N = 1..8", function()
      for n = 1, 8 do
        for s = 1, n do
          local x, y = Stick((s - 1) * TWO_PI / n)
          assert.equal(s, RM.PickSlice(x, y, n), "n=" .. n .. " slice=" .. s)
        end
      end
    end)

    it("returns the two neighbours just either side of each boundary", function()
      local eps = 1e-6
      for n = 2, 8 do
        local w = TWO_PI / n
        for s = 1, n do
          local boundary = (s - 1) * w + w / 2
          local nextSlice = s % n + 1
          local x1, y1 = Stick(boundary - eps)
          local x2, y2 = Stick(boundary + eps)
          assert.equal(s, RM.PickSlice(x1, y1, n), "before n=" .. n .. " s=" .. s)
          assert.equal(nextSlice, RM.PickSlice(x2, y2, n), "after n=" .. n .. " s=" .. s)
        end
      end
    end)

    it("gives the clockwise slice on an exact boundary", function()
      -- N = 4: boundaries at 45, 135, 225, 315 degrees (x/y = +-1 are exact).
      assert.equal(2, RM.PickSlice(1, 1, 4))
      assert.equal(3, RM.PickSlice(1, -1, 4))
      assert.equal(4, RM.PickSlice(-1, -1, 4))
      assert.equal(1, RM.PickSlice(-1, 1, 4))
      -- N = 2: boundaries at 90 and 270 degrees.
      assert.equal(2, RM.PickSlice(1, 0, 2))
      assert.equal(1, RM.PickSlice(-1, 0, 2))
    end)

    it("treats top as 1 and puts the right of top at 2 for N >= 2", function()
      for n = 2, 8 do
        assert.equal(1, RM.PickSlice(0, 1, n))
        local x, y = Stick(TWO_PI / n)
        assert.equal(2, RM.PickSlice(x, y, n))
      end
    end)

    it("returns 1 for N = 1 anywhere outside the dead zone", function()
      for a = 0, 7 do
        local x, y = Stick(a * 0.9)
        assert.equal(1, RM.PickSlice(x, y, 1))
      end
    end)

    it("returns nil inside the dead zone", function()
      assert.is_nil(RM.PickSlice(0, 0, 4))
      assert.is_nil(RM.PickSlice(0, RM.DEAD_ZONE - 0.001, 4))
      local x, y = Stick(1.2, RM.DEAD_ZONE - 0.001)
      assert.is_nil(RM.PickSlice(x, y, 6))
      assert.equal(1, RM.PickSlice(0, RM.DEAD_ZONE, 4))
    end)

    it("accepts a custom dead zone", function()
      assert.is_nil(RM.PickSlice(0, 0.8, 4, 0.9))
      assert.equal(1, RM.PickSlice(0, 0.8, 4, 0.7))
    end)

    it("returns nil for bad input", function()
      assert.is_nil(RM.PickSlice(nil, 1, 4))
      assert.is_nil(RM.PickSlice(1, nil, 4))
      assert.is_nil(RM.PickSlice("1", 1, 4))
      assert.is_nil(RM.PickSlice(1, "1", 4))
      assert.is_nil(RM.PickSlice(0, 1, nil))
      assert.is_nil(RM.PickSlice(0, 1, "4"))
      assert.is_nil(RM.PickSlice(0, 1, 0))
      assert.is_nil(RM.PickSlice(0, 1, 9))
      assert.is_nil(RM.PickSlice(0, 1, 2.5))
      assert.is_nil(RM.PickSlice(0, 1, 4, "x"))
    end)
  end)

  describe("PICK_SLICE_SOURCE", function()
    it("is safe for the restricted environment", function()
      local src = RM.PICK_SLICE_SOURCE
      assert.is_nil(src:find("function", 1, true))
      assert.is_nil(src:find("{", 1, true))
      for _, name in ipairs({ "atan2", "sin", "cos", "sqrt", "floor" }) do
        for pos in src:gmatch("()" .. name .. "%(") do
          assert.equal("math.", src:sub(pos - 5, pos - 1), name .. " must be math." .. name)
        end
      end
    end)

    it("is what SnippetFragment returns", function()
      assert.equal(RM.PICK_SLICE_SOURCE, RM.SnippetFragment())
    end)

    it("runs in an environment with only math", function()
      local f = loadstring("local x, y, n, dead = ...; local slice; " .. RM.SnippetFragment()
        .. " return slice")
      setfenv(f, { math = math })
      assert.equal(2, f(1, 0, 4, 0.5))
    end)
  end)

  describe("SlicePosition", function()
    it("puts slice 1 straight up and the rest evenly clockwise", function()
      for n = 1, 8 do
        local x1, y1 = RM.SlicePosition(1, n, 100)
        assert.near(0, x1, 1e-9)
        assert.near(100, y1, 1e-9)
        for i = 1, n do
          local x, y = RM.SlicePosition(i, n, 100)
          assert.near(100, math.sqrt(x * x + y * y), 1e-9)
          assert.equal(i, RM.PickSlice(x, y, n, 1))
        end
      end
    end)

    it("puts slice 2 of 4 on the right and slice 3 at the bottom", function()
      local x, y = RM.SlicePosition(2, 4, 50)
      assert.near(50, x, 1e-9)
      assert.near(0, y, 1e-9)
      x, y = RM.SlicePosition(3, 4, 50)
      assert.near(0, x, 1e-9)
      assert.near(-50, y, 1e-9)
    end)

    it("returns nil for invalid input", function()
      assert.is_nil(RM.SlicePosition(0, 4, 10))
      assert.is_nil(RM.SlicePosition(5, 4, 10))
      assert.is_nil(RM.SlicePosition(1, 9, 10))
      assert.is_nil(RM.SlicePosition(1.5, 4, 10))
      assert.is_nil(RM.SlicePosition(1, 4, "10"))
      assert.is_nil(RM.SlicePosition(nil, 4, 10))
    end)
  end)

  describe("TextBoxWidth", function()
    it("fits the box corners on the circle", function()
      local w = RM.TextBoxWidth(68, 2, 18)
      assert.is_true(math.abs((w / 2) ^ 2 + 18 ^ 2 - 68 ^ 2) < 1e-9)
    end)

    it("is narrower with more lines, and nil for bad input or a box too tall", function()
      assert.is_true(RM.TextBoxWidth(68, 3, 18) < RM.TextBoxWidth(68, 2, 18))
      assert.is_nil(RM.TextBoxWidth(68, 8, 18))
      assert.is_nil(RM.TextBoxWidth(0, 2, 18))
      assert.is_nil(RM.TextBoxWidth("x", 2, 18))
      assert.is_nil(RM.TextBoxWidth(68, 0, 18))
    end)
  end)
end)
