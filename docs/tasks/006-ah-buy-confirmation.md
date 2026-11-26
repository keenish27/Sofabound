# Tasks for 006: Controller Buy confirmation in the Auction House
Spec: docs/specs/006-ah-buy-confirmation.md

Sensitive areas: secure click buttons, override bindings for `PAD1` / `PAD2` (protected in
combat), post-hooks on Blizzard's Auction House Buy dialog (purchases must stay untainted),
and the spec 005 Settings API rules. T1, T2, T4 and T5 are `Sensitive: yes`.

Execution order: T1 → T2, with T3 in parallel (T3 only touches `tests/wow_stubs.lua` and
`tests/stubs_spec.lua`). Then T4 (needs T1, T2, T3), then T5.

Release: the 0.5.0 bump and CHANGELOG entry (AC12) are done by `/build-ticket`'s release
step after T5. There's no task for them.

## Blizzard code on Forever (checked in the export)

Paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm names. Never copy them into the repo.

`Blizzard_AuctionHouseUI` is load-on-demand (`## LoadOnDemand: 1`) and loads
`Shared\Blizzard_AuctionHouseBuyDialog.lua/.xml` with no game-type condition.

| Spec item | What Forever has | File |
|---|---|---|
| The dialog | `AuctionHouseFrame.BuyDialog`: an unnamed `Frame` (`parentKey="BuyDialog"`, `inherits="AuctionHouseBuyDialogTemplate"`, `hidden="true"`), a **child of `AuctionHouseFrame`** | `Shared/Blizzard_AuctionHouseFrame.xml:181` |
| Buttons | `BuyNowButton` (`AuctionHouseDialogButtonTemplate, ButtonWithDisableTooltipTemplate`), `CancelButton`, `OkayButton`, all `Button`s inheriting `UIPanelButtonTemplate`, `hidden="true"`, `<OnClick method="OnClick"/>` | `Shared/Blizzard_AuctionHouseBuyDialog.xml:41-49, 82-92` |
| Clicks | `BuyNowButton:OnClick` → `self:GetParent():BuyNow()`; `CancelButton:OnClick` and `OkayButton:OnClick` → `self:GetParent():Cancel()` (which is `self:Hide()`) | `Blizzard_AuctionHouseBuyDialog.lua:63-82, 272` |
| `BuyNow` | `SetState(Purchasing)`, then `C_AuctionHouse.ConfirmCommoditiesPurchase(itemID, quantity)`, then a 2 s timer → `SetState(Waiting)` | `…BuyDialog.lua:263-270` |
| `SetState(buyState)` | `AuctionHouseBuyDialogMixin:SetState`, a mixin method on the frame, always called as `self:SetState(…)`, so `hooksecurefunc(BuyDialog, "SetState", fn)` sees every call. `BuyState` is a **file-local** enum (`EnumUtil.MakeEnum`), so Couchcraft must not depend on its values; read the buttons instead | `…BuyDialog.lua:94-101, 166-239` |
| OnShow / OnHide | XML `<OnShow method="OnShow"/>`, `<OnHide method="OnHide"/>`. `HookScript` on both is valid | `…BuyDialog.xml:126-131` |
| Shown | `AuctionHouseFrameMixin:StartCommoditiesPurchase` → `self.BuyDialog:SetItemID(…)` (→ `SetState(WaitingForQuote)`), then `self.BuyDialog:Show()` | `Blizzard_AuctionHouseFrame.lua:844-848` |
| Hidden | `Cancel()` / Okay; `COMMODITY_PURCHASE_SUCCEEDED` → `Hide()`; quote expiry in `OnUpdate` (`GetQuoteDurationRemaining() == 0` → `Hide()`, only while PriceConfirmed/PriceUpdated); `SetDisplayMode` (any tab change) hides every `AuctionHouseFrameDialogs` entry (`"BuyDialog"`); closing the AH hides it as a child | `…BuyDialog.lua:121-129, 158-160`; `…Frame.lua:529-531, 590-592` |
| Secure click | `SECURE_ACTIONS.click` calls `delegate:Click(button)` when the delegate has no access constraints and no `ScriptedInput` forbidden aspect. The dialog buttons are plain Buttons, so this is valid (same path as spec 004) | `Blizzard_FrameXML/SecureTemplates.lua:557-564` |
| `ConfirmCommoditiesPurchase` | `SecretArguments = "AllowedWhenUntainted"`, no `HasRestrictions` (as the spec says) | `Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua:83-92` |
| A/B icons | `GAMEPAD_FACE_BOTTOM = "PAD1"` is a key of the input icon sets, so `InputIconTextureSetUtility.GetActiveInputIconButtonTextures("PAD1")` / `("PAD2")` works like spec 004's bumper lookup | `Blizzard_SharedXML/Shared/GamepadConstants.lua:8`; `…/InputIcons/InputIconTexture.lua:558` |

Button state per `SetState` (read from `…BuyDialog.lua:166-235`). `BuyNowButton` is enabled
through `ButtonWithDisableMixin:SetDisableTooltip(title)` → `SetEnabled(title == nil)`
(`Blizzard_UIPanelTemplates/Shared/UIPanelTemplatesShared.lua:324-328`):

| State | BuyNow | Cancel | Okay |
|---|---|---|---|
| WaitingForQuote | shown, disabled | shown, **disabled** | hidden |
| PriceConfirmed | shown, enabled (disabled if the price is more than `GetMoney()`) | shown, enabled | hidden |
| PriceUpdated | same as PriceConfirmed | shown, enabled | hidden |
| PriceUnavailable | hidden | hidden | shown (enabled) |
| Purchasing | shown, **disabled** | shown, **disabled** | hidden |
| Waiting (2 s after BuyNow) | shown, disabled | shown, disabled | hidden |
| anything else | dialog hides | | |

