# Record: T2: Add the shared footer order, the settings data and the focus model
- Completed: 2026-12-22
- Files: Sofabound/SettingsData.lua (new), Sofabound/SettingsState.lua (new), Sofabound/ControllerUI.lua (edit),
  Sofabound/Sofabound.toc (edit), tests/settings_data_spec.lua (new), tests/settings_state_spec.lua (new),
  tests/footer_order_spec.lua (new), tests/controller_ui_spec.lua (edit), tests/ring_editor_spec.lua (edit, load-order pin)
- Review rounds: 1 (no must-fix findings)
- Coder model: sonnet
- Security: not needed (Sensitive: no; the code reviewer agreed)
- Design: APPROVE (no must-fix findings)
- Tests: added the three new spec files, updated two; luacheck clean, busted 5457 passing, 0 pending
- Decisions (both follow today's code): `Reset` leaves an invalid saved value alone, because it already reads as the default. Without
  the Rings rows, Use Slices With and Ring Editor are left out too.
- Open nits:
  - `SettingsData.Reset`: an error in one module function stops the later ones.
  - `SettingsState.lua`'s header is 7 lines (the limit is 3).
  - `ControllerUI.lua:43-44`: the comment reads as if footer_order_spec.lua also checks dialog buttons.
  - footer_order_spec.lua doesn't see a footer made through `pcall(ui.NewFooter, ...)`. There are none.
  - A window registered by a later spec has no description until that spec adds one.
- Pattern conflicts: the footer words (Select, Back, Close, Cancel) are fixed English, as in the ring editor. Blizzard uses its own
  translated strings (`ACTION_LABEL_SELECT`, `FRAME_ACTION_BACK` and so on). The designer suggests keeping this for now and changing
  both windows together in a later spec.
- Carry to T3: row states, tooltip text, footer table
- Carry to T4: choice field name, ends of the select, button order test
- Carry to test plan: the white words and line breaks look right in the tooltips of Default Ring Style and Use Slices With
