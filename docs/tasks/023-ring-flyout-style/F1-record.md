# Record: 023 F1: Make the Style row's dropdown a shared control
- Completed: 2026-12-01
- Files: `Sofabound/ChoiceBox.lua` (new), `Sofabound/RingEditorStyle.lua` (edit), `Sofabound/Sofabound.toc`
  (edit), `tests/choice_box_spec.lua` (new), `tests/ring_editor_style_spec.lua` (edit),
  `tests/static_spec.lua` (edit), `docs/test-plans/023-ring-flyout-style.md` (edit), `F1.md` (edit)
- Review rounds: 1 (code review and security review both passed the same snapshot; nits and low findings only)
- Coder model: opus (`Sensitive: yes`)
- Security: PASS (four low findings, listed below)
- Tests: added `choice_box_spec.lua`, five Style row tests and three static tests (AC32). Two existing Style
  row tests now read `TEXT_WIDTH`, `BOX_W` and `ArrowBackground` from `ChoiceBox`; the expected values
  didn't change. `check.sh` exited 0: luacheck clean, busted 4081 passing, 0 pending. With the stubs, the
  code reviewer ran the same steps on the old and new row, and every recorded state matched. Their steps
  didn't cover move mode, pickers, the confirm panel, the rename box, combat or refused saves. The
  reviewer read the code and relied on the existing tests for those.
- Open nits (no code change needed for F1):
  - `choice_box_spec.lua`, "it has its own copy" check: it still passes if `SetChoices` keeps the window's
    table. Fix: redraw (`SetValue`) before checking.
  - No test clicks an arrow that steps to `false`, which `ChoiceBox` allows as a value.
  - `static_spec.lua`: the new block separates the spec 019 rename comment from its `describe`.
  - `static_spec.lua`: the `ChoiceBox` check doesn't catch `SetPassThroughButtons`, named regions or
    `loadstring`. `ChoiceBox.lua` uses none of them.
  - `Open()` problem (security, low): see the first note for F2 below. Nothing calls `Open()` in F1.
- Unverified: how the row looks and works in game, which the stubs can't show. Nothing opens the list yet.
  Still to check in game once F2 opens it: its art, layering and mouse blocking, and whether the covers
  over disabled arrows get clicks. Both reviewers judged `GetRect` on our own plain frames, out of combat,
  to be ordinary use, so it isn't a `risk`. It hasn't been tested in game, and only `Open()` calls it.
- Carry to F2:
  - **Fix `Open()` before using it.** It sets `open = true` before placing the list, so an error while
    placing it would leave `IsOpen()` true with the list hidden. Place the list first. Treat a secret position as
    unknown: use `issecretvalue`, if it exists, before any type check, comparison or math.
  - **API:** pass `onChoose`, `onBoxClick` and `onBlockedStep` to `ChoiceBox.New`. `onBlockedStep` makes the
    covers: invisible buttons shown over disabled arrows only while the list is open. The control never
    closes itself after a click, so the window must do that. Methods: `Open`, `Close`, `IsOpen`,
    `MoveHighlight`, `GetHighlighted`, `SetValue`, `SetChoices` and `Reset`.
  - Default is `"default"` in the control. Change it back to nil before saving.
  - `Draw` updates an open list but doesn't close it. F2 must close it when the selected ring changes,
    or is edited elsewhere, deleted or retired. `RingEditorStyle.Hide` already closes it through `Reset`.
  - In browse mode, `OnMouseClick` runs `RingEditorDrag.Drop` before its other mode checks. Use a separate list
    mode, or check for an open list before `Drop`. Also block the drag and receive-drag scripts on the slots
    and drop area, and list row clicks while something is on the cursor. `RingEditorStyle.Click` returns
    early when an arrow can't step, and `onBlockedStep` needs its own route.
  - **The list should open above the box:** there are 66 pixels below the box, and the list needs 73. Add
    a test that uses the editor's real layout. The list's background art extends 22 pixels below it, over the
    box, so check in game that the value is still readable.
  - A clickable box always uses its normal art. If hover and press art are added, check it separately so a
    missing piece doesn't make the box and arrows flat.
  - List rows have a faint mouse-over texture, like the editor's other rows. The spec doesn't mention it.
    It doesn't move the highlight.
  - If F2 edits those test files, fix the nits above.
- Carry to test plan: F1's retest steps are in the test plan's results, under "F1 fixed". F2 rewrites the J
  steps and adds the popup checks.
