# ForeverPanel: hide the stance bar and macro names

First built as an addon of its own, StanceBarForever (branch
`stancebarforever`, never merged). Carl moved it into ForeverPanel on
2026-12-18: "no need for two addons".

## Why

On WoW Forever the game's stance bar cannot be hidden. No setting does it,
and the "Stance Bar" box in Edit Mode only shows the bar while editing. Carl
wants it gone, with his forms on a bar he places, sizes and fills himself
(up to 12 slots), holding macros such as his "Cat" one without the macro's
name written across the icon.

## Goals

- A switch that hides the game's stance bar.
- Switches that take the macro names off the buttons of the game's action
  bars, bar by bar, so the bar holding the forms can show icons only.

## Non-goals

- A bar of our own. The game's Action Bars 2-8 already move and size in
  Edit Mode, with 6 to 12 buttons at 50% to 200%, and empty slots stay
  invisible, so four forms look like a four-button bar.
- A separate addon (Carl, 2026-12-18).
- Changing WardrobeForever. Its weapon swap sits on the game's stance
  buttons, so it goes when they are hidden; a macro of Carl's own can do
  the same swap with `/equipslot`.
- Classic Era. ForeverPanel loads there too, but its stance bar and action
  bars are the old frames: the switches are only offered where Forever's
  `StanceBar` and `MainActionBar.actionButtons` exist.

## Anti-goals

- Anything that makes the bars misbehave in combat, as showing and hiding
  Blizzard bars from code did (WoWUIBugs #888, the main bar vanishing).
- Writing Edit Mode's layout or calling its wrappers, directly or through a
  Blizzard script our code sets off.

## Approaches

| Approach | Trade-off |
|---|---|
| **A. Hide switch, plus macro names off a game bar** (picked) | Small; nothing of ours to click in a fight. Uses up one of the game's bars |
| B. A bar of our own, its buttons using a switched-off game bar's slots | Free drag and size slider, the game still does cooldowns and glow. Medium, still uses up a game bar |
| C. A bar of our own remembering its own buttons | No game bar used; every button behaviour is our code, dropping onto it only out of combat. Biggest |

Carl picked A (2026-12-18).

## Design

- **On ForeverPanel's settings page**, declared through
  `ns.RegisterSetting` like every other option:
  - **Hide the stance bar**, a checkbox in the "extras" group with the other
    tweaks to Blizzard's UI (left column).
  - **Hide macro names on:** a new `heading` setting type (a label alone)
    in a group of its own in the right column, under the action bars'
    layout switch, with a checkbox for each of Action Bar 1 to 8 hanging
    under it (my call: bar by bar, so other bars keep their macro names).
- **Saved per character** in a new `ForeverPanelCharDB`
  (`SavedVariablesPerCharacter`, `ns.charDb`, defaults through
  `ns.AddCharDefaults`), read and written through the settings' `get` and
  `set`, so a warrior alt keeps its stance bar (my call). The rest of
  ForeverPanel stays account-wide.
- **Hiding the stance bar:** out of combat, `StanceBar` is parented to a
  hidden frame of ours. When the game shows the bar again on a form change,
  it shows inside something hidden, and nothing appears. A change made
  during a fight waits for it to end (`PLAYER_REGEN_ENABLED`), and is only
  waited for when there is one to make.
- **Turning it off:** the bar is never put back on screen from our code
  while the game is showing it. Its OnShow runs `StanceBarMixin:Update`,
  whose `UpdateGridLayout` lays out the whole bottom stack through Edit
  Mode's wrappers, which from addon code taints them for the session
  (found in the final review, 2026-12-18). So it stays under our frame
  until the next `/reload`, when the game parents it itself, and the player
  is told so. If the game has the bar hidden at that moment, it goes back
  under `UIParent` at once, with no OnShow.
- **Macro names:** each chosen bar's buttons have their `Name` font string
  set to alpha 0. The game only ever sets that string's text, so the alpha
  stays; unticking sets it back to 1, on bars we hid only. Font strings are
  not protected, so this works at once, in combat too.

## To confirm in the game

Marked unconfirmed in ForeverPanel's README until Carl has seen them:

- The stance bar stays hidden through form changes, a fight, a reload and
  opening Edit Mode.
- The main bar and the other bars still work in combat with it hidden.
- Stance key bindings still work with it hidden.
- The bottom stack keeps the stance bar's room when it was in its default
  place (the game stacks by `IsShown`, not `IsVisible`).
- A macro's name stays hidden after dragging a new macro onto the button
  and after a reload.

## Left to the builder

- The page's wording, the README and the tests.
- No Wago upload, and no version bump, until Carl asks for a release.
