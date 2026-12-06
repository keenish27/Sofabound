# Record: T2: Move the buy panel onto QuantityPicker and remove AHQuantityPicker's own picker
- Completed: 2026-12-05
- Files: Sofabound/AHQuantityPicker.lua (edit), tests/ah_quantity_picker_spec.lua (edit),
  tests/static_spec.lua (edit), tests/settings_spec.lua (edit, line 877 only, allowed by the user 2026-12-05)
- Review rounds: 1 (code-reviewer APPROVE with 2 nits; security-reviewer PASS, no findings). Before
  review, check.sh failed at tests/settings_spec.lua:877 (called the removed `AHQuantityPicker.StepBy`);
  the coder's edit there was refused as outside the task's files, the run stopped (needs-user, work on
  `wip/027-t2`), and the user allowed the one-line edit to `ns.QuantityPicker.StepBy(4)`.
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Tests: buy-panel tests adapted to QuantityPicker (ring editor now closes the picker as Cancel, 3 tests
  renamed to say so); added: X/ApplyQuantity without QuantityPicker, IsOpen only for the AH's own open,
  old buttons and footer gone; new static check that AHQuantityPicker.lua names no picker keys or
  MoneyFrame art. quantity_picker_spec.lua unchanged (T1 already covered the moved tests).
  luacheck clean, busted 4891 passing, 0 pending
- Open nits:
  - N1: for up to 0.2 s after the ring editor opens, QuantityPicker's own poll can take back keys the
    editor took, until the AH's poll closes the picker (a press of A in that window could apply).
    Optional fix: pass `holdKeys = EditorShown` in `Open` (needs a one-line index change, which says
    the AH doesn't use it).
  - N2: while another caller holds the shared picker open, the (X) Quantity prompt stays shown and X
    bound, but X does nothing (Open refuses). No such caller exists yet.
- Unverified: the buy panel in game (test plan); T1's Alt-Z step.
- Carry to T3: the sell panels are "for the AH" too (same `openForAH`/`IsOpen`); if it fits, fix N2 there
  by treating any open picker as `pickerOpen` in `PromptState` without closing another caller's picker.
- Carry to test plan: ring editor opened while the buy picker is open closes it as Cancel (box
  unchanged, bumpers back, X prompt back after the editor closes); press A right as the editor opens
  (N1) and note what happens.
