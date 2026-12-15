# Record: T4: Add the X module: binding, tap and setting
- Completed: 2026-12-14
- Files: Sofabound/AHXShortcuts.lua (new), tests/ah_x_shortcuts_spec.lua (new); Sofabound/Sofabound.toc, Sofabound/Settings.lua,
  .luacheckrc, tests/wow_stubs.lua, tests/static_spec.lua, tests/settings_spec.lua, tests/ring_editor_place_spec.lua,
  tests/stick_scroll_spec.lua, tests/tab_switch_spec.lua (edit)
- Review rounds: 1 (code APPROVE, security PASS; nits only)
- Coder model: opus (Sensitive: yes)
- Decisions: `Bind()` never binds or takes X back while `IsKeyDown("PAD3")` reads true (a failing read counts as up). With no
  AH popup list or `StaticPopup_Visible`, X is never bound. The button is built with `ControllerUI.TryCreateFrame`, with no
  `type` or `clickbutton`; both edges are handled in `PreClick`.
- Security: PASS (no findings above low)
- Design: not needed (UI: no)
- Tests: 79 in ah_x_shortcuts_spec, plus settings, static, ring editor and stub tests; luacheck clean, busted 5296 passing, 0 pending
- Open nits: the "press dropped" tests press without `wow.SetKeyDown`, so they test only the fallback path (the real path is
  covered by the "X taken while held" tests). The static `PostButton` exception allows a plain read into a local (human review).
  `Settings.lua:2-3` header has an oddly short line.
- Unverified: the tap's cursor move from the secure button's `PreClick` (U2 and U3 cover its parts, not the whole)
- Carry to T5: in its task file, "Notes from T4"
- Carry to T6: in its task file, "Notes from T4"
