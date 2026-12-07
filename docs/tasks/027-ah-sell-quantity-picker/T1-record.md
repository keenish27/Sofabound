# Record: T1: Add the reusable QuantityPicker module (popup, maths, keys, footer, combat)
- Completed: 2026-12-05
- Files: Sofabound/QuantityPicker.lua (new), Sofabound/Sofabound.toc (edit),
  tests/quantity_picker_spec.lua (new), tests/static_spec.lua (edit),
  docs/tasks/027-ah-sell-quantity-picker.md (edit: "QuantityPicker's API" notes)
- Review rounds: 2 (round 1: code review found Confirm closed and reopened the picker when
  `onConfirm` returned false; security review found a `holdKeys` that calls `Close()` could leave the
  six PAD keys bound while closed and into combat. Fixed: `onConfirm` now runs while open, `Refresh`
  re-checks open/combat/callbacks after `holdKeys`, `PLAYER_REGEN_DISABLED` clears any keys still
  bound, and the popup's `OnHide` closes as Cancel. Round 2: both reviewers approved.)
- Coder model: opus (Sensitive: yes)
- Security: PASS (round 1 medium and low fixed; one low left, below)
- Tests: added quantity_picker_spec.lua (105 tests), static checks (no AH/TabSwitch/RingEditor
  names in QuantityPicker.lua, its `GLOBAL_LINES` entry, TOC order); luacheck clean, busted 4905
  passing, 0 pending
- Open nits: (security, low) a `holdKeys` that calls `Close()` then `Open(other)` inside the opening
  Refresh makes the outer `Open` send the second caller's `onOpen` again and return true to the
  first caller; no key leak. Fix if touched: `Open` reports success only while `callbacks` is still
  the table it created. (code) `Open` doesn't refuse while UIParent is hidden.
- Unverified: the popup's `OnHide` close on Alt-Z or a cinematic, in game.
- Carry to T2, T3: `onConfirm` runs while the picker is still open; return `false` to keep it open
  untouched; a `Close()` inside it closes as Cancel. Hiding the popup or UIParent (Alt-Z) closes it
  as Cancel. Don't reopen the picker from `onClose` or `onCancel` (it could bind A/B behind a hidden UI).
- Carry to test plan: open the picker, press Alt-Z, show the UI again: the picker is closed, and A
  and B do normal gamepad actions with no errors.
