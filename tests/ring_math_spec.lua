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

  describe("PickSlice (8 fixed slots, AC1)", function()
    local W = TWO_PI / 8

    it("returns each slot for its own center angle", function()
      for s = 1, 8 do
        local x, y = Stick((s - 1) * W)
        assert.equal(s, RM.PickSlice(x, y), "slot=" .. s)
      end
    end)

    it("up 1, up-right 2, right 3, down 5, left 7", function()
      assert.equal(1, RM.PickSlice(0, 1))
      assert.equal(2, RM.PickSlice(0.7, 0.7))
      assert.equal(3, RM.PickSlice(1, 0))
      assert.equal(5, RM.PickSlice(0, -1))
      assert.equal(7, RM.PickSlice(-1, 0))
    end)

    it("returns the two neighbours just either side of each 45 degree boundary", function()
      local eps = 1e-6
      for s = 1, 8 do
        local boundary = (s - 1) * W + W / 2
        local nextSlot = s % 8 + 1
        local x1, y1 = Stick(boundary - eps)
        local x2, y2 = Stick(boundary + eps)
        assert.equal(s, RM.PickSlice(x1, y1), "before s=" .. s)
        assert.equal(nextSlot, RM.PickSlice(x2, y2), "after s=" .. s)
      end
    end)

    it("puts the exact diagonals on the diagonal slots", function()
      -- x/y = +-1 is exactly 45, 135, 225, 315 degrees: the centers of slots 2, 4, 6, 8. (These
      -- were the boundaries of a 4-entry ring, which rounded clockwise to 2, 3, 4, 1 before
      -- spec 010.)
      assert.equal(2, RM.PickSlice(1, 1))
      assert.equal(4, RM.PickSlice(1, -1))
      assert.equal(6, RM.PickSlice(-1, -1))
      assert.equal(8, RM.PickSlice(-1, 1))
    end)

    it("ignores any extra argument: there's no count to depend on", function()
      -- A stale 4-argument call (x, y, n, dead) would pass n as `dead`; check the 3-argument
      -- form is what decides, and the result is a slot 1..8 for every direction.
      for step = 0, 63 do
        local x, y = Stick(step * TWO_PI / 64 + 0.001)
        local slot = RM.PickSlice(x, y)
        assert.is_true(slot >= 1 and slot <= 8)
        assert.equal(slot, RM.PickSlice(x, y, RM.DEAD_ZONE))
      end
    end)

    it("returns nil inside the dead zone", function()
      assert.is_nil(RM.PickSlice(0, 0))
      assert.is_nil(RM.PickSlice(0, RM.DEAD_ZONE - 0.001))
      local x, y = Stick(1.2, RM.DEAD_ZONE - 0.001)
      assert.is_nil(RM.PickSlice(x, y))
      assert.equal(1, RM.PickSlice(0, RM.DEAD_ZONE))
      assert.equal(0.5, RM.DEAD_ZONE)
    end)

    it("accepts a custom dead zone", function()
      assert.is_nil(RM.PickSlice(0, 0.8, 0.9))
      assert.equal(1, RM.PickSlice(0, 0.8, 0.7))
      assert.equal(3, RM.PickSlice(0.2, 0, 0.1))
    end)

    it("returns nil for bad input", function()
      assert.is_nil(RM.PickSlice(nil, 1))
      assert.is_nil(RM.PickSlice(1, nil))
      assert.is_nil(RM.PickSlice("1", 1))
      assert.is_nil(RM.PickSlice(1, "1"))
      assert.is_nil(RM.PickSlice(0, 1, "x"))
      assert.is_nil(RM.PickSlice(0, 1, "0.5"))
      assert.is_nil(RM.PickSlice(0, 1, true))
      assert.is_nil(RM.PickSlice({}, 1))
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

    it("runs in an environment with only math and only x, y, dead defined", function()
      local f = loadstring("local x, y, dead = ...; local slice; " .. RM.SnippetFragment()
        .. " return slice")
      -- Reading an undefined global (e.g. a leftover `n`) raises instead of returning nil.
      setfenv(f, setmetatable({ math = math }, {
        __index = function(_, key) error("global read: " .. tostring(key)) end,
      }))
      assert.equal(3, f(1, 0, 0.5))
      assert.equal(8, f(-1, 1, 0.5))
      assert.is_nil(f(0, 0.1, 0.5))
    end)

    it("no longer references a slice count `n`", function()
      assert.is_nil(RM.PICK_SLICE_SOURCE:find("%f[%w_]n%f[^%w_]"))
      assert.truthy(RM.PICK_SLICE_SOURCE:find("% " .. RM.MAX_SLICES .. " + 1", 1, true))
    end)
  end)

  describe("SlicePosition", function()
    it("puts slice 1 straight up and the rest evenly clockwise; 8-slot positions round-trip", function()
      for n = 1, 8 do
        local x1, y1 = RM.SlicePosition(1, n, 100)
        assert.near(0, x1, 1e-9)
        assert.near(100, y1, 1e-9)
        for i = 1, n do
          local x, y = RM.SlicePosition(i, n, 100)
          assert.near(100, math.sqrt(x * x + y * y), 1e-9)
          if n == RM.MAX_SLICES then
            assert.equal(i, RM.PickSlice(x, y, 1))
          end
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
