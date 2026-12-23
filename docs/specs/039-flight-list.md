# 039: Flight list beside the flight map

Status: Built
Client: WoW Forever, Interface 16001
Version bump: minor (0.11.0 → 0.12.0) (user decision, 2026-12-23)
Major UI change: yes (a new panel with its own focus look and D-pad behavior beside a Blizzard window)

## Goal
With a controller, the player picks a flight from a list with Up and Down, instead of steering between points on the map.

## User stories
- As a controller player, I open the flight map and go down a list of zones and flight points until I reach the one I want.
- As a controller player, I see each choice on the map, with its route and price, before I press A.
- As a mouse player, my flight map doesn't change.

## Behavior
1. When the flight map opens with a controller in use, a panel beside it lists every flight point the player can fly to from
   here, plus the one they're at. Points that can't be reached aren't listed.
2. Flight points are grouped under zone headings. Zones are A to Z, and so are the points in each zone. A row shows the
   flight point's name and its price (user decision, 2026-12-23). The current flight point says "You are here" instead of a price.
3. There are two areas, **List** and **Map**. It opens in the List with the current flight point selected, so the player starts
   from where they are and an extra press of A can't buy a flight (user's idea, 2026-12-23). Without a current point, the first
   row is selected. In the List, Up and Down move one row, skipping headings, and repeat when held. The list stops at each end,
   and scrolls to keep the selected row in view. Left and Right do nothing.
4. In the List, the selected row lights up with Sofabound's arrow beside it. At the same time Blizzard's own cursor goes to that point on
   the map, so Blizzard shows its arrow, the route, and the tooltip with the price (both arrows: user decision, 2026-12-23).
5. **A** takes the flight. It presses Blizzard's own flight point, which the cursor is already on. **B** closes the map, as
   today. Sofabound binds neither.
6. **LB** goes to the Map and **RB** goes to the List (user's idea, also the ui-designer's choice, 2026-12-23: Blizzard's
   combined bags use LB/RB to move between bags). Neither wraps. In the Map, all four D-pad directions are Blizzard's own, and
   the list's selection follows. If the cursor lands on something that isn't in the list, such as the close X, no row is
   selected. RB then goes back to the last selected row and puts the cursor on it.
7. The panel closes with the map. Sofabound holds keys only while the map has controller focus: LB and RB in both areas, and the
   four D-pad directions only in the List. With LT/RT on another window the panel stays shown without its glow, arrow and
   prompts, gives every key back, and keeps its area for when focus returns.
8. In combat the panel is hidden and its keys are let go, so the map works as it does without Sofabound. If the map is still
   open after combat, the panel comes back in the area it was in.
9. Controller only (user decision, 2026-12-23): with Gamepad UI off there is no panel.
10. A setting, **Flight List**, turns it off. It's on by default and applies at once.
11. Changing area, or taking or giving back the D-pad for any other reason out of combat, waits until no D-pad direction is held.
    Otherwise Blizzard never sees the release and its cursor keeps moving. When combat starts, the keys are let go at once.
    While a direction is held in the Map, Blizzard's cursor keeps stepping and the list follows, then RB's switch happens.
    In the same way, LB and RB are taken only once neither is held, or targeting mode sticks (user decision, 2026-12-23, F1).

## Design
From the ui-designer (2026-12-23). A narrow panel beside Blizzard's flight map, with Blizzard's metal frame and the rows, arrow
and scroll bar of Sofabound's Settings category list. Measurements are UI units from the panel's top left: x right, y down.
Atlas and export sources are Blizzard's own flight map, Options list and `DefaultPanelTemplate` files.

### Placement
- The panel's TOPLEFT is at `TaxiFrame`'s TOPRIGHT, (8, 0). It's at most 608 tall, the map's height.
- Strata HIGH at frame level 2000 while the map has controller focus, else MEDIUM, the map's own, at its own level (F2).
- Always on the right. `SetClampedToScreen(true)`: with too little room it slides left over the map's right edge.
- Its parent is `UIParent`, never the map: Blizzard's cursor searches the map's children and would stop on our scroll bar. It
  isn't in `UIPanelWindows` or `UISpecialFrames`. It can't be moved.
- On narrow screens, or with right action bars, it can overlap open bags. Nothing moves to make room.
- The focused window is on top: the panel comes to the front when the map gets controller focus. Another window, such as the
  character window, may cover it while that window has focus (user decision, 2026-12-23, F2). It needs both HIGH and the raised
  level: parts of the character window are HIGH too.
- Even while the map has focus, these stay in front of the panel: the map's tooltip, Blizzard's red error text and pop-ups, and
  Sofabound's Settings window and ring editor. They're DIALOG or above. The user confirmed this for our own windows and pop-ups (2026-12-23).
