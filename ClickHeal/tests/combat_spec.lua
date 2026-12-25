local helpers = require("helpers")

local FILES = { "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "Row.lua", "Group.lua" }

local function loggedIn()
    local ns, env = helpers.loadAddon(FILES)
    -- These are about re-stacking rows on the addon's own bar, which is the
    -- layout that does any stacking. Set before login, not after: rows are
    -- built during it and take their width from the layout in force then.
    env.ClickHealDB = { bar = { attached = false, showSelf = true } }
    helpers.login(ns, env)
    return ns, env
end

describe("applying out of combat", function()
    it("writes the spells", function()
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")

        assertTrue(ns.Group.ApplyAll())
        assertEqual("Regrowth", helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell)
    end)

    it("leaves nothing pending", function()
        local ns = loggedIn()
        ns.Group.ApplyAll()

        assertFalse(ns.Group.Pending())
    end)
end)

describe("applying in combat", function()
    it("refuses, and says so by returning false", function()
        local ns, env = loggedIn()
        env.__setCombat(true)

        assertFalse(ns.Group.ApplyAll())
    end)

    it("writes nothing at all", function()
        -- The client blocks this, not us. Attempting it and being refused is
        -- an error in the player's face, so we do not attempt it.
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        ns.Group.ApplyAll()

        env.__setCombat(true)
        ns.Slots.Set(1, "Rejuvenation")
        ns.Group.ApplyAll()

        assertEqual(
            "Regrowth",
            helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell,
            "still the old spell"
        )
    end)

    it("holds the change", function()
        local ns, env = loggedIn()
        env.__setCombat(true)
        ns.Group.ApplyAll()

        assertTrue(ns.Group.Pending())
    end)

    it("applies it the moment combat ends", function()
        local ns, env = loggedIn()
        env.__setCombat(true)
        ns.Slots.Set(1, "Rejuvenation")
        ns.Group.ApplyAll()

        env.__setCombat(false)

        assertEqual(
            "Rejuvenation",
            helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell
        )
        assertFalse(ns.Group.Pending())
    end)

    it("does nothing when combat ends with nothing waiting", function()
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        ns.Group.ApplyAll()

        env.__setCombat(true)
        env.__setCombat(false)

        assertFalse(ns.Group.Pending())
    end)
end)

describe("what stays safe in combat", function()
    it("still refreshes health, which touches nothing secure", function()
        local ns, env = loggedIn()
        env.__setCombat(true)
        env.units.party1.health = 9

        ns.Group.RefreshAll()
        assertEqual(9, helpers.rowFor(ns, "party1").health:GetValue())
    end)

    it("still dims a unit that goes out of range mid-fight", function()
        local ns, env = loggedIn()
        env.__setCombat(true)
        env.units.party1.inRange = false

        env.__tick()
        assertTrue(helpers.rowFor(ns, "party1"):GetAlpha() < 1)
    end)
end)

describe("re-ordering, which moves secure buttons", function()
    it("waits for combat to end like everything else secure", function()
        local ns, env = loggedIn()
        ns.Group.ApplyAll()

        env.__setCombat(true)
        ns.db.bar.selfBottom = true
        ns.Group.ApplyAll()

        env.__setCombat(false)

        local player = helpers.rowFor(ns, "player")
        local party1 = helpers.rowFor(ns, "party1")
        local _, _, _, _, playerY = player:GetPoint(1)
        local _, _, _, _, party1Y = party1:GetPoint(1)

        assertTrue(playerY < party1Y, "you moved to the bottom once the fight ended")
    end)
end)

-- FIX 5: a roster change re-stacks the rows (Group.Layout skips absent
-- units to stay contiguous), and re-stacking moves secure buttons the same
-- as any other re-ordering.
describe("a roster change while re-stacking", function()
    it("defers the re-stack in combat and catches up once combat ends", function()
        local ns, env = loggedIn()
        env.__setCombat(true)
        env.units.party2 = nil -- party2 leaves mid-fight

        helpers.fire(env, "GROUP_ROSTER_UPDATE")
        assertTrue(ns.Group.Pending(), "the re-stack is held like any other secure change")

        env.__setCombat(false)

        local player = helpers.rowFor(ns, "player")
        local party1 = helpers.rowFor(ns, "party1")
        local _, _, _, _, playerY = player:GetPoint(1)
        local _, _, _, _, party1Y = party1:GetPoint(1)

        assertEqual(playerY - (ns.Row.HEIGHT + ns.Group.RowGap()), party1Y, "party1 sits directly under you, no hole left where party2 was")
        assertFalse(ns.Group.Pending())
    end)
end)

-- EXTRA REQUIREMENT: Group.Build() itself writes secure attributes
-- (Row.Create calls SetAttribute), and PLAYER_LOGIN can fire mid-fight -- a
-- /reload during a pull, or reconnecting after a disconnect mid-fight. If
-- Build does not hold off the same way ApplyAll does, the addon is left
-- half-built for the rest of the session: the anchor exists (satisfying
-- Build's own idempotence guard) but no rows do, and nothing tells the
-- player why their buttons never showed up.
describe("logging in during combat", function()
    it("holds the whole build, not just the spells", function()
        local ns, env = helpers.loadAddon(FILES)
        env.__setCombat(true)
        helpers.login(ns, env)

        assertNil(
            helpers.rowFor(ns, "party1"),
            "Row.Create's SetAttribute is blocked exactly like ApplyAll's writes"
        )
    end)

    it("does not leave the guard falsely satisfied while still in combat", function()
        local ns, env = helpers.loadAddon(FILES)
        env.__setCombat(true)
        helpers.login(ns, env)

        -- If Build had already created the anchor before checking combat,
        -- this second call would see the anchor and report "built" even
        -- though no row exists yet and the fight is still on.
        assertFalse(ns.Group.Build(), "asking again mid-fight must still be held")
    end)

    it("builds the rows and applies the spells the moment combat ends", function()
        local ns, env = helpers.loadAddon(FILES)
        env.__setCombat(true)
        helpers.login(ns, env)

        -- A build owed reports the same as an apply owed: both are "a
        -- secure change is waiting", which is what Pending() promises.
        assertTrue(ns.Group.Pending())

        env.__setCombat(false)

        assertTrue(helpers.rowFor(ns, "party1") ~= nil, "rows built")
        assertEqual(
            "Rejuvenation",
            helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell,
            "spells applied (the stub player is a druid)"
        )
        assertFalse(ns.Group.Pending())
    end)

    it("refreshes the rows immediately once the deferred build completes", function()
        -- Not "eventually, once the range ticker gets to it": the ticker
        -- polls for range and only happens to cover names and health too,
        -- up to RANGE_INTERVAL seconds late. A row that just came into
        -- being should not sit blank in the meantime.
        local ns, env = helpers.loadAddon(FILES)
        env.__setCombat(true)
        helpers.login(ns, env)

        env.__setCombat(false)

        assertEqual(
            "Borgir",
            helpers.rowFor(ns, "party1").name:GetText(),
            "refreshed without needing the range ticker to fire first"
        )
    end)

    it("also catches up on PLAYER_ENTERING_WORLD, in case PLAYER_REGEN_ENABLED is lost across a loading screen", function()
        local ns, env = helpers.loadAddon(FILES)
        env.__setCombat(true)
        helpers.login(ns, env)

        -- Flip combat off directly instead of through __setCombat, which
        -- fires PLAYER_REGEN_ENABLED itself -- that is exactly the event
        -- this scenario assumes never arrived.
        env.__inCombat = false
        helpers.fire(env, "PLAYER_ENTERING_WORLD")

        assertTrue(helpers.rowFor(ns, "party1") ~= nil, "rows built")
        assertEqual(
            "Rejuvenation",
            helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell,
            "spells applied"
        )
    end)
end)

-- FIX 1 (review of this task): Build's only callers today are the login
-- handler and the regen-enabled handler, but the combat branch that defers
-- it must protect its own invariant rather than lean on whichever caller
-- happened to invoke it. Calling Build() on its own, with no login handler
-- involved, must still guarantee the eventual apply.
describe("Build asked for directly, without going through login", function()
    it("still arms the apply for whenever the deferred build completes", function()
        local ns, env = helpers.loadAddon(FILES)
        helpers.fire(env, "ADDON_LOADED", "ClickHeal")
        ns.Slots.Set(1, "Regrowth")

        env.__setCombat(true)
        assertFalse(ns.Group.Build(), "held: combat is active")

        env.__setCombat(false)

        assertEqual(
            "Regrowth",
            helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell,
            "the deferred build must arm its own apply, not rely on a caller to"
        )
    end)
end)
