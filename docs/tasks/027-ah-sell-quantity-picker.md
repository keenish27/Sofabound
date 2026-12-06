# Tasks for 027: AH quantity picker on the Sell tab, as a reusable picker
Spec: docs/specs/027-ah-sell-quantity-picker.md

| Task | Title | Depends on | Sensitive | Status |
|---|---|---|---|---|
| T1 | Add the reusable QuantityPicker module (popup, maths, keys, footer, combat) | none | yes | done |
| T2 | Move the buy panel onto QuantityPicker and remove AHQuantityPicker's own picker | T1 | yes | needs-user |
| T3 | Add the Sell tab prompt and picker, the posting bans, the tooltip and the 0.9.3 notes | T2 | yes | todo |

T1 adds `QuantityPicker.lua` to the TOC, fully tested, but nothing opens it yet: the buy panel still
uses its own copy, so the addon works exactly as before (the two use different global names, so they
can't clash). T2 switches the buy panel to the new module and deletes the old copy; the buy panel
behaves as spec 020 after it. T3 adds the sell panels. The addon loads and works after each task.

Why T1 and T2 are separate: the refactor touches a 1,000-line file and its 1,900-line test file. T1
builds and tests the new module from the old code without having to load or edit the big test file;
T2 is the rewiring plus adapting those tests. Together they would be over the reading and output
budget. The short duplicate between T1 and T2 is deliberate and removed in T2.

The version stays 0.9.3 (spec: "Version bump: none"). No task touches the TOC's version. T3 adds a
line to the existing 0.9.3 entry in `CHANGELOG.md` and to the README's "New in 0.9.3". There is no
release task.

## Shared decisions
These are design choices within the spec, which always comes first. Names for new functions and
fields are suggestions unless a task says otherwise.

### Where the code lives
- **`Sofabound/QuantityPicker.lua`** (new, T1): `ns.QuantityPicker`. In the TOC right after
  `ChoiceBox.lua` (after `ControllerUI.lua`, which it uses, and well before `AHQuantityPicker.lua`).
  `AHQuantityPicker.lua` must stay right after `AHBuyConfirm.lua` and right before `StickScroll.lua`
  (existing TOC tests).
- It is **caller-agnostic**: no Auction House, TabSwitch or ring-editor names in its code. Anything
  the AH needs (bumper pause, ring-editor rule, what "apply" means) comes in through the caller's
  options and callbacks.
- **`Sofabound/AHQuantityPicker.lua`** keeps only the AH glue (spec Behavior 3): finding the panels,
  reading the maximum, the (X) Quantity prompt and its X binding, the conditions, the bumper pause,
  applying the amount, and the ring-editor rule. It keeps `IsOpen`, `IsEnabled`, `SettingsChanged`,
  `GetStatus`, `Resolve`, `IsPanelVisible`, `ApplyQuantity` and `PromptState` as public functions.
  The moved functions (`Clamp`, `Step`, `StartValue`, `ArrowStates`, `HoldStep`, `NormalizeMax`,
  `IsValidQuantity`, `Open`, `Close`, `Confirm`, `StepBy`, `SetMax`, `GetValue`, `GetMax`,
  `GetFrame`) live on `ns.QuantityPicker`; AHQuantityPicker doesn't keep aliases for them (no other
  Sofabound file uses them; their tests move to `tests/quantity_picker_spec.lua`).

### QuantityPicker's API (T1)
- `QuantityPicker.Open(opts)` with `opts = { anchor, value, max, onConfirm, onCancel, onOpen,
  onClose, holdKeys }`:
  - `anchor`: the frame the popup's `BOTTOMLEFT` goes to (its `TOPLEFT`), clamped to screen.
  - `value`: the start value, clamped to 1…max (`StartValue`); `max`: normalized with `NormalizeMax`.
  - `onConfirm(n)`: called on Okay (A or the mouse) with the value. The picker then closes, **unless
    `onConfirm` returns `false`**: then it stays open (spec 020's "an Okay that can't apply leaves the
    picker open until a close path runs", needed for spec 027 Behavior 4).
    `onConfirm` runs **while the picker is still open** (`IsOpen()` true, keys bound); a `false`
    leaves everything as is, a `Close()` from inside it closes as Cancel with no further Okay
    callbacks, and a raising `onConfirm` closes with `onCancel` then `onClose`.
  - `onCancel()`: called after every close that isn't a confirmed Okay (B, mouse Cancel, `Close()`,
    combat, `SetMax` below 1, the popup hidden by anything else).
  - `onOpen()` / `onClose()`: notifications after the picker opened / after it closed (for any
    reason). The AH uses them for the bumper pause and to re-evaluate.
  - `holdKeys()`: optional; while it returns true, the picker drops its keys and hides its footer,
    and takes them back once it returns false. The AH doesn't use it (the ring editor closes the
    picker instead, see "Bindings and keys").
  - Returns true when opened. Refused (false, nothing changes) in combat, while already open, without
    a usable max, or without an anchor. Never raises.
