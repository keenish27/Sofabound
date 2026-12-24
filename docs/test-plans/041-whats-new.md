# Test plan 041: What's New window

Spec: docs/specs/041-whats-new.md (layout and texts: see its Design)
Tasks: docs/tasks/041-whats-new.md
Branch: spec/041-whats-new
Client: WoW Forever, Interface 16001. Release under test: 0.12.0

Automated: `.claude/scripts/check.sh` covers AC1-AC16, as far as stubs can show. **W1 (a window opening by itself
just after login and taking the controller) has never been seen in game.** You accepted that on 2026-12-23: do A first.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- Controller with Enable Gamepad UI (Beta) on, plus mouse and keyboard.
- **RESET** means: type `/run SofaboundDB.whatsNew.seen=nil` then `/reload`. It only forgets that you saw the notes.
  If the client asks whether to allow custom scripts, allow it.
- "Grey" means: Close is greyed with no A icon, and lights up once A and B have been left alone for about a second. Mashing or
  holding either keeps it grey, so that isn't a fail (F1).

## Install

Only when you ask for it, **with the game closed**. Delete the installed `Sofabound/` folder (and any older copy under
a former name) from `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in.
Do not copy over it. Don't type anything else first: your first login is step A1.

## A. First login (W1; AC1, AC10, AC14). Login 1, character 1

- **A1** Start the game fresh and log in, if you can somewhere busy that loads slowly. As the loading screen ends,
  **mash A**, and stop as soon as you see the window. Pass: it appears after the loading screen, Close is grey, mashing
  didn't close it, and Close then lights up. **RECORD** if Close was already lit when you first saw it.
- **A2** Read it: "Version 0.12.0", three notes worded as in the spec, no scroll bar, last line not cut off.
- **A3** Press **A once**. Pass: it closes. Then A jumps and LT/RT reach your action bars.
- **A4** Without reloading, fight something and use abilities. Pass: they all work, with no "Interface action failed".
- **A5** `/reload`. Pass: no window after 10 seconds. `/sofa version` shows 0.12.0.
- **A6** `/logout`, then log in on another character. Pass: no window. (**Login 2**: stay on it for B to D.)

## B. Open again, combat (W1 on reload; AC4, AC6)

- **B1** **RESET**, mashing A as in A1. Pass: same as A1. A fresh A closes it, then A jumps.
- **B2** Open your bags. Start a fight with something weak and type `/sofa new`. Pass: only the chat line "What's New can
  be opened after combat."
- **B3** Still fighting, **RESET**. Pass: nothing during the fight; the window comes after it, grey.
- **B4** While it's grey, **LT/RT to the bags and back**. Pass: no A icon or glow while away, no icon until
  Close lights up. Away again afterwards: no glow or icon, A works the bags. Back: both return, A closes it.
- **B5** **RESET** near an enemy. With the window open, attack it (right-click it with the mouse, or let it come).
  Pass: the window closes at once, and comes back after the fight, grey again. If you can, have the loot window open as
  it returns. No errors.
- **B6** **RESET** and hold a ring's button as soon as the loading screen ends (within 2 seconds). Pass: the ring works
  normally and isn't closed; the window opens after you close the ring.

## C. What counts as seen (AC1, AC12)

- **C1** **RESET**, and with the window open type `/reload`. Pass: it opens again. (Escape here would close it as seen.)
- **C2** With it open, type `/logout` (not the game menu, which closes it as seen), then log in on character 1
  (**Login 3**). Pass: it opens again.
- **C3** Close it with the **close X** right away, while grey. Pass: it closes; `/reload`, no window.
- **C4** **RESET**, press **Escape** while grey: closes. `/reload`: no window. Same once more with **Alt-Z** twice.
- **C5** **RESET**, and with the window open use your Hearthstone. Pass: the loading screen closes it and nothing opens
  after zoning. `/reload`: it opens again. Close it.
- **C6** Type only the `/run` part of RESET, then enter any loading screen (a boat, portal or instance door). Pass:
  zoning doesn't open it. `/reload`: it opens. Close it.

## D. Settings (AC5-AC8, AC11, AC13)

- **D1** `/sofa settings`. Pass: it opens on **General**, first in the list, with Minimap Button (your old choice; no
  longer on Rings), Show What's New (on) and What's New. "Open What's New" fits its button; tooltips read right.
- **D2** Settings, General, What's New, **A** (no grey), then **B**. Pass: back on the What's New row with arrow, band
  and glow, footer Select / Category / Back, and LT/RT focus on Settings. Repeat closing with **A**, then with a
  **mouse click on Close**.
- **D3** Open it from there again and click the **close X**. Pass: it closes and Settings does not come back.
- **D4** `/sofa rings`, its Settings button, then General, Open What's New. **B**, then **B** twice more. Pass: back to
  Settings, then the editor on the same ring.
- **D5** With Settings open, `/sofa new`: Settings closes. With it open, `/sofa settings`: it closes. The same pair
  with `/sofa rings`. Never two of these windows at once.
- **D6** `/sofa help` lists `new`.
- **D7** Turn **Show What's New off**. `/sofa new` and the button still open it. **RESET**: no window. Turn it on,
  `/reload`: still no window.
- **D8** Turn it off, Defaults, **X** (These Settings) on General. Pass: it's on again; `/reload`: no window.
- **D9** Turn **Enable Gamepad UI off** (reloads), then **RESET**. Pass: grey, then
  normal, never an icon or glow; A or B closes it. `/sofa settings`, General: the button works and B comes back, with
  no arrow, glow or footer. Turn Gamepad UI back on.

## E. Optional (not needed for a pass)

- **E1 First install (AC2).** Covered by unit tests; only do this if you don't mind **Sofabound's settings going back
  to defaults**. Rings are saved per character and stay. `/run SofaboundDB=nil`, `/reload`. Pass: no window, also
  after a second `/reload`.
- **E2 Long notes (AC15).** In the **installed copy only**, repeat the three notes in `WhatsNewNotes.lua` until there
  are about 9 (or ask Claude to), `/reload`, `/sofa new`. Pass: no overlap; the D-pad, mouse wheel, arrows and thumb
  scroll; the last line is fully visible at the end. **Then reinstall** (Install, above).

## Results

### 2026-12-23, 0.12.0 (branch `spec/041-whats-new`, build `4d85c82`)
- **A1** **F**. First login, mashing A: the window closed before it could be read. The user thinks Close was already lit when
  first seen. Issue F1.
- Extra check, `/reload` without pressing anything: whether Close was grey or lit when first seen: couldn't tell.
- Everything else: untested.

### To retest after F1 (all untested again)
- **A1** as written, mashing A for a few seconds after the window appears too. Pass: Close is grey when first seen, stays grey while
  mashing, and lights up about a second after the last press.
- **A3** One fresh A closes it. Then A jumps and LT/RT reach the action bars.
- **B1** The same on a reload.
- **B1a (new)** **RESET**, press nothing. **RECORD** whether Close was grey or lit when the window was first seen, and whether it went lit,
  then grey again. Pass: grey when first seen.
- **B1b (new)** **RESET**. When the window appears, press and **hold A for 3 seconds**, then let go. Pass: Close stays grey while held, letting
  go doesn't close the window, and Close lights up about a second later.
- **B3 to B6**, **C3**, **C4**, **D2** and **D9** also use the changed code. They hadn't been tested before.

### 2026-12-23, 0.12.0, retest after F1 (branch `spec/041-whats-new`, build `a9d92bd`)
- **A1 to A5** **P**. F1 confirmed.
- **A6** **U**: no other character to test with right now.
- **B1**, **B1a**, **B1b**, **B2 to B6** **P**. B1a: Close was grey when the window was first seen.
- **C1 to C4** **P**. **C5**, **C6** **U**.
- **D1 to D9** **P**.
- **E1**, **E2** **U** (optional).
