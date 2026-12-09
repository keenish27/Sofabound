# Record: T1: Add the gear rule, the Gear list and the gear-free Items list
- Completed: 2026-12-08
- Files: Sofabound/RingData.lua, Sofabound/RingPicker.lua, Sofabound/Rings.lua, .luacheckrc,
  tests/wow_stubs.lua, tests/stubs_spec.lua, tests/ring_data_spec.lua, tests/ring_picker_spec.lua,
  tests/ring_display_spec.lua, tests/rings_spec.lua (all edit)
- Review rounds: 1 (code review approved, nits only)
- Coder model: sonnet (default)
- Security: not needed (Sensitive: no; reviewer flagged nothing security-relevant)
- Design: not needed (UI: no)
- Tests: added IsGearEquipLoc (AC2a), Items without gear (AC2b), "Gear (spec 031)" block (10 tests),
  worn-item slice display (AC5), PLAYER_EQUIPMENT_CHANGED in the event list, stub tests and export
  signature checks; luacheck clean, busted 5313 passing, 0 pending
- Open nits:
  - RingPicker.lua:222 reads `_G.GetInventoryItemID` inside the slot loop; could read it once.
  - RingPicker.lua:188-197 `IsGearItem` runs per bag slot, not per ID (picker rebuilds only).
  - ring_picker_spec.lua:224 secret-equipLoc test doesn't restore `_G.issecretvalue` itself (Reset does).
  - The "missing GetItemInfoInstant" test doesn't also assert Items still lists the item.
- Pattern conflicts: none
- Unverified: none beyond the spec's in-game ACs
- Notes: no secret-value stub helper; tests override `_G.issecretvalue`. `AddWornItems` calls
  `_G.GetInventoryItemID` under pcall directly (static_spec pins `CallAPI`'s `_G[space]` line).
  `.luacheckrc` lists the three new globals (NUM_BAG_SLOTS precedent).
- Carry to T2: `RingPicker.Rows("gear")` already routes to `RingPicker.Gear`; T2 adds "gear" to TABS,
  the note and the editor event.
