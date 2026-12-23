# Record: T1: Share the ring editor's window parts and controller keys
- Completed: 2026-12-22
- Files: Sofabound/WindowParts.lua (new), Sofabound/WindowKeys.lua (new), Sofabound/RingEditor.lua (edit),
  Sofabound/RingEditorPopup.lua (edit), Sofabound/Sofabound.toc (edit), .luacheckrc (edit, comment only),
  tests/window_keys_spec.lua (new), tests/static_spec.lua (edit), tests/ring_editor_spec.lua (edit)
- Review rounds: 1 (no must-fix findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (two low findings, both carried on)
- Design: not needed (UI: no)
- Tests: added window_keys_spec.lua (15); static checks now also cover the `Window*` files. The load-order pin in
  ring_editor_spec.lua changed too: T1 didn't list that file, but the index fixes the TOC order. luacheck clean,
  busted 5420 passing, 0 pending
- Decision: the poll and the deferred unbind check `owner:IsVisible()`, not the window's `IsShown()`, because a key set only knows
  its owner. Both reviewers found it safe.
- Open nits: the poll doesn't restart if `Bind` runs before a pending unbind is handled (older than this spec, not reachable
  today); two empty section banners in RingEditor.lua
- Unverified: nothing was tested in game
- Carry to T2: the TOC order test in ring_editor_spec.lua needs updating
- Carry to T3: the poll fix, the `onInput` guard, one window at a time, the TOC order test
- Carry to T5: one window at a time (with a test), the empty banners
- Carry to test plan: the ring editor's A/B/X/Y and D-pad still work, and the player's keys come back after closing it, also when
  combat starts while it's open
