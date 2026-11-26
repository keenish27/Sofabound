# Tasks for 007: Button-prompt footer for the Auction House Buy dialog
Spec: docs/specs/007-ah-buy-prompt-footer.md

Sensitive areas: T2 changes `Bind` / `Unbind` and the combat path of the spec 006 module, and
adds a Couchcraft frame under Blizzard's purchase dialog. T2 is `Sensitive: yes`. T1 adds a
plain, unprotected footer helper plus test stubs, with no Blizzard hooks, bindings or clicks:
`Sensitive: no`.

Execution order: T1 → T2. (T2 needs T1's helper and stubs; there's nothing to run in
parallel.)

Release: the 0.5.1 bump and CHANGELOG entry (AC11) are done by `/build-ticket`'s release
step after T2. There's no task for them.

## Blizzard code on Forever (checked in the export)

Paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm names. Never copy them into the repo.

| Spec item | What Forever has | File |
|---|---|---|
| Footer background | `gamepad-footer-slot-bg` (slot) and `gamepad-footer-slot-frameneutral` (border), each `SetAllPoints` on the prompt container, `SetAtlas(atlas, true)` | `Blizzard_GamepadSharedUtility/InputPrompts/InputLegendPromptGroup.lua:5-8, 84-93` |
| Layout | `ICON_SIZE = 24`, `STANDARD_PROMPT_PADDING = 15`, `LEGEND_BACKGROUND_PADDING = 10`; first prompt at `(10, -10)`; width = used − 15 + 10; height = 10 + 24 + 10 = 44 | `…/InputLegendPromptGroup.lua:250-306` |
| Clamping | `inputPromptLegend:SetClampedToScreen(true)` | `…/InputLegendPromptGroup.lua:79` |
| Prompt | `InputPromptOneIconWithTextTemplate`: 24×24 icon; text (`GameFontNormal`, `justifyH="LEFT"`) anchored `LEFT` to the icon's `RIGHT` (+4, 0) | `…/InputPrompts/InputPrompts.xml:8, 31-42` |
| Disabled prompt | `DisablePrompt`: icons `SetDisabled()`, **text `SetAlpha(0.5)`** (not recoloured); `EnablePrompt`: alpha 1 | `…/InputPrompts/InputPrompts.lua:122-148` (see Questions) |
| Button texts | `BuyNowButton text="AUCTION_HOUSE_DIALOG_BUY_NOW"`, `CancelButton text="CANCEL"`, `OkayButton text="OKAY"` (the fallback globals are exactly the XML texts) | `Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseBuyDialog.xml:82-92` |
| Dialog layering | dialog template `frameLevel="1000"`; its `DarkOverlay` `setAllPoints`, `frameLevel="1500"` (inside the dialog only, so it can't cover a footer below it) | `…/Blizzard_AuctionHouseBuyDialog.xml:51, 96` |
| AH darkening | `AuctionHouseFrame.DialogOverlay` is a `Button`, `frameLevel="1000"`, shown by the dialog's `OnShow`. A child of the dialog with a level above 1000 draws over it | `…/Blizzard_AuctionHouseFrame.xml:174`; `…BuyDialog.lua:105` |
| `C_Texture.GetAtlasInfo(atlas)` | Exists in the generated docs, `Environment = "All"`, `MayReturnNothing = true` (nil for an unknown atlas). `C_Texture.GetAtlasExists` also exists. Still unverified in game | `Blizzard_APIDocumentationGenerated/TextureUtilsDocumentation.lua:44-89` |

## Design decisions made here

1. **The footer frame code is a small reusable helper in `ControllerUI.lua`** (the spec's
   preference). It holds no module state: the footer object carries its own last-shown state.
   `AHBuyConfirm` owns when it shows (only from `Bind`, hidden by `Unbind`).
2. **`NewKeyIcon` gets an optional `size` argument** (default 26), so TabSwitch is unchanged
   and the footer asks for 24.
3. **Change detection lives in the helper**: `SetFooterPrompts` compares the new items with the
   footer's last ones and does nothing when they match, unless `refreshLook` is set
   (event-driven updates pass it, so a controller change is picked up as now; the poll doesn't).
4. **Prompt width with no label** is the icon only (24), with no 4 px gap.
5. **Anchoring is done once at setup** by `AHBuyConfirm` (the helper doesn't anchor):
   `TOPLEFT` to the dialog's `BOTTOMLEFT` at module constants `FOOTER_X, FOOTER_Y = 0, 0`.

## T1: Add a footer helper to ControllerUI and the stubs it needs
- Depends on: none
- Files: Couchcraft/ControllerUI.lua (edit), .luacheckrc (edit: `C_Texture`),
  tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/controller_ui_spec.lua (edit)
- Do:
  - **Stubs** (`tests/wow_stubs.lua`, written from the export, not pasted from it):
    - `Button:SetText(text)` / `Button:GetText()`.
    - `FontString:GetStringWidth()`: a fixed width per character (e.g. `6 * #text`, 0 for
      nil/empty), so tests can predict layouts.
    - `Texture:SetColorTexture(r, g, b, a)` (records it). Check `SetAtlas(atlas, useAtlasSize)`
      stays compatible with a second argument.
    - `Frame:SetClampedToScreen(clamped)` / `IsClampedToScreen()`.
    - Region sizes if missing: `SetSize`, `SetWidth`, `SetHeight`, `GetWidth`, `GetHeight`
      (check what `Region` already has; add only what's missing).
    - `C_Texture` fake with `GetAtlasInfo(atlas)` returning a table for names in
      `M.knownAtlases` (a set tests fill; the footer atlases are in it by default) and nil
      otherwise. Add `C_Texture` to `INSTALLED`; `Reset()` restores the default set.
    - The globals `AUCTION_HOUSE_DIALOG_BUY_NOW = "Buy Now"`, `CANCEL = "Cancel"`,
      `OKAY = "Okay"`, installed by `Reset()` (add them to `INSTALLED`).
    - `MakeBuyDialog`: each button gets its XML text via `SetText` from those globals at
      creation (`BuyNowButton` ← `AUCTION_HOUSE_DIALOG_BUY_NOW`, `CancelButton` ← `CANCEL`,
      `OkayButton` ← `OKAY`).
    - Export fidelity check in tests/stubs_spec.lua (pending without the export): the buy
      dialog XML contains `text="AUCTION_HOUSE_DIALOG_BUY_NOW"`, `text="CANCEL"`,
      `text="OKAY"`; `InputLegendPromptGroup.lua` contains `"gamepad-footer-slot-bg"` and
      `"gamepad-footer-slot-frameneutral"`; `TextureUtilsDocumentation.lua` contains
      `Name = "GetAtlasInfo"`.
  - **`ControllerUI.NewKeyIcon(name, parent, bindingKey, labelText, size)`**: `size` optional,
    default 26. No other change.
  - **`ControllerUI.HasAtlas(atlas)`**: true when `C_Texture.GetAtlasInfo` is a function and
    returns a non-nil value for `atlas` (inside `pcall`); false otherwise, including when
    `C_Texture` or the function is missing.
  - **`ControllerUI.NewFooter(name, parent, keys)`**: `keys` is a list of
    `{ bindingKey = "PAD1", fallbackText = "A" }`. Creates:
    - a plain `Frame` via `TryCreateFrame("Frame", name, parent, "SmartNavigationIgnoredTemplate", nil)`;
      `EnableMouse(false)`; `SetClampedToScreen(true)`; height 44; hidden. When
      `parent:GetFrameLevel()` returns a number, set the footer's level to that + 1 (above the
      AH `DialogOverlay` at 1000; the dialog's own `DarkOverlay` covers only the dialog).
      No scripts, no secure template, no `InputPrompt*` template.
    - background: `footer.bg` (`BACKGROUND` layer, all points) gets `gamepad-footer-slot-bg`
      and `footer.border` (`BORDER` layer, all points) gets `gamepad-footer-slot-frameneutral`
      when **both** pass `HasAtlas`; otherwise `footer.bg:SetColorTexture(0, 0, 0, 0.6)` and
      the border is hidden. `footer.usesAtlas` records which.
    - one prompt per key in `footer.prompts[i]`: `.icon` = `NewKeyIcon(nil, footer, bindingKey, fallbackText, 24)`
      and `.text` = a `GameFontNormal` font string anchored `LEFT` to the icon's `RIGHT`
      (+4, 0), `justifyH` left. All hidden.
  - **`ControllerUI.SetFooterPrompts(footer, items, refreshLook)`**: `items[i]` is nil (no
    prompt for `keys[i]`) or `{ label = <string or nil>, enabled = <bool> }`. Returns true when
    it changed anything.
    - If `items` match the footer's last items (same presence, label and enabled per index)
      and `refreshLook` is falsy, return false without touching any widget.
    - Otherwise store a copy, then for each index: hide the icon and text when nil; else
      `SetIconLook(prompt.icon, enabled)`, set the text (hidden when the label is nil or
      empty), colour it gold `(1, 0.82, 0, 1)` with text alpha 1 when enabled and alpha 0.5
      when not (Blizzard's `DisablePrompt`; user decision), and show it.
    - Layout of the shown prompts, left to right: first icon at `TOPLEFT` (10, -10); each
      prompt's width = 24 + (label and 4 + `GetStringWidth()` or 0); 15 between prompts;
      footer width = 10 + sum of widths + 15 × (count − 1) + 10; height 44.
    - Hide the footer when no prompt is shown, show it otherwise.
  - **`ControllerUI.HideFooter(footer)`**: hides it and clears its stored items, so the next
    `SetFooterPrompts` redraws.
  - Header comment: footers are plain, unprotected, mouse-disabled frames with no click
    handling; they never use Blizzard's prompt/footer/binding-group code or register on
    `EventRegistry`. Avoid writing `CreatePromptedBindingFooter`, `InputPromptLegend`,
    `PromptedBinding`, `GamepadMode` or `EventRegistry` anywhere in ControllerUI.lua, comments
    included (T2's static test bans them there).
  - `.luacheckrc`: add `C_Texture` with a comment (spec 007; checked before use).
- Acceptance:
  - Prepares AC1, AC2, AC4, AC8, AC9 (wired up in T2).
  - AC4 (helper part): enabled prompt → normal icon look and gold text; disabled → disabled
    look (`icon.lookEnabled == false`) and gold text at alpha 0.5; repeating the same items without
    `refreshLook` touches nothing (returns false; e.g. a spy on `SetIconLook` isn't called and
    the stored width is unchanged).
  - AC8 (helper part): the footer is not `protected`, mouse disabled, has no `OnClick`/
    `PreClick`/`PostClick` scripts, and its template is `SmartNavigationIgnoredTemplate` (or
    none when that raises).
  - AC9 (helper part): with a footer atlas missing from `wow.knownAtlases`, or with
    `C_Texture` / `GetAtlasInfo` missing, the background is the colour texture and nothing
    raises.
  - Existing TabSwitch and spec 006 tests pass unchanged (`NewKeyIcon` default size 26).
  - AC11: `~/.luarocks/bin/luacheck Couchcraft tests` clean; `~/.luarocks/bin/busted` passes
    with 0 pending (with the export).
- Tests:
  - tests/controller_ui_spec.lua: `NewKeyIcon` default 26 and explicit 24; `HasAtlas` (known,
    unknown, API missing, raising); `NewFooter` structure (parent, level parent + 1, clamped,
    mouse off, hidden, 44 high, prompts and anchors, atlas and fallback backgrounds);
    `SetFooterPrompts` layout widths for two prompts, one prompt, a prompt with no label (24),
    a hidden first prompt (the second moves to x = 10), colours and looks, no-change skip,
    `refreshLook` redraw, empty items hide the footer; `HideFooter` then the same items redraw.
  - tests/stubs_spec.lua: the new stub methods, `C_Texture` / globals reset, button texts in
    `MakeBuyDialog`, the export fidelity check.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/ControllerUI.lua (edit: NewKeyIcon size param; HasAtlas, NewFooter, SetFooterPrompts, HideFooter), .luacheckrc (edit: C_Texture), tests/wow_stubs.lua (edit: Button Set/GetText, GetStringWidth, SetColorTexture, SetAtlas useAtlasSize, SetClampedToScreen, C_Texture fake with knownAtlases, button-text globals, MakeBuyDialog button texts), tests/stubs_spec.lua (edit), tests/controller_ui_spec.lua (edit)
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: sonnet
  - Security: not run (Sensitive: no; reviewer flagged nothing security-relevant)
  - Tests: added footer/HasAtlas/NewKeyIcon-size tests and stub + export-fidelity tests, luacheck clean, busted 476 passing, 0 pending
  - Open nits: stubs_spec.lua:1599 test name says "clears them from INSTALLED" but only checks values after Reset; gold (1, 0.82, 0) repeated at ControllerUI.lua:121 and :220
  - Unverified: C_Texture.GetAtlasInfo and the two footer atlases on the live client; real GetStringWidth widths
  - Carry to T2: pass labels already checked as plain non-secret strings (SetFooterPrompts compares labels with ~=)

## T2: Replace the A/B prompts in AHBuyConfirm with the footer
- Depends on: T1
- Files: Couchcraft/AHBuyConfirm.lua (edit), .luacheckrc (edit: `AUCTION_HOUSE_DIALOG_BUY_NOW`,
  `CANCEL`, `OKAY`), tests/ah_buy_confirm_spec.lua (edit)
- Do:
  - **Remove** the two prompts: `NewPrompt`, `UpdatePrompt`, `PROMPT_A` / `PROMPT_B`,
    `PROMPT_GAP`, `promptA` / `promptB`. `CouchcraftAHBuyConfirmAPrompt` / `…BPrompt` are no
    longer created.
  - **`AHBuyConfirm.ChooseFooter(s)`** (pure, exported): same `s` as `ChooseTargets`. Returns
    `a, b`, each nil or `{ button = "buyNow" | "cancel" | "okay", enabled = <bool> }`:
    - A: `okay` when Okay is shown; else `buyNow` when Buy Now is shown; else nil. `enabled` =
      that button's enabled flag.
    - B: `cancel` when Cancel is shown **and Okay isn't**; else nil. `enabled` = Cancel's flag.
    - Non-table input → nil, nil. Reuse two result tables or allocate; if reused, document it
      (the poll calls this every 0.2 s).
  - **Labels**: `LabelFor(key)` reads `buttons[key]:GetText()` (only if `GetText` is a
    function); usable when `type(text) == "string"` and not empty (and not a secret value,
    when `issecretvalue` exists). Else the global (`AUCTION_HOUSE_DIALOG_BUY_NOW` for buyNow,
    `CANCEL`, `OKAY`) if it's a non-empty string. Else nil (icon only).
  - **Setup**: after the secure buttons, create the footer with
    `ControllerUI.NewFooter("CouchcraftAHBuyConfirmFooter", dialog, { { bindingKey = "PAD1", fallbackText = "A" }, { bindingKey = "PAD2", fallbackText = "B" } })`,
    anchor it `TOPLEFT` to the dialog's `BOTTOMLEFT` at `FOOTER_X, FOOTER_Y` (constants,
    0, 0, with a comment that they're tuned in game). Still before any hook is installed.
    `Resolve` doesn't require `GetText` (labels fall back).
  - **`Bind(fromPoll)`**: keep the targets and bindings exactly as now. Replace the
    `UpdatePrompt` calls with: `ChooseFooter` on the same `ReadButtons()` state, build the two
    items (`label = LabelFor(button)`, `enabled`), and
    `ControllerUI.SetFooterPrompts(footer, items, not fromPoll)`. Reuse the item tables so the
    poll doesn't allocate.
  - **`Unbind()`** and the skipped-setup path: `ControllerUI.HideFooter(footer)` (when it
    exists) instead of `HidePrompts`. Keep the `PLAYER_REGEN_DISABLED` rule: if lockdown has
    already started, the footer stays with the still-live keys until `PLAYER_REGEN_ENABLED`.
  - Header comment: replace the prompt wording with the footer (a plain, unprotected,
    mouse-disabled Couchcraft child of the dialog; no Blizzard footer/prompt code). Keep the
    AC8 banned strings of spec 006 and this spec out of the file, comments included; the
    existing `EventRegistry` focus callback is the only `EventRegistry` use.
  - `.luacheckrc`: add the three globals with a comment (spec 007, label fallbacks; read as
    plain globals, checked to be strings).
- Acceptance (unit tests with the spec 006 fixtures: `wow.InstallGamepadUI()`, Gamepad style,
  `wow.MakeAuctionHouse()`, AH focus, `SetState`, `wow.PressKey`):
  - AC1: after `SetState("PriceConfirmed")`, `CouchcraftAHBuyConfirmFooter` is visible, parented
    to the dialog, anchored `{ "TOPLEFT", dialog, "BOTTOMLEFT", 0, 0 }`, prompt 1 shows the
    PAD1 atlas with text "Buy Now", prompt 2 the PAD2 atlas with "Cancel", the background uses
    the footer atlases, and the width matches the layout formula.
  - AC2: changed button text (e.g. `SetText("Acheter")`) is used after the next event-driven
    update and the width follows; empty text or a non-string → the global; global also
    missing → icon only (text hidden, prompt width 24).
  - AC3: `ChooseFooter` for every state: PriceConfirmed / PriceUpdated → A buyNow enabled, B
    cancel enabled; WaitingForQuote / Purchasing / Waiting → both present, disabled;
    `notEnoughMoney` → A disabled, B enabled; PriceUnavailable → A okay enabled, B nil; all
    hidden → nil, nil; non-table → nil, nil.
  - AC4: in WaitingForQuote both prompts are shown with the disabled look and gold text at alpha 0.5;
    after PriceConfirmed both are gold and normal. From the poll with nothing changed
    (`wow.AdvanceTime(1)`), `SetFooterPrompts` changes nothing (spy or return value);
    changing a button's enabled state directly then `wow.AdvanceTime(0.25)` updates the look.
  - AC5: `_G.CouchcraftAHBuyConfirmAPrompt` and `…BPrompt` are nil after setup; the dialog's
    only Couchcraft child is the footer. Rewrite the existing prompt tests (anchoring beside
    the buttons, "re-anchors a prompt") as footer tests; don't just delete them.
  - AC6: the footer is visible exactly while the module's PAD1/PAD2 are bound, across every
    spec 006 close/unbind flow (Cancel, Okay, purchase success, quote expiry, AH hide, tab
    change, focus moving away, `PLAYER_REGEN_DISABLED`, Mkb switch, setting off): assert
    footer visible ⇔ overrides present in each. The locked-down edge case keeps the footer
    with the live keys.
  - AC7: every spec 006 binding/target/press assertion still passes unchanged.
  - AC8 (static): ControllerUI.lua and AHBuyConfirm.lua contain none of
    `CreatePromptedBindingFooter`, `InputPromptLegend`, `PromptedBinding`, `InputPrompt`,
    `GamepadMode`, `SmartNavigation_`, `SmartNavigation:`, `SmartNavigation.`; ControllerUI.lua
    contains no `EventRegistry`; AHBuyConfirm.lua has exactly one `RegisterCallback`. The
    spec 006 static ban still passes.
  - AC8 (unit): the footer isn't `protected`, mouse is off, it has no click scripts; the
    spec 006 "adds or changes nothing on the dialog" test still passes (the footer is only in
    `children`).
  - AC9: with the footer atlases removed from `wow.knownAtlases` or `C_Texture` missing, the
    footer uses the colour background and still shows; spec 006's skip cases (no `BuyDialog`,
    missing `OkayButton`, no `SetState`, no `hooksecurefunc`) create no footer and raise
    nothing.
  - AC10 (unit part): in Mkb style no footer shows.
  - AC11.
- Tests: tests/ah_buy_confirm_spec.lua covering the above.
- Sensitive: yes (combat lockdown: changes `Bind` / `Unbind` and the combat path of the
  module that binds PAD1/PAD2 to Blizzard's purchase buttons; adds a frame under Blizzard's
  purchase dialog)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/AHBuyConfirm.lua (edit: old A/B prompts removed; ChooseFooter, LabelFor/IsUsableText, CouchcraftAHBuyConfirmFooter at FOOTER_X/FOOTER_Y = 0, 0; Bind updates and Unbind hides the footer; RegisterListeners reads RegisterCallback once), .luacheckrc (edit: AUCTION_HOUSE_DIALOG_BUY_NOW, CANCEL, OKAY), tests/ah_buy_confirm_spec.lua (edit), tests/wow_stubs.lua (edit: fake dialog frame level 1000), tests/stubs_spec.lua (edit: frame-level export check)
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; informational: when tuning FOOTER_X/Y keep the footer anchored to the dialog, never the reverse)
  - Tests: ChooseFooter, label fallbacks, footer layout/looks, footer visible iff bound across all spec 006 flows, poll no-change, static bans, atlas fallbacks, Mkb; luacheck clean, busted 498 passing, 0 pending
  - Open nits: if the dialog were visible with all three buttons hidden, keys stay bound while the footer hides (impossible with Blizzard's SetState; could add a comment at ControllerUI.lua:240-243); PROMPT_A/PROMPT_B constants kept in tests/ah_buy_confirm_spec.lua:9 only for AC5 nil checks
  - Unverified: C_Texture.GetAtlasInfo and footer atlases in game, real GetStringWidth, footer offset (0, 0), layering over the AH overlay, issecretvalue/type behavior on a real secret

## Gaps
None. Mapping:
- AC1 → T2 (unit with the fake dialog), T1 (helper, atlases), manual
- AC2 → T2 (labels), T1 (stub button texts and `GetStringWidth`)
- AC3 → T2 (`ChooseFooter`)
- AC4 → T1 (looks, colours, no-change skip), T2 (wiring from the poll), manual
- AC5 → T2
- AC6 → T2, manual
- AC7 → T2 (spec 006 tests kept), T1 (TabSwitch unchanged)
- AC8 → T1 (helper is plain), T2 (static + unit)
- AC9 → T1 (atlas fallback, missing `C_Texture`), T2 (skip cases)
- AC10 → manual (T2 covers the Mkb unit part)
- AC11 → every task, plus the `/build-ticket` release step (no task, by instruction)

## Questions for the user
Resolved: a disabled prompt keeps the gold label at alpha 0.5, matching Blizzard (user decision).

## Unverified on Forever (for addon-tester's in-game plan)
- `C_Texture.GetAtlasInfo` exists in game and returns info for `gamepad-footer-slot-bg` and
  `gamepad-footer-slot-frameneutral`: `/dump C_Texture.GetAtlasInfo("gamepad-footer-slot-bg")`.
  If nil, the footer shows the plain dark background.
- The footer reads as attached below the dialog at offset (0, 0); tune `FOOTER_X` / `FOOTER_Y`
  if it overlaps the dialog border or floats.
- The footer draws above the darkened Auction House (`DialogOverlay`, level 1000) and isn't
  covered by anything.
- It looks like the footers under bags / Merchant / Mail (slot background and border, 24 px
  icons, gold text, spacing).
- Greyed prompts while the quote loads and while purchasing; A greyed with too little gold.
- PriceUnavailable shows "(A) Okay" only; B still presses Okay.
- Clamping: move the dialog's position low (small window / UI scale) and check the footer stays
  on screen. Note that clamping moves only the footer, so it may overlap the dialog then.
- Footer hides on every close path and when combat starts (AC6, AC10), with no Lua errors or
  "Interface action failed".
- Localized text: on a non-English client the labels follow the buttons and the width fits.