### Where the spec doesn't match Forever (handled in the tasks; nothing here needs a new decision)
1. **Buy Now isn't hidden while Purchasing**: it stays shown but disabled. The spec's result
   holds: a second A does nothing (a disabled button ignores `Click`, and Couchcraft
   doesn't target a disabled button).
2. **Cancel is disabled** while WaitingForQuote, Purchasing and Waiting. A mouse click
   can't cancel then either, so B does nothing then. Targets are therefore "shown **and**
   enabled" (see Q1 for the B prompt).
3. **Not enough gold**: in PriceConfirmed, Buy Now is disabled, so A has no target and B
   cancels.
4. **The dialog is a child of `AuctionHouseFrame`.** When the AH closes, the dialog's
   `OnHide` fires but its `IsShown()` stays true until the AH next reopens (then
   `SetDisplayMode(Buy)` hides it). "The dialog is shown" must therefore be
   `BuyDialog:IsVisible()`, never `IsShown()`.

## Design decisions made here

1. **Share the stateless helpers, keep state and bindings separate.**
   - T1 moves TabSwitch's stateless controller helpers into a new `Couchcraft/ControllerUI.lua`:
     secure click button creation, `clickbutton` updates, the input icon lookup with the text
     fallback, and the gamepad-style check. TabSwitch and the new module both use it.
   - Why: the secure button setup (`type="click"`, `useOnKeyDown`, `RegisterForClicks`,
     parented to UIParent, never anchored, 1×1, alpha 0, mouse off, shown once) is the most
     sensitive code in the addon. One reviewed copy means a fix after an in-game finding
     applies to both features. The helpers hold no state, so sharing them can't couple the
     features.
   - **Not shared**: binding owner, combat flag, poll frame, setup status. The new module has
     its **own private binding owner** for `PAD1` / `PAD2`. `ClearOverrideBindings(owner)`
     only clears that owner's keys, so neither feature can clear the other's bindings, and
     no owner has to rebuild both sets. Each module keeps its own
     `PLAYER_REGEN_DISABLED` / `ENABLED` handlers. `ns.RegisterEvent` allows several
     listeners per event (`Core.lua:17-26`).
2. **Bumper pausing goes through TabSwitch's existing gate.** T2 adds a pause flag to
   TabSwitch's `IsActive(rec)` (today: focused and enabled). The new module only calls
   `ns.TabSwitch.SetPaused("AuctionHouse", "AHBuyConfirm", paused)`; TabSwitch's own `Apply` /
   `ApplyAll` do the unbinding and rebinding with their existing combat rules. There's no
   second LB/RB binding path.
3. **Focus is read live from TabSwitch.** T2 adds `ns.TabSwitch.IsControllerFocused(key)`, a
   pure read that re-evaluates at call time (controller style plus the FrameControlsManager
   rule for `"fcm"` entries). The new module calls it whenever it re-evaluates, so the order
   in which the two modules hear about focus changes doesn't matter. If TabSwitch skipped
   the AH entry, this returns false and the buy confirmation stays inert. That's acceptable
   (no errors, nothing bound); it's noted for the test plan.
4. **A and B stay bound for as long as the feature is active**, with `clickbutton = nil`
   when a key has no target. A press then does nothing, which is the spec's "nothing". Smart
   navigation's A (clicking whatever the cursor is on behind the dialog) and B can't act
   while the dialog is open and focused.

## T1: Extract TabSwitch's stateless controller helpers into ControllerUI.lua
- Depends on: none
- Files: Couchcraft/ControllerUI.lua (new), Couchcraft/Couchcraft.toc (edit: add
  `ControllerUI.lua` after `TabCycler.lua`, before `TabSwitch.lua`), Couchcraft/TabSwitch.lua
  (edit), tests/controller_ui_spec.lua (new)
- Do:
  - This is a **refactor with no behavior change**. Every existing test in
    tests/tab_switch_spec.lua, tab_switch_windows_spec.lua and settings_spec.lua must pass
    unchanged, including frame names (`CouchcraftTabIndicators_<key>Left` / `…Right` /
    `…LeftIcon` / `…RightIcon`), attributes, templates and icon looks.
  - **`Couchcraft/ControllerUI.lua`** (`local addonName, ns = ...`, sets `ns.ControllerUI`).
    Holds no state. Reads Blizzard globals at call time, like TabSwitch. Header comment: the
    secure-button rules from TabSwitch's header (UIParent parent, never anchored, attributes
    only out of combat, Couchcraft never calls `Click` on a Blizzard frame).
    - `TryCreateFrame(frameType, name, parent, template, fallback)`: moved as is.
    - `NewSecureClickButton(name, postClick)`: TabSwitch's `NewSecureButton` body.
      `SecureActionButtonTemplate, SmartNavigationIgnoredTemplate`, falling back to
      `SecureActionButtonTemplate`; parent `UIParent`; `SetSize(1, 1)`, `SetAlpha(0)`,
      `EnableMouse(false)`; `type = "click"`, `useOnKeyDown = true`;
      `RegisterForClicks("AnyDown", "AnyUp")`; `SetScript("PostClick", postClick)` when
      `postClick` is a function (never `PreClick`); `Show()`. Returns the button. The caller
      must be out of combat (document it; don't check it here).
    - `SetClickTarget(button, target)`: writes the `clickbutton` attribute only if it changed
      (moved as is).
    - `LookupAtlas(key, enabled)` with the `InputIconTextureState` fallback values
      (Normal = 1, Disabled = 5): moved as is, including the `pcall`.
    - `NewKeyIcon(name, parent, bindingKey, labelText)`: TabSwitch's `NewIcon` body made
      generic. A plain frame (`SmartNavigationIgnoredTemplate`, falling back to none),
      26×26, `.icon` texture, `.label` font string (`GameFontNormal`) with `labelText`,
      `.bindingKey`.
    - `SetIconLook(icon, enabled)`: TabSwitch's `SetLook` (atlas when found, otherwise the text
      in gold or grey; sets `icon.lookEnabled`).
    - `IsGamepadStyle()`: moved from TabSwitch as is.
  - **`TabSwitch.lua`**: replace the moved locals with calls to `ns.ControllerUI`. Keep
    `KEY_LEFT` / `KEY_RIGHT`, the name prefix and every other piece of state in TabSwitch.
    Keep the header rules, pointing to ControllerUI for the button setup.
  - `.luacheckrc`: nothing new expected.
