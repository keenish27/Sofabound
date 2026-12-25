# Record: T4: Describe macro slices in the README and What's New
- Completed: 2026-12-24
- Files: `README.md`, `Sofabound/WhatsNewNotes.lua`, `tests/whats_new_spec.lua`, `tests/whats_new_login_spec.lua` (edit)
- Review rounds: 1 (approved)
- Security: not needed (Sensitive: no)
- Design: not needed (UI: no)
- Tests: the version rule now also allows exactly the next patch, minor or major, with pass and fail cases; the login tests read the notes' version;
  luacheck clean, busted 5950 passing, 0 pending. The reviewer's copy with the TOC and changelog at 0.12.1 passes too
- Open nits: a few edited README paragraphs wrap unevenly in the source (the rendered page is fine)
- Unverified: how the new notes look in the What's New window
- Carry to test plan: after updating, What's New opens once with the 0.12.1 notes, and nothing is cut off
- Carry to report: the CurseForge description is updated by hand
