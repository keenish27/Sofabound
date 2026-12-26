# Record: T3: Update the docs and What's New, and set version 0.12.2
- Completed: 2026-12-25
- Files: Sofabound/Sofabound.toc, Sofabound/WhatsNewNotes.lua, README.md, CHANGELOG.md, tests/whats_new_spec.lua (edits)
- Review rounds: 1 (approved, nits only)
- Security: not needed (Sensitive: no)
- Design: not needed (UI: no)
- Decision: README says "Sofabound never turns off Stealth or Shadowform to mount", not the task's "Picking a mount never ends Stealth", because
  the game itself might end Stealth when it summons.
- Tests: the What's New notes test now expects the 0.12.2 notes; luacheck clean, busted 6267 passing, 0 pending
- Open nits, all README wording: "Open it as a radial menu" now follows the cooldown sentences, so "it" is unclear (line 77). The Stealth and
  Shadowform sentence ends a druid and shaman tip, so a druid may read it as covering Prowl (190-193). "Warrior stances, paladin auras and
  hunter aspects don't turn off" says what the game does, which is unproven; "work as before" is safer (187).
- Carry to test plan: a druid who is Prowling is in Cat Form, so a mount pick out of combat should leave Cat Form and probably end Prowl. Note what happens.
- Carry to release: the CurseForge description is updated by hand.