- Acceptance:
  - No spec 006 AC directly. This prepares AC1–AC2 (prompts, secure buttons) without
    duplicating sensitive code.
  - Every existing test passes unchanged; spec 004 AC5/AC13/AC15 and spec 005 behavior are
    unchanged.
  - AC12: `~/.luarocks/bin/luacheck Couchcraft tests` clean; `~/.luarocks/bin/busted` passes
    with 0 pending (with the export).
- Tests: tests/controller_ui_spec.lua:
  - `NewSecureClickButton`: parent is `UIParent`, no points, size 1×1, alpha 0, mouse off,
    shown, `protected`, attributes `type = "click"` / `useOnKeyDown = true`, registered clicks
    `{ "AnyDown", "AnyUp" }`, the PostClick script runs after the delegated click, and the
    fallback template is used when `SmartNavigationIgnoredTemplate` errors.
  - `SetClickTarget`: no `SetAttribute` call when the value is unchanged.
  - `LookupAtlas`: nil without `InputIconTextureSetUtility`, the atlases after
    `wow.InstallInputIcons()`, nil when the lookup raises.
  - `NewKeyIcon` / `SetIconLook`: text fallback colours, atlas path.
  - `IsGamepadStyle`: false without the API, true and false with `wow.SetInputStyle`.
  - The TOC order (`ControllerUI.lua` before `TabSwitch.lua`).
- Sensitive: yes (secure frames, combat lockdown: moves the secure button code)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/ControllerUI.lua (new: TryCreateFrame, NewSecureClickButton, SetClickTarget, LookupAtlas, NewKeyIcon, SetIconLook, IsGamepadStyle — stateless, no combat checks, documented as the caller's job), Couchcraft/Couchcraft.toc (edit: before TabSwitch.lua), Couchcraft/TabSwitch.lua (edit: thin wrappers, same names/keys/labels/PostClick), tests/controller_ui_spec.lua (new, 21 tests)
  - Review rounds: 1 (approved first pass; reviewer verified behavior line by line and that T1 passes alone without T3's stub changes — 337/0 pending)
  - Coder model: opus (sensitive)
  - Security: PASS (secure-button rules preserved exactly; no shared mutable state; nothing written to Blizzard objects)
  - Tests: existing spec files unchanged and passing; luacheck clean; busted 355 passing / 0 pending with the export (tree incl. T3 work in progress)
  - Open nits: TabSwitch caches SetClickTarget/SetLook as locals but calls the others through the table (pick one style or comment); SetIconLook calls ControllerUI.LookupAtlas through the public table (T4 must never assign ns.ControllerUI.*)
  - Unverified: none (pure extraction)

## T2: Add a pause gate and a live focus query to TabSwitch
- Depends on: T1 (same file)
- Files: Couchcraft/TabSwitch.lua (edit), tests/tab_switch_spec.lua (edit)
- Do:
  - **`TabSwitch.SetPaused(key, source, paused)`**:
    - `key` and `source` are Couchcraft's own string constants; a non-string raises (like
      `RegisterWindow`).
    - Keep `pauses[key][source] = true` (remove the entry when `paused` is false). A key with
      no record yet is fine: the pause applies once the window sets up.
    - Out of combat (`not InCombat()`): run `ApplyAll()` so the change applies at once. In
      combat: only record it. Nothing is bound in combat, and the existing
      `PLAYER_REGEN_ENABLED` handler's `ApplyAll()` catches up.
    - Never errors before init or when the key's entry was skipped.
  - **`TabSwitch.IsPaused(key)`**: true when any source pauses the key (read only).
  - **Gate**: `IsActive(rec)` becomes focused **and** `IsWindowEnabled` **and** not
    `IsPaused(rec.entry.key)`. `Refresh` also returns early for a paused window (no icon
    show, no target update). Focus keeps being tracked while paused, so unpausing a focused
    window binds it and shows its icons straight away, as spec 005 does for re-enabling.
    `UpdateTargets` and the poll already only act on `boundRec`, which can't be a paused
    window; keep it that way.
  - **`TabSwitch.IsControllerFocused(key)`**: a pure read, no writes and no side effects.
    - false when there's no entry with that key or its status isn't `"done"`;
    - false unless `ns.ControllerUI.IsGamepadStyle()`;
    - for `"fcm"` entries: `ManagerFocuses(rec.window)` evaluated now (not the cached
      `rec.focused`);
    - for `"methods"` entries: `rec.focused`.
    - It ignores the window's enabled setting and pauses. The buy confirmation depends on
      focus only, not on the bumper settings (spec "Settings page": it isn't tied to the
      bumper master).
  - Update the header comment: pauses are a third gate (alongside focus and settings) and go
    through `Apply` only. Combat rules unchanged.
- Acceptance:
  - AC6 (unit, the TabSwitch part): with the AH focused and bound,
    `SetPaused("AuctionHouse", "X", true)` clears TabSwitch's `PADLSHOULDER` /
    `PADRSHOULDER` overrides and hides the AH icons; `wow.PressBumper` does nothing;
    `SetPaused(…, false)` while still focused rebinds and shows the icons with no new focus
    event. Two sources: the window stays paused until both clear.
  - AC7 (unit): `SetPaused` with `wow.inCombat = true` makes no override call and no
    `wow.blocked` entry; after `PLAYER_REGEN_ENABLED` the state matches the pause.
  - AC10 (unit): pausing a key that was skipped at setup, or that has no entry, raises
    nothing; other windows keep working. A paused AH doesn't affect Communities.
  - `IsControllerFocused`: false in Mkb style, false before setup or for an unknown key,
    follows the manager for `"fcm"` live (change `GamepadMode.FrameControlsManager` without
    firing the event and the read follows), follows `FocusGamepad` / `UnfocusGamepad` for
    `"methods"`, and stays true with the window disabled in settings or paused.
  - Every existing test still passes.
  - AC12.
- Tests: tests/tab_switch_spec.lua (fake entries): the cases above, plus `SetPaused`
  argument validation and the combat deferral.
- Sensitive: yes (combat lockdown, override bindings via TabSwitch's gate)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/TabSwitch.lua (edit: SetPaused/IsPaused per-source pause gate; IsActive = focused and enabled and not paused; Refresh returns early when paused; IsControllerFocused(key) pure read — live ManagerFocuses for fcm, rec.focused for methods, false unless set up and gamepad style), tests/tab_switch_spec.lua (edit: +20 tests)
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no new protected paths in combat; IsControllerFocused read-only; pauses keyed by Couchcraft constants)
  - Tests: luacheck clean; busted 378 passing / 0 pending with the export, 361 / 17 without
  - Open nits: SetPaused runs ApplyAll even when the paused state didn't change (harmless; T4 calls only on change); SetPaused doesn't run EvaluateManagerEntries first like SettingsChanged does (could briefly bind the AH if the dialog's OnHide arrives before the AH's own OnHide; out of combat, harmless)
  - Unverified: none beyond spec 004's FrameControlsManager item (if AuctionHouseFrame isn't the active focused frame while the dialog is open, IsControllerFocused("AuctionHouse") is false)

