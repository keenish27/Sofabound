# Record: T2: Remove the quantity picker
- Completed: 2026-12-14
- Files: deleted Sofabound/AHQuantityPicker.lua, Sofabound/QuantityPicker.lua, tests/ah_quantity_picker_spec.lua,
  tests/ah_quantity_picker_sell_spec.lua, tests/quantity_picker_spec.lua. Edited Sofabound/Sofabound.toc, AHSearchShortcuts.lua,
  AHSellPlace.lua, StickScroll.lua, StickScrollWindows.lua, Settings.lua; .luacheckrc; tests/static_spec.lua,
  settings_spec.lua, ah_buy_confirm_spec.lua, ah_search_shortcuts_spec.lua, ah_sell_place_spec.lua, stick_scroll_spec.lua,
  tab_switch_spec.lua, ring_editor_place_spec.lua
- Review rounds: 1 (code APPROVE, security PASS, nits only)
- Coder model: opus (Sensitive: yes)
- Decisions: the write check (`AH_WRITE_LINES`) also lets through two exact lines that only check a method exists, beside the
  index's one real call. `C_AuctionHouse` is banned by the every-file check instead. AC8's check also catches the name as two words.
- Security: PASS (no findings)
- Design: not needed (UI: no)
- Tests: AC7 for every AH file, AC8 but for the saved key; luacheck clean, busted 5195 passing, 0 pending
- Open nits: uneven comment wrapping at `Settings.lua:57-60` (T4 edits there); `.claude/agents/ui-designer.md:50` still names
  `QuantityPicker.lua`; lost checks of the stub sell panels (carried to T4)
- Unverified: the "disable Sofabound" popup being gone in game (AC10)
- Carry to T3, T4, T6: in each task file, "Notes from T2"