- `Close()` closes as Cancel; it works in combat too (an insecure frame). `IsOpen()`, `GetValue()`,
  `GetMax()`, `GetFrame()`, `StepBy(delta)`, `Confirm()` as in spec 020.
- `SetMax(n)`: while open and out of combat, clamps the value down to a new usable max (or raises
  the max and keeps the value); a max below 1 (or unusable: nil, secret, non-number) **closes as
  Cancel** (spec 027 Behavior 1). Returns true when the max changed or the picker closed.
- `Refresh(fromPoll)`: re-applies the keys and footer (event-driven: re-sets the keys; from a poll:
  only when another owner took one), honouring `holdKeys`. The picker runs its own poll while open
  (every 0.2 s, as spec 020) that calls it; callers call it from their own event-driven re-checks.
- State changes finish before callbacks run (except `onConfirm`, above): the frame is hidden, the hold stopped and the keys
  cleared, then `onConfirm`/`onCancel` and `onClose` are called, each under `pcall`, so an error in a
  caller can't leave keys bound. The callbacks of the call that opened the picker are dropped once
  it has closed.
- Pure maths unchanged from spec 020, as module functions: `Clamp`, `Step`, `StartValue`,
  `ArrowStates`, `HoldStep`, `NormalizeMax`, `IsValidQuantity` (and `MAX_QUANTITY` 99999999 stays
  the cap).

### Names
- QuantityPicker's key buttons: `SofaboundQuantityPicker_A`, `_B`, `_Left`, `_Right`, `_LB`, `_RB`
  (plain insecure 1×1 buttons, `AnyDown`/`AnyUp`). Its footer: `SofaboundQuantityPickerFooter`.
  Its binding owner is a new private frame, separate from every other feature's.
- AHQuantityPicker keeps `SofaboundAHQuantity_X` (X) and `SofaboundAHQuantityPromptFooter` (the buy
  prompt). T2 deletes the old `SofaboundAHQuantity_A/_B/_Left/_Right/_LB/_RB` buttons and the
  `SofaboundAHQuantityFooter` footer.
- Sell prompt footers (T3), one per sell panel, each a child of its panel:
  `SofaboundAHQuantityCommoditiesSellPromptFooter` and `SofaboundAHQuantityItemSellPromptFooter`.
- Bumper pause source stays `"AHQuantityPicker"` with key `"AuctionHouse"`.

### Bindings and keys
- The X binding stays on AHQuantityPicker's owner; A, B, D-pad ←/→, LB/RB are on QuantityPicker's
  owner, set when the picker opens and cleared when it closes. While the picker is open,
  AHQuantityPicker binds nothing (X and the prompt are gone, as in spec 020) but keeps its poll
  running for its close conditions and the maximum.
- Press/release rules, hold-repeat timing and the "key no longer runs our button" stop are unchanged
  from spec 020 (`OwnsKey` via `GetBindingAction`, read at call time).
- Ring editor (user decision 2026-12-05, spec Behavior 4 and 11): on **both** panels, the editor
  being shown while the picker is open closes the picker **as Cancel** (nothing applied). This
  replaces spec 020's rule for the buy panel (picker kept open with its keys dropped); spec 020's
  ring-editor test for the open picker changes to expect Cancel. The X prompt is hidden and X unbound
  while the editor is shown, and comes back once it closes, as in spec 020. The AH no longer passes
  `holdKeys`; it stays an optional, caller-agnostic option of the module (T1).

### Combat
- Out of combat only. QuantityPicker registers its own `PLAYER_REGEN_DISABLED`: close as Cancel, and
  clear its keys if lockdown hasn't started (else at `PLAYER_REGEN_ENABLED`, as spec 020). Nothing
  opens, binds, steps or confirms in combat. AHQuantityPicker keeps its own combat handling for X.
- No secure frames, no secure templates, no hooks other than `HookScript("OnShow"/"OnHide")` post-hooks
  on Blizzard panels (re-evaluate only).

