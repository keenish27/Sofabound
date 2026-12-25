# Record: T3: Add the Macros tab, macro drops and the missing-macro look
- Completed: 2026-12-24
- Files: `Sofabound/RingPicker.lua`, `RingEditorState.lua`, `RingEditorAddPicker.lua`, `RingEditorPopup.lua` (comment), `RingEditor.lua`,
  `RingEditorDrag.lua`, and the specs `ring_picker`, `ring_editor_state`, `ring_editor_add`, `ring_editor`, `ring_editor_split`, `ring_editor_drag` (edit)
- Review rounds: 1 (approved by all three)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (no findings)
- Tests: Macros cases in all six specs, tab counts and scale updated; luacheck clean, busted 5949 passing, 0 pending
- Decisions: only the Macros note is read again at each draw, because the Toys note scans the whole Toy Box. Dropping a macro whose text can't be read
  gets "Rings can't hold that.", since it might open a ring
- Unverified: everything carried to the test plan below
- Carry to test plan: all nine tabs and both LB/RB icons fit and look sharp, with Enable Gamepad UI (Beta) on and off (off hides LB/RB)
- Carry to test plan: the tab's tooltip and the header read "Macros"
- Carry to test plan: both notes fit in two lines without being cut off, also on an empty tab
- Carry to test plan: a 16-letter macro name in both lists shows its whole "(Character)" ending in the row and in the editor slot
- Carry to test plan: a missing macro's slot looks clearly greyed, its name doesn't shift, and it goes back to normal when the macro is restored
- Carry to test plan: drop an ordinary macro, a ring macro (red text, stays on the cursor) and a ring's tab on itself
- Carry to test plan: an open Macros tab and the slots update after a macro is edited in Blizzard's window
