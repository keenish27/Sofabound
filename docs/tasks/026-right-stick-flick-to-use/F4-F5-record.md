# Record: 026 F4 and F5: rolling the stick skips sides, uses mid-roll, and loses the last release
- Completed: 2026-12-05
- Files: Sofabound/Ring.lua (edit), docs/specs/026-right-stick-flick-to-use.md (edit),
  docs/test-plans/026-right-stick-flick-to-use.md (edit), docs/tasks/026-right-stick-flick-to-use/F4.md (edit),
  F5.md (edit), F4-F5-record.md (new), tests/ring_flick_button_spec.lua (edit), tests/ring_spec.lua (edit),
  tests/static_spec.lua (edit), tests/camera_hold_spec.lua (edit), tests/ring_display_spec.lua (edit),
  tests/ring_flyout_spec.lua (edit)
- What changed: `SofaboundRing_Flick` is replaced by four buttons `SofaboundRing_FlickUp/Down/Left/Right`
  (`Ring.FLICK_NAMES`; all or nothing; each key bound to its own button) (F5). At a reading of at least
  `Ring.FLICK_FAR` (0.8), every event but a push aims from the marked keys (one key: its side; two adjacent:
  the corner), if that slot is the reading's or next to it (F4 option A). A release uses the entry only when
  no other stick key is still marked; a DOWN for a marked key inside the center box unmarks it (F4 part 2).
- Review rounds: 1 (code review: addon code approved; one `risk` finding, see Unverified, plus nits;
  security: no findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Tests: four-button creation/binding/name-taken/wrong-key tests; full-tilt roll both ways (aim 1..8..1;
  old code 1,2,2,4,4,...), roll-and-let-go, fast roll, stale marks, 0.79 vs 0.81, diagonal release, probe
  tries #6/#7/#14, in-box DOWN unmark; 32 fail on the old rules. Fingerprints recomputed. luacheck clean,
  busted 4798 passing, 0 pending (check.sh exit 0)
- Open nits: Ring.lua:31 header comment has a short re-wrapped line; ring_flick_button_spec "fast roll"
  push step at 170° doesn't test the push exemption (covered by the 30° step elsewhere); a key whose release
  is lost stays marked, so later releases in that session use nothing until B/tap (follows the user's
  part-2 rule; documented in the spec); a mislabeled DOWN outside the box leaves a mark that can shift the
  far-out aim by at most one slot.
- Unverified: all in game. Code review `risk`: a corner flick aimed about 31-34° off a side can fire both
  keys and let the first go at r of 0.8 or more, so the final release would use the side. The rev 8 probe log
  has no such flick (its far-out first releases were rolls; e.g. #15 rolled to down and back, and the new
  rule picks down). Retest step B11 checks it; if it fails, raise `FLICK_FAR` (full-tilt rolls never read
  under 0.9) or ask the user.
  **User accepted (2026-12-05):** leave this risk to the in-game retest (B11) rather than change the code now.
- Carry to test plan: "Retest after F4 and F5" in Results (B4, B6 changed; B8-B11 added).
- Carry to release: CHANGELOG/README 0.9.3 flick notes: rolling the stick at full tilt now highlights sides
  and corners; letting go after a roll uses the highlighted entry; nothing is used while another direction is
  still held. Uninstall note: the four `SofaboundRing_Flick*` names replace `SofaboundRing_Flick` (only matters
  to anyone binding it by hand). The `SofaboundProbe` test addon can be deleted once F4/F5 are confirmed.
