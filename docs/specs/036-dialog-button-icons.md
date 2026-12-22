# 036: A and B icons on our confirmation dialogs' buttons, like Blizzard

Status: Built
Client: WoW Forever, Interface 16001
Version bump: none (joins 0.10.1, which isn't released yet; user decision, 2026-12-22)
Major UI change: no (moves existing prompts onto existing buttons, with Blizzard's own measurements; the user chose the
look from a mock-up)

## Goal
Confirmation dialogs show A and B on their buttons, as Blizzard's group invite and duel pop-ups do, instead of in a
footer below.

## User stories
- As a controller player, I see which button A and B press by looking at the buttons themselves, in every confirmation.

## Behavior
Blizzard's pop-ups (`GamepadMode.AddGamepadIconToButton`, `UpdateGamepadIconAnchor`) draw the key icon left of the
button's text and hide it while the button is disabled.

### Ring editor dialog (Rename, Delete, Clear)
1. Accept and Yes show the A icon, and Cancel and No show the B icon, left of the text. The text moves right so that icon and
   text are centred together, exactly as Blizzard does.
2. The dialog's footer is gone. The editor's own footer stays hidden while the dialog is open, as today.
3. With Gamepad UI off there are no icons and the text is centred. Switching while the dialog is open updates it.

### Auction House Buy dialog
4. Buy Now shows A and Cancel shows B. When Blizzard shows the single Okay button, it shows A only (B still presses it).
5. The icon is left of the text. **Blizzard's text doesn't move**, so the pair sits about 10 px left of centre (user
   decision, 2026-12-22: no writes to Blizzard's button).
6. An icon shows only while A and B are bound to the dialog and its button is shown and enabled. A disabled button has no
   icon, as in Blizzard's pop-ups; the footer used to dim it.
7. The footer below the dialog is gone.

### Both
8. What A and B do, the mouse, the sounds and the settings are unchanged. Icons follow the active controller, and show
   "A" / "B" text when its art is missing.

This replaces spec 007's footer, and in spec 033 the "no A/B key icons" rule in behavior 7 and the centred dialog's footer.

## Design
- Icon: `ControllerUI.NewKeyIcon`, square, `floor(button height × 0.8)` = 17 px on these 22 px buttons. Its RIGHT is
  3 px left of the visible text, vertically centred.
- Icon art: as in Blizzard's icon, 76 x 75 art is drawn 5 px past the icon on every side, because it has wide transparent
  padding. Other art fills the icon. The size, gap and offset above are the icon's, without the overhang (F1).
- Ring dialog text offset: `(icon width + 3) / 2` = 10 px right with the icon, 0 without.
- The ring dialog's labels have a fixed width wider than their text, so the icon must be placed from the text's
  drawn width, not the label's left edge. Icon and text stay inside the button in every locale.
- Mock-up: "Icon only" for the Buy dialog, "Exact match" for the ring dialog (kept outside the repo).

## Data & SavedVariables
None.

## Events / APIs involved
No new events. The Buy dialog icons use the module's existing updates (dialog hooks, focus change, 0.2 s poll).

## Combat & taint considerations
- `GamepadMode.AddGamepadIconToButton` and Blizzard's input icon templates are never used: they write on the button and
  use shared controller code.
- Buy dialog: the icons are Sofabound's own plain frames, unprotected, mouse off and ignored by smart navigation.
  They're children of Blizzard's buttons and anchored to their text. Nothing is written to the buttons, their text or
  their scripts.
- Combat: the icons hide and return with the A/B bindings, as the footer does today. The ring editor closes in combat.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| D1: a plain addon frame that is a child of Blizzard's Buy Now button and anchored to its text leaves buying clean | Only a footer attached to the dialog is confirmed (spec 007), nothing on the buttons | See "Test D1" | risk accepted by the user (2026-12-22); tested in the final in-game test (AC10) |

### Test D1
Not run before the build. AC10 covers the same steps with the real icons. To check the idea alone, with a version that
still has the footer: out of combat, with a controller; `/reload` afterwards removes it.
1. `/reload`, open the Auction House, then run:
   `/run local b=AuctionHouseFrame.BuyDialog.BuyNowButton local f=CreateFrame("Frame",nil,b) f:SetSize(17,17) f:SetPoint("RIGHT",b:GetFontString(),"LEFT",-3,0) local t=f:CreateTexture() t:SetAllPoints() t:SetColorTexture(0,1,0)`
2. Buy a cheap commodity: a green square shows just left of "Buy Now", and the text hasn't moved.
3. Press A to buy. Then open the dialog again and press B. Then buy once by clicking Buy Now with the mouse.
4. Close the Auction House, open a mailbox for about 30 seconds, close it and walk for about 10 seconds.

**Pass:** the square is in place, both purchases and the cancel work, and there's no "Interface action failed", blocked
action, Lua error or "disable addon" pop-up. **Fail:** anything else. Then the Buy dialog keeps its footer.

## Addon communication
None.

## Edge cases
- Buy Now becomes disabled or enabled while the dialog is up (price loading or expired): its icon follows within 0.2 s.
- Blizzard's dark loading overlay covers the icons along with the buttons.
- The Auction House loses controller focus: the icons hide, since A and B no longer press the buttons.
- Alt-Z or closing the Auction House with the dialog up: the icons go with it and don't linger next time.
- Buttons without readable text objects: the Buy dialog works with no icons and no errors.

## Out of scope
- The **Place on Action Bar panel**: Blizzard's version of that window uses a footer.
- The Add slice picker, the ring editor's main window and the Auction House X prompt: they aren't confirmations.
- Blizzard's own pop-ups, including the Auction House buyout one, which already have icons.

## Acceptance criteria
- [ ] AC1: Rename, Delete and Clear: A icon on Accept / Yes and B icon on Cancel / No, with the Design's size, gap and text
  offset. The dialog has no footer, and the editor's footer is hidden (unit test).
- [ ] AC2: With Gamepad UI off, the ring dialog has no icons and centred text. Switching either way while it's open updates
  it (unit test).
- [ ] AC3: The icon is placed from the text's drawn width, and with long labels icon and text stay inside the button
  (unit test).
- [ ] AC4: Buy dialog: price confirmed → A on Buy Now and B on Cancel; Buy Now disabled → B only; Okay state → A on Okay
  only (unit test).
- [ ] AC5: Buy dialog icons show only while A/B are bound, and hide on combat, focus loss, dialog close and the setting
  being turned off. `SofaboundAHBuyConfirmFooter` is no longer made (unit test).
- [ ] AC6: Sofabound calls no setter on Blizzard's Buy dialog buttons or their text, and no `GamepadMode` function. The
  icons are unprotected with the mouse off (unit and static tests).
- [ ] AC7: Missing key art shows "A" / "B" text. A button without a text object gives no icon and no error, and A/B still
  work (unit test).
- [ ] AC8: TOC version stays 0.10.1. The 0.10.1 entries in `CHANGELOG.md` and `README.md` each gain a line for this change.
  `check.sh` exits 0.
- [ ] AC9 (in game): The ring dialog's buttons look like a Blizzard group invite or duel pop-up's.
- [ ] AC10 (in game, `/reload` first): Buy and cancel with A, B and the mouse. The icons are on the right buttons, and there's no
  failed-action message, blocked action or Lua error. Then a mailbox open for about 30 seconds, closed, and about 10 seconds
  of walking bring no "disable addon" pop-up. If it fails, the Buy dialog goes back to its footer.

## Open questions
None.
