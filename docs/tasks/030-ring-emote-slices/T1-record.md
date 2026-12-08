# Record: T1: Add the emote slice kind: saved data, names, display and adding
- Completed: 2026-12-08
- Files: Sofabound/RingEmotes.lua (new), Sofabound/RingData.lua (edit), Sofabound/RingDisplay.lua (edit),
  Sofabound/Rings.lua (edit), Sofabound/Sofabound.toc (edit), .luacheckrc (edit),
  tests/ring_emotes_spec.lua (new), tests/wow_stubs.lua, tests/stubs_spec.lua, tests/static_spec.lua,
  tests/ring_data_spec.lua, tests/ring_display_spec.lua, tests/rings_spec.lua,
  tests/ring_flyout_tooltip_spec.lua, tests/ring_commands_spec.lua (edit)
- Review rounds: 1 (code-reviewer and ui-designer approved; nits only)
- Coder model: sonnet (default)
- Security: not needed (Sensitive: no)
- Design: APPROVE (no blocking findings)
- Tests: added/updated as above, luacheck clean, busted 5251 passing, 0 pending
- Open nits:
  - `RingEmotes.lua:79` walks `1 .. MAXEMOTEINDEX - 1` as the spec says, but the export has
    `EMOTE628_TOKEN = "LEAN"` with `MAXEMOTEINDEX = 628` and Blizzard's loops include it. LEAN falls back
    to "Lean" anyway. A fix needs the spec wording, the loop, the test (`ring_emotes_spec.lua:37-44`) and
    the stub comment ("one above the highest index") changed together.
  - `AddEntry` now refuses a non-positive or too-large number with "Couldn't add that." before the
    resolvers, instead of "No item with ID 0 exists." Nothing was saved either way.
  - `UnitFactionGroup("player")` takes one argument; Blizzard's chat menu passes `true` as a second.
  - `Rings.lua:1062` `EntryIcon` comment doesn't mention emote slices.
  - No test asserts `RingEmotes.lua`'s TOC position directly.
  - `Capitalize` upper-cases only the first byte (non-Latin first letters stay as is).
  - The static emote-globals check is a text pattern; a local alias of the lists would pass it.
  - ui-designer (spec nit, for the user): a saved faction cheer shows its saved name
    (`DisplayName(token)`), but plays the player's own faction's cheer. Showing
    `DisplayName(PlayerToken(token))` would match Blizzard's chat menu. Spec as written is followed.
- Unverified: icon 3750314 on a ring slice, flyout button, editor slot and as the ring macro's
  action-bar icon (only `SetTexture` was probed); names match Blizzard's radial; never dimmed in combat;
  tooltip name only; long names ("Forthealliance") wrap on the ring and fit in the editor.
- Carry to test plan: the unverified items above.
