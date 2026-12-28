# ClickHeal (World of Warcraft AddOn)

A row of spell buttons beside every member of your party, so healing,
dispelling or buffing someone is one click on a button that already knows who
it is for.

Blizzard's party frames make you target first and cast second. ClickHeal
removes the targeting step.

By default the buttons hang off Blizzard's own unit frames, so a row of icons
sits beside the person it casts on:

```
 (O) Skyler Aldira   [Reju][ MW ]
     122/122
     194/194

 (O) Iuna Tic        [Reju][ MW ]
     73/73
     90/90
```

If your UI has no party frames to hang from — raid-style party frames replace
them, and so do most unit-frame addons — ClickHeal falls back to a bar of its
own, which draws the unit frames itself, in the look of the game's own party
frames: portrait, name, health and mana with their numbers, and rage or energy
for a warrior or rogue. Click a frame to target that person. Hold Ctrl and drag
the bar anywhere; a pale backdrop shows
where to grab it while you hold Ctrl over it:

```
 Skyler    ████████░░   [Reju][ MW ]
 Borgir    ████░░░░░░   [Reju][ MW ]
 Nimue     ██████░░░░   [Reju][ MW ]
```

You can also choose the bar outright — see Settings. (Sketched as text because
this is a text file; in game each box shows the spell's own icon.)

A slot holds any spell you can cast on a friendly unit, so a dispel is not a
special case: Remove Curse, Cleanse and Abolish Poison go in a slot exactly
like Regrowth does. So do buffs — Thorns, Mark of the Wild. Every row shows
the same slots, so slot 3 is the same spell whether it is on your own row or
party member 2's — only who it is cast on changes. There are three exceptions,
and in all of them the buttons after the missing one close up:

- A resurrection (Rebirth, Revive, Resurrection, Redemption, Ancestral
  Spirit) cannot target you, so it is left off your own row.
- Innervate only gives mana back, so it is left off the row of a warrior or a
  rogue.
- A spell that only ever goes on you, like a mage's Frost Armor, Ice Armor
  and Mage Armor, is on your own row only. On a party member's row it would
  still land on you. Your own row shows its timer, so you can see when to
  cast it again. With **Show my own icons** off it shows nowhere, and picking
  one says so.

A whole row fades when the person is offline, because every spell on it is
useless at once. When they are dead, everything fades but the resurrection,
the one spell that still does something. Being out of range is judged per
icon instead, since a
40-yard heal and a melee-range debuff do not share a reach — the icons that
cannot land go dark while the rest stay lit. Someone the game cannot see at
all, outside the instance you are in or in another zone, has every icon
dark.

An icon you cannot pay for goes grey and dark, and clicking it does nothing,
the way the action bars' own buttons dim when you are out of mana. It is judged
per spell and by the rank that button casts, so a Mark of the Wild on a
low-level party member, a cheaper rank, stays lit while the top rank on
someone else's row is grey. Only mana counts: a spell that is unusable for any
other reason, a cooldown for one, stays lit. The game's buttons cannot be
disabled in combat, which is when mana runs out, so the click is stopped by a
plain frame of ClickHeal's own laid over the icon. It still takes a spell you
drop or click onto it, so an empty-mana slot can be reassigned.

Hovering a button shows the game's own tooltip for its spell -- rank, mana cost,
range, cast time and what it does -- dimmed or not, in combat too. It is the
rank that button casts, so a lower rank on a low-level party member shows the
lower cost. It sits where the game puts the tooltips of its own buttons, the
corner of the screen by default, so it does not cover the rest of the row. On
a client that will not show a spell by its ID it shows the spell's name. The
**Show spell tooltips** setting turns it off.

Both depend on the client being willing to answer, and some are not: range in
particular comes back on some clients as a value an addon is not allowed to
read. ClickHeal does not guess. Where it cannot tell, it leaves the icon lit,
because being told a spell is out of reach when it is not costs you a cast you
had.

Swiftmend goes dark on anyone with no Rejuvenation or Regrowth on them, since
there is nothing there for it to consume, and lights up the moment one lands.
Another druid's counts as well as yours, as it did in the original game; that
is not yet confirmed on WoW Forever. Like range, it only darkens the icon: the
button still clicks. WoW Forever does not let addons read buffs in combat, so
there the game itself lights the icon, through the same frames that draw the
timers.

A buff goes grey and dark on anyone already carrying a stronger rank of it,
as an icon you cannot pay for does: your Mark of the Wild rank 6 over a
druid of 60's rank 7 only gets "A more powerful spell is already active".
A row casting a lower rank, for someone too low for your top one, greys for
every rank above that one. The group version counts as the same buff: a Gift
of the Wild at least as strong as your Mark greys it. The stronger buff's time
shows on the greyed icon, in green, and never under it: a number under an icon
is a buff you can renew. Prayer of Fortitude, Arcane Brilliance, the greater blessings and
the rest work the same way. It goes for buffs a person carries once,
whoever cast them -- Mark of the Wild, Thorns, Fortitude, Arcane Intellect,
the blessings and their like -- and never for a heal over time, since
another druid's Rejuvenation runs beside yours. The game does the watching,
through the same frames, so it greys in combat too. The button still clicks,
since the game lets no addon block a click by what buffs someone has: clicking
it in Cat Form takes you out of the form, and then the cast is refused. A client without those frames greys nothing.

Under each icon is how long your own copy of that spell has left on that
person — 7 s of Rejuvenation ticking down on one party member, 38 m of Mark of
the Wild on another. Blank means nobody has it on them, which is the signal to
click. On WoW Forever the game writes these numbers itself, through its own
aura container: in combat it lets no addon read anyone's buffs, and the
game's own numbers are the ones that keep counting mid-fight. On a client
without that container, ClickHeal works them out itself, on the same terms
as range above.

A buff somebody else cast counts, and is greyed. Re-casting over a Mark of the
Wild that is already running buys nothing, so a blank there would be asking
for a wasted global cooldown — but two druids' Rejuvenations run on the same
target independently, so a white 7s that turned out to be another druid's
would be a heal you thought you had. Grey says "it is covered, and not by
you".

Every rank counts, the ones you have not learned too: a druid of 60's Mark
of the Wild has its number on your row at 52. ClickHeal carries the spell
IDs of every rank of the buffs it offers, which are vanilla's, and uses one
only once the game names it as that spell, so an ID Forever changed is left
out rather than matching the wrong buff. `/ch auras` lists the ranks the
game has confirmed for each button.

A buff can be on someone twice: two druids' Rejuvenations, or two of your
own. Each copy runs out on its own, so each gets a number: the first under
the icon, where a single one always is, and the second above it, in green so
the two are not read as one. Yours come first, and somebody else's is dimmed
in either place, so your Rejuvenation and another druid's read white under
the icon and dark green above it. When the copy under the icon runs out, the
one above moves down into its place and turns white. A stronger rank than the
one you cast is numbered on its greyed icon instead.

On your own row every number is white, because this client will not say who
cast the buffs on your own unit: asked which of them you cast, it answers
none, including the Mark of the Wild you cast on yourself a moment earlier.
Silence is read as yours there rather than as somebody else's, which would
grey the whole row. `/ch auras` prints what the client is actually saying.

Buttons show the cooldown sweep, the same one the action bars draw — including
the global cooldown, so a click gives you the feedback you expect.

Each row casts the rank its person can take. The game refuses a rank
learned more than ten levels above the target, so your top Mark of the Wild
fails on a party member of level 8. Their row casts the highest rank you
know that they can take instead, and moves up as they level. Someone who
can take your top rank gets it, as before. It goes for every spell on the
bar, heals included: a lower Healing Touch is plenty for a low-level
player's health, and cheaper. Like every change to a button, a new rank
waits for the fight to end.

A cure blinks while there is something for it to remove. When a party member
carries a curse, the Remove Curse button on their row flashes, framed in the
curse's purple, until the curse is gone; the same goes for poison, disease
and magic with Cure Poison, Abolish Poison, Cure Disease, Abolish Disease,
Dispel Magic, Purify, Cleanse and Remove Lesser Curse. The frame takes the
colour of the debuff actually there, so a Cleanse button framed green is
being asked for a poison. The game does the watching, through the same aura
container that draws the timers, so it blinks in combat too. A client
without that container blinks nothing.

## Icons, and assigning spells

A button shows the spell's real in-game icon. A slot holding a spell you have
not learned yet shows no button at all, and the icons either side close up
around the gap — so the Remove Curse you set up for level 24 simply appears,
in its slot, the moment you learn it.

That only applies to spells the client will not draw an icon for because you
cannot cast them. A spell you *can* cast but whose icon cannot be looked up
keeps its button and shows a question mark, so a client with a missing lookup
costs you a picture rather than the button.

There are three ways to put a spell in a slot, and they store the same thing:

- **Drag it there.** Pick up a spell from your spellbook and drop it on any
  button. The slot it lands in takes that spell, on every row. Out of
  combat the button's icon updates right away. Mid-fight it does not: the
  spell is saved, but the button — icon, cast target, everything about it —
  is left exactly as it was until the fight ends (see "What it cannot do,
  and why" below). A healer who drags a replacement heal onto a button
  mid-fight will see nothing happen, and that is expected, not a dropped
  click.
- **Click it there.** Click a spell in your spellbook to pick it up instead
  of dragging it, then click a button — no click-and-hold needed. Out of
  combat this assigns the spell exactly as a drag does. Mid-fight it does
  not, and not merely by being held: the game will not let ClickHeal
  intercept that click at all, so it falls through to an ordinary click
  instead — the button casts whatever spell it already had, on that party
  member, and the spell you picked up is left sitting on your cursor for
  you to place once the fight is over.
- **Pick it.** Open `/ch settings` and press **Pick** beside a slot. The list
  offers every spell you know that can be cast on a friendly target, so
  passives, attacks and professions stay out of it — as does any spell
  another slot already holds, since two buttons casting the same thing is one
  button wasted, and the list is your class's own -- heals, blessings, buffs
  and dispels, not the racials and professions that share a spellbook with
  them. Its first entry empties the slot. Click the panel behind it to
  close the list without choosing. The same out-of-combat/mid-fight split as
  dragging applies here too.

  There is no longer anywhere to type a spell's name, which costs the one
  thing typing could do that picking cannot: setting up a spell you have not
  learned yet. A seeded slot can still hold one, and the panel goes on
  showing it — the picker simply will not offer it until you learn it.

  **Drag a row** to reorder the slots. The row you are holding follows the
  cursor and the others part to leave a gap where it will land, so you can
  see the order you are about to get before you let go. The rows in between
  slide along, which means dropping row 5 on row 1 puts it first rather than
  swapping the two.

Dropping something that is not a spell — an item, a macro — onto a button
does nothing: the button is unchanged and whatever you were carrying stays
exactly where it was, on your cursor.

Clicking a button while carrying one of those is different, not nothing:
ClickHeal has no way to tell that click apart from an ordinary one, so the
button casts normally, on whoever its row is for, while the item or macro is
left sitting on your cursor, unplaced, for you to deal with afterward.

A spell you have not learned yet is kept, not rejected — setting up the Remove
Curse you get at level 24 is sensible, not a typo. ClickHeal says so once and
keeps it.

## What it cannot do, and why

**Addon code cannot cast a spell in this game.** Casting on a unit is
protected: the only route is one of Blizzard's secure buttons carrying "cast
*this* on *that unit*", which **you** click. ClickHeal sets those attributes;
the game does the rest.

Three consequences you will notice:

- **Changes take effect out of combat.** Editing a spell — by typing or by
  dragging — changing the number of buttons, or moving your own row to the
  bottom is held until the fight ends. The game refuses those changes
  mid-fight, so ClickHeal waits rather than putting an error on your screen.
  Picking a spell up and clicking a button, rather than dragging it, is the
  exception: mid-fight the game will not even let ClickHeal suppress that
  click, so instead of holding the assignment for later it lets the click
  through as an ordinary cast and leaves the spell on your cursor — see
  "Icons, and assigning spells" above.
- **A button can only ever cast on the person whose row it sits in.** Its unit
  is fixed when the row is built and never changes.
- **Whether a row is on screen is Blizzard's decision, not ours** — the game's
  own `RegisterUnitWatch` handles it, which is why a party change mid-fight
  works at all.

## Install

1. Copy this folder into your client's `Interface/AddOns` as `ClickHeal`, so
   the result is `.../Interface/AddOns/ClickHeal/ClickHeal.toc`.
2. Restart the client and enable ClickHeal from the AddOns list.

The repo's `package.ps1` does step 1 for you, from the root:

    .\package.ps1 ClickHeal -Install

See the [repo README](../README.md) for packaging and test commands.

Built against Classic Era 1.15.x (`11509`) and the 1.60.x Classic beta
(`16001`).

## Commands

`/clickheal` or the short `/ch`:

- `/ch` - Show the command list
- `/ch lock` - Stop the bar being dragged
- `/ch reset` - Put the bar back in the middle
- `/ch settings` - Open the settings panel
- `/ch debug` - Print what happens when a spell button is clicked, for
  working out why one is not casting
- `/ch anchors` - Report which unit frame each row found to hang off
- `/ch auras` - Report what the buff timers can read on each unit, for
  working out why an icon has no number under it

`lock` and `reset` are about the addon's own bar. Attached to the unit
frames there is nothing to drag: the frames decide where the icons go, and
the two offsets in Settings nudge them from there.

## Settings

Each character keeps its own spells and its own number of buttons. Everything
else here, from icon size to the minimap button, is shared by every character
on the account.

| Setting | Does |
|---|---|
| Buttons per player | How many slots each row shows, 1 to 15, six by default. Saved for this character |
| Icon size | How big each spell icon is, 12 to 48. Blizzard's own action buttons are 36; these default to 24 because five rows of them sit beside five unit frames |
| Show spell tooltips | On by default. Hovering a spell button shows the game's own tooltip for it: rank, mana cost, range and cast time. Dimmed buttons show it too |
| Sit beside the party frames | On by default. Hangs the icons off Blizzard's unit frames. Turn it off for the addon's own draggable bar. Falls back to the bar by itself if your UI has no party frames |
| Distance from the frame | How far right of the unit frame the icons sit. Negative puts them on the left |
| Height against the frame | How far above the middle of the unit frame the icons sit. Negative puts them below |
| Show my own icons | On by default. Turn it off to keep the party's icons and drop the row beside your own frame. A spell only for yourself, like Frost Armor, shows on that row and nowhere else |
| Put my row at the bottom | Whether you sit above the party or below it. Only affects the bar — attached, the unit frames decide the order |
| Spells | Saved for this character. One row per slot. Type a spell's name, or assign it from a row's button instead — drag a spell onto one, or click it up in the spellbook and click the button (see "Icons, and assigning spells" above) |
| Lock the frame | Stops the bar being dragged, with Ctrl held too. Only affects the bar |
| Show my party in a raid | On by default. In a raid, your own raid group stands in a block of its own, with a unit frame and spell buttons for each person, which you move by holding Ctrl and dragging. Your own row stays beside your frame. Off, a raid shows your own row only, and the party's come back when the group is a party again |
| Show my mana in Bear and Cat Form | On by default. A mana bar under your rage or energy bar, as wide as it, whenever that bar shows something other than mana, so you can see whether you can shift out and heal. Hidden in caster form, where Blizzard's own bar already shows mana |

Slots are seeded with a starting set the first time you log in, for four
classes: Druid (Rejuvenation, Healing Touch, Mark of the Wild, Thorns, Revive),
Priest (Flash Heal, Renew, Dispel Magic, Power Word: Fortitude), Paladin (Holy
Light, Flash of Light, Cleanse, Blessing of Might) and Shaman (Healing Wave,
Lesser Healing Wave, Cure Poison, Lightning Shield). Any other class starts
with every slot empty — fill them by typing or dragging, same as anyone else
would to change a seeded slot. A slot you deliberately empty afterward stays
empty; it is seeded once, not refilled at every login. A spell added to a
starting set later, like Revive, is given once to setups seeded before it, in
the first empty slot.

Up to 0.4.2 the spells and the number of buttons were shared by the whole
account, so emptying a slot on an alt emptied it on your main too. Since then
each character has its own. The first time a character logs in after updating,
it starts from that shared list if it knows at least one spell on it.
Otherwise it gets its own class's starting set. The shared list itself is left
alone for characters that have not logged in yet. Whether the game always
knows a character's spells by the time it logs in, which this check depends
on, is not yet confirmed on WoW Forever.

## Party only

Raid is not supported. Forty people with a five-slot bar each is 200
buttons — taller than a screen stacked, wider than one in columns. It needs
its own layout, decided by someone who is raiding.

What a raid does get is your own group. In a raid the game's party1 to
party4 are the people in your subgroup, so ClickHeal can still heal them. The
game puts its party frames away in a raid, though, so there is nothing for
icons to sit beside.

**Show my party in a raid** gathers them in a block of their own instead,
with a unit frame like the game's own beside each person's buttons:

```
 Anna      ████████░░   [Reju][ MW ]
 Bertil    ████░░░░░░   [Reju][ MW ]
```

Hold Ctrl and drag it where you want it; **Lock the frame** and `/ch reset` work on it. The
game does not let addons move these buttons in combat, so when a party turns
into a raid mid-fight the block appears once the fight ends.

Turn it off and a raid shows your own row only.

## Tests

The slot logic, the row building, the layout and the combat queue are covered
by unit tests that run outside the game against a stubbed WoW API
(`tests/wow_stub.lua`).

From the repo root:

```powershell
.\run-tests.ps1 ClickHeal
```

Or a single suite by hand, from this folder:

```
lua tests/runner.lua tests/slots_spec.lua
```

What the tests prove is that ClickHeal asks for the right thing: that party2's
third button carries `spell="Remove Curse"` and `unit="party2"`. Whether the
client honours it is something only the client can answer.
