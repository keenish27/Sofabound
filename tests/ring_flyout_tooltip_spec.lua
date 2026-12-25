-- RingFlyoutTooltip: the selected flyout entry's tooltip (spec 023 T6: AC12 and AC13's rules). The
-- tests that open a real flyout, with every way of closing it, are in ring_flyout_spec.lua.
local wow = require("tests.wow_stubs")

describe("RingFlyoutTooltip (spec 023 T6)", function()
  local ns, Tooltip, tip, root, secrets
  -- A secret in the tests is an ordinary value the code would otherwise accept, marked as secret.
  -- SECRET_NIL marks nil itself.
  local SECRET_NIL = {}

  local function Secret(...)
    for i = 1, select("#", ...) do secrets[(select(i, ...))] = true end
    _G.issecretvalue = function(value)
      if value == nil then value = SECRET_NIL end
      return secrets[value] == true
    end
  end

  local function Info(changes)
    local info = { kind = "item", id = 5, name = "Bread", displayName = "Bread", icon = 1 }
    for key, value in pairs(changes or {}) do info[key] = value end
    return info
  end
  -- One entry of each kind, the call it makes and the ID that call needs.
  local function Entries()
    return {
      { Info(), { "SetItemByID", 5 }, "id" },
      { Info({ kind = "spell", id = 6, name = "Heal", displayName = "Heal (Rank 2)" }),
        { "SetSpellByID", 6, false, true }, "id" },
      { Info({ kind = "mount", id = 7, spellID = 23227, name = "Palomino", displayName = "Palomino" }),
        { "SetMountBySpellID", 23227 }, "spellID" },
      { Info({ kind = "toy", id = 8, name = "Train", displayName = "Train" }), { "SetToyByItemID", 8 }, "id" },
      { Info({ kind = "pet", id = 9, guid = "BattlePet-0-A", name = "Cat", displayName = "Cat" }),
        { "SetCompanionPet", "BattlePet-0-A" }, "guid" },
    }
  end

  local function TakeCalls()
    local calls = tip.calls
    tip.calls = {}
    return calls
  end
  local function Select(info, from) Tooltip.SelectionChanged(from or root, info) end
  local function Update(info, from) Tooltip.DataUpdated(from or root, info) end

  -- The tooltip is on screen, ours and in its normal place, showing `text`.
  local function CheckShown(text, label)
    assert.is_true(tip.raw:IsVisible(), label)
    assert.equal(root, tip.owner, label)
    assert.equal(text, tip.text, label)
    assert.equal(1, tip.raw:GetNumPoints(), label)
    local point, relative = tip.raw:GetPoint(1)
    assert.equal("BOTTOMRIGHT", point, label)
    assert.equal(_G.GameTooltipDefaultContainer, relative, label)
  end
  local function CheckHidden(label)
    assert.is_false(tip.raw:IsVisible(), label)
    assert.is_nil(tip.owner, label)
  end
  -- The calls that show just the name.
  local function NameCalls(name) return { "anchor", root }, { "SetText", name }, { "Show" } end

  before_each(function()
    ns = wow.LoadAddon()
    Tooltip = ns.RingFlyoutTooltip
    tip = wow.MakeGameTooltip()
    root = _G.CreateFrame("Frame", nil, _G.UIParent)
    secrets = {}
  end)

  after_each(function()
    assert.same({}, wow.GameTooltipProblems())
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
    assert.same({}, wow.chat)
  end)

  it("loads right before RingFlyout.lua", function()
    local pos = {}
    for i, file in ipairs(wow.TocFiles()) do pos[file] = i end
    assert.equal(pos["RingFlyout.lua"], pos["RingFlyoutTooltip.lua"] + 1)
  end)

  it("shows only the name for an emote or macro entry, with no per-kind call (specs 030, 042)", function()
    Select(Info({ kind = "emote", id = "DANCE", name = "Dance", displayName = "Dance", icon = 3750314 }))
    assert.same({ { "anchor", root }, NameCalls("Dance") }, TakeCalls())
    CheckShown("Dance")
    Select(Info({ kind = "macro", id = "account:Heal", name = "Heal", displayName = "Heal (General)" }))
    assert.same({ { "anchor", root }, NameCalls("Heal (General)") }, TakeCalls())
    CheckShown("Heal (General)")
  end)

  describe("each entry type (AC12)", function()
    it("anchors the tooltip and makes its exact call, whatever UberTooltips is, in combat too", function()
      for _, uber in ipairs({ "0", "1", false }) do
        wow.cvars.UberTooltips = uber or nil
        wow.inCombat = uber == "1"
        for _, entry in ipairs(Entries()) do
          Select(entry[1])
          assert.same({ { "anchor", root }, entry[2] }, TakeCalls())
          local words = {}
          for i, value in ipairs(entry[2]) do words[i] = tostring(value) end
          CheckShown(table.concat(words, " "))
        end
      end
    end)

    it("never reads UberTooltips", function()
      local read = 0
      local function Read() read = read + 1 end
      _G.GetCVar, _G.GetCVarNumberOrDefault = Read, Read
      for _, entry in ipairs(Entries()) do Select(entry[1]) end
      assert.equal(0, read)
    end)

    it("shows the name, anchored again, when the method is missing, raises or returns anything but true", function()
      local answers = { "missing", "raise", "none", "stopped", "error",
        function() return 1 end, function() return "true" end, function() return nil, true end,
        function() error(true, 0) end }
      for _, entry in ipairs(Entries()) do
        for i, answer in ipairs(answers) do
          local label = entry[2][1] .. " " .. i
          tip.answers[entry[2][1]] = answer
          Select(entry[1])
          local expected = { { "anchor", root }, NameCalls(entry[1].displayName) }
          if answer ~= "missing" then table.insert(expected, 2, entry[2]) end
          assert.same(expected, TakeCalls(), label)
          CheckShown(entry[1].displayName, label)
        end
        tip.answers = {}
      end
    end)

    it("a result of true that's secret doesn't count", function()
      tip.answers.SetItemByID = function() return true end
      Secret(true)
      Select(Info())
      CheckShown("Bread")
    end)

    it("makes no call and shows the name when the ID is missing or secret", function()
      for _, entry in ipairs(Entries()) do
        local info, key = entry[1], entry[3]
        local id = info[key]
        -- These methods would accept nil or the ID, so only our check stops the call.
        tip.answers[entry[2][1]] = function() return true end
        info[key] = nil
        Select(info)
        assert.same({ { "anchor", root }, NameCalls(info.displayName) }, TakeCalls(), key)
        CheckShown(info.displayName)
        info[key] = id
        secrets = {}
        Secret(id)
        Select(info)
        assert.same({ { "anchor", root }, NameCalls(info.displayName) }, TakeCalls(), key)
        CheckShown(info.displayName)
        _G.issecretvalue = nil
      end
    end)

    it("shows the name for a secret, missing or unknown kind", function()
      Secret("item")
      Select(Info())
      assert.same({ { "anchor", root }, NameCalls("Bread") }, TakeCalls())
      _G.issecretvalue = nil
      for _, info in ipairs({ Info({ kind = "macro" }), { id = 5, name = "Bread" } }) do
        Select(info)
        CheckShown("Bread")
      end
    end)

    it("works without issecretvalue", function()
      _G.issecretvalue = nil
      Select(Info())
      CheckShown("SetItemByID 5")
    end)
  end)

  describe("the name (AC12)", function()
    before_each(function()
      for name in pairs(wow.GAME_TOOLTIP.entries) do tip.answers[name] = "none" end
    end)

    it("is displayName, otherwise name", function()
      local info = { kind = "spell", id = 6, name = "Heal", displayName = "Heal (Rank 2)" }
      Select(info)
      CheckShown("Heal (Rank 2)")
      for _, missing in ipairs({ false, "", 5, {} }) do
        info.displayName = missing
        Select(info)
        CheckShown("Heal")
      end
      info.displayName = nil
      Select(info)
      CheckShown("Heal")
    end)

    it("hides ours when there's no usable name", function()
      for _, missing in ipairs({ false, "", 5, {} }) do
        tip.answers.SetItemByID = "error" -- leaves the tooltip ours
        Select({ kind = "item", id = 5, name = missing })
        CheckHidden()
        assert.same({ { "anchor", root }, { "SetItemByID", 5 }, { "Hide" } }, TakeCalls())
      end
      Select({ kind = "item", id = 5 })
      CheckHidden()
    end)

    it("a secret one goes straight to SetText, and only it", function()
      Secret("Hidden", 77, false)
      local args
      tip.answers.SetText = function(...)
        args = { n = select("#", ...), ... }
        tip.text = "secret text"
      end
      for _, info in ipairs({
        { kind = "spell", id = 6, name = "Plain", displayName = "Hidden" },
        { kind = "spell", id = 6, name = "Plain", displayName = 77 }, -- not text: only its secrecy counts
        { kind = "spell", id = 6, name = "Plain", displayName = false },
        { kind = "spell", id = 6, name = "Hidden" },
        { kind = "spell", id = 6, name = false },
      }) do
        local expected = info.displayName
        if expected == nil then expected = info.name end
        Select(info)
        assert.same({ n = 1, expected }, args)
        CheckShown("secret text")
      end
    end)

    it("a secret nil counts as a name", function()
      local args
      tip.answers.SetText = function(...)
        args = { n = select("#", ...), ... }
        tip.text = "secret text"
      end
      tip.Take({}, "Other") -- so the owner isn't a secret nil too
      tip.answers.SetItemByID = "error"
      Secret(SECRET_NIL)
      Select({ kind = "item", id = 5, name = "Plain" })
      assert.same({ n = 1 }, args)
      CheckShown("secret text")
    end)

    it("hides ours when SetText refuses a secret name", function()
      tip.refusesSecretText = true
      Secret("Hidden")
      Select(Info({ displayName = "Hidden" }))
      CheckHidden()
      assert.same({ { "anchor", root }, { "SetItemByID", 5 }, { "anchor", root }, { "SetText", "Hidden" },
        { "Hide" } }, TakeCalls())
    end)

    it("hides ours when SetText or Show is missing or raises", function()
      for _, name in ipairs({ "SetText", "Show" }) do
        for _, answer in ipairs({ "missing", "raise" }) do
          tip.answers[name] = answer
          TakeCalls()
          Select(Info())
          local calls = TakeCalls()
          assert.same({ "Hide" }, calls[#calls], name .. " " .. answer)
          CheckHidden(name .. " " .. answer)
        end
        tip.answers[name] = nil
      end
    end)
  end)

  describe("missing or broken APIs (AC12)", function()
    it("no GameTooltip: nothing happens", function()
      for _, value in ipairs({ false, 5, {} }) do
        _G.GameTooltip = value or nil
        Select(Info())
        Update(Info({ name = "New" }))
        Select(nil)
        Tooltip.Hidden(root)
      end
      assert.same({}, tip.calls)
    end)

    it("no anchor function, or one that raises: nothing is shown", function()
      local anchor = _G.GameTooltip_SetDefaultAnchor
      for _, value in ipairs({ false, 5 }) do
        _G.GameTooltip_SetDefaultAnchor = value or nil
        Select(Info())
        assert.same({}, TakeCalls())
        CheckHidden()
      end
      _G.GameTooltip_SetDefaultAnchor = anchor
      tip.answers.anchor = "raise" -- after it has set the owner
      Select(Info())
      assert.same({ { "anchor", root }, { "anchor", root }, { "Hide" } }, TakeCalls())
      CheckHidden()
    end)

    it("an anchor function that raises the first time: the name is shown", function()
      local anchor, times = _G.GameTooltip_SetDefaultAnchor, 0
      _G.GameTooltip_SetDefaultAnchor = function(...)
        times = times + 1
        anchor(...)
        if times == 1 then error("boom") end
      end
      Select(Info())
      CheckShown("Bread")
    end)

    it("shows nothing when it isn't ours after anchoring", function()
      local other = {}
      tip.answers.anchor = function() tip.Take(other, "Other") end
      Select(Info())
      assert.same({ { "anchor", root } }, TakeCalls())
      assert.equal("Other", tip.text)
      assert.equal(other, tip.owner)
      assert.is_true(tip.raw:IsVisible())
    end)

    it("shows nothing when the owner can't be read after anchoring", function()
      tip.answers.anchor = function()
        tip.owner = root
        tip.answers.GetOwner = "raise"
      end
      Select(Info())
      assert.is_false(tip.raw:IsVisible())
      assert.same({ { "anchor", root } }, TakeCalls())
    end)

    it("a Hide that's missing or raises is fine, and the key is still forgotten", function()
      for _, answer in ipairs({ "missing", "raise" }) do
        for _, close in ipairs({ function() Select(nil) end, function() Update(nil) end,
          function() Tooltip.Hidden(root) end }) do
          tip.answers.Hide = nil
          Select(Info())
          tip.answers.Hide = answer
          close()
          TakeCalls()
          Update(Info({ name = "New" }))
          assert.same({}, TakeCalls())
        end
      end
    end)
  end)

  describe("who owns it (AC13)", function()
    local other = {}

    it("no selection, no data and Hidden hide ours", function()
      for _, close in ipairs({ function() Select(nil) end, function() Select(false) end,
        function() Update(nil) end, function() Tooltip.Hidden(root) end }) do
        Select(Info())
        TakeCalls()
        close()
        assert.same({ { "Hide" } }, TakeCalls())
        CheckHidden()
        close() -- already hidden
        assert.same({}, TakeCalls())
      end
    end)

    it("never hides one that something else owns or that has no owner, and forgets its key", function()
      for _, owner in ipairs({ other, false }) do
        for _, close in ipairs({ function() Select(nil) end, function() Update(nil) end,
          function() Tooltip.Hidden(root) end }) do
          Select(Info())
          tip.Take(owner or nil, "Other")
          TakeCalls()
          close()
          assert.same({}, TakeCalls())
          assert.equal("Other", tip.text)
          assert.equal(owner or nil, tip.owner)
          -- Its key was forgotten too: even if it were ours again, data updates wouldn't rebuild it.
          tip.owner = root
          Update(Info({ name = "New" }))
          assert.same({}, TakeCalls())
        end
      end
    end)

    it("data updates never take it back after something else takes or hides it, but a new selection does", function()
      for _, lose in ipairs({ function() tip.Take(other, "Other") end, tip.Vanish }) do
        Select(Info())
        lose()
        TakeCalls()
        for _, name in ipairs({ "Bread", "New", "Newer" }) do Update(Info({ name = name, displayName = name })) end
        assert.same({}, TakeCalls())
        assert.is_not.equal(root, tip.owner)
        Select(Info())
        CheckShown("SetItemByID 5")
      end
    end)

    it("isn't touched when the owner is secret, or GetOwner is missing or raises", function()
      local answers = {
        missing = "missing", raise = "raise",
        -- The root itself, marked as secret: it would count as ours if it weren't secret.
        secret = function()
          Secret(root)
          return root
        end,
      }
      for label, answer in pairs(answers) do
        for _, act in ipairs({ function() Select(Info({ id = 6 })) end, function() Select(nil) end,
          function() Update(Info({ name = "New" })) end, function() Update(nil) end,
          function() Tooltip.Hidden(root) end }) do
          tip.answers.GetOwner, secrets = nil, {}
          Select(Info())
          TakeCalls()
          tip.answers.GetOwner = answer
          act()
          assert.same({}, TakeCalls(), label)
          assert.equal("SetItemByID 5", tip.text, label)
          assert.is_true(tip.raw:IsVisible(), label)
        end
      end
    end)

    it("a secret nil owner isn't touched or compared", function()
      tip.Take(nil, "Other")
      tip.raw:Show()
      Secret(SECRET_NIL)
      Select(Info())
      assert.same({}, TakeCalls())
      assert.equal("Other", tip.text)
    end)

    it("a change that came while the owner couldn't be read is drawn when it can be read again", function()
      Select(Info())
      tip.answers.GetOwner = "raise"
      Update(Info({ name = "New" }))
      tip.answers.GetOwner = nil
      TakeCalls()
      Update(Info({ name = "New" }))
      assert.same({ { "anchor", root }, { "SetItemByID", 5 } }, TakeCalls())
    end)

    it("two flyouts: the old one's calls don't affect the new one's tooltip or key", function()
      local old = _G.CreateFrame("Frame", nil, _G.UIParent)
      Select(Info({ id = 6 }), old)
      Select(Info())
      TakeCalls()
      Tooltip.Hidden(old)
      Select(nil, old)
      Update(nil, old)
      Update(Info({ name = "New" }), old)
      assert.same({}, TakeCalls())
      CheckShown("SetItemByID 5")
      Update(Info({ name = "New" })) -- the new one still has its key
      assert.same({ { "anchor", root }, { "SetItemByID", 5 } }, TakeCalls())
    end)

    it("data updates from a flyout that isn't the last one selected do nothing, even if the tooltip is its own",
      function()
      local old = _G.CreateFrame("Frame", nil, _G.UIParent)
      Select(Info(), old)
      tip.answers.GetOwner = "raise"
      Select(Info({ id = 6 })) -- can't be shown, so the old tooltip is still there
      tip.answers.GetOwner = nil
      assert.equal(old, tip.owner)
      TakeCalls()
      Update(Info({ name = "New" }), old)
      assert.same({}, TakeCalls())
    end)

    it("data updates do nothing before a selection, even if the tooltip is ours", function()
      tip.Take(root, "Ours")
      Update(Info())
      assert.same({}, TakeCalls())
    end)
  end)

  describe("changes during a call (AC13)", function()
    local other, root2 = {}, nil
    local TOY = { kind = "toy", id = 8, name = "Train", displayName = "Train" }

    -- Runs fn once, at the nth call of `name`: "before" it takes effect, or "after" (even if it raises).
    local function During(name, when, fn, nth)
      local left = nth or 1
      tip[when][name] = function()
        left = left - 1
        if left == 0 then
          tip[when][name] = nil
          fn()
        end
      end
    end

    local function CheckShows(owner, text, label)
      assert.equal(owner, tip.owner, label)
      assert.equal(text, tip.text, label)
      assert.is_true(tip.raw:IsVisible(), label)
    end
    local function CheckGone(label)
      assert.is_false(tip.raw:IsVisible(), label)
      assert.is_true(tip.owner ~= root and tip.owner ~= root2, label)
    end
    local function Names(calls)
      local list = {}
      for i, call in ipairs(calls) do list[i] = call[1] end
      return list
    end

    -- What can happen during a call. `check` is given the number of calls made by then, and checks
    -- how it ended.
    local EVENTS = {
      foreign = { function() tip.Take(other, "Other") end, function(made, label)
        CheckShows(other, "Other", label)
        assert.equal(made, #tip.calls, label) -- no more calls
      end },
      unreadable = { function() tip.answers.GetOwner = "raise" end, function(made, label)
        assert.equal(made, #tip.calls, label)
      end },
      secret = { function()
        tip.answers.GetOwner = function()
          Secret(root)
          return root
        end
      end, function(made, label)
        assert.equal(made, #tip.calls, label)
      end },
      close = { function() Tooltip.Hidden(root) end, function(_, label) CheckGone(label) end },
      ["no selection"] = { function() Select(nil) end, function(_, label) CheckGone(label) end },
      ["close, then something else takes it"] = { function()
        Tooltip.Hidden(root)
        tip.Take(other, "Other")
      end, function(made, label)
        CheckShows(other, "Other", label)
        assert.equal(made, #tip.calls, label)
      end, foreign = true },
      ["a newer selection"] = { function()
        tip.answers = {}
        Select(TOY)
      end, function(made, label)
        CheckShows(root, "SetToyByItemID 8", label)
        -- The old draw makes no more calls and doesn't hide it. The new one anchors and shows the toy.
        assert.same({ "anchor", "SetToyByItemID" }, Names({ unpack(tip.calls, made + 1) }), label)
      end },
      ["closing, then selecting again"] = { function()
        tip.answers = {}
        Tooltip.Hidden(root)
        Select(TOY)
      end, function(made, label)
        CheckShows(root, "SetToyByItemID 8", label)
        assert.same({ "anchor", "SetToyByItemID" }, Names({ unpack(tip.calls, made + 1) }), label)
      end },
      ["a newer selection in another flyout"] = { function()
        tip.answers = {}
        Select(TOY, root2)
      end, function(_, label) CheckShows(root2, "SetToyByItemID 8", label) end },
      ["closing, then another flyout"] = { function()
        tip.answers = {}
        Tooltip.Hidden(root)
        Select(TOY, root2)
        Tooltip.Hidden(root)
      end, function(_, label) CheckShows(root2, "SetToyByItemID 8", label) end },
      ["a newer selection, then a close"] = { function()
        Select(TOY)
        Tooltip.Hidden(root)
      end, function(_, label) CheckGone(label) end },
    }
    EVENTS.foreign.foreign = true

    -- The entry method's answers, and whether it counts as shown.
    local OUTCOMES = { { nil, true }, { "none" }, { "stopped" }, { "error" }, { "raise" } }
    local POINTS = {
      { "anchor", 1, "anchor" }, { "SetItemByID", 1, "entry" }, { "anchor", 2, "the second anchor" },
      { "SetText", 1, "SetText" }, { "Show", 1, "Show" },
    }

    -- Starts a draw of item 5 with a selection, or with new data for the tooltip already shown.
    local function Start(how)
      if how == "update" then
        local answers, before, after = tip.answers, tip.before, tip.after
        tip.answers, tip.before, tip.after = {}, {}, {}
        Select(Info({ name = "Old", displayName = "Old" }))
        tip.answers, tip.before, tip.after = answers, before, after
        TakeCalls()
        Update(Info())
      else
        Select(Info())
      end
    end

    before_each(function()
      root2 = _G.CreateFrame("Frame", nil, _G.UIParent)
    end)

    for name, event in pairs(EVENTS) do
      it(name .. ", before or after each call, whatever the call returns", function()
        local ran = 0
        for _, how in ipairs({ "selection", "update" }) do
          for outcome = 1, #OUTCOMES do
            for _, point in ipairs(POINTS) do
              for _, when in ipairs({ "before", "after" }) do
                for _, raises in ipairs({ false, true }) do
                  local call, nth = point[1], point[2]
                  local answer, shown = OUTCOMES[outcome][1], OUTCOMES[outcome][2]
                  local entry = call == "SetItemByID"
                  local reached = not shown or (call == "anchor" and nth == 1) or entry
                  local own = raises and (call == "SetText" or call == "Show")
                  -- Something else can take the tooltip before a call takes effect. Only a call that
                  -- changes nothing then (one that raises) can be told apart from our own change.
                  local blind = event.foreign and when == "before" and not own
                    and not (entry and answer == "raise")
                  if reached and (own or not raises) and not blind then
                    ran = ran + 1
                    local label = table.concat({ how, tostring(answer), point[3], when, tostring(raises) }, ", ")
                    -- A new module and tooltip each time, so nothing is left from the last one.
                    assert(loadfile("Sofabound/RingFlyoutTooltip.lua"))("Sofabound", ns)
                    Tooltip, tip, secrets = ns.RingFlyoutTooltip, wow.MakeGameTooltip(), {}
                    root = _G.CreateFrame("Frame", nil, _G.UIParent)
                    root2 = _G.CreateFrame("Frame", nil, _G.UIParent)
                    tip.answers.SetItemByID = answer
                    if own then tip.answers[call] = "raise" end
                    local made
                    During(call, when, function()
                      made = #tip.calls
                      event[1]()
                    end, nth)
                    Start(how)
                    assert.is_number(made, label .. ": never happened")
                    tip.answers.GetOwner, _G.issecretvalue = nil, nil
                    event[2](made, label)
                    assert.same({}, wow.errors, label)
                    assert.same({}, wow.GameTooltipProblems(), label)
                  end
                end
              end
            end
          end
        end
        assert.equal(event.foreign and 78 or 120, ran)
      end)
    end

    describe("the cases from the security review", function()
      local CASES = {
        { "A: taken during the entry method, which returns false", "SetItemByID", "stopped",
          { "anchor", "SetItemByID" } },
        { "B: taken during the entry method, which raises", "SetItemByID", "raise", { "anchor", "SetItemByID" } },
        { "C: taken during the first anchor call", "anchor", nil, { "anchor" } },
        { "E: taken during SetText", "SetText", nil, { "anchor", "SetItemByID", "anchor", "SetText" } },
      }
      for _, case in ipairs(CASES) do
        it(case[1], function()
          if case[2] == "SetText" then tip.answers.SetItemByID = "none" else tip.answers.SetItemByID = case[3] end
          During(case[2], "after", function() tip.Take(other, "Other") end)
          Start("update")
          assert.same(case[4], Names(TakeCalls()))
          CheckShows(other, "Other")
          -- Later data doesn't take it back either.
          Update(Info({ name = "New" }))
          assert.same({}, TakeCalls())
        end)
      end

      it("D: the owner can't be read after the method fails", function()
        for _, answer in ipairs({ "stopped", "error", "raise" }) do
          tip.answers = { SetItemByID = answer }
          During("SetItemByID", "after", function() tip.answers.GetOwner = "raise" end)
          Start("update")
          assert.same({ "anchor", "SetItemByID" }, Names(TakeCalls()))
        end
      end)

      it("F: closed during an entry method that fails", function()
        tip.answers.SetItemByID = "stopped"
        During("SetItemByID", "before", function() Tooltip.Hidden(root) end)
        Select(Info())
        assert.same({ "anchor", "SetItemByID", "Hide" }, Names(TakeCalls()))
        CheckGone()
      end)

      it("G: closed during the first anchor call, before or after it sets the owner", function()
        for _, when in ipairs({ "before", "after" }) do
          During("anchor", when, function() Tooltip.Hidden(root) end)
          Select(Info())
          assert.same({ "anchor", "Hide" }, Names(TakeCalls()))
          CheckGone()
        end
      end)
    end)

    it("the fallback anchor needs an owner that's nil or our root", function()
      for _, case in ipairs({ { nil, true }, { true, true }, { false, false } }) do
        local owner = case[1]
        if owner == true then owner = root elseif owner == false then owner = other end
        tip.answers.SetItemByID = function()
          tip.Take(owner, "Left")
          return false
        end
        Select(Info())
        if case[2] then
          CheckShows(root, "Bread")
        else
          CheckShows(other, "Left")
        end
      end
    end)

    it("a secret nil owner before the fallback anchor: no more calls", function()
      tip.answers.SetItemByID = "none"
      During("SetItemByID", "after", function() Secret(SECRET_NIL) end)
      Select(Info())
      assert.same({ "anchor", "SetItemByID" }, Names(TakeCalls()))
    end)

    it("a call that returns true after something else hid or took the tooltip isn't repeated", function()
      for _, lose in ipairs({ tip.Vanish, function() tip.Take(other, "Other") end }) do
        During("SetItemByID", "after", lose)
        Select(Info())
        assert.same({ "anchor", "SetItemByID" }, Names(TakeCalls()))
        assert.is_not.equal(root, tip.owner)
      end
    end)

    it("inside our own Hide: a close, or a new selection in this flyout or another", function()
      for _, when in ipairs({ "before", "after" }) do
        for _, hide in ipairs({
          function() Select(nil) end, function() Tooltip.Hidden(root) end, function() Update(nil) end,
          -- A draw that fails and hides what's left.
          function()
            tip.answers.SetItemByID, tip.answers.SetText = "error", "raise"
            Select(Info())
          end,
        }) do
          for _, act in ipairs({ "close", "select", "other", "select and close" }) do
            local label = when .. ", " .. act
            tip.answers = {}
            Select(Info())
            local ran = false
            During("Hide", when, function()
              ran, tip.answers = true, {}
              if act == "close" then
                Tooltip.Hidden(root)
              else
                Select(TOY, act == "other" and root2 or root)
                if act == "select and close" then Tooltip.Hidden(root) end
              end
            end)
            hide()
            assert.is_true(ran, label)
            if act == "select" then
              CheckShows(root, "SetToyByItemID 8", label)
            elseif act == "other" then
              CheckShows(root2, "SetToyByItemID 8", label)
              Tooltip.Hidden(root2)
            else
              CheckGone(label)
            end
            Tooltip.Hidden(root)
            CheckGone(label)
          end
        end
      end
    end)

    it("inside a read of the owner: a close or a new selection, at each read", function()
      Select(Info()) -- so every draw below starts with the leftover check
      -- The leftover check, the check before the draw, and one after the first anchor. Showing the
      -- name adds one before the second anchor, one after it and one before Show.
      local READS = { ["true"] = 3, none = 6, error = 6 }
      for _, how in ipairs({ "selection", "update" }) do
        for answer, expected in pairs(READS) do
          Tooltip.Hidden(root)
          tip.answers = { SetItemByID = answer ~= "true" and answer or nil }
          local reads = 0
          tip.after.GetOwner = function() reads = reads + 1 end
          Start(how)
          tip.after = {}
          assert.equal(expected, reads, how .. ", " .. answer)
        end
      end
      for _, how in ipairs({ "selection", "update" }) do
        for _, answer in ipairs({ "true", "none", "error" }) do
          for _, act in ipairs({ "close", "select", "other" }) do
            for nth = 1, READS[answer] do
              local label = table.concat({ how, answer, act, nth }, ", ")
              tip.answers = { SetItemByID = answer ~= "true" and answer or nil }
              Tooltip.Hidden(root)
              local ran = false
              During("GetOwner", "after", function()
                ran = true
                if act == "close" then
                  Tooltip.Hidden(root)
                else
                  Select(TOY, act == "other" and root2 or root)
                end
              end, nth)
              Start(how)
              assert.is_true(ran, label)
              if act == "close" then
                CheckGone(label)
              else
                CheckShows(act == "other" and root2 or root, "SetToyByItemID 8", label)
              end
              tip.after = {}
              Tooltip.Hidden(root)
              Tooltip.Hidden(root2)
            end
          end
        end
      end
    end)

    it("a close or a new selection in the owner check right before a call stops that call", function()
      for _, case in ipairs({
        -- The call made just before that check, and the calls made by then.
        { "anchor", 1, { "anchor" } },
        { "SetItemByID", 1, { "anchor", "SetItemByID" } },
        { "anchor", 2, { "anchor", "SetItemByID", "anchor" } },
        { "SetText", 1, { "anchor", "SetItemByID", "anchor", "SetText" } },
      }) do
        for _, act in ipairs({ "close", "select" }) do
          tip.answers = { SetItemByID = "error" }
          Tooltip.Hidden(root)
          TakeCalls()
          During(case[1], "after", function()
            During("GetOwner", "after", function()
              if act == "close" then Tooltip.Hidden(root) else Select(TOY) end
            end)
          end, case[2])
          Select(Info())
          local expected = { unpack(case[3]) }
          for _, name in ipairs(act == "close" and { "Hide" } or { "anchor", "SetToyByItemID" }) do
            expected[#expected + 1] = name
          end
          assert.same(expected, Names(TakeCalls()), case[1] .. case[2] .. act)
        end
      end
    end)

    it("a new selection in the owner check before a draw: only the new one is drawn", function()
      for _, how in ipairs({ "selection", "update" }) do
        if how == "update" then Select(Info({ name = "Old" })) end
        TakeCalls()
        -- An update's first owner check is the one for a leftover tooltip.
        During("GetOwner", "after", function() Select(TOY) end, how == "update" and 2 or 1)
        if how == "update" then Update(Info()) else Select(Info()) end
        assert.same({ "anchor", "SetToyByItemID" }, Names(TakeCalls()), how)
        CheckShows(root, "SetToyByItemID 8")
      end
    end)

    it("a new selection in the leftover check: its own tooltip isn't hidden first", function()
      Select(Info())
      TakeCalls()
      During("GetOwner", "after", function() Select(TOY) end)
      Select(Info({ id = 6 }), root2)
      assert.same({ "anchor", "SetToyByItemID" }, Names(TakeCalls()))
      CheckShows(root, "SetToyByItemID 8")
    end)

    it("a Hide that raises or is missing after a failed draw isn't reported", function()
      for _, answer in ipairs({ "raise", "missing" }) do
        tip.answers = { SetItemByID = "error", SetText = "raise", Hide = answer }
        Select(Info())
        assert.same({}, wow.errors)
        assert.is_false(tip.raw:IsVisible())
      end
    end)

    it("a close or a new selection in the owner check before hiding after a failed draw: no extra Hide", function()
      for _, act in ipairs({ "close", "select" }) do
        tip.answers = { SetItemByID = "error", SetText = "raise" }
        During("SetText", "after", function()
          During("GetOwner", "after", function()
            if act == "close" then Tooltip.Hidden(root) else Select(TOY) end
          end)
        end)
        Select(Info())
        local calls = Names({ unpack(TakeCalls(), 5) })
        assert.same(act == "close" and { "Hide" } or { "anchor", "SetToyByItemID" }, calls)
      end
    end)

    it("new data during a draw is drawn when that draw ends, while the tooltip is ours", function()
      local new = Info({ name = "New", displayName = "New" })
      for _, point in ipairs({ { "anchor" }, { "SetItemByID" }, { "SetText", "none" }, { "Show", "none" } }) do
        for _, when in ipairs({ "before", "after" }) do
          tip.answers = { SetItemByID = point[2] }
          Tooltip.Hidden(root)
          During(point[1], when, function() Update(new) end)
          Select(Info())
          local label = point[1] .. " " .. when
          CheckShows(root, point[2] and "New" or "SetItemByID 5", label)
          local draws = 0
          for _, call in ipairs(TakeCalls()) do
            if call[1] == "SetItemByID" then draws = draws + 1 end
          end
          assert.equal(2, draws, label)
          Update(new)
          assert.same({}, TakeCalls(), label) -- its key was saved
        end
      end
      During("anchor", "after", function()
        Update(new)
        tip.Take(other, "Other")
      end)
      tip.answers = {}
      Select(Info())
      assert.same({ "anchor" }, Names(TakeCalls()))
      CheckShows(other, "Other")
    end)

    it("an old draw can't change the key saved for a newer selection", function()
      for _, when in ipairs({ "before", "after" }) do
        for _, name in ipairs({ "anchor", "SetItemByID" }) do
          During(name, when, function() Select(TOY) end)
          Select(Info())
          TakeCalls()
          Update(TOY)
          assert.same({}, TakeCalls())
          Update(Info())
          assert.same({ "anchor", "SetItemByID" }, Names(TakeCalls()))
        end
      end
    end)

    it("code that always calls back can't loop without end, and a close still hides the tooltip", function()
      for _, name in ipairs({ "GetOwner", "anchor", "SetItemByID", "SetText", "Show", "Hide" }) do
        for _, when in ipairs({ "before", "after" }) do
          for _, act in ipairs({ "select", "update", "close", "select and close" }) do
            for _, answer in ipairs({ "true", "none", "error" }) do
              local label = table.concat({ name, when, act, answer }, ", ")
              tip.answers = { SetItemByID = answer ~= "true" and answer or nil }
              local times = 0
              tip[when][name] = function()
                times = times + 1
                if times > 200 then return end -- so a failing test ends
                if act == "update" then
                  Update(Info({ name = "Name " .. times, displayName = "Name " .. times }))
                elseif act == "close" then
                  Tooltip.Hidden(root)
                else
                  Select(Info({ id = 5 }))
                  if act == "select and close" then Tooltip.Hidden(root) end
                end
              end
              Select(Info())
              Update(Info({ name = "New" }))
              Tooltip.Hidden(root)
              assert.is_true(times < 200, label .. ": " .. times)
              tip[when][name] = nil
              Tooltip.Hidden(root)
              CheckGone(label)
              tip.calls = {}
            end
          end
        end
      end
    end)

    it("if it still has work after its last round, it hides a closed flyout's tooltip, and catches up later",
      function()
      -- Five selections in a row, each made during the last one's draw. The fifth is then closed.
      local times = 0
      tip.after.SetItemByID = function()
        times = times + 1
        if times < 5 then Select(Info()) else Tooltip.Hidden(root) end
      end
      Select(Info())
      assert.equal(5, times)
      CheckGone()
      assert.same({ "Hide" }, TakeCalls()[11])
      -- If the last one is a new selection, the next update draws it, because the tooltip is still ours.
      times = 0
      tip.after.SetItemByID = function()
        times = times + 1
        Select(times < 5 and Info() or TOY)
      end
      Select(Info())
      assert.equal(5, times)
      assert.equal("SetItemByID 5", tip.text)
      tip.after.SetItemByID = nil
      Update(TOY)
      CheckShows(root, "SetToyByItemID 8")
    end)

    describe("a selection left waiting when Settle ends", function()
      -- Each leaves the toy selected but not drawn, with the tooltip still ours. Returns the number of
      -- errors that should have been reported.
      local LEAVE = {
        ["at the round limit"] = function()
          local times = 0
          tip.after.SetItemByID = function()
            times = times + 1
            Select(times < 5 and Info() or TOY)
          end
          Select(Info())
          assert.equal(5, times)
          return 0
        end,
        ["inside the Hide of the last leftover check"] = function()
          local times, hides = 0, 0
          tip.after.SetItemByID = function()
            times = times + 1
            if times < 5 then Select(Info()) else Tooltip.Hidden(root) end
          end
          tip.before.Hide = function()
            hides = hides + 1
            Select(TOY)
          end
          tip.answers.Hide = "raise" -- so the tooltip stays ours
          Select(Info())
          assert.same({ 5, 1 }, { times, hides })
          return 0
        end,
        ["after a reported error"] = function()
          Select(Info()) -- so there's a leftover check, which raises before the selection is handled
          _G.issecretvalue = function() error("boom") end
          Select(TOY)
          return 1
        end,
      }

      for name, leave in pairs(LEAVE) do
        local function Leave()
          local expected = leave()
          local errors = wow.errors
          wow.errors, tip.before, tip.after, tip.answers, _G.issecretvalue = {}, {}, {}, {}, nil
          assert.equal(expected, #errors)
          for _, err in ipairs(errors) do assert.is_truthy(tostring(err):find("boom", 1, true)) end
          CheckShows(root, "SetItemByID 5")
          TakeCalls()
        end

        for what, act in pairs({
          ["the same data"] = function() Update(TOY) end,
          ["changed data"] = function() Update(Info({ kind = "toy", id = 8, name = "New", displayName = "New" })) end,
          ["another flyout closing"] = function() Tooltip.Hidden(root2) end,
        }) do
          it(name .. ": " .. what .. " doesn't take the tooltip back, but a real new selection does", function()
            Leave()
            tip.Take(other, "Other")
            for _ = 1, 2 do
              act()
              assert.same({}, TakeCalls())
              CheckShows(other, "Other")
              assert.same({}, wow.errors)
            end
            Select(TOY)
            assert.same({ { "anchor", root }, { "SetToyByItemID", 8 } }, TakeCalls())
            CheckShows(root, "SetToyByItemID 8")
            assert.same({}, wow.errors)
          end)
        end

        it(name .. ": a later update draws it, once, while the tooltip is ours", function()
          Leave()
          Update(TOY)
          assert.same({ { "anchor", root }, { "SetToyByItemID", 8 } }, TakeCalls())
          CheckShows(root, "SetToyByItemID 8")
          Update(TOY)
          assert.same({}, TakeCalls())
          assert.same({}, wow.errors)
        end)
      end
    end)

    it("hides the last flyout's tooltip before drawing another's, in case that draw can't start", function()
      Select(Info())
      TakeCalls()
      _G.GameTooltip_SetDefaultAnchor = nil
      Select(TOY, root2)
      CheckGone()
      assert.same({ "Hide" }, Names(TakeCalls()))
    end)

    it("a tooltip left up because its owner couldn't be read is hidden by a later call", function()
      Select(Info())
      tip.answers.GetOwner = "raise"
      Tooltip.Hidden(root)
      tip.answers.GetOwner = nil
      CheckShows(root, "SetItemByID 5")
      Tooltip.Hidden(root2)
      CheckGone()
    end)

    it("a newer selection that can't be drawn leaves the tooltip alone, and the next update draws it", function()
      During("SetItemByID", "after", function()
        tip.answers.GetOwner = "raise"
        Select(TOY)
      end)
      Select(Info())
      assert.same({ "anchor", "SetItemByID" }, Names(TakeCalls()))
      tip.answers.GetOwner = nil
      Update(TOY)
      CheckShows(root, "SetToyByItemID 8")
    end)

    it("an unexpected error is reported, and later calls still work", function()
      _G.issecretvalue = function() error("boom") end
      Select(Info())
      local errors = wow.errors
      wow.errors = {}
      assert.equal(1, #errors)
      assert.is_truthy(tostring(errors[1]):find("boom", 1, true))
      _G.issecretvalue = nil
      Select(Info())
      CheckShows(root, "SetItemByID 5")
    end)
  end)

  it("N1: a selection made while the owner couldn't be read is drawn by the next update, once", function()
    Select(Info())
    tip.answers.GetOwner = "raise"
    Select(Info({ id = 6 }))
    tip.answers.GetOwner = nil
    CheckShown("SetItemByID 5")
    TakeCalls()
    Update(Info({ id = 6 }))
    assert.same({ { "anchor", root }, { "SetItemByID", 6 } }, TakeCalls())
    CheckShown("SetItemByID 6")
    Update(Info({ id = 6 }))
    assert.same({}, TakeCalls())
    -- Even if its info is empty (nothing to show, so it hides the old tooltip).
    tip.answers.GetOwner = "raise"
    Select({})
    tip.answers.GetOwner = nil
    Update({})
    CheckHidden()
    Select(Info())
    -- Not if something else has taken it by then.
    tip.answers.GetOwner = "raise"
    Select(Info({ id = 7 }))
    tip.answers.GetOwner = nil
    tip.Take({}, "Other")
    TakeCalls()
    Update(Info({ id = 7 }))
    assert.same({}, TakeCalls())
    assert.equal("Other", tip.text)
  end)

  describe("the key (AC12)", function()
    local REBUILT = 2 -- an anchor and an entry call

    it("a new selection is always shown, even with the same key or the same table", function()
      local info = Info()
      for _, each in ipairs({ info, Info(), info }) do
        Select(each)
        assert.equal(REBUILT, #TakeCalls())
      end
    end)

    it("the same data rebuilds nothing, and fields outside the key don't count", function()
      for _, entry in ipairs(Entries()) do
        local info = entry[1]
        Select(info)
        TakeCalls()
        for i = 1, 5 do
          local again = {}
          for key, value in pairs(info) do again[key] = value end
          again.icon, again.count, again.start, again.duration = i, i, i, i
          again.known, again.usable, again.onCooldown = i % 2 == 0, i % 2 == 1, i % 2 == 0
          Update(again)
        end
        assert.same({}, TakeCalls())
      end
    end)

    it("a change to each field rebuilds it once, including to and from nil", function()
      local base = { kind = "mount", id = 7, name = "Mount", displayName = "Mount", spellID = 1, guid = "A" }
      for key, value in pairs({ kind = "item", id = 8, name = "New", displayName = "New", spellID = 2,
        guid = "B" }) do
        local changed, without = {}, {}
        for k, v in pairs(base) do changed[k], without[k] = v, v end
        changed[key], without[key] = value, nil
        Select(base)
        for _, info in ipairs({ changed, without, base }) do
          TakeCalls()
          Update(info)
          local calls = TakeCalls()
          assert.equal("anchor", (calls[1] or {})[1], key)
          assert.equal(root, tip.owner, key)
          Update(info)
          Update(info)
          assert.same({}, TakeCalls(), key)
        end
      end
    end)

    it("every secret counts as the same value, different from any plain one, and is never compared", function()
      -- Two secrets in turn. Comparing them would show they differ and rebuild the tooltip each time.
      for _, key in ipairs({ "kind", "id", "name", "displayName", "spellID", "guid" }) do
        _G.issecretvalue = nil
        Select(Info())
        secrets = {}
        Secret("secret A", "secret B", false)
        TakeCalls()
        Update(Info({ [key] = "secret A" }))
        assert.is_true(#TakeCalls() > 0, key) -- plain (or nil) to secret
        Update(Info({ [key] = "secret B" }))
        Update(Info({ [key] = false }))
        Update(Info({ [key] = "secret A" }))
        assert.same({}, TakeCalls(), key)
        Update(Info())
        assert.is_true(#TakeCalls() > 0, key) -- and back
      end
    end)

    it("a secret nil is different from a plain nil", function()
      local info = { kind = "item", id = 5, name = "Bread", displayName = "Bread" }
      Select(info)
      TakeCalls()
      Secret(SECRET_NIL) -- spellID and guid
      Update(info)
      assert.equal(REBUILT, #TakeCalls())
      Update(info)
      assert.same({}, TakeCalls())
    end)

    it("never changes info", function()
      for _, entry in ipairs(Entries()) do
        local info, copy = entry[1], {}
        for key, value in pairs(info) do copy[key] = value end
        local writes = 0
        local proxy = setmetatable({}, { __index = info, __newindex = function() writes = writes + 1 end })
        Select(proxy)
        tip.answers[entry[2][1]] = "none"
        Update(setmetatable({ name = "New" }, { __index = info, __newindex = function() writes = writes + 1 end }))
        Select(proxy)
        assert.equal(0, writes)
        assert.is_nil(next(proxy))
        assert.same(copy, info)
      end
    end)
  end)
end)