### Sell panel glue (T3)
- The sell part is set up together with the buy part (same `ADDON_LOADED` / init path). If the buy
  part can't be set up, the module skips as now (`GetStatus()` "skipped"). If only the sell pieces are
  missing (a panel, its `QuantityInput`, `InputBox:GetInputChangedCallback`, `PostButton`, `GetItem`,
  `C_AuctionHouse.GetAvailablePostCount`, `AUCTION_HOUSE_STATIC_POPUPS`, `StaticPopup_Visible` or
  `AuctionHouseMultisellProgressFrame`), the sell part stays off quietly and the buy part works. A
  panel missing its own pieces is skipped on its own; the other sell panel still works.
- The "active panel" is whichever of the buy panel and the two sell panels is visible; with more than
  one visible, none (no prompt; an open picker closes as Cancel).
- The picker remembers which panel opened it and, for a sell panel, the `GetItem()` value at the
  open. A different value later (compared by reference: Blizzard's `SetItem` stores a new object and
  resets the box) closes it as Cancel.
- Maximum: `C_AuctionHouse.GetAvailablePostCount(panel:GetItem())`, read at call time under `pcall`,
  only when every other prompt condition holds (or the picker is open for that panel). nil, a secret
  or a non-number hides the prompt; below 2 hides it; an open picker follows it through
  `QuantityPicker.SetMax`.
- Popups: each name in `AUCTION_HOUSE_STATIC_POPUPS` checked with `StaticPopup_Visible(name)`, under
  `pcall`, plus `AuctionHouseMultisellProgressFrame:IsShown()`. These are read only.
- Apply: as the buy panel, `QuantityInput:SetQuantity(n)` then the box's own
  `InputBox:GetInputChangedCallback()()`, out of combat only, with the panel visible and still the
  one that opened the picker.

### Static checks
- Spec 020's bans stay as strict (StackSplitFrame, SmartNavigation, GamepadMode, the purchase
  functions, the `C_AuctionHouse` allowance). When a check allows something new, allow exactly that
  and test that the check still catches a bad use.
- T3 adds the posting bans in every file (spec "Combat & taint considerations", AC10) and allows
  `C_AuctionHouse.GetAvailablePostCount` in `AHQuantityPicker.lua` only.
- New globals go in `.luacheckrc` deliberately, with a comment.

### Tests
- Stubs for the sell panels are written from the Blizzard export (paths and line numbers in the
  comments, as the buy panel's stubs do), never copied.
- `.claude/scripts/check.sh` must exit 0 with 0 pending after each task.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the in-game parts in the test plan.

| AC | Tasks |
|---|---|
| AC1 | Already met before planning (spec: R1 and R3 passed, R2 risk accepted, 2026-12-05) |
| AC2 | T1 (module exists, loads before `AHQuantityPicker.lua`, holds popup, keys, footer, hold-repeat, maths); T2 (`AHQuantityPicker.lua` no longer builds a picker or binds its keys; static check) |
| AC3 | T1 |
| AC4 | T2 (spec 020's tests pass, moved or adapted; the ring-editor test now expects Cancel); in-game test plan for the buy panel |
| AC5 | T3 |
| AC6 | T3 |
| AC7 | T3 (stub panels); in-game test plan |
| AC8 | In-game test plan only (T3's feature): post on both panels after applying; on the item panel post 2 or more auctions and watch the progress bar (R2's accepted risk) |
| AC9 | T3 (every Behavior 11 case, the max following); T1 (combat and `SetMax` in the module) |
| AC10 | T3 (posting bans, `GetAvailablePostCount` allowance); T1 and T2 keep spec 020's bans passing |
| AC11 | T3 |
| AC12 | In-game test plan (T3): mouse and keyboard on the Sell tab unchanged, Blizzard's Max button works |
| AC13 | T3 (CHANGELOG and README lines, no TOC change); every task keeps `check.sh` at exit 0, 0 pending |

## Gaps
None. R1 and R3 passed in game and R2's risk was accepted by the user (2026-12-05). The bindings,
picker frame, footer and `HookScript("OnShow"/"OnHide")` on an AH panel are spec 020's confirmed cases
(same API, frame kind and combat state).

Noted for the test plan, not a gap: `StaticPopup_Visible` and `AuctionHouseMultisellProgressFrame:IsShown()`
are only read (Blizzard's `StaticPopup_Visible` wraps its own work in `securecallfunction`,
`Blizzard_StaticPopup/StaticPopup.lua:179`), so they write no Blizzard state. The in-game test should
still check that the prompt hides while Blizzard's post warning is shown and that posting through
that warning gives no errors (part of AC8).

## Questions for the user
None open. The one question from planning (ring editor while the picker is open) was answered on
2026-12-05: close as Cancel on both panels. It's in the spec (Behavior 4) and in "Bindings and keys".
