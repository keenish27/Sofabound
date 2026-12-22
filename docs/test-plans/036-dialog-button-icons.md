# Test plan 036: A and B icons on our confirmation dialogs' buttons

Spec: docs/specs/036-dialog-button-icons.md
Tasks: docs/tasks/036-dialog-button-icons.md
Branch: spec/036-dialog-button-icons
Client: WoW Forever, Interface 16001. Release under test: 0.10.1

Automated: AC1-AC8 are covered (see `.claude/scripts/check.sh`). This plan covers AC9, AC10 and the accepted risk D1,
and repeats a few of AC1-AC7 in the real client.

**Replaces** the footer steps of test plan 007, and spec 033's steps that expect a footer under the ring editor's
dialog or no icons on its buttons.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- **ESSENTIAL** = minimum if short of time. **RECORD** = write down the exact result.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed", blocked-action popups and a
  "disable addon" popup.
- "Interface action failed" shows once per load: **`/reload` before each step marked (reload)**.
- On any failure write the step ID, the exact message, and whether you did `/reload` since install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Do not copy over it.
2. Remove any `SofaboundProbe` folder. Log in, `/reload`. Sofabound shows 0.10.1.

## Setup

- Controller, Enable Gamepad UI (Beta) on, a keyboard within reach.
- A cheap commodity to buy (herb, cloth, ore), enough gold for four or five, and a mailbox nearby.
- "Auction House buy confirmation" ticked in `/sofa settings`.

## A. Buying at the Auction House (AC10 and D1, do this first)

- **A1 ESSENTIAL (reload, RECORD)** `/reload`, open the Auction House, pick the commodity and press **Buy**.
  Expected once the price shows: the A icon left of "Buy Now", the B icon left of "Cancel", no bar below the dialog,
  and Blizzard's text where it always was (each icon and text pair sits a little left of centre, on purpose).
  While the price is loading there are no icons.
- **A2 ESSENTIAL** Press **A**: the item is bought and the dialog and icons go.
- **A3 ESSENTIAL** Open the dialog again and press **B**: it closes, nothing is bought.
- **A4 ESSENTIAL** Buy once by clicking **Buy Now** with the mouse, then open it again and click **Cancel**.
- **A5 ESSENTIAL (RECORD)** Close the Auction House. Open the mailbox for about 30 seconds, close it, then walk for
  about 10 seconds. Expected: no "disable addon" popup, and nothing from the list above in A1-A5.

**If any of A1-A5 fails**, stop using the Buy dialog, record it and run `/fix-results 036`: the Buy dialog goes back to
its footer (spec 036, AC10). Groups C and D can still be tested.

## B. More Buy dialog states

- **B1** Open Buy for a stack you can't afford. Expected: no icon on the greyed Buy Now, B on Cancel. A does nothing,
  B closes it.
- **B2** With the dialog open, press `/` or Enter to open chat. Expected: both icons hide. Close chat and they return.
- **B3** Open the dialog, then close the whole Auction House with the mouse (the window's X). Reopen it: no icons are
  left over, and they show again on the next Buy.
- **B4** Untick "Auction House buy confirmation", open Buy: no icons, and no bar. Tick it again.
- **B5** (only if it comes up) The "price unavailable" dialog with one **Okay** button: it shows the A icon only, and
  both A and B close it.

## C. Ring editor dialog (AC9)

Open with `/sofa rings`. Use a spare ring (New Ring) with at least one slice, so Delete and Clear are safe.

- **C1 ESSENTIAL** **Change Name**: A on Accept, B on Cancel, icon and text centred together, no bar under the dialog,
  and the editor's own footer hidden. B closes it and the footer returns.
- **C2 ESSENTIAL** **Clear**, then **Delete**: A on Yes, B on No, the same look. Check A, B and a mouse click all work.
- **C3 ESSENTIAL (RECORD)** Compare with a Blizzard popup with two buttons (group invite or duel, or the
  Auction House buyout popup on a piece of gear, which you can cancel). Expected: icon size, gap and centring look the same. A screenshot of each helps.
- **C4** The icons and text stay inside both buttons in all three dialogs.

## D. Gamepad UI off, and combat

Changing Enable Gamepad UI (Beta) reloads the whole UI, so it can't be switched with a dialog open in game. The unit
tests cover switching while open.

- **D1** Turn the setting off. `/sofa rings`, then with the mouse open Change Name and Delete: no icons, text centred, no
  bar. Open a Buy dialog too: no icons. Turn the setting back on and check C1 once more.
- **D2** Open a ring dialog and get into combat: the editor closes. Afterwards, reopen it: no stray icons.
- **D3** (only if you can be attacked with the Buy dialog open) The icons hide when combat starts and return after it,
  if the dialog is still open. No blocked-action popup.

## After the test

If A1-A5 pass, `/fix-results` should add to `docs/client-facts.md`, "Auction house": a plain addon frame that is a
child of Blizzard's Buy Now button and anchored to its text left buying clean (spec 036, D1).

## Results

### 2026-12-22, commit c3eeecf (0.10.1), first run
| Step | Result | Seen |
|---|---|---|
| A1-A5 | P | AC10 and D1: no problems reported |
| B1 | P | Blizzard's own Buy button and the "hold X" Buy footer were greyed, so the dialog couldn't be opened. The greyed Buy Now **inside** the dialog wasn't seen (unit tests only) |
| B2-B4 | P | |
| B5 | U | The "price unavailable" dialog didn't come up |
| C1, C2 | P | |
| C3 | **F** | Our A and B icons are smaller than Blizzard's. Screenshots: Blizzard's "delete this macro" popup next to our Buy dialog. See F1 |
| C4 | P | |
| D1, D2 | P | |
| D3 | U | |

### Retest after F1 (larger icon art): steps
Install again first. Use the game's default text size: above it, Blizzard's popups grow and ours don't.
1. **A1-A5** again (`/reload` first): the Buy dialog's icons changed.
2. **C3 on both dialogs** (RECORD): ours should look the same size as Blizzard's, or about 1 px larger. **If they still look
   small**, run this with the controller on and write down what it prints (76 75 is expected):
   `/run local a=InputIconTextureSetUtility.GetActiveInputIconButtonTextures("PAD1")[1] local i=C_Texture.GetAtlasInfo(a) print(a,i.width,i.height)`
3. **C1, C2 and C4** again: the icons don't touch the text or stick out of the buttons.

Still untested from the first run: **B5** and **D3**, only if they come up, and the greyed Buy Now inside the dialog (B1).

### 2026-12-22, commit a034120 (0.10.1), retest after F1
| Step | Result | Seen |
|---|---|---|
| A1-A5 | P | |
| C1, C2, C4 | P | |
| C3 | P | F1 confirmed |

The user reported that all the tests passed, without details per step. B5, D3 and the greyed Buy Now inside the dialog
(B1) weren't mentioned, so they stay untested.
