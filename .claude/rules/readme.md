---
paths:
  - "README.md"
---

# README

- Each version gets a `## New in X.Y.Z` section near the top of `README.md`, newest first, written
  in the style already there. Specs that share a version each add a line to the same section.
- Also work new features into "What it does" and "Controller tips", so the README still describes
  them once their "New in" section is gone.
- Keep only the **3 most recent** "New in" sections. Adding a 4th removes the oldest. Before
  removing it, move anything still useful into "What it does" or the tips. Old notes stay in
  `CHANGELOG.md`.
- The CurseForge description isn't updated by the release (`.pkgmeta` ignores `README.md`): tell the
  user to paste README changes there by hand.