## T3: Stub the Auction House Buy dialog and generic key presses for tests
- Depends on: none (parallel with T1 and T2: no shared files)
- Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
- Do (write the fakes from the state table above; don't paste Blizzard code):
  - `Button:SetEnabled(enabled)`: `Enable()` / `Disable()`.
  - **`M.PressKey(key)`**: like `PressBumper`'s override path for any key (`"PAD1"`,
    `"PAD2"`, …): finds the override (priority first), runs a down click then an up click
    on `_G[buttonName]` (PreClick, OnClick, PostClick), and returns whether a button handled
    it. `PressBumper` keeps its current behavior (it may call `PressKey` for the override
    path).
  - **`M.MakeAuctionHouse()`**: a fake `AuctionHouseFrame` (global name, child of `UIParent`)
    with:
    - three `Button` tabs in `.Tabs` (Buy, Sell, Auctions) whose `OnClick` calls
      `SetDisplayMode`, like `MakeAuctionHouse` in tests/tab_switch_windows_spec.lua;
    - `SetDisplayMode(mode)`: when the mode changes, sets `selectedTab` and **hides
      `BuyDialog`**, as Blizzard's does; `OnShow` sets the Buy mode;
    - `.BuyDialog = M.MakeBuyDialog(frame)`.

    tests/tab_switch_windows_spec.lua may keep its own helper. Don't change it in this task.
  - **`M.MakeBuyDialog(parent)`**: an unnamed `Frame`, child of `parent`, starts hidden,
    with:
    - `BuyNowButton`, `CancelButton`, `OkayButton`: `Button` children, start hidden.
      `OnClick` calls `self:GetParent():BuyNow()` (BuyNow) or `self:GetParent():Cancel()`
      (Cancel, Okay), and records `{ button = "BuyNow" | "Cancel" | "Okay", secure = M.inSecureClick, inCombat = M.inCombat }`
      in `dialog.clicks`.
    - `SetState(name)`: name is one of `"WaitingForQuote"`, `"PriceConfirmed"`,
      `"PriceUpdated"`, `"PriceUnavailable"`, `"Purchasing"`, `"Waiting"`. Applies the shown
      and enabled states from the table above. With `dialog.notEnoughMoney = true`,
      PriceConfirmed/PriceUpdated leave Buy Now disabled. Any other value hides the dialog.
      It records `dialog.state`.
    - `BuyNow()`: `SetState("Purchasing")` and counts `dialog.purchases`. `Cancel()`:
      `Hide()`.
    - `StartPurchase()` (test helper standing in for `StartCommoditiesPurchase`):
      `SetState("WaitingForQuote")`, then `Show()`.
  - **`C_AuctionHouse` watch**: `MakeAuctionHouse` installs `_G.C_AuctionHouse` as an empty
    table whose `__index` records each accessed key in `M.auctionHouseAPIReads` and returns a
    no-op function. The fake dialog never touches it, so any read comes from Couchcraft code
    (AC8). Add `C_AuctionHouse` and `AuctionHouseFrame` to `INSTALLED`; `Reset()` clears
    `M.auctionHouseAPIReads`.
  - **Export fidelity check** (stubs_spec, keeps the fake honest): when `wow.HasBlizzardUI()`,
    read `Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseBuyDialog.lua`, `.xml` and
    `Blizzard_AuctionHouseFrame.xml`/`.lua` from `wow.BlizzardUIPath()`, and assert they contain:
    - `function AuctionHouseBuyDialogMixin:SetState(buyState)`
    - `function AuctionHouseBuyDialogMixin:Cancel()`
    - `self.BuyNowButton:SetShown(buyNowShown)`
    - `self.CancelButton:SetEnabled(buyNowEnabled)`
    - `self.OkayButton:SetShown(okayShown)`
    - `parentKey="BuyNowButton"`, `parentKey="CancelButton"`, `parentKey="OkayButton"`
    - `<OnShow method="OnShow"/>`, `<OnHide method="OnHide"/>`
    - `parentKey="BuyDialog"`, and `"BuyDialog",` in `AuctionHouseFrameDialogs`.

    `pending(wow.BLIZZARD_UI_MISSING)` when the export is missing. These are short
    identifiers for matching, not copied code.
