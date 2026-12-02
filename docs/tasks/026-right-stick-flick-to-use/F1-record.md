# Record: 026 F1: Flicking the right stick toward an entry doesn't use it
- Completed: 2026-12-02
- Files: Sofabound/Ring.lua (edit), tests/ring_flick_button_spec.lua (edit), tests/ring_spec.lua (edit),
  tests/camera_hold_spec.lua (edit), docs/specs/026-right-stick-flick-to-use.md (edit, committed earlier
  with the user's choice), docs/test-plans/026-right-stick-flick-to-use.md (edit)
- Cause: at a push, the right-stick reading lags behind the key (in game 0.26-0.30 while the key had
  fired), so the 0.5 dead zone stored no aim and the release had nothing to use.
- Fix (user's choice A, 2026-12-02): only at a push (DOWN for an unmarked stick key) with no slot from
  the 0.5 rule, a reading from `Ring.FLICK_PUSH_DEAD` (0.15) stores its slot; under that, the key's own
  slot (Up 1, Right 3, Down 5, Left 7) unless another stick key is marked (then the previous aim stays).
  Every other event keeps the 0.5 rule; the second tap and `PICK_SLICE_SOURCE` are unchanged.
- Review rounds: 1 (code APPROVE, nits only; security PASS, lows only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings above low)
- Tests: new "a weak reading at a push (AC7, F1)" tests (in-game sequence, 0.15 floor both sides, each
  key's slot, diagonal second key, other events keep 0.5) in and out of combat, plus one through real
  SecureHandlers; two old tests updated for the new rule; fingerprints updated. 21 tests fail without
  the fix. luacheck clean, busted 4731 passing, 0 pending.
- Open nits: `tests/ring_flick_button_spec.lua:292-298` "keeps the last" test now passes for the wrong
  reason (its push reads 0.42, which stores slot 2 = previous aim); `Sofabound/Ring.lua:31` header still
  defines `flick-aim` as set only past the dead zone (the paragraph below it is right); exact 0.15
  boundary untested. Security low: a key whose release was lost stays marked, so a later push under 0.15
  keeps the old aim instead of the key's slot (no worse than before; if seen, clear other marks when a
  push reads in the center); readings 0.15-0.5 are trusted to point the right way (user accepted with A).
- Unverified: in game (A1, A10 and the rest of A, B, C, E2).
- Carry to release: 0.9.3 notes: "Flicking the right stick toward a ring entry now works when the push
  is quick (the stick's first reading no longer has to be past halfway)." Don't change version or
  CHANGELOG here.
- Carry to test plan: retest list added under "Retest after F1".
