# Record: F1: The picker isn't highlighted like Blizzard's, and the yellow arrow shows through
- Completed: 2026-12-06
- Files: Sofabound/QuantityPicker.lua (edit), tests/quantity_picker_spec.lua (edit),
  tests/static_spec.lua (edit), tests/wow_stubs.lua (edit), .luacheckrc (edit, comments only),
  docs/tasks/027-ah-sell-quantity-picker/F1.md (edit), docs/test-plans/027-ah-sell-quantity-picker.md (edit)
- Review rounds: 2
  - Round 1: security PASS (2 low); code CHANGES REQUESTED: the close-time `ShowCursor(false)` could
    re-show smart navigation after Blizzard had hidden it (AH popup, AH closing). Fixed by remembering the
    active frame at hide and restoring only if it's unchanged; cursor calls also check the Combat addon
    restriction (security low); guards moved into the call wrappers (nit).
  - Round 2: code APPROVE (2 nits), security PASS (1 low test nit).
- Coder model: opus (Sensitive: yes)
- Security: PASS (round-1 low on the combat restriction fixed; one accepted low below)
- Tests: quantity_picker_spec (glow by style, tint/alpha per CVar incl. junk and secrets; HideCursor once at
  open in gamepad style only and only with an active frame; ShowCursor at close only out of combat, only
  after a hide and only if the active frame is unchanged, for every close path; Combat restriction; D-pad
  up/down bound to no-ops and cleared); static_spec (exactly `SmartNavigation:HideCursor(true)`,
  `SmartNavigation:ShowCursor(false)` and `return SmartNavigation:GetActiveFrame()` in QuantityPicker.lua
  only, ~40 rejected forms); stubs model HideCursor/ShowCursor/SetActiveFrame per the export. luacheck clean,
  busted 5054 passing, 0 pending
- Open nits:
  - The restore can't tell whether the arrow was visible at open; if Blizzard had hidden it (no selected
    button), Okay/Cancel could show an arrow on nothing. Unlikely (the picker opens with X on an AH button).
  - The glow's tint and opacity are read at each open; Blizzard's glow changes only through CVar callbacks,
    so the two may look different after a load. Compare in the retest (F1-1).
  - Untinted CVar values reset the glow to white; Blizzard leaves the earlier tint.
  - static_spec checks one line at a time, so a call continued on the next line (`:Hide()`) would pass.
    Only deliberately disguised code gets through.
  - Accepted low: if lockdown starts before PLAYER_REGEN_DISABLED, the picker's keys (now including D-pad
    up/down) stay bound until combat ends. Same as the existing keys.
- Unverified: the glow's look on our frame; HideCursor/ShowCursor called from the addon at open/close (the
  probe ran them from `/run` and `C_Timer`); whether Blizzard re-shows the arrow while the picker is open
  (we don't re-hide it); a combat close (restore skipped, the arrow returns on a D-pad press).
- Carry to test plan: done ("Retest after F1", F1-1 to F1-7).
- Carry to release: none