- Acceptance:
  - Supports AC1–AC8 and AC10 testing in T4.
  - AC12: luacheck clean; busted passes with 0 pending with the export (the fidelity check
    runs and passes).
- Tests: tests/stubs_spec.lua: `SetEnabled`; `PressKey` (down then up, priority override
  wins, false when unbound); each `SetState` row of the table; `notEnoughMoney`; BuyNow/
  Cancel/Okay clicks; `StartPurchase` shows; AH `SetDisplayMode` hides the dialog; hiding the
  AH fires the dialog's `OnHide` while `IsShown()` stays true and `IsVisible()` is false;
  `C_AuctionHouse` reads recorded; `Reset` clears the new globals; the export fidelity check.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: tests/wow_stubs.lua (edit: Button:SetEnabled, wow.PressKey with registered-click filtering, wow.MakeBuyDialog, wow.MakeAuctionHouse incl. StartCommoditiesPurchase/"CommoditiesBuy" mode, recording C_AuctionHouse fake), tests/stubs_spec.lua (edit: +24 tests incl. an export fidelity check)
  - Review rounds: 3 (round 1: in the client a commodity purchase runs in "CommoditiesBuy" mode, so a Buy-tab click or AH reopen closes the dialog — the fake stayed in "Buy" and would have asserted the opposite; also PressKey delivered unregistered clicks. Round 2: the secure template was given a default AnyDown/AnyUp registration the client doesn't have, hiding a forgotten RegisterForClicks. Round 3: approved)
  - Coder model: sonnet (rounds 1–2); opus (round 3; fable unavailable)
  - Security: PASS (test-only; no Blizzard code copied; fixed file reads under the export folder)
  - Tests: verified alone against committed code: luacheck clean, busted 358 passing / 0 pending with the export
  - Open nits: unknown SetState in the client still hides the three buttons (stub just hides the dialog)
  - Carry to T4: B can't cancel while Cancel is disabled (WaitingForQuote/Purchasing/Waiting); B targets Okay in PriceUnavailable; "dialog up" must use IsVisible(); secure buttons must call RegisterForClicks("AnyDown","AnyUp") (ControllerUI does)
  - Unverified: none (test-only)

## T4: Add the Auction House buy confirmation module (A buys, B cancels)
- Depends on: T1, T2, T3
- Files: Couchcraft/AHBuyConfirm.lua (new), Couchcraft/Couchcraft.toc (edit: add
  `AHBuyConfirm.lua` after `TabSwitchWindows.lua`, before `Settings.lua`),
  tests/ah_buy_confirm_spec.lua (new), .luacheckrc (edit, only if a new global is read
  directly)
- Do:
  - **File and header** (`local addonName, ns = ...`, `ns.AHBuyConfirm`). The header states
    the rules:
    - Couchcraft never calls the dialog's methods (`BuyNow`, `Cancel`, `SetState`, …),
      `C_AuctionHouse`, or `Click` on a Blizzard frame. Purchases happen only through
      Blizzard's secure click on Blizzard's own button.
    - Blizzard frames are only read and post-hooked (`HookScript`, `hooksecurefunc`). Nothing
      is assigned on them; the only Couchcraft frames under the dialog are the two prompts.
    - Bindings and secure attributes change only out of combat.
    - Avoid writing the banned strings from the AC8 static test anywhere, comments included.
  - **Defaults** at file load: `ns.DB_DEFAULTS.ahBuyConfirm = { enabled = true }`. No
    migration, `schemaVersion` stays 1. `AHBuyConfirm.IsEnabled()` reads
    `ns.db.ahBuyConfirm.enabled ~= false` at call time (true before init or when the table is
    missing). Never cache or replace the table (T5's setting holds a reference).
  - **Setup, once** (status `nil` / `"done"` / `"skipped"`, like TabSwitch's `TrySetup`):
    from `ns.OnInitialize` when `C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI")`, and on
    `ADDON_LOADED("Blizzard_AuctionHouseUI")`. Deferred while in combat
    (`PLAYER_REGEN_ENABLED` runs it). Inside `pcall`. Check everything first and skip
    quietly (AC10) when anything is missing:
    - `SetOverrideBindingClick`, `ClearOverrideBindings`, `hooksecurefunc` are functions;
    - `_G["AuctionHouseFrame"]` (a name constant, resolved like TabSwitch's registry; no new
      `.luacheckrc` entry needed) is a table with a `BuyDialog` table;
    - the dialog has `HookScript`, `IsVisible` and a `SetState` function;
    - `BuyNowButton`, `CancelButton`, `OkayButton` are tables with `Click`, `IsShown`,
      `IsEnabled` and `GetObjectType` functions.
  - **Frames created at setup** (out of combat):
    - two secure buttons via `ns.ControllerUI.NewSecureClickButton`:
      `CouchcraftAHBuyConfirmA` and `CouchcraftAHBuyConfirmB`, with `PostClick` →
      `Evaluate()`;
    - two prompts via `ns.ControllerUI.NewKeyIcon`: `CouchcraftAHBuyConfirmAPrompt`
      (`"PAD1"`, label `"A"`) and `…BPrompt` (`"PAD2"`, label `"B"`), **parented to the
      dialog** (so they also hide with it), hidden;
    - a private, unnamed binding owner frame (separate from TabSwitch's) and a private poll
      frame.
  - **Hooks** (post-hooks only), installed after the frames are created:
    `dialog:HookScript("OnShow", …)`, `dialog:HookScript("OnHide", …)` and
    `hooksecurefunc(dialog, "SetState", …)`. Each only calls `Evaluate()`. Never call the
    original or any other dialog method.
  - **Target choice: pure, exported for tests.**
    `AHBuyConfirm.ChooseTargets(s)`, where `s = { buyNow = {shown, enabled}, cancel = {…}, okay = {…} }`
    holds plain booleans, returns `aKey, bKey`, each `"buyNow" | "cancel" | "okay" | nil`. A
    button counts only when it's shown **and** enabled.
    - A: `buyNow`, else `okay`, else nil.
    - B: `cancel`, else `okay`, else nil.
  - **`Evaluate()`**: the only function that binds.
    1. Compute `paused = status == "done" and IsEnabled() and dialog:IsVisible()`. Call
       `ns.TabSwitch.SetPaused("AuctionHouse", "AHBuyConfirm", paused)` when it changed.
       This also runs in combat, because TabSwitch only records it then. (See Q2 for whether
       the pause should also apply with the setting off.)
    2. If in combat (own `combat` flag or `InCombatLockdown()`), stop here.
    3. `active = status == "done" and IsEnabled() and dialog:IsVisible()
       and ns.TabSwitch.IsControllerFocused("AuctionHouse")`.
    4. If active:
       - read the three buttons' `IsShown()` / `IsEnabled()` and call `ChooseTargets`;
       - `ControllerUI.SetClickTarget` on A and B (the Blizzard button or nil);
       - for each prompt: show it and anchor it when its key has a target, otherwise hide it.
         The A prompt goes `RIGHT` to the target's `LEFT` (-4, 0) and the B prompt goes `LEFT`
         to the target's `RIGHT` (4, 0), so both fit beside Okay. Re-anchor only when the
         target changed, and re-read the look with `SetIconLook(prompt, true)` when shown;
       - `ClearOverrideBindings(owner)` then
         `SetOverrideBindingClick(owner, true, "PAD1", "CouchcraftAHBuyConfirmA", "LeftButton")`
         and the same for `"PAD2"` / `…B`. Re-set on each evaluate, as TabSwitch does,
         because Blizzard's gamepad binding manager can rebind the same keys. Both keys stay
         bound even when a key has no target (design decision 4);
       - start the 0.2 s poll (`OnUpdate` on the poll frame, throttled; it calls `Evaluate`).
    5. Otherwise, if bound: `ClearOverrideBindings(owner)`, set both `clickbutton`s to nil,
       hide both prompts and stop the poll. Clearing the targets means `/click` on an unbound
       button does nothing.
  - **Events**:
    - `PLAYER_REGEN_DISABLED`: set `combat = true`; if not yet locked down, unbind, clear the
      targets and hide the prompts.
    - `PLAYER_REGEN_ENABLED`: `combat = false`, run any deferred setup, then `Evaluate()`.
    - `INPUT_DEVICE_INTERFACE_TRANSITION` (wrapped in `pcall`, as in TabSwitch) → `Evaluate()`.
    - An `EventRegistry` callback for `"Gamepad.RefreshFrameFocus"` on a private owner table
      (only if `EventRegistry.RegisterCallback` exists) → `Evaluate()`.
  - **`AHBuyConfirm.SettingsChanged()`** (T5's callback calls it): in combat, do nothing
    (`PLAYER_REGEN_ENABLED` catches up). Otherwise `Evaluate()`. Never errors before init or
    setup.
  - Never reference `GamepadMode` binding groups, `SmartNavigation_MarkFrameIgnored`, or
    Blizzard's dialog methods. Read `GamepadMode` only through TabSwitch.
- Acceptance (unit tests use `wow.InstallGamepadUI()`, `wow.SetInputStyle("Gamepad")`,
  `wow.MakeAuctionHouse()`, AH focus via `wow.SetGamepadFocus(ah, true)`,
  `dialog:StartPurchase()` / `SetState`, and `wow.PressKey`):
  - AC1: after `SetState("PriceConfirmed")`, `PAD1` is bound on the module's owner, the A
    prompt is shown and anchored to `BuyNowButton`, and `wow.PressKey("PAD1")` records
    exactly one `BuyNow` click with `secure == true` (one purchase per press). Same for
    PriceUpdated.
  - AC2: `wow.PressKey("PAD2")` records a `Cancel` click inside a secure click; the dialog
    hides; the B prompt was anchored to `CancelButton`.
  - AC3: in WaitingForQuote, both keys are bound, PAD1/PAD2 record no click, and both prompts
    are hidden. After one A press (→ Purchasing), a second PAD1 records nothing. The
    `notEnoughMoney` case: A does nothing, B cancels.
  - AC4: in PriceUnavailable, both prompts sit beside `OkayButton` and either key records an
    `Okay` click and hides the dialog.
  - AC5: for each way the dialog closes (Cancel, Okay, purchase success via `Hide()`, quote
    expiry via `Hide()`, the AH hiding with the dialog open, a tab change through
    `SetDisplayMode`), the module's `PAD1` / `PAD2` overrides are gone, both `clickbutton`s
    are nil, the prompts are hidden and the poll is stopped. After the AH closes, the
    dialog's `IsShown()` is still true and nothing rebinds (the `IsVisible` rule).
  - AC6: with the AH focused and TabSwitch bound, opening the dialog removes TabSwitch's
    LB/RB overrides and hides the AH tab icons. Closing it rebinds them while the AH is still
    focused. TabSwitch's bindings and the module's `PAD1` / `PAD2` never clear each other: two
    different owners in `wow.overrideBindings`, and clearing one leaves the other's keys
    intact.
  - AC7: opening the dialog with `wow.inCombat = true` binds and shows nothing.
    `PLAYER_REGEN_DISABLED` while bound clears the module's overrides and hides the prompts.
    After `PLAYER_REGEN_ENABLED`, a still-open, focused dialog is bound again with current
    targets. `wow.blocked` is empty in every flow, and no `clickbutton` changes while in
    combat. `ADDON_LOADED("Blizzard_AuctionHouseUI")` in combat defers setup until after
    combat.
  - AC8 (static): a test reads every file in `wow.TocFiles()` and asserts none contains
    `C_AuctionHouse`, `ConfirmCommoditiesPurchase`, `StartCommoditiesPurchase`, `BuyNow(`,
    `Cancel(`, `SetItemID`, `SetDialogOverlayShown` or `:Click(`. (T2R's existing ban on
    `:Click(` and `SetDisplayMode` still applies.)
  - AC8 (unit): after full flows, `wow.auctionHouseAPIReads` is empty, every dialog button
    click has `secure == true`, and no field on the dialog or its buttons was added or
    changed apart from the `SetState` post-hook (compare key sets and function identities
    before and after setup; the original `SetState` still runs and its button states
    apply). `OnShow` / `OnHide` originals still run.
  - AC9 (module part): `ns.db.ahBuyConfirm.enabled = false` then `SettingsChanged()` while
    bound unbinds and hides at once, and also unpauses TabSwitch (see Q2). Turning it back
    on with the dialog still open and focused rebinds. A 0.4.0 DB gets
    `ahBuyConfirm = { enabled = true }` after init, and a saved `false` survives a reload.
  - AC10: each of these skips quietly (`LoadAndInit` and `ADDON_LOADED` raise nothing, no
    module frames or overrides, and AH bumper switching still works): no `BuyDialog`; a
    missing `OkayButton`; a `BuyDialog` without `SetState`; `hooksecurefunc` missing.
  - Mouse/keyboard (AC11, unit part): in `Mkb` style, opening the dialog binds nothing and
    shows no prompts. Switching to Mkb (`wow.SetInputStyle("Mkb")` then firing
    `INPUT_DEVICE_INTERFACE_TRANSITION`) while bound unbinds.
  - Focus moving away (`wow.SetGamepadFocus(otherFrame, true)`) unbinds; focus coming back
    rebinds.
  - Stale target: change the button state directly (outside `SetState`), then
    `wow.AdvanceTime(0.25)`; the target follows.
  - `ChooseTargets`: every state row from the table, plus all-hidden → nil, nil.
  - AC12.
- Tests: tests/ah_buy_confirm_spec.lua covering all of the above.
- Sensitive: yes (secure frames, combat lockdown, override bindings, hooks on Blizzard's
  purchase dialog; new SavedVariables key, no migration)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/AHBuyConfirm.lua (new), Couchcraft/Couchcraft.toc (edit: after TabSwitchWindows.lua, before Settings.lua), .luacheckrc (edit: GetBindingAction), tests/ah_buy_confirm_spec.lua (new), tests/wow_stubs.lua (edit: last-set-wins override ties, GetBindingAction stub), tests/stubs_spec.lua (edit: +3), tests/tab_switch_spec.lua (edit: one line — the expected 0.3.0-DB table gains the ahBuyConfirm default)
  - Design: once-only, pcall'd setup with full pre-checks; private binding owner + poll frame; CouchcraftAHBuyConfirmA/B via ControllerUI.NewSecureClickButton (PostClick re-evaluates); prompts parented to the dialog; post-hooks (HookScript OnShow/OnHide, hooksecurefunc SetState) only call Evaluate; pure ChooseTargets (shown AND enabled); up = setup && setting on && dialog:IsVisible(); TabSwitch.SetPaused only on change; bind out of combat iff up && IsControllerFocused("AuctionHouse"). The poll re-reads targets and re-takes PAD1/PAD2 only when GetBindingAction shows another owner took them.
  - Review rounds: 2 (round 1: the poll never re-took A/B although Blizzard's binding manager re-binds PAD1/PAD2 often (Smart Navigation etc.) — fixed with OwnsKeys() via GetBindingAction; prompts no longer hide while keys stay live in the locked edge case; ReadButtons reuses a table. Round 2: approved; reviewer confirmed from Blizzard's code that focused popups take FrameControlsManager focus first, so we unbind and never take A/B from them)
  - Coder model: opus (sensitive)
  - Security: PASS (purchases only via Blizzard's untainted button OnClick through the secure click; post-hooks can't taint the purchase path; no accidental-purchase paths; low: up to 0.2 s where Blizzard may hold A/B; lockdown edge case as in T2R)
  - Tests: luacheck clean; busted 441 passing / 0 pending with the export, 424 / 17 without; mutation checks on every guard
  - Open nits: optional test pinning that the poll never re-takes keys from a frame that has focus
  - Unverified (in game): AuctionHouseFrame stays the focused frame while the dialog is open; our priority PAD1/PAD2 beat the gamepad UI's A/B; GetBindingAction exists (`/dump GetBindingAction("PAD1", true)` with the dialog open → `CLICK CouchcraftAHBuyConfirmA:LeftButton`); a StaticPopup over the dialog gets A/B and the dialog gets them back after; moving the Smart Nav cursor doesn't steal A/B; release of a B/Okay press doesn't reach Smart Nav and close the AH; prompt placement and atlases

## T5: Add the "Auction House buy confirmation" checkbox to the Settings page
- Depends on: T4
- Files: Couchcraft/Settings.lua (edit), tests/settings_spec.lua (edit)
- Do:
  - In `Build`, after the per-window checkbox loop, register
    `RegisterBoolean(api, cat, used, "COUCHCRAFT_AHBUYCONFIRM_ENABLED", "enabled", ns.db.ahBuyConfirm, "Auction House buy confirmation")`,
    using the existing validated path: argument checks, `GetVariable()` check, boolean
    default `true`. Then
    `api.CreateCheckbox(cat, setting, "A buys and B cancels in the Auction House Buy dialog while using a controller.")`,
    and check the initializer is a table. **No** `SetParentInitializer`: it's independent of
    the bumper master (AC9).
  - `GetSavedTables` (or a sibling) also checks `ns.db.ahBuyConfirm` is a table; if not, the
    page isn't built (same rule as the tabSwitch tables). Never replace the table.
  - Callbacks: keep `OnChanged` for the bumper settings. Add `OnBuyConfirmChanged`, which
    only calls `ns.AHBuyConfirm.SettingsChanged()`. Attach it after full success, together
    with the others (callbacks are only attached once everything is registered, as today).
    `RegisterAddOnCategory` stays last.
  - Update the header comment: the new setting binds to `CouchcraftDB.ahBuyConfirm`
    (key `enabled`), and its callback only notifies the buy confirmation module.
- Acceptance:
  - AC9 (unit, with `wow.InstallSettings()`): the layout is the QoL header, then
    "Controller bumper tab switching", "Auction House", "Communities", then "Auction House
    buy confirmation" with the tooltip above. It reads true on a fresh DB and has no parent
    initializer, so it isn't greyed when the master is off (`SetValue(false)` on the master
    leaves it with no modify predicate). `SetValue(false)` writes
    `CouchcraftDB.ahBuyConfirm.enabled` (the same table) and, with the dialog open and
    focused, unbinds `PAD1` / `PAD2` at once; `SetValue(true)` rebinds. In combat it writes
    the value, makes no override call and no `wow.blocked` entry, and applies after
    `PLAYER_REGEN_ENABLED`. A saved `false` reads false after `LoadAndInit`. The variable
    name is unique and `COUCHCRAFT_`-prefixed.
  - Spec 005 tests still pass with the extra checkbox (update the expected layout and count).
  - AC11 of spec 005 still holds: a missing Settings API leaves no page and no error, and
    the buy confirmation still follows `CouchcraftDB.ahBuyConfirm`.
  - AC12.
- Tests: tests/settings_spec.lua: the cases above, with `wow.MakeAuctionHouse()` and
  `wow.InstallGamepadUI()` for the binding flows.
- Sensitive: yes (taint in Blizzard's Options window via callbacks; combat lockdown through
  the module's bindings)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/Settings.lua (edit: "Auction House buy confirmation" checkbox last in QoL; COUCHCRAFT_AHBUYCONFIRM_ENABLED → CouchcraftDB.ahBuyConfirm.enabled via the validated RegisterBoolean path; no parent initializer; OnBuyConfirmChanged → AHBuyConfirm.SettingsChanged() only), tests/settings_spec.lua (edit: +11 tests; spec 005 counts/layout updated)
  - Judgement call (accepted by review): AHBuyConfirm module missing → page registers without this checkbox; module present but saved table broken → no page
  - Review rounds: 1 (approved first pass, no nits)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; spec 005 isolation of callbacks holds)
  - Tests: luacheck clean; busted 452 passing / 0 pending with the export, 435 / 17 without
  - Open nits: none
  - Unverified (in game): checkbox under the bumper boxes, clickable with the master off; toggling with the Buy dialog open removes/restores A/B at once; combat change applies after combat; `/reload` twice → no "previously registered" error

## Gaps
None. Mapping:
- AC1 → T4 (unit), T3 (fake dialog), manual
- AC2 → T4 (unit), manual
- AC3 → T4 (unit), manual
- AC4 → T4 (unit)
- AC5 → T4 (unit), manual
- AC6 → T2 (TabSwitch gate), T4 (wiring), manual
- AC7 → T4 (unit), T2 (pause in combat), manual
- AC8 → T4 (static + unit), T3 (`C_AuctionHouse` watch)
- AC9 → T5 (checkbox), T4 (defaults, `SettingsChanged`), manual
- AC10 → T4 (unit), T2 (pausing a skipped or unknown key)
- AC11 → manual (T4 covers the Mkb unit part)
- AC12 → every task, plus the `/build-ticket` release step (no task, by instruction)

## Questions for the user
None. Answered (user decisions): (1) the B prompt is **hidden** while Cancel is disabled;
(2) the bumpers pause **only while the buy confirmation setting is on**. Spec 006 was updated
with these answers and the four findings from the export (Buy Now disabled but shown while
purchasing, Cancel disabled while waiting/purchasing, not enough gold, use `IsVisible()`).

## Unverified on Forever (for addon-tester's in-game plan)
- The FrameControlsManager keeps `AuctionHouseFrame` as the active, UI-focused frame while
  the Buy dialog is open, so `IsControllerFocused("AuctionHouse")` is true. If it isn't,
  nothing binds; check with the A/B prompts.
- Couchcraft's priority override on `PAD1` / `PAD2` beats the gamepad UI's own A/B
  bindings while the dialog is open, and clearing it gives smart navigation its A/B back
  (AC5, AC11).
- **The release half of the press**: after B cancels (or A/B press Okay), the binding is
  cleared during the down click. Check that the button's release doesn't reach smart
  navigation's B and close the AH or go back. If it does, delay the unbind until the next
  frame (or until the key is released).
- One A press makes exactly one purchase. Pressing A again while Purchasing/Waiting does
  nothing.
- `PAD1` / `PAD2` atlases render beside the buttons (Xbox/PlayStation/Switch layouts), and
  the "A"/"B" text fallback shows otherwise. On a layout with swapped face buttons, check
  which physical button `PAD1` is (the spec says `PAD1` / `PAD2`).
- The prompts sit beside the dialog buttons and aren't hidden behind them (the dialog's
  frame level is 1000).
- Quote expiry (wait about 30 s on a confirmed price), purchase success, Okay after a price
  jump, and closing the AH (walk away) with the dialog open each remove the prompts and give
  A/B back.
- AC7: get into combat with the dialog open (e.g. near the AH while flagged). There's no
  `ADDON_ACTION_BLOCKED`, and A/B come back after combat if the dialog is still open.
- AC11 taint run: `/console taintLog 1`; buy commodities with A, cancel with B, then buy a
  single item and bid via the standard popups with the controller; close the AH; open and
  close the Communities window in combat. Nothing is blamed on Couchcraft.
- The bumpers pause while the dialog is open and work again after it closes, with no new
  focus change needed.
