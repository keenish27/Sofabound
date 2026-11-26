# 007: Button-prompt footer for the Auction House Buy dialog

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: patch (0.5.0 → 0.5.1)

## Goal
Show the Buy dialog's A/B prompts (spec 006) in a footer attached below the dialog, as
Blizzard's controller windows do (bags, Merchant, Mail). The footer lists each key and what it
does, e.g. **(A) Buy Now  (B) Cancel**. The loose icons next to the buttons go away.

## User stories
- As a controller player, when the commodity Buy dialog is up, I see a footer bar under it
  that looks like the ones under my bags, telling me A buys and B cancels.
- As a controller player, I can see at a glance when a key won't do anything yet (e.g. while
  the price quote loads), because its prompt is greyed out.
- As a mouse-and-keyboard player, nothing changes.

## Behavior

### Blizzard's visual language (from the exported code)
- Blizzard windows build footers with `GamepadSharedUtility.CreatePromptedBindingFooter`
  (`Blizzard_GamepadSharedUtility/PromptedBindings/PromptedBindingFooter.lua`), which draws an
  `InputPromptLegend` (`InputPrompts/InputLegendPromptGroup.lua`):
  - a background slot, atlas `gamepad-footer-slot-bg`, with border atlas
    `gamepad-footer-slot-frameneutral`;
  - prompts in one row, each a 24×24 key icon with a `GameFontNormal` label 4 px to its
    right (`InputPromptOneIconWithTextTemplate`);
  - 10 px padding inside the background, 15 px between prompts, height 24 + 2×10 = 44 px;
  - default anchoring: the legend's `TOPLEFT` to the window's `BOTTOMLEFT`;
  - unavailable prompts are drawn disabled (`DisablePrompt`) rather than removed, when the
    binding is set to stay visible;
  - clamped to the screen.
- The Auction House has no footer of its own on Forever, so nothing else draws there.

### What the player sees
1. While Couchcraft's A/B bindings for the Buy dialog are active (exactly spec 006's
   conditions: dialog visible, AH has controller focus, controller mode, setting on, out of
   combat), a footer shows **left-aligned directly below the dialog** (user decision).
2. The footer shows, left to right:
   - **A** prompt:
     - when **Okay** is shown (price unavailable): label = Okay's text;
     - otherwise when **Buy Now** is shown: label = Buy Now's text;
     - otherwise no A prompt.
   - **B** prompt:
     - when **Cancel** is shown and Okay isn't: label = Cancel's text;
     - otherwise no B prompt. In the Okay state the footer shows **(A) Okay only** (user
       decision), though B still presses Okay as in spec 006.
3. Labels are the **target button's own text** (user decision), so they're localized and
   match the dialog. If a button's text isn't a usable string, fall back to Blizzard's global
   for that button (`AUCTION_HOUSE_DIALOG_BUY_NOW`, `CANCEL`, `OKAY`), and failing that show
   the icon with no label.
4. A prompt is drawn **greyed out** when its button is shown but disabled (user decision):
   - A while waiting for the quote, while purchasing, or with too little gold;
   - B while Cancel is disabled (waiting for the quote, purchasing).
   Greyed = the key's disabled icon look (`ControllerUI.SetIconLook(icon, false)`) and the gold
   label at half opacity, matching Blizzard's `DisablePrompt` (user decision). Enabled =
   normal icon and gold label at full opacity.
5. When neither prompt applies, the footer is hidden.
6. When the bindings are removed (dialog closes, AH loses focus, combat starts, mouse mode,
   setting turned off), the footer hides with them. It never shows while A/B aren't bound.
7. The old A/B icons next to Buy Now and Cancel are **removed** (user decision).
8. What A and B press is **unchanged** from spec 006 (`ChooseTargets`). Only the prompts move.

### How it should be built
- **Own frames only.** Don't use `CreatePromptedBindingFooter`, `PromptedBindingMixin` or
  `InputPromptLegends`: they create `GamepadMode` binding groups and register callbacks on
  `SmartNavigation` / `EventRegistry`, which is Blizzard's shared controller state (CLAUDE.md
  rule). Don't inherit Blizzard's `InputPrompt*` templates either. Build the footer from plain
  frames, textures and font strings that copy the look above.
- The footer is a plain, unprotected, mouse-disabled frame parented to the dialog (like the
  current prompts), with `SmartNavigationIgnoredTemplate` when available (same
  `TryCreateFrame` fallback as `ControllerUI.NewKeyIcon`). It isn't a secure frame and gets
  no click handling. A global name, if any, starts with `Couchcraft`.
- Background: the two footer atlases when they exist (check with `C_Texture.GetAtlasInfo`, if
  that API exists on Forever; the task verifies it), otherwise a plain dark semi-transparent
  texture so the prompts stay readable.
- Key icons reuse `ControllerUI.NewKeyIcon` / `SetIconLook` (24×24 to match Blizzard; the
  task decides whether to add a size parameter or resize after creation), keeping the
  existing "A"/"B" text fallback when no atlas is found.
- Layout is recomputed when a label's text or the set of shown prompts changes: width =
  padding + each prompt (icon + 4 + label width) + 15 between prompts + padding. Label width
  comes from the font string's `GetStringWidth`.
- The footer is anchored `TOPLEFT` to the dialog's `BOTTOMLEFT`. The x/y offset is a module
  constant, starting at (0, 0) and tuned in game so it reads as attached (Blizzard uses small
  offsets on Mail and Merchant). It must appear above the darkened Auction House behind the
  dialog; the dialog's own `DarkOverlay` (inset inside the dialog) must not cover it.