- Accepted risk (user, 2026-12-23): while the map has focus, the panel may cover part of a raid warning, boss emote or event toast at the
  top centre of the screen. They're HIGH too. This is read from Blizzard's code, not seen in game.
- Blizzard's tooltip can cover some rows for points near the map's right edge. It's never moved.

### Layout
| Region | x | y | w | h |
|---|---|---|---|---|
| Panel | 0 | 0 | 280 | 40 + the list's height |
| Title "Flight List" (template's place) | 30 | 1 | 226 | 20 |
| Inset | 8 | 26 | 266 | panel height - 32 |
| List (`ScrollList.New`), bar included | 32 | 30 | 236 | its rows x 22, at least 88, at most the tallest panel - 40 |
| Row or heading *n*, before scrolling | 32 | 30 + (n-1) x 22 | 223 | 20 |

| In a row | From the row's left edge |
|---|---|
| Zone heading | text at 4 |
| Flight point's name | text at 14, one line, ending 8 before the price; cut with an ellipsis if too long |
| Price, or "You are here" | right-aligned, 6 from the row's right edge |
| Focus arrow | its art's right edge at 7, as the Settings category list |

- Scrolling shows the whole selected row, and its zone heading too if that's the slot above.
- The scroll bar shows only when the list overflows. The right stick isn't used (`ScrollList.AttachStick` stops walking).

### Art
| Part | Atlas, template or font | Fallback |
|---|---|---|
| Panel | `DefaultPanelTemplate` through `WindowParts.NewFromTemplate` (no portrait, no close button) | plain frame with `RingEditorArt.DecorateDialog` and `DIALOG_BACKGROUND_DARK`; title in `GameFontNormal`, centred, y 8 |
| Inset | `WindowParts.NewInset` | its own |
| Focus glow, List area only | `RingEditorArt.NewFocusGlow`: `gamepad-uiframemetal-focus`, scale 0.5, offsets -10, 14, 14, -14, level 505 | no glow |
| Selected row's bar | `Options_List_Active`, stretched to the row | white at 0.12 |
| Focus arrow | `ChoiceBox.NewPointer(panel, "RIGHT")`, level from `WindowParts.ArrowLevel(panel, true)` | its own |
| Scroll bar | `ScrollList` | its own |
| Zone heading | `GameFontNormal` (gold) | none needed |
| Flight point's name | `GameFontHighlight` (white), left | none needed |
| Price | `GameFontHighlight`, right: `MoneyFormatterUtil.FormatMoney(cost, GameTooltipMoneyFormat)` | `GetMoneyString(cost)`, then no price |

### Wording
| Where | Text |
|---|---|
| Panel title, setting | Flight List |
| Current flight point, in place of a price | `TAXINODEYOUAREHERE`, else "You are here", in `GREEN_FONT_COLOR` like its green point on the map |
| Heading for names with no zone | `OTHER`, else "Other" |
| Setting's description | While using a controller, show a list of flights beside the flight map. Press LB or RB to move between the map and the list. |

### Areas and prompts
| Input | List | Map |
|---|---|---|
| Up / Down | Previous / next flight point | Blizzard's |
| Left / Right | Nothing | Blizzard's |
| LB | To the Map | Nothing |
| RB | Nothing | To the List |
| A, B, LT / RT, sticks | Blizzard's | Blizzard's |

One `ControllerUI.NewFooter`, a child of our panel, in the shared `KEY_ORDER`:

| Area | Prompts | Position |
|---|---|---|
| List | A Select · LB Flight Map · B Close | its TOP at the panel's BOTTOM, (0, -4) |
| Map | A Select · RB Flight List · B Close | its TOPLEFT at `TaxiFrame`'s BOTTOMLEFT, (0, -8) |

- Text: `ACTION_LABEL_SELECT`, `FLIGHT_MAP`, `FRAME_ACTION_CLOSE`, with the English above as fallbacks.
- Pressing A on the current flight point shows Blizzard's own red "You are already there!".
- A is dimmed on the current flight point, on a point that can't be reached, and with no selection.
- D-pad Left/Right isn't used to change area, unlike Blizzard's quest log: this map needs all four directions to move.

### States
| State | Panel | Row's bar | Our arrow | Glow | Prompts | Keys held |
|---|---|---|---|---|---|---|
| List | shown | shown | shown | shown | under the panel | LB, RB, D-pad |
| List, selected row scrolled out with the mouse wheel | shown | out of view | none | shown | under the panel | LB, RB, D-pad; the next Up or Down scrolls back |
| Map, on a listed point | shown | shown | none | none | under the map | LB, RB |
| Map, on something not listed | shown | none | none | none | under the map | LB, RB |
| Focus on another window or pop-up | shown | stays | none | none | none | none |
| Combat, no flights to list, setting off, or Gamepad UI off | hidden | | | | none | none |

- Blizzard's yellow arrow is on the map point in both areas: A needs it there.
- No sounds of our own.
- The panel takes mouse clicks so they don't reach what's behind it, but its rows don't react.

### Setting
Settings window, Windows page, row 7, after Right Stick Scrolling's children (y 332 to 358; the inset ends at 416). A normal label,
not an indented child: Flight List, checkbox, on, `flightList.enabled`.

## Data & SavedVariables
`SofaboundDB.flightList.enabled`, default `true`, merged into existing saves like other defaults. The list isn't saved: it's
read each time the map opens.

## Events / APIs involved
- `TAXIMAP_OPENED(system)`, `TAXIMAP_CLOSED`, `PLAYER_REGEN_DISABLED` / `_ENABLED`.
- Flight masters open `TaxiFrame` (buttons `TaxiButton1..n`; P1). Blizzard's other map, `FlightMapFrame`, isn't supported: no
  panel beside it.
- `NumTaxiNodes`, `TaxiNodeGetType` (`"REACHABLE"`, `"CURRENT"`), `TaxiNodeName`, `GetNumRoutes`, `TaxiNodeCost`. Call
  `GetNumRoutes(n)` before `TaxiNodeCost(n)`: without it, flights with 2 or more hops read 0 (P8).
- `SmartNavigation:SetTargetButtonForFrame(<map>, <flight point>)`, then `(<map>, nil)`: moves Blizzard's cursor, which runs
  the point's own mouse-over code. `SecureHelper`-wrapped, and already used at the Auction House (specs 028, 029, 034).
- `SmartNavigation:GetCurrentButton()`, read only, to follow the cursor in the Map.
- `SetOverrideBindingClick` on `PADLSHOULDER`, `PADRSHOULDER` and the four `PADD*` keys to plain Sofabound buttons, and
  `IsKeyDown` to check for a held direction.

## Combat & taint considerations
- Sofabound never calls `TakeTaxiNode`, never clicks a flight point, and never writes to or scrolls Blizzard's flight map.
- The cursor call is made only out of combat with the Combat restriction off, under the Auction House shortcuts' rules. Each
  call is added to the smart-navigation whitelist in `tests/static_spec.lua`, for this feature's file only.
- Keys are set and cleared out of combat only. `PLAYER_REGEN_DISABLED` still allows clearing them.
- The panel doesn't join LT/RT focus: the cursor call selects a point only while the flight map has focus.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| P1: which flight map opens, and what the names, types and prices look like | The export has both, and names decide the zone grouping | Open the map with the probe. Pass: it names one map, and names read "Point, Zone" | passed (2026-12-23): `TaxiFrame`; all 9 names read "Point, Zone". 4 of the 9 prices read 0: see P8 |
| P2: Up/Down bound to our buttons move Blizzard's cursor from point to point, with its route and tooltip | The cursor call is proven only at the Auction House, on ordinary buttons | Press Up/Down. Pass: arrow, route and price follow each press, with no error | passed (2026-12-23): cursor, route and tooltip followed every press while the map had focus |
| P3: A then takes the flight, with nothing blocked afterwards | The cursor was put there by addon code | Press A, fly, land, cast, use a mailbox. Pass: no failed-action message or popup | passed (2026-12-23): flew, landed and used a mailbox with no issues reported |
| P4: Left/Right still move on the map, and the current point can be read | Reading `GetCurrentButton()` here is new | Press Left/Right. Pass: the probe prints the point it lands on, and Up/Down still work | passed (2026-12-23): the highlighted row stayed in step with the map |
| P6: the first row can be selected as the map opens, with no key press | Blizzard's cursor may not be ready yet | Open the map. Pass: the cursor goes to the first listed flight | passed (2026-12-23) with the first flight, on all 5 openings. Starting on the current point: P9 |
| P7: a `DefaultPanelTemplate` panel beside the map, with Blizzard's price text and `OTHER` | Sofabound hasn't used this template or formatter, or anchored a window to a Blizzard one | The probe draws it. Pass: metal frame, title, coin icons, the map's X clear, and "Other" printed | passed (2026-12-23, screenshot): frame, title, coin icons, close X clear; `OTHER` is "Other" |
| P5: combat starting with the map open | The cursor call is refused in combat | Get attacked with the map open, once with Down held. Pass: no message, the D-pad works Blizzard's way, and nothing keeps moving | risk accepted by the user (2026-12-23): flight masters are in protected areas, so combat there is hard to test. They'll report it if it goes wrong |
| P8: the right price for every flight as the map opens | `TaxiNodeCost` read 0 for Rog'mar while Blizzard's tooltip showed 15s 21c. Blizzard calls `GetNumRoutes` first | Read each price after `GetNumRoutes`. Pass: every row matches its tooltip | passed (2026-12-23): after `GetNumRoutes`, all 9 reachable flights had a price, unchanged when their tooltip was open. Before it, flights with 2 or more hops read 0 |
| P9: starting on the current flight point | The cursor was only sent to reachable points, and A there isn't known | Open the map, then press A at once. Pass: the cursor is on the current point, and A flies nowhere and gives no blocked-action message | passed (2026-12-23): the cursor was on the current point at once, and A gave only Blizzard's red "You are already there!" |
| P10: LB/RB switch areas, and targeting works afterwards | They're normally the targeting modifiers, and were never overridden with this map open | Switch five times, close the map, then target and use an ability with LB and RB. Pass: one switch per press, no stuck modifier, no message | passed (2026-12-23): one switch per press, extra presses did nothing, and the user reported no targeting trouble |
| P11: handing the D-pad over cleanly | Blizzard repeats a direction until it sees the release | Hold Down in the Map and press RB; hold Down in the List and press LB. Pass: the area changes on letting go, and nothing keeps moving | passed (2026-12-23): the area changed on letting go, both ways, and nothing kept moving. While held in the Map, Blizzard kept stepping and the list followed; the user saw no real problem with it |
| P12: the glow and prompt texts | One atlas and two strings are only read in the export | The probe prints them. Pass: no `nil` | passed (2026-12-23): glow 392x265; "Select", "Flight Map", "Close" |

## Addon communication
None.

## Edge cases
- No reachable flight points: no panel.
- A name with no ", " (other languages, unusual points): the whole name is the row, under a last heading "Other". If no name
  has a zone, there are no headings and the list is plain A to Z.
- The map is redrawn or its points change while it's open: the list is read again and keeps the selected point if it's still
  there.
- Two points with the same name stay separate rows: rows go by the map's own index.
- A price that reads 0 is left blank.
- `SmartNavigation` or the cursor call is missing: no panel, and no keys are bound.
- Another Sofabound window or a Blizzard pop-up takes the controller: same as losing focus (Behavior 7).

## Out of scope
- Mouse support for the list.
- Favorites, recent flights, search, flight times, and undiscovered flight points.
- Changing Blizzard's map, its tooltip or its D-pad movement.
- The world map, and boats and zeppelins.

## Acceptance criteria
- [ ] AC1: With a controller, opening the flight map shows the panel with exactly the reachable flight points, each with the
  price Blizzard's tooltip shows, and the current one marked "You are here". The current one is selected.
- [ ] AC2: Zones and the points in them are A to Z. Names without a zone follow the edge case above.
- [ ] AC3: In the List, Up/Down move one point, skip headings, repeat when held, stop at the ends and keep the selected row in
  view. Left/Right do nothing.
- [ ] AC4: Each move puts Blizzard's cursor on that flight point, and Blizzard shows its route and tooltip.
- [ ] AC5: A takes the selected flight and B closes the map. Sofabound binds neither, and its code never calls `TakeTaxiNode`.
- [ ] AC6: LB goes to the Map and RB to the List, without wrapping. In the Map no D-pad key is bound, and the list selects the
  point the cursor is on, or no row if it isn't listed. RB then goes back to the last selected row.
- [ ] AC7: Keys are bound only while the panel is shown and the map has controller focus: LB/RB in both areas, the D-pad only in
  the List.
- [ ] AC8: In combat the panel is hidden, its keys are free and no cursor call is made. It comes back after combat if the map is
  still open. Checked by unit tests only: no in-game combat step (P5).
- [ ] AC9: With Gamepad UI off, the setting off, or no reachable points, there's no panel and nothing is bound.
- [ ] AC10: The Flight List setting is on by default, works at once, and is reset by Defaults.
- [ ] AC11: After a flight, casting and using a mailbox bring no failed-action message, popup or Lua error.
- [ ] AC12: The panel matches the Design section.
- [ ] AC13: It opens in the List. The glow, arrow, bar and prompts match the States table in each area.
- [ ] AC14: Out of combat, the D-pad is never taken or given back while a direction is held, and LB and RB are never taken while
  either is held.
- [ ] AC15: While the map has controller focus, the panel is in front of any Blizzard window below strata DIALOG that overlaps
  it, such as the character window or spellbook. It stays behind the map's tooltip, the red error text, pop-ups, and Sofabound's Settings window and ring editor.

## Open questions
None.
