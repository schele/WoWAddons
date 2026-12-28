local helpers = require("helpers")

local FILES = { "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "Row.lua", "Group.lua" }

local function loggedIn(before)
    local ns, env = helpers.loadAddon(FILES)
    if before then before(ns, env) end

    -- Most of this file is about the addon's own bar -- the stacking, the
    -- backdrop, the dragging -- none of which the attached layout has, and
    -- the attached layout is what ships by default. Set in the saved
    -- variables rather than on ns.db after login, because rows are built
    -- during login and take their width from the layout in force at the
    -- time. Set after `before` so a test seeding its own ClickHealDB does
    -- not lose it. The attached describe at the foot of the file turns it
    -- back on and re-applies, which is what a real settings change does.
    env.ClickHealDB = env.ClickHealDB or {}
    env.ClickHealDB.bar = env.ClickHealDB.bar or {}
    env.ClickHealDB.bar.attached = false
    -- Likewise: the player's row ships switched off, and most of this file
    -- is about a stack that includes it. The describe that covers switching
    -- it off turns it off itself.
    env.ClickHealDB.bar.showSelf = true

    helpers.login(ns, env)
    return ns, env
end

describe("the order of the rows", function()
    it("puts you first and the party in party order", function()
        local ns = loggedIn()
        local units = ns.Group.Units()

        assertEqual(5, #units)
        assertEqual("player", units[1])
        assertEqual("party1", units[2])
        assertEqual("party4", units[5])
    end)

    it("puts you last when you ask for it", function()
        local ns = loggedIn(function(_, env)
            env.ClickHealDB = { bar = { selfBottom = true } }
        end)
        local units = ns.Group.Units()

        assertEqual("party1", units[1])
        assertEqual("player", units[5])
    end)

    it("keeps the party in party order either way", function()
        local ns = loggedIn(function(_, env)
            env.ClickHealDB = { bar = { selfBottom = true } }
        end)
        local units = ns.Group.Units()

        assertEqual("party1", units[1])
        assertEqual("party2", units[2])
        assertEqual("party3", units[3])
        assertEqual("party4", units[4])
    end)
end)

describe("building the group", function()
    it("builds a row for every unit", function()
        local ns = loggedIn()

        for _, unit in ipairs(ns.Group.Units()) do
            assertTrue(helpers.rowFor(ns, unit) ~= nil, unit .. " has a row")
        end
    end)

    it("hands every row to RegisterUnitWatch", function()
        -- Showing and hiding a frame holding secure buttons is blocked in
        -- combat, which is exactly when the party changes. Blizzard's own
        -- watcher runs in the secure environment, so it is allowed to.
        local ns, env = loggedIn()

        assertEqual(5, #env.__watched)
        for _, row in ipairs(env.__watched) do
            assertTrue(row.unitWatched)
        end
    end)

    it("builds once, however often it is asked", function()
        local ns, env = loggedIn()
        local before = #env.__watched

        ns.Group.Build()
        assertEqual(before, #env.__watched, "no second set of rows")
    end)

    it("seeds the spells from the player's class", function()
        local ns = loggedIn()
        assertEqual("Rejuvenation", ns.Slots.Spell(1), "the stub player is a druid")
    end)
end)

describe("layout", function()
    it("stacks the rows downward from the anchor", function()
        local ns = loggedIn()
        ns.Group.Layout()

        local first = helpers.rowFor(ns, "player")
        local second = helpers.rowFor(ns, "party1")

        local _, _, _, _, firstY = first:GetPoint(1)
        local _, _, _, _, secondY = second:GetPoint(1)

        assertTrue(secondY < firstY, "party1 sits below you")
    end)

    it("re-stacks in the new order when you move to the bottom", function()
        local ns = loggedIn()
        ns.db.bar.selfBottom = true
        ns.Group.Layout()

        local player = helpers.rowFor(ns, "player")
        local party1 = helpers.rowFor(ns, "party1")

        local _, _, _, _, playerY = player:GetPoint(1)
        local _, _, _, _, party1Y = party1:GetPoint(1)

        assertTrue(playerY < party1Y, "you sit below party1 now")
    end)

    it("sizes the anchor to the rows it actually stacked", function()
        -- The stub's default party has player, party1 and party2 "in the
        -- world" (UnitExists true); party3 and party4 are not, so only 3
        -- rows are placed.
        local ns = loggedIn()
        ns.Group.Layout()

        local anchor = ns.Group.Anchor()
        local placedRows = 3
        local expectedHeight = placedRows * ns.Row.HEIGHT + (placedRows - 1) * ns.Group.RowGap()

        assertEqual(
            helpers.rowFor(ns, "player"):GetWidth(),
            anchor:GetWidth(),
            "the backdrop must match the rows sitting on it, not the slot maximum"
        )
        assertEqual(expectedHeight, anchor:GetHeight())
    end)

    it("narrows the anchor when a slot stops showing a button", function()
        local ns = loggedIn()
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Rejuvenation")
        ns.Slots.Set(2, "Regrowth")
        ns.Group.ApplyAll()
        local twoButtons = ns.Group.Anchor():GetWidth()

        -- Not a spell this player has learned, so it loses its button.
        ns.Slots.Set(2, "Tranquility")
        ns.Group.ApplyAll()

        assertTrue(
            ns.Group.Anchor():GetWidth() < twoButtons,
            "the backdrop must give back the space the hidden button held"
        )
        assertEqual(
            helpers.rowFor(ns, "player"):GetWidth(),
            ns.Group.Anchor():GetWidth()
        )
    end)

    it("lays your row directly under the last present party member, leaving no hole, when selfBottom is on", function()
        -- FIX 5: with a fixed slot per unit, a two-person party used to lay
        -- out party1, [hidden], [hidden], [hidden], player -- your row
        -- floating below three empty slots. Layout must skip absent units
        -- so the visible rows stay contiguous.
        local ns, env = loggedIn(function(_, e)
            e.units.party2 = nil
            e.ClickHealDB = { bar = { selfBottom = true } }
        end)
        ns.Group.Layout()

        local party1 = helpers.rowFor(ns, "party1")
        local player = helpers.rowFor(ns, "player")

        local _, _, _, _, party1Y = party1:GetPoint(1)
        local _, _, _, _, playerY = player:GetPoint(1)

        assertEqual(party1Y - (ns.Row.HEIGHT + ns.Group.RowGap()), playerY, "no hole where party2-4 would have gone")
    end)

    it("still lays out a unit whose UnitExists raises", function()
        -- Same secret-value problem as Row.Refresh: the client can refuse to
        -- let tainted code branch on a boolean it returned. Skipping a unit
        -- we cannot check would withhold a row from someone who is present,
        -- so unknown counts as present and all five slots get placed --
        -- against the three the stub's default party would otherwise place.
        local ns, env = loggedIn()
        env.UnitExists = function() error("secret boolean value") end

        local ok = pcall(ns.Group.Layout)

        assertTrue(ok, "Layout must not propagate the raise")

        local placedRows = 5
        assertEqual(placedRows * ns.Row.HEIGHT + (placedRows - 1) * ns.Group.RowGap(),
            ns.Group.Anchor():GetHeight(),
            "a unit we cannot check must still get a row")
    end)

    -- Solo, with your own row switched off, so the stack holds nothing. The
    -- stub's default party has party1 and party2 in the world; clearing them
    -- and party3/party4's absence leaves UnitExists false for all four.
    local function holdingNothing(ns, env)
        for _, unit in ipairs({ "party1", "party2", "party3", "party4" }) do
            env.units[unit] = nil
        end
        ns.db.bar.showSelf = false
        ns.Group.Layout()
    end

    it("hides the backdrop while it is holding no rows", function()
        -- Layout clamps the anchor to one row's height (math.max(placed, 1))
        -- so that there is still something to grab. That clamp is what makes
        -- hiding the backdrop necessary: drawn over that empty strip it is a
        -- pale rectangle sitting in the middle of the screen with nothing in
        -- it, which reads as a stray texture rather than as a drag handle.
        local ns, env = loggedIn()
        holdingNothing(ns, env)

        assertFalse(ns.Group.Anchor().background:IsShown())
    end)

    it("puts the backdrop back as soon as a row returns", function()
        -- The other edge of the same rule: hiding on empty is only correct
        -- if a row coming back brings it with it, or the bar stays invisible
        -- for the rest of the session.
        local ns, env = loggedIn()
        holdingNothing(ns, env)

        ns.db.bar.showSelf = true
        ns.Group.Layout()

        assertTrue(ns.Group.Anchor().background:IsShown())
    end)
end)

describe("the anchor", function()
    it("starts where the database says", function()
        local ns = loggedIn()
        assertEqual("CENTER", ns.db.anchor.point)
    end)

    it("does not move while locked", function()
        local ns = loggedIn()
        ns.db.bar.locked = true

        local anchor = ns.Group.Anchor()
        anchor.scripts.OnDragStart(anchor)

        assertFalse(anchor.moving == true, "a locked frame stays put")
    end)

    it("moves while unlocked", function()
        local ns = loggedIn()
        ns.db.bar.locked = false

        local anchor = ns.Group.Anchor()
        anchor.scripts.OnDragStart(anchor)

        assertTrue(anchor.moving)
    end)

    it("refuses to start moving in combat, and says why", function()
        -- FIX 3: StartMoving repositions every row hanging off the anchor --
        -- rows full of secure buttons -- which the client refuses in combat
        -- the same as any other secure change.
        local ns, env = loggedIn()
        ns.db.bar.locked = false
        env.__setCombat(true)

        local anchor = ns.Group.Anchor()
        anchor.scripts.OnDragStart(anchor)

        assertFalse(anchor.moving == true, "a frame full of secure buttons must not move mid-fight")
        assertMatch("combat", helpers.printed(env):lower(), "told the player why")
    end)

    it("remembers where it was dropped", function()
        local ns = loggedIn()
        local anchor = ns.Group.Anchor()

        -- No nils in the middle: GetPoint unpacks this table, and a hole makes
        -- the length operator unreliable.
        anchor.points = { { "TOPLEFT", "UIParent", "TOPLEFT", 120, -40 } }
        anchor.scripts.OnDragStop(anchor)

        assertEqual("TOPLEFT", ns.db.anchor.point)
        assertEqual(120, ns.db.anchor.x)
        assertEqual(-40, ns.db.anchor.y)
    end)

    it("falls back to the documented default, not a bare zero, when the drop has no point", function()
        -- GetPoint(1) returning nothing is the edge the round-trip test above
        -- cannot reach, since it always hands OnDragStop a full point. x's
        -- literal 0 fallback used to match DEFAULT_ANCHOR.x by coincidence,
        -- hiding that y's did not (DEFAULT_ANCHOR.y is -200, not 0).
        local ns = loggedIn()
        local anchor = ns.Group.Anchor()

        anchor.points = {}
        anchor.scripts.OnDragStop(anchor)

        assertEqual("CENTER", ns.db.anchor.point)
        assertEqual(0, ns.db.anchor.x)
        assertEqual(-200, ns.db.anchor.y)
    end)

    it("goes back to the middle on /ch reset", function()
        local ns, env = loggedIn()
        ns.db.anchor.point, ns.db.anchor.x, ns.db.anchor.y = "TOPLEFT", 120, -40

        helpers.command(env, "reset")

        assertEqual("CENTER", ns.db.anchor.point)
        assertEqual(0, ns.db.anchor.x)
    end)

    it("stores the reset position immediately in combat, but leaves the frame alone until combat ends", function()
        -- FIX 3: /ch reset used to call SetPoint on the anchor unguarded,
        -- moving every row hanging off it -- rows full of secure buttons --
        -- mid-fight. The database write is not secure and must not wait;
        -- only the actual move does, via the same pending queue ApplyAll
        -- uses.
        local ns, env = loggedIn()
        local anchor = ns.Group.Anchor()
        anchor:ClearAllPoints()
        anchor:SetPoint("TOPLEFT", 120, -40)
        ns.db.anchor.point, ns.db.anchor.x, ns.db.anchor.y = "TOPLEFT", 120, -40

        env.__setCombat(true)
        helpers.command(env, "reset")

        assertEqual("CENTER", ns.db.anchor.point, "the database is written immediately")
        assertEqual(0, ns.db.anchor.x)
        assertEqual(-200, ns.db.anchor.y)

        local point, x, y = anchor:GetPoint(1)
        assertEqual("TOPLEFT", point, "the frame itself has not moved yet")
        assertEqual(120, x)
        assertEqual(-40, y)

        env.__setCombat(false)

        point, x, y = anchor:GetPoint(1)
        assertEqual("CENTER", point, "moved once combat ends")
        assertEqual(0, x)
        assertEqual(-200, y)
    end)

    it("does not lose a reset deferred across a loading screen that swallows PLAYER_REGEN_ENABLED", function()
        -- FIX 1: ApplyAll used to clear `pending` without repositioning.
        -- PLAYER_ENTERING_WORLD's own direct ApplyAll call (in the watcher
        -- below) was exactly such a clearer, so when it ran first, runPending
        -- found `pending` already false and skipped the reposition entirely
        -- -- the database said centred, the frame stayed put, and they
        -- disagreed until the next reload. PLAYER_ENTERING_WORLD is the
        -- fallback path for precisely the runs where PLAYER_REGEN_ENABLED
        -- itself never arrives, so this defeated the deferral exactly when
        -- it was most needed.
        local ns, env = loggedIn()
        local anchor = ns.Group.Anchor()
        anchor:ClearAllPoints()
        anchor:SetPoint("TOPLEFT", 120, -40)
        ns.db.anchor.point, ns.db.anchor.x, ns.db.anchor.y = "TOPLEFT", 120, -40

        env.__setCombat(true)
        helpers.command(env, "reset")
        assertTrue(ns.Group.Pending(), "the reposition is deferred")

        -- Leave combat without firing PLAYER_REGEN_ENABLED -- the event this
        -- fallback exists for losing across a loading screen.
        env.__inCombat = false
        helpers.fire(env, "PLAYER_ENTERING_WORLD")

        local point, x, y = anchor:GetPoint(1)
        assertEqual("CENTER", point, "the frame caught up with the database")
        assertEqual(0, x)
        assertEqual(-200, y)
    end)

    it("does not move the frame when PLAYER_ENTERING_WORLD itself arrives mid-fight", function()
        -- FIX 2: repositionAnchor() inside runPending used to run unguarded,
        -- unlike its siblings Group.Build and Group.ApplyAll, which re-check
        -- InCombatLockdown themselves. PLAYER_ENTERING_WORLD can fire while
        -- still in combat (a loading screen finishing mid-fight), and
        -- SetPoint on the anchor moves every row of secure buttons hanging
        -- off it -- exactly what the drag and reset guards exist to prevent.
        local ns, env = loggedIn()
        local anchor = ns.Group.Anchor()
        anchor:ClearAllPoints()
        anchor:SetPoint("TOPLEFT", 120, -40)
        ns.db.anchor.point, ns.db.anchor.x, ns.db.anchor.y = "TOPLEFT", 120, -40

        env.__setCombat(true)
        helpers.command(env, "reset") -- arms a reposition
        assertTrue(ns.Group.Pending())

        -- Still in combat when PLAYER_ENTERING_WORLD fires.
        helpers.fire(env, "PLAYER_ENTERING_WORLD")

        local point, x, y = anchor:GetPoint(1)
        assertEqual("TOPLEFT", point, "the frame must not move while still in combat")
        assertEqual(120, x)
        assertEqual(-40, y)
        assertTrue(ns.Group.Pending(), "the reposition is still owed")

        env.__setCombat(false)

        point, x, y = anchor:GetPoint(1)
        assertEqual("CENTER", point, "moved once combat actually ends")
        assertEqual(0, x)
        assertEqual(-200, y)
        assertFalse(ns.Group.Pending())
    end)

    it("toggles the lock on /ch lock", function()
        local ns, env = loggedIn()
        assertFalse(ns.db.bar.locked)

        helpers.command(env, "lock")
        assertTrue(ns.db.bar.locked)
    end)
end)

describe("keeping the rows current", function()
    it("refreshes every row on demand", function()
        local ns, env = loggedIn()
        env.units.party1.health = 12

        ns.Group.RefreshAll()
        assertEqual(12, helpers.rowFor(ns, "party1").health:GetValue())
    end)

    it("sweeps every row's copy of a spell when the client reports a cooldown", function()
        -- A cooldown belongs to the player, not to a unit, so one cast puts
        -- the same spell on cooldown on every row at once. Refreshing only
        -- the row that was clicked would leave four rows showing a spell as
        -- ready that is not.
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Rejuvenation")
        ns.Group.ApplyAll()
        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 100, duration = 1.5, isEnabled = true }

        helpers.fire(env, "SPELL_UPDATE_COOLDOWN")

        for _, unit in ipairs({ "player", "party1", "party2" }) do
            local _, duration =
                helpers.rowFor(ns, unit).buttons[1].cooldown:GetCooldownTimes()
            assertEqual(1.5, duration, unit .. " must sweep too")
        end
    end)

    it("gives a spell its button back the moment the player learns it", function()
        -- Which buttons exist depends on what the player knows, so the bar
        -- changes shape on levelling up. Without this the slot would sit
        -- empty until the next roster change or reload.
        local ns, env = loggedIn()
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Tranquility")
        ns.Group.ApplyAll()
        assertFalse(helpers.rowFor(ns, "player").buttons[1]:IsShown())

        env.__spells["Tranquility"] = true
        helpers.fire(env, "SPELLS_CHANGED")

        assertTrue(helpers.rowFor(ns, "player").buttons[1]:IsShown())
    end)

    it("sweeps a spell that was already on cooldown when it was assigned", function()
        -- Nothing fires SPELL_UPDATE_COOLDOWN just because a button changed
        -- hands, so without a redraw here the new spell would look ready
        -- until some unrelated cooldown happened to start.
        local ns, env = loggedIn()
        env.__spellCooldowns["Healing Touch"] =
            { startTime = 100, duration = 8, isEnabled = true }

        -- Slots.Set only writes the slot; ApplyAll is what puts it on the
        -- buttons, and is what every real assignment path calls next.
        ns.Slots.Set(1, "Healing Touch")
        ns.Group.ApplyAll()

        local _, duration =
            helpers.rowFor(ns, "player").buttons[1].cooldown:GetCooldownTimes()
        assertEqual(8, duration)
    end)

    it("polls for range, because the game fires no event for it", function()
        local ns, env = loggedIn()
        env.units.party1.inRange = false

        env.__tick()
        assertTrue(helpers.rowFor(ns, "party1"):GetAlpha() < 1)
    end)

    it("refreshes when the roster changes", function()
        local ns, env = loggedIn()
        env.units.party1.name = "Someone Else"

        helpers.fire(env, "GROUP_ROSTER_UPDATE")
        assertEqual("Someone Else", helpers.rowFor(ns, "party1").name:GetText())
    end)

    it("refreshes the right row when its health changes", function()
        local ns, env = loggedIn()
        env.units.party2.health = 7

        helpers.fire(env, "UNIT_HEALTH", "party2")
        assertEqual(7, helpers.rowFor(ns, "party2").health:GetValue())
    end)
end)

describe("hanging the rows off Blizzard's unit frames", function()
    local function attached(ns)
        ns.db.bar.attached = true
        ns.Group.ApplyAll()
    end

    it("points each party row at that party member's own frame", function()
        local ns, env = loggedIn()
        attached(ns)

        local _, relativeTo = helpers.rowFor(ns, "party1"):GetPoint(1)
        assertEqual(env.PartyFrame.MemberFrame1.healthBar, relativeTo)
    end)

    it("points your own row at the player frame", function()
        local ns, env = loggedIn()
        attached(ns)

        local _, relativeTo = helpers.rowFor(ns, "player"):GetPoint(1)
        assertEqual(env.PlayerFrame.healthBar, relativeTo)
    end)

    it("hides the backdrop, which now has nothing to sit behind", function()
        local ns = loggedIn()
        attached(ns)

        assertFalse(ns.Group.Anchor().background:IsShown())
    end)

    it("leaves the anchor itself shown, since the rows are its children", function()
        -- Hiding a frame hides everything under it, so hiding the anchor
        -- would take every row with it -- icons included.
        local ns = loggedIn()
        attached(ns)

        assertTrue(ns.Group.Anchor():IsShown())
    end)

    it("falls back to the bar when the unit frames are not there", function()
        local ns, env = loggedIn()
        env.PlayerFrame = nil
        attached(ns)

        local _, relativeTo = helpers.rowFor(ns, "party1"):GetPoint(1)
        assertEqual(ns.Group.Anchor(), relativeTo, "back on our own bar")
        assertTrue(ns.Group.Anchor().background:IsShown())
    end)

    it("puts the backdrop back when the setting is turned off again", function()
        local ns = loggedIn()
        attached(ns)

        ns.db.bar.attached = false
        ns.Group.ApplyAll()

        assertTrue(ns.Group.Anchor().background:IsShown())
        local _, relativeTo = helpers.rowFor(ns, "party1"):GetPoint(1)
        assertEqual(ns.Group.Anchor(), relativeTo)
    end)
end)

describe("which layout ships by default", function()
    it("attaches to the unit frames without being asked", function()
        -- Note this file's loggedIn turns it off for every other test here,
        -- so nothing else in group_spec would catch this changing.
        local ns, env = helpers.loadAddon(FILES)
        helpers.login(ns, env)

        assertTrue(ns.db.bar.attached)
        assertTrue(ns.Row.Attached())
    end)
end)

describe("attaching before Blizzard has built its frames", function()
    -- Blizzard creates the party frames in its own handler for the roster
    -- event this addon also watches, and nothing orders the two. At login
    -- ours ran first and found no member frame at all, so this is the
    -- ordinary state at startup rather than an exotic one.
    local function attachedWithout(ns, env, index)
        env.PartyFrame["MemberFrame" .. index] = nil
        ns.db.bar.attached = true
        ns.Group.ApplyAll()
    end

    it("still gives the row a position, since one with none does not render", function()
        local ns, env = loggedIn()
        attachedWithout(ns, env, 1)

        local point, relativeTo = helpers.rowFor(ns, "party1"):GetPoint(1)
        assertTrue(point ~= nil, "a row with no point is invisible, not merely misplaced")
        assertEqual(ns.Group.Anchor(), relativeTo, "parked on the bar meanwhile")
    end)

    it("leaves the rows that did find their frames alone", function()
        local ns, env = loggedIn()
        attachedWithout(ns, env, 1)

        local _, relativeTo = helpers.rowFor(ns, "player"):GetPoint(1)
        assertEqual(env.PlayerFrame.healthBar, relativeTo)
    end)

    it("picks the frame up on a later pass once it exists", function()
        local ns, env = loggedIn()
        attachedWithout(ns, env, 1)

        env.PartyFrame.MemberFrame1 = env.CreateFrame("Frame")
        env.__runTimers()

        local _, relativeTo = helpers.rowFor(ns, "party1"):GetPoint(1)
        assertEqual(env.PartyFrame.MemberFrame1, relativeTo)
    end)

    it("gives up rather than retrying for ever on a frame that never comes", function()
        -- A UI that simply has no party frames would otherwise queue a
        -- retry from every pass, which queues another, for the rest of the
        -- session.
        local ns, env = loggedIn()
        attachedWithout(ns, env, 1)

        local passes = 0
        while #env.__timers > 0 and passes < 50 do
            passes = passes + 1
            env.__runTimers()
        end

        assertTrue(passes < 50, "the retries must stop on their own")
        assertEqual(0, #env.__timers)
    end)
end)

describe("the anchor report", function()
    it("prints a line for every unit without erroring", function()
        -- A diagnostic that throws is worse than none: it is reached for
        -- precisely when something is already wrong.
        local ns, env = loggedIn()
        ns.db.bar.attached = true
        ns.Group.ApplyAll()

        local ok = pcall(helpers.command, env, "anchors")

        assertTrue(ok, "/ch anchors must survive whatever it finds")
        local printed = helpers.printed(env)
        for _, unit in ipairs(ns.Group.Units()) do
            assertTrue(printed:find(unit, 1, true) ~= nil, unit .. " is reported")
        end
    end)

    it("survives a unit whose frame is missing entirely", function()
        local ns, env = loggedIn()
        env.PartyFrame.MemberFrame1 = nil
        ns.db.bar.attached = true
        ns.Group.ApplyAll()

        local ok = pcall(helpers.command, env, "anchors")

        assertTrue(ok)
        assertTrue(helpers.printed(env):find("NONE", 1, true) ~= nil,
            "and says which one it could not find")
    end)
end)

describe("turning your own icons off", function()
    it("empties your row and leaves the party's alone", function()
        local ns, env = loggedIn()
        ns.db.bar.showSelf = false
        ns.Group.ApplyAll()

        assertFalse(helpers.rowFor(ns, "player").buttons[1]:IsShown())
        assertTrue(helpers.rowFor(ns, "party1").buttons[1]:IsShown(),
            "the party is why the addon is on screen at all")
    end)

    it("clears the spell, so an empty row cannot cast", function()
        -- A hidden button that still carries a spell is one keybind or one
        -- stray click away from casting.
        local ns, env = loggedIn()
        ns.db.bar.showSelf = false
        ns.Group.ApplyAll()

        assertNil(helpers.attrs(helpers.rowFor(ns, "player").buttons[1]).spell)
    end)

    it("leaves no gap in the stack where your row was", function()
        local ns, env = loggedIn()
        ns.db.bar.showSelf = false
        ns.Group.ApplyAll()

        -- party1 and party2 are the stub's other present units, so with the
        -- player's row gone they are the whole stack.
        local _, _, _, _, firstY = helpers.rowFor(ns, "party1"):GetPoint(1)
        assertEqual(0, firstY, "party1 takes the top slot")
    end)

    it("comes back when it is turned on again", function()
        local ns, env = loggedIn()
        ns.db.bar.showSelf = false
        ns.Group.ApplyAll()

        ns.db.bar.showSelf = true
        ns.Group.ApplyAll()

        assertTrue(helpers.rowFor(ns, "player").buttons[1]:IsShown())
    end)

    it("is on by default, because most healers heal themselves", function()
        -- Loaded raw, because loggedIn sets it explicitly for everything
        -- else here and so would hide this changing.
        --
        -- False for as long as saved variables did not persist on the client
        -- being developed against: with nothing remembered between sessions
        -- the default *is* the setting, so it had to be one player's
        -- preference rather than what suits a new install. Saving works now,
        -- so it is back to the general case.
        local ns, env = helpers.loadAddon(FILES)
        helpers.login(ns, env)

        assertTrue(ns.db.bar.showSelf)
    end)
end)

describe("hiding in a raid", function()
    -- In a raid, party1-4 are your own subgroup, so the rows go on showing
    -- beside whatever frames the game gives those units -- among the raid
    -- frames, on top of the other groups' names.
    local function hidingInRaid(ns)
        ns.db.bar.showInRaid = false
        ns.Group.ApplyAll()
    end

    local function partyVisible(ns)
        return helpers.rowFor(ns, "party1"):IsVisible()
    end

    local function ownVisible(ns)
        return helpers.rowFor(ns, "player"):IsVisible()
    end

    it("shows them by default, for a healer looking after their own group", function()
        local ns, env = helpers.loadAddon(FILES)
        helpers.login(ns, env)

        assertTrue(ns.db.bar.showInRaid)
    end)

    it("follows the old switch, which was the other way round", function()
        local ns = loggedIn(function(_, env)
            env.ClickHealDB = { bar = { hideInRaid = true } }
        end)
        assertFalse(ns.db.bar.showInRaid)
        assertNil(ns.db.bar.hideInRaid)

        ns = loggedIn(function(_, env)
            env.ClickHealDB = { bar = { hideInRaid = false, showInRaid = false } }
        end)
        assertFalse(ns.db.bar.showInRaid, "a choice already made is kept")

        ns = loggedIn(function(_, env)
            env.ClickHealDB = { bar = { hideInRaid = false } }
        end)
        assertTrue(ns.db.bar.showInRaid)
    end)

    it("leaves the rows on screen in a raid while it is on", function()
        local ns, env = loggedIn()
        env.__setRaid(true)

        assertTrue(partyVisible(ns))
        assertTrue(ownVisible(ns))
    end)

    it("takes the party's rows away in a raid when it is off, and keeps your own", function()
        local ns, env = loggedIn()
        hidingInRaid(ns)
        env.__setRaid(true)

        for _, unit in ipairs({ "party1", "party2", "party3", "party4" }) do
            assertFalse(helpers.rowFor(ns, unit):IsVisible(), unit)
        end
        assertTrue(ownVisible(ns), "your own row is the one you still click")
    end)

    it("hides them without touching each row's own unit watch", function()
        -- The rows' own show and hide stay Blizzard's, by unit. What is
        -- hidden is the frame they hang under.
        local ns, env = loggedIn()
        hidingInRaid(ns)
        env.__setRaid(true)

        assertTrue(helpers.rowFor(ns, "party1"):IsShown())
        assertTrue(helpers.rowFor(ns, "party1").unitWatched)
    end)

    it("leaves the rows alone in a party", function()
        local ns, env = loggedIn()
        hidingInRaid(ns)

        assertTrue(partyVisible(ns))
        assertTrue(ownVisible(ns))
    end)

    it("brings them back when the raid turns into a party", function()
        local ns, env = loggedIn()
        hidingInRaid(ns)
        env.__setRaid(true)
        env.__setRaid(false)

        assertTrue(partyVisible(ns))
    end)

    it("hides them when a raid forms mid-fight", function()
        -- The reason it is a state driver: the game's secure code does the
        -- hiding, so it happens there and then, where anything ClickHeal did
        -- itself would be refused until the fight ended.
        local ns, env = loggedIn()
        hidingInRaid(ns)
        env.__setCombat(true)

        env.__setRaid(true)

        assertFalse(partyVisible(ns))
        assertTrue(ownVisible(ns))
    end)

    it("starts hidden after logging in inside a raid", function()
        local ns, env = loggedIn(function(_, env)
            env.ClickHealDB = { bar = { showInRaid = false } }
            env.__inRaid = true
        end)

        assertFalse(partyVisible(ns))
        assertTrue(ownVisible(ns))
    end)

    it("waits for the fight to end when switched off mid-fight", function()
        local ns, env = loggedIn()
        env.__setRaid(true)
        env.__setCombat(true)

        hidingInRaid(ns)
        assertTrue(partyVisible(ns), "nothing secure is written in combat")

        env.__setCombat(false)
        assertFalse(partyVisible(ns))
    end)

    it("puts the rows back when switched on inside a raid", function()
        local ns, env = loggedIn()
        hidingInRaid(ns)
        env.__setRaid(true)

        ns.db.bar.showInRaid = true
        ns.Group.ApplyAll()

        assertTrue(partyVisible(ns))
        env.__setRaid(false)
        env.__setRaid(true)
        assertTrue(partyVisible(ns), "and stops watching for the raid")
    end)

    it("closes your row up to the top of the bar, with no gap where the party was", function()
        -- Below the party is where selfBottom puts you. With them hidden,
        -- leaving your row down there would float it under four empty rows.
        local ns, env = loggedIn(function(_, env)
            env.ClickHealDB = { bar = { selfBottom = true } }
        end)
        env.__setRaid(true)
        hidingInRaid(ns)

        local _, _, _, _, y = helpers.rowFor(ns, "player"):GetPoint(1)
        assertEqual(0, y)
        assertEqual(ns.Row.HEIGHT, ns.Group.Anchor():GetHeight(),
            "the drag handle covers your row alone")
    end)
end)

describe("the gap between rows", function()
    it("keeps one row's numbers off the next row's icons", function()
        local ns = loggedIn()
        assertTrue(ns.Group.RowGap() >= ns.Row.TIMER_GAP + ns.Row.TIMER_HEIGHT)
    end)
end)

describe("the unit frames on the bar", function()
    it("clear each other, whatever the icon size", function()
        local ns = loggedIn()
        for _, size in ipairs({ 12, 24, 48 }) do
            ns.db.bar.iconSize = size
            ns.Group.ApplyAll()
            assertTrue(ns.Row.HEIGHT + ns.Group.RowGap() >= ns.Row.FRAME_HEIGHT, tostring(size))
        end
    end)

    it("take the mouse only while Ctrl is held, and not when locked", function()
        local ns, env = loggedIn()
        local anchor = ns.Group.Anchor()
        assertFalse(anchor.mouseEnabled, "a click between two icons moves nothing")

        env.__setCtrl(true)
        assertTrue(anchor.mouseEnabled)
        anchor:GetScript("OnEnter")(anchor)
        assertEqual(1, anchor.background:GetAlpha())

        env.__setCtrl(false)
        assertFalse(anchor.mouseEnabled)
        assertEqual(0, anchor.background:GetAlpha())

        ns.db.bar.locked = true
        env.__setCtrl(true)
        assertFalse(anchor.mouseEnabled)
    end)

    it("let the bar be grabbed through them while Ctrl is held, and take clicks otherwise", function()
        local ns, env = loggedIn()
        local click = helpers.rowFor(ns, "party1").targetButton
        assertTrue(click.mouseEnabled)

        env.__setCtrl(true)
        assertFalse(click.mouseEnabled, "the drag goes to the bar")
        env.__setCtrl(false)
        assertTrue(click.mouseEnabled)

        ns.db.bar.locked = true
        env.__setCtrl(true)
        assertTrue(click.mouseEnabled, "nothing to drag when locked")
    end)

    it("take clicks again when a fight starts with Ctrl held", function()
        local ns, env = loggedIn()
        local click = helpers.rowFor(ns, "party1").targetButton
        env.__setCtrl(true)
        -- The event comes just before the client locks the frames.
        for _, frame in ipairs(env.__frames) do
            if frame.registeredEvents.PLAYER_REGEN_DISABLED then
                frame:Fire("PLAYER_REGEN_DISABLED")
            end
        end
        assertTrue(click.mouseEnabled)
    end)

    it("stay in hand when Ctrl is let go halfway through a drag", function()
        local ns, env = loggedIn()
        local anchor = ns.Group.Anchor()
        env.__setCtrl(true)
        anchor:GetScript("OnDragStart")(anchor)
        env.__setCtrl(false)
        assertTrue(anchor.mouseEnabled, "it still has to hear the button let go")

        anchor:GetScript("OnDragStop")(anchor)
        assertFalse(anchor.mouseEnabled)
    end)

    it("cannot be picked up in combat", function()
        local ns, env = loggedIn()
        local anchor = ns.Group.Anchor()
        env.__setCombat(true)
        env.__setCtrl(true)
        assertFalse(anchor.mouseEnabled)
    end)

    it("draw the new face when somebody else takes the place", function()
        local ns, env = loggedIn()
        assertEqual("Borgir", helpers.rowFor(ns, "party1").portrait.portraitOf)

        env.units.party1.name = "Anna"
        helpers.fire(env, "GROUP_ROSTER_UPDATE")
        assertEqual("Anna", helpers.rowFor(ns, "party1").portrait.portraitOf)

        env.units.party1.name = "Bertil"
        helpers.fire(env, "UNIT_PORTRAIT_UPDATE", "party1")
        assertEqual("Bertil", helpers.rowFor(ns, "party1").portrait.portraitOf)
    end)
end)

describe("showing your party in a raid", function()
    local function inRaid(attached)
        local ns, env = loggedIn()
        ns.db.bar.attached = attached ~= false
        ns.db.bar.showInRaid = true
        ns.Group.ApplyAll()
        env.__setRaid(true)
        helpers.fire(env, "GROUP_ROSTER_UPDATE")
        return ns, env
    end

    local function placed(ns, unit)
        local _, relativeTo, _, _, y = helpers.rowFor(ns, unit):GetPoint(1)
        return relativeTo, y
    end

    it("stacks the party on the bar from the top, with names and health", function()
        local ns = inRaid()

        for index = 1, 2 do
            local unit = "party" .. index
            local relativeTo, y = placed(ns, unit)
            assertEqual(ns.Group.Anchor(), relativeTo, unit)
            assertEqual(-(index - 1) * (ns.Row.HEIGHT + ns.Group.RowGap()), y, unit)
            assertTrue(helpers.rowFor(ns, unit).name:IsVisible(), unit)
            assertTrue(helpers.rowFor(ns, unit).health:IsVisible(), unit)
        end
        assertTrue(helpers.rowFor(ns, "party1"):IsVisible())
        assertTrue(ns.Group.Anchor().background:IsShown())
    end)

    it("starts the buttons after the health bar, on the party's rows only", function()
        local ns = inRaid()

        assertTrue(ns.Row.CurrentWidth("party1") > ns.Row.CurrentWidth("player"))
        assertEqual(ns.Row.CurrentWidth("party1"), ns.Group.Anchor():GetWidth())
    end)

    it("leaves your own row on your frame, with no second name", function()
        local ns, env = inRaid()

        assertEqual(env.PlayerFrame.healthBar, (placed(ns, "player")))
        assertFalse(helpers.rowFor(ns, "player").name:IsVisible())
        assertFalse(helpers.rowFor(ns, "player").health:IsVisible())
    end)

    it("changes nothing in a party", function()
        local ns, env = loggedIn()
        ns.db.bar.attached = true
        ns.db.bar.showInRaid = true
        ns.Group.ApplyAll()

        assertEqual(env.PartyFrame.MemberFrame1.healthBar, (placed(ns, "party1")))
        assertFalse(helpers.rowFor(ns, "party1").name:IsVisible())
    end)

    it("hides rows beside the party frames when it is off, as the game puts those away", function()
        -- They used to stay, all four in one pile with no names.
        local ns, env = loggedIn()
        ns.db.bar.attached = true
        ns.db.bar.showInRaid = false
        ns.Group.ApplyAll()
        assertTrue(helpers.rowFor(ns, "party1"):IsVisible(), "in a party")

        env.__setRaid(true)
        helpers.fire(env, "GROUP_ROSTER_UPDATE")
        assertFalse(helpers.rowFor(ns, "party1"):IsVisible())
        assertTrue(helpers.rowFor(ns, "player"):IsVisible(), "your own stays")

        ns.db.bar.showInRaid = true
        ns.Group.ApplyAll()
        assertTrue(helpers.rowFor(ns, "party1"):IsVisible(), "switched on inside the raid")

        env.__setRaid(false)
        helpers.fire(env, "GROUP_ROSTER_UPDATE")
        assertTrue(helpers.rowFor(ns, "party1"):IsVisible(), "and in a party again")
    end)

    it("goes back to the party frames when the raid ends", function()
        local ns, env = inRaid()
        env.__setRaid(false)
        helpers.fire(env, "GROUP_ROSTER_UPDATE")

        assertEqual(env.PartyFrame.MemberFrame1.healthBar, (placed(ns, "party1")))
        assertFalse(helpers.rowFor(ns, "party1").name:IsVisible())
        assertFalse(ns.Group.Anchor().background:IsShown())
    end)

    it("waits for the fight to end when a raid forms mid-fight", function()
        local ns, env = loggedIn()
        ns.db.bar.attached = true
        ns.db.bar.showInRaid = true
        ns.Group.ApplyAll()
        env.__setCombat(true)
        env.__setRaid(true)
        helpers.fire(env, "GROUP_ROSTER_UPDATE")
        assertEqual(env.PartyFrame.MemberFrame1.healthBar, (placed(ns, "party1")))
        assertFalse(helpers.rowFor(ns, "party1"):IsVisible(), "hidden rather than piled up")

        env.__setCombat(false)
        assertTrue(helpers.rowFor(ns, "party1"):IsVisible())
        assertEqual(ns.Group.Anchor(), (placed(ns, "party1")))
        assertTrue(helpers.rowFor(ns, "party1").name:IsVisible())
    end)

    it("keeps your row on the bar when the bar is where it lives", function()
        local ns = inRaid(false)
        assertEqual(ns.Group.Anchor(), (placed(ns, "player")))
        assertEqual(ns.Group.Anchor(), (placed(ns, "party1")))
    end)
end)

describe("the icon size reaching the layout", function()
    it("stacks the rows by the new height", function()
        -- Group reads Row.HEIGHT from half a dozen places, so the size has
        -- to be synced before anything is laid out rather than after.
        local ns = loggedIn()
        ns.db.bar.iconSize = 40
        ns.Group.ApplyAll()

        local _, _, _, _, firstY = helpers.rowFor(ns, "player"):GetPoint(1)
        local _, _, _, _, secondY = helpers.rowFor(ns, "party1"):GetPoint(1)

        assertEqual(-(ns.Row.HEIGHT + ns.Group.RowGap()), secondY - firstY,
            "the gap between rows follows the icons")
        assertEqual(42, ns.Row.HEIGHT, "40 plus the row's own 2")
    end)

    it("sizes the backdrop to the taller rows", function()
        local ns = loggedIn()
        local before = ns.Group.Anchor():GetHeight()

        ns.db.bar.iconSize = 40
        ns.Group.ApplyAll()

        assertTrue(ns.Group.Anchor():GetHeight() > before)
    end)
end)

describe("the aura report", function()
    it("reports every unit, and what each row's buttons are holding", function()
        -- Reached for when an icon has no number under it, which is to say
        -- when something is already wrong: it has to survive whatever it
        -- finds, and it has to cover the units the player is looking at.
        local ns, env = loggedIn()
        env.__now = 1000
        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1007 } }

        local ok = pcall(helpers.command, env, "auras")

        assertTrue(ok, "/ch auras must survive whatever it finds")
        local printed = helpers.printed(env)
        for _, unit in ipairs(ns.Group.Units()) do
            assertTrue(printed:find(unit, 1, true) ~= nil, unit .. " is reported")
        end
        assertMatch("Rejuvenation: 7s", printed)
    end)

    it("survives being asked before the rows exist", function()
        -- A build held back by combat leaves no rows at all, and that is
        -- exactly the state someone runs a diagnostic in.
        local ns, env = helpers.loadAddon(FILES)
        env.__inCombat = true
        helpers.login(ns, env)

        local ok = pcall(helpers.command, env, "auras")

        assertTrue(ok, "a diagnostic with no rows to read must still report")
    end)
end)

describe("the aura report saying who draws the timers", function()
    local FILES_WITH_SLOTS = { "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "AuraSlots.lua", "Row.lua", "Group.lua" }

    local function reportWith(container)
        local ns, env = helpers.loadAddon(FILES_WITH_SLOTS)
        env.__auraContainer = container
        helpers.login(ns, env)
        helpers.command(env, "auras")
        return helpers.printed(env)
    end

    it("says the game draws them where it has the container", function()
        assertMatch("timers: drawn by the game", reportWith(true))
    end)

    it("says ClickHeal draws them where it does not", function()
        assertMatch("timers: drawn by ClickHeal", reportWith(false))
    end)

    it("has no probe any more", function()
        local ns, env = helpers.loadAddon(FILES_WITH_SLOTS)
        helpers.login(ns, env)

        helpers.command(env, "probe")

        assertMatch("Unknown command: probe", helpers.printed(env))
    end)
end)

describe("the game's timers when the party changes", function()
    it("has every row's container read its unit afresh", function()
        -- "party2" can come to mean somebody else, and the container only
        -- re-reads a unit when one of its auras changes: without this, a
        -- row could go on showing the last person's buffs.
        local ns, env = helpers.loadAddon({ "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "AuraSlots.lua", "Row.lua", "Group.lua" })
        env.__auraContainer = true
        helpers.login(ns, env)
        local before = {}
        for unit, row in pairs(ns.Group.Rows()) do
            before[unit] = row.auraContainer.refreshes
        end

        helpers.fire(env, "GROUP_ROSTER_UPDATE")

        for unit, row in pairs(ns.Group.Rows()) do
            assertTrue(row.auraContainer.refreshes > before[unit], unit .. " re-read")
        end
    end)
end)

describe("a party member levelling up", function()
    local function withMarks(ns, env)
        env.__learnRank(1, "Mark of the Wild", 1126, 1)
        env.__learnRank(2, "Mark of the Wild", 5232, 10)
        env.__learnRank(3, "Mark of the Wild", 6756, 20)
        env.units.party1.level = 5
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Mark of the Wild")
        ns.Group.ApplyAll()
    end

    it("gives their row the rank they can now take", function()
        local ns, env = loggedIn()
        withMarks(ns, env)
        assertEqual(5232, helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell)

        env.units.party1.level = 11
        helpers.fire(env, "UNIT_LEVEL", "party1")

        assertEqual("Mark of the Wild", helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell)
    end)

    it("waits for the fight to end, as every change to a button does", function()
        local ns, env = loggedIn()
        withMarks(ns, env)

        env.__setCombat(true)
        env.units.party1.level = 11
        helpers.fire(env, "UNIT_LEVEL", "party1")
        assertEqual(5232, helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell)

        env.__setCombat(false)
        assertEqual("Mark of the Wild", helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell)
    end)
end)