- Put the "what does the footer show" choice in a **pure function** (e.g.
  `AHBuyConfirm.ChooseFooter(state)`) taking the same `{ shown, enabled }` button state that
  `ChooseTargets` reads, returning per-key `{ button = "buyNow" | "cancel" | "okay", enabled }`
  or nil. Unit-test it on its own.
- The existing poll and hooks drive updates. From the poll, touch the footer only when the
  displayed state (labels, enabled flags, shown prompts) changed, so it doesn't churn. A
  controller change is picked up on the next event-driven update, as now.
- The task decides whether the footer frame code lives in `ControllerUI.lua` (reusable for
  later footers) or `AHBuyConfirm.lua`. A reusable helper is preferred if it stays small.

## Data & SavedVariables
None. No new settings. The existing "Auction House buy confirmation" checkbox controls the
footer along with the bindings.

## Events / APIs involved
- Existing from spec 006: `AuctionHouseFrame.BuyDialog`, `BuyNowButton`, `CancelButton`,
  `OkayButton`, `SetState` / `OnShow` / `OnHide` hooks, the poll.
- New reads: `Button:GetText()` on the three dialog buttons, `FontString:GetStringWidth()`,
  `Texture:SetAtlas`, `C_Texture.GetAtlasInfo` (verify on Forever; skip the check and use the
  fallback if missing), `Frame:SetClampedToScreen`, the globals `AUCTION_HOUSE_DIALOG_BUY_NOW`,
  `CANCEL`, `OKAY`.
- Every new global read goes in `.luacheckrc` deliberately, and the test stubs get what they
  need (`GetText`, `GetStringWidth`, atlas info). Coders check the stubs against the Blizzard
  export.

## Combat & taint considerations
- The footer is unprotected and only shows while the bindings are active, which is never in
  combat. If combat starts with the footer up, it hides along with the bindings, at the same
  point and under the same rule as spec 006's prompts (a prompt never hides while its key is
  still live).
- No calls into Blizzard's prompt, footer, binding-group or smart navigation code. No writes
  to Blizzard frames: reading the buttons' text and state is read-only, and the footer is a
  Couchcraft child of the dialog, as the old prompts were.

## Addon communication
None.

## Edge cases
- Price updated (`PriceUpdated`): A stays "Buy Now", enabled. Blizzard shows the new price.
- Price unavailable: footer shows only "(A) Okay".
- Purchasing / waiting for the quote: both prompts shown, both greyed.
- Not enough gold: A greyed, B enabled.
- Localized clients: labels follow the buttons' text and the footer width follows the label
  widths.
- A button's text is empty or not a string: use the global fallback, else icon only.
- The dialog sits low on a small screen: the footer is clamped to the screen.
- Footer atlases missing after a patch: plain dark background. Key atlases missing: "A"/"B"
  text, as now.
- Dialog or buttons missing: the feature skips quietly as in spec 006 (no footer, no errors).
- Switching controller type while the dialog is up: icons update on the next event-driven
  update, as now.

## Out of scope
- Changing what A/B press, or when they're bound (spec 006 behavior stays).
- Footers for other windows or dialogs (a reusable helper may make that easier later).
- Prompts for keys Couchcraft doesn't bind (e.g. smart navigation's own buttons).
- Using Blizzard's `PromptedBindingFooter` / `InputPromptLegends` code.
- New settings or a footer position option.

## Acceptance criteria
- [ ] AC1: With a controller and the price confirmed, a footer appears left-aligned below the
  Buy dialog showing "(A) Buy Now  (B) Cancel" with the controller's A/B icons, in Blizzard's
  footer style (slot background and border). *(manual + unit with a fake dialog)*
- [ ] AC2: The footer labels are the buttons' own text, falling back to the
  `AUCTION_HOUSE_DIALOG_BUY_NOW` / `CANCEL` / `OKAY` globals and then to icon-only.
  *(unit)*
- [ ] AC3: `ChooseFooter` returns: price confirmed → A buyNow enabled, B cancel enabled;
  waiting/purchasing → both present and disabled; not enough gold → A disabled, B enabled;
  price unavailable → A okay, no B; nothing shown → nothing. *(unit)*
- [ ] AC4: Disabled prompts are drawn greyed (disabled icon look, gold label at half opacity) and enabled ones
  normal (gold label, full opacity). The footer updates from the poll only when what it shows changed.
  *(unit + manual)*
- [ ] AC5: The old A/B icons beside Buy Now and Cancel no longer exist. *(unit + manual)*
- [ ] AC6: The footer shows exactly when the A/B bindings are active and hides whenever they're
  removed (dialog closes, AH loses focus, combat, mouse mode, setting off). *(unit + manual)*
- [ ] AC7: What A and B press is unchanged: all spec 006 tests still pass. *(unit)*
- [ ] AC8: No Couchcraft code calls `CreatePromptedBindingFooter`, `InputPromptLegends`,
  `GamepadMode.*`, or `SmartNavigation` / `EventRegistry` registration for the footer, and no
  Blizzard `InputPrompt*` template is inherited. The footer is unprotected and mouse-disabled.
  *(static + unit)*
- [ ] AC9: Missing footer atlases fall back to a plain background; missing `GetAtlasInfo`,
  dialog or buttons skip quietly with no errors. *(unit)*
- [ ] AC10: Mouse/keyboard play is unchanged. No Lua errors, blocked actions or "Interface
  action failed" after using the dialog with the footer, including when combat starts with it
  open. *(manual)*
- [ ] AC11: The release step bumps the TOC to 0.5.1 and adds a CHANGELOG entry. luacheck is
  clean and busted passes with 0 pending (with the Blizzard export). *(automated)*

## Open questions
- Exact footer offset under the dialog: start at (0, 0) and tune during the in-game test.
- Whether `C_Texture.GetAtlasInfo` exists on Forever (unverified; the task checks the export
  and falls back if not).
