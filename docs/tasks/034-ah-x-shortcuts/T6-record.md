# Record: T6: Show the X footer and update the docs
- Completed: 2026-12-14
- Files: Sofabound/AHXShortcuts.lua, .luacheckrc, tests/ah_x_shortcuts_spec.lua, tests/wow_stubs.lua, README.md, CHANGELOG.md,
  docs/client-facts.md, docs/specs/020-list-scroll-bars-and-ah-quantity-picker.md, docs/specs/027-ah-sell-quantity-picker.md,
  docs/specs/029-ah-sell-place-cursor-item.md, CLAUDE.md (all edit)
- Review rounds: 1 (code APPROVE, security PASS, design APPROVE; nits only)
- Coder model: opus (Sensitive: yes)
- Decisions: T5's press check moved into `ReadHold`, shared by `OnPress` and the footer. Footer hides at combat start even if
  X stays bound under lockdown (spec: `PLAYER_REGEN_DISABLED` hides). `OwnsKey` reads `GetBindingAction` under `pcall`.
  The CLAUDE.md hard-rule line carries no date, like the others.
- Security: PASS (no findings)
- Design: APPROVE (2 wording nits, below)
- Tests: footer block (layout, labels per panel with secret/raising text, every States row, same-frame "Release:" removal,
  raising draw functions, no footer, no atlases); AssertLive/AssertIdle check the footer; luacheck clean, busted 5377 passing, 0 pending
- Open nits: README.md:31-32 and CHANGELOG.md:9 "or use its Max button": only Sell has Max. README.md:157-160 "posting has
  none": Blizzard can show a server post warning ("usually has none"). AHXShortcuts.lua:397-398/419: if another owner takes X
  while it's held, the footer shows until release (`bound and OwnsKey()` would fix). ah_x_shortcuts_spec.lua:1302 title says X
  down in combat but never presses. client-facts.md:239 "SetPostItem is a likely second source" is inference, not observed.
  README "New in 0.9.3" still describes the picker (ages out with the next "New in").
- Unverified: footer position with FOOTER_X/FOOTER_Y = 0,0 on all four panels (clear of tabs, RB icon, clamp); couch
  readability; ring around the X icon; real label global text.
- Carry to test plan: footer placement and AC13 checks above; footer hides at combat start and returns after.
- Carry to release: CurseForge description needs the README changes pasted by hand. `.claude/agents/ui-designer.md` still
  names `QuantityPicker.lua` (user to decide).
