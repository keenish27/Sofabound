# Record: T2: Bind the stick directions while a ring is open, and use the aimed entry on release
- Completed: 2026-12-02
- Files: Sofabound/Ring.lua (edit), tests/ring_flick_button_spec.lua (new), tests/ring_spec.lua (edit),
  tests/static_spec.lua (edit), tests/camera_hold_spec.lua (edit: its snippet fingerprint table, not
  in the task's file list), tests/wow_stubs.lua (edit: `SecureActionOnClick` records `toy` actions,
  checked against `SECURE_ACTIONS.toy` in the export)
- Review rounds: 1 (code review APPROVE, security PASS; nits only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings; one low note for the test plan, below)
- Tests: added ring_flick_button_spec.lua (78 tests, incl. runs through the export's real
  SecureHandlers.lua); static checks: `PickCallUse`/`PICK_CALLERS` (now also covers
  `SummonPickedPet`), flick name and `PADRSTICK*` lines pinned, flick wrap in `OWN_WRAPS`, new
  pinned lines; luacheck clean, busted 4673 passing, 0 pending
- Open nits: `tests/ring_flick_button_spec.lua:537` `combat and {} or { }` is `{}` either way;
  `:124-128` wrap count via `select(2, (function() ... end)())` is hard to read; `Ring.lua:331-334`
  step 2 can store `flick-aim` with no session if the client delivers a release after
  `ClearBindings` (harmless: no key marked, `GetFlickAim` nil, next open resets; spec fixes the order).
- Unverified: the client's fallback from a `-KeyUp`-style suffix to the plain `type` attribute (C code;
  probe revs 2-5 cast with these names); items, toys, pets and mounts used from the flick button;
  whether a key's release reaches the button after its binding is cleared (safe either way).
- Carry to test plan: AC12 needs one pet flick and one mount flick: summon out of combat, then
  dismount the active mount in combat by flick; pass = no errors, no failed or blocked-action
  messages, `/reload` before each try. AC13: the center box (±0.5 per axis) and the dead zone
  (radius 0.5) overlap at the corners, so a release reading like (0.45, 0.3) can update the aim
  just before use; add "a straight flick never uses the neighbouring diagonal".
- Carry to T3: `Ring.GetFlickAim()` returns the header's `flick-aim` as a whole number 1-8 only
  while a `flick-key-*` is marked, else nil (no header, bad value). The flick button is
  `Ring.FLICK_NAME` ("SofaboundRing_Flick"); drive it in tests with `wow.KeyDown("PADRSTICKUP")` etc.
  and `wow.SetStick`. Center box constant: `Ring.FLICK_CENTER`. Snippet fingerprints live in both
  `tests/ring_spec.lua` and `tests/camera_hold_spec.lua`.
