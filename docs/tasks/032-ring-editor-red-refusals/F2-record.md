# Record: 032 F2: The ring editor accepts a quest key from the keyring

- Completed: 2026-12-09
- Files: Sofabound/Rings.lua (edit), Sofabound/RingPicker.lua (edit), tests/wow_stubs.lua (edit),
  tests/rings_spec.lua (edit), tests/ring_commands_spec.lua (edit), tests/ring_editor_drag_spec.lua (edit),
  tests/ring_picker_spec.lua (edit), docs/specs/018-ring-editor-mouse-drag-and-drop.md (edit, Behavior 1.6),
  CLAUDE.md (edit, "Item data loading"), docs/test-plans/032-ring-editor-red-refusals.md (edit),
  docs/tasks/032-ring-editor-red-refusals/F2.md (edit)
- Review rounds: 1 (code APPROVE, security PASS; nits only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings beyond one test nit)
- Design: not needed (UI: no; refusal texts unchanged)
- Tests: added key tests for ItemHasNoUse/IsKeyItem (fallback 13, Enum override, bad class reads), drop
  (slot and tab), `/sofa ring add` (ID, item:ID, link, bag name, unloaded by event and poll), Add picker (key
  not listed, placeholder drops out, raise/absent Rings still listed), existing key slice kept; stub
  GetItemInfoInstant returns per-item classID/subClassID. luacheck clean, busted 5402 passing, 0 pending
- Open nits:
  - `Rings.lua` repeats RingPicker's "Enum value or fallback" logic (`EnumValue`); share it if a third copy appears.
  - `Rings.lua`'s new `PlainNumber` has no NaN check, unlike RingPicker's (no effect: NaN never equals 13).
  - The `Key = "SECRET"` test case is rejected by the number check before the secret check matters.
  - The Add picker still never scans the keyring (bags 0..NUM_BAG_SLOTS), as before.
- Pattern conflicts: none
- Unverified: whether `Enum.ItemClass` exists on Forever (fallback 13 covers it); a key carried in a normal bag
  (C1 read only the keyring copy; class is per item ID, so it should match); A4/D7 in game.
- Carry to test plan: retest A4 (with the keyring key), A5, D3, D4, new D7.
- Carry to release: the 0.9.4 line from F1 can say "... items with no use, including keys, ...".
