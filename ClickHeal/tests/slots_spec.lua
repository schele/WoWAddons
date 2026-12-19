local helpers = require("helpers")

local FILES = { "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua" }

local function loggedIn()
    local ns, env = helpers.loadAddon(FILES)
    helpers.login(ns, env)
    return ns, env
end

describe("the slot count", function()
    it("defaults to the shipped count", function()
        local ns = loggedIn()
        assertEqual(ns.Slots.DEFAULT_COUNT, ns.Slots.Count())
    end)

    it("ships as six", function()
        -- Named separately from the test above so that changing the number
        -- is a deliberate edit here rather than something that quietly
        -- follows a constant.
        local ns = loggedIn()
        assertEqual(6, ns.Slots.DEFAULT_COUNT)
    end)

    it("goes up to fifteen", function()
        -- Pinned for the same reason: eight was too few for a druid's heals,
        -- buffs, cures and both resurrections, and ten filled up as soon as
        -- Innervate joined them.
        local ns = loggedIn()
        assertEqual(15, ns.Slots.MAX)
    end)

    it("clamps above the maximum", function()
        local ns = loggedIn()
        ns.charDb.slots = 99
        assertEqual(ns.Slots.MAX, ns.Slots.Count())
    end)

    it("clamps below one", function()
        local ns = loggedIn()
        ns.charDb.slots = 0
        assertEqual(1, ns.Slots.Count())
    end)

    it("builds more buttons than it uses, so growing needs no new frame", function()
        -- A frame created at the wrong moment is a frame the client refuses.
        local ns = loggedIn()
        assertTrue(ns.Slots.MAX > ns.Slots.Count())
    end)
end)

describe("setting a spell", function()
    it("stores a spell the client knows", function()
        local ns = loggedIn()
        local ok = ns.Slots.Set(1, "Regrowth")

        assertTrue(ok)
        assertEqual("Regrowth", ns.Slots.Spell(1))
    end)

    it("stores a spell the client does not know, and warns", function()
        -- ns.Spells.IsKnown only knows spells this character has learned. A
        -- level 5 Druid setting up Remove Curse for level 24 is being
        -- sensible, not making a typo, and refusing them would reject our own
        -- seeds.
        local ns = loggedIn()
        local ok, message = ns.Slots.Set(1, "Tranquility")

        assertTrue(ok, "stored anyway")
        assertEqual("Tranquility", ns.Slots.Spell(1))
        assertMatch("Tranquility", message, "but said so")
    end)

    it("says a spell you cast on yourself needs your own row, when that row is off", function()
        -- Frost Armor goes on your own row only. With that row switched
        -- off, it would go nowhere, and the slot would seem not to work.
        local ns, env = helpers.loadAddon({ "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "Row.lua" })
        helpers.login(ns, env)
        env.__spells["Frost Armor"] = true
        ns.db.bar.showSelf = false

        local ok, message = ns.Slots.Set(1, "Frost Armor")

        assertTrue(ok, "stored anyway")
        assertEqual("Frost Armor", ns.Slots.Spell(1))
        assertMatch("Show my own icons", message, "and says where to turn it on")
    end)

    it("says nothing of your own row while it shows", function()
        local ns, env = helpers.loadAddon({ "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "Row.lua" })
        helpers.login(ns, env)
        env.__spells["Frost Armor"] = true

        local _, message = ns.Slots.Set(1, "Frost Armor")

        assertNil(message)
    end)

    it("trims surrounding space", function()
        local ns = loggedIn()
        ns.Slots.Set(1, "  Regrowth  ")

        assertEqual("Regrowth", ns.Slots.Spell(1))
    end)

    it("clears a slot given an empty string", function()
        local ns = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(1, "")

        assertNil(ns.Slots.Spell(1))
    end)

    it("refuses a slot number outside the range", function()
        local ns = loggedIn()

        assertFalse((ns.Slots.Set(0, "Regrowth")))
        assertFalse((ns.Slots.Set(ns.Slots.MAX + 1, "Regrowth")))
    end)
end)

describe("seeding", function()
    it("fills empty slots for the class", function()
        local ns = loggedIn()
        ns.Slots.Seed("DRUID")

        assertEqual("Rejuvenation", ns.Slots.Spell(1))
        assertEqual("Healing Touch", ns.Slots.Spell(2))
        assertEqual("Mark of the Wild", ns.Slots.Spell(3))
        assertEqual("Thorns", ns.Slots.Spell(4))
        assertEqual("Revive", ns.Slots.Spell(5))
        assertNil(ns.Slots.Spell(6), "the seed is five long; the rest stay empty")
    end)

    it("gives Revive once to a druid seeded before it was in the seed", function()
        local ns = loggedIn()
        -- A configuration from before Revive: seeded, four spells, and no
        -- record of having been given it.
        ns.charDb.seeded = true
        for index, spell in ipairs({ "Rejuvenation", "Healing Touch", "Mark of the Wild", "Thorns" }) do
            ns.Slots.Set(index, spell)
        end

        ns.Slots.Seed("DRUID")

        assertEqual("Revive", ns.Slots.Spell(5))
    end)

    it("does not give Revive back once it has been removed", function()
        local ns = loggedIn()
        ns.Slots.Seed("DRUID")
        ns.Slots.Set(5, "")
        ns.Slots.Seed("DRUID")

        assertNil(ns.Slots.Spell(5))
    end)

    it("does not slot Revive twice when the player already has it", function()
        local ns = loggedIn()
        ns.charDb.seeded = true
        ns.Slots.Set(2, "Revive")

        ns.Slots.Seed("DRUID")

        assertEqual("Revive", ns.Slots.Spell(2))
        assertNil(ns.Slots.Spell(1), "not added again in the first empty slot")
    end)

    it("leaves a slot the player already chose", function()
        local ns = loggedIn()
        ns.Slots.Set(1, "Healing Touch")
        ns.Slots.Seed("DRUID")

        assertEqual("Healing Touch", ns.Slots.Spell(1))
    end)

    it("does not refill a slot the player deliberately emptied", function()
        -- Seeding is a starting point, not a policy. Emptying slot 2 and
        -- logging in again must not put Rejuvenation back.
        local ns = loggedIn()
        ns.Slots.Seed("DRUID")
        ns.Slots.Set(2, "")
        ns.Slots.Seed("DRUID")

        assertNil(ns.Slots.Spell(2))
    end)

    it("does nothing for a class it has no set for", function()
        local ns = loggedIn()
        ns.Slots.Seed("WARLOCK")

        assertNil(ns.Slots.Spell(1))
    end)

    it("survives being asked with no class at all", function()
        local ns = loggedIn()
        ns.Slots.Seed(nil)

        assertNil(ns.Slots.Spell(1))
    end)
end)

describe("each character's own list", function()
    -- The game hands every character on the account the same ClickHealDB
    -- (## SavedVariables) and each its own ClickHealCharDB
    -- (## SavedVariablesPerCharacter). Passing one `account` table to two
    -- logins is how a test stages a main and an alt.
    local function character(account, options)
        options = options or {}
        local ns, env = helpers.loadAddon(FILES)
        env.ClickHealDB = account
        env.ClickHealCharDB = options.saved
        if options.knows then
            env.__spells = {}
            for _, spell in ipairs(options.knows) do
                env.__spells[spell] = true
            end
        end
        helpers.login(ns, env)
        ns.Slots.Seed(options.class or "DRUID")
        return ns, env
    end

    local function setCount(ns, count)
        for _, setting in ipairs(ns.settings) do
            if setting.key == "slots" then
                ns.SetSettingValue(setting, count)
            end
        end
    end

    -- What a player who used ClickHeal before lists were per character has
    -- saved: one list for the whole account, the main's or whoever last
    -- changed it.
    local function sharedBefore()
        return {
            bar = {
                spells = { [4] = "Thorns", [5] = "Mark of the Wild", [6] = "Remove Curse" },
                slots = 14,
            },
            seeded = true,
            seedAdded = { Revive = true },
        }
    end

    it("an alt emptying a slot leaves the main's spell in it", function()
        -- Reported 2026-12-19: removing spells on an alt removed them on the
        -- main as well.
        local account = {}
        local main = character(account)
        local alt = character(account)

        alt.Slots.Set(1, "")

        assertEqual("Rejuvenation", main.Slots.Spell(1), "the main's")
        assertNil(alt.Slots.Spell(1), "the alt's")
    end)

    it("an alt's spell goes on the alt's bar only", function()
        local account = {}
        local main = character(account)
        local alt = character(account)

        alt.Slots.Set(7, "Innervate")

        assertNil(main.Slots.Spell(7))
    end)

    it("keeps the button count per character", function()
        local account = {}
        local main = character(account)
        local alt = character(account)

        setCount(main, 14)

        assertEqual(14, main.Slots.Count())
        assertEqual(alt.Slots.DEFAULT_COUNT, alt.Slots.Count())
    end)

    it("seeds a new alt even though the main was seeded", function()
        local account = {}
        character(account)
        local alt = character(account, { class = "PRIEST", knows = { "Flash Heal" } })

        assertEqual("Flash Heal", alt.Slots.Spell(1))
    end)

    it("starts from the list the account shared before, its count and its seeding", function()
        local ns = character(sharedBefore())

        assertNil(ns.Slots.Spell(1), "not seeded over")
        assertEqual("Thorns", ns.Slots.Spell(4))
        assertEqual("Remove Curse", ns.Slots.Spell(6))
        assertEqual(14, ns.Slots.Count())
        for index = 1, ns.Slots.MAX do
            assertTrue(ns.Slots.Spell(index) ~= "Revive", "Revive was given out already")
        end
    end)

    it("splits the list it shared before, so an alt's change stays the alt's", function()
        local account = sharedBefore()
        local main = character(account)
        local alt = character(account)

        alt.Slots.Set(4, "")
        alt.Slots.Set(1, "Regrowth")

        assertEqual("Thorns", main.Slots.Spell(4))
        assertNil(main.Slots.Spell(1))
    end)

    it("leaves the list it shared before for characters yet to log in", function()
        local account = sharedBefore()
        local main = character(account)
        main.Slots.Set(4, "")

        local later = character(account)

        assertEqual("Thorns", later.Slots.Spell(4))
    end)

    it("does not take a list made of another class's spells", function()
        -- A Priest alt knows none of a Druid's spells, so a shared Druid list
        -- is no starting point for it; its own class's set is.
        local ns = character(sharedBefore(), { class = "PRIEST", knows = { "Flash Heal", "Renew" } })

        assertEqual("Flash Heal", ns.Slots.Spell(1))
        assertNil(ns.Slots.Spell(6), "not the Druid's Remove Curse")
        assertEqual(ns.Slots.DEFAULT_COUNT, ns.Slots.Count())
    end)

    it("takes the shared list once, so a slot emptied afterwards stays empty", function()
        local account = sharedBefore()
        local ns, env = character(account)
        ns.Slots.Set(4, "")

        local again = character(account, { saved = env.ClickHealCharDB })

        assertNil(again.Slots.Spell(4))
    end)
end)

describe("slot defaults", function()
    it("starts unlocked, with the player's own row on top", function()
        local ns = loggedIn()
        assertFalse(ns.db.bar.locked)
        assertFalse(ns.db.bar.selfBottom)
    end)
end)

describe("moving a spell to another slot", function()
    local function filled(ns, names)
        for index = 1, ns.Slots.MAX do
            ns.Slots.Set(index, names[index] or "")
        end
    end

    it("slides the ones between along rather than swapping", function()
        -- Dragging row 3 onto row 1 means "put this first". A swap would
        -- send whatever was first down to row 3, which nobody dragging
        -- asked for.
        local ns = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch", "Regrowth" })

        assertTrue(ns.Slots.Move(3, 1))

        assertEqual("Regrowth", ns.Slots.Spell(1))
        assertEqual("Rejuvenation", ns.Slots.Spell(2))
        assertEqual("Healing Touch", ns.Slots.Spell(3))
    end)

    it("slides the other way just as well", function()
        local ns = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch", "Regrowth" })

        ns.Slots.Move(1, 3)

        assertEqual("Healing Touch", ns.Slots.Spell(1))
        assertEqual("Regrowth", ns.Slots.Spell(2))
        assertEqual("Rejuvenation", ns.Slots.Spell(3))
    end)

    it("carries empty slots along like any other", function()
        -- A slot holds nothing as a hole in the table, not an empty string,
        -- so shifting in place would have to special-case every gap.
        local ns = loggedIn()
        filled(ns, { "Rejuvenation", nil, "Regrowth" })

        ns.Slots.Move(3, 1)

        assertEqual("Regrowth", ns.Slots.Spell(1))
        assertEqual("Rejuvenation", ns.Slots.Spell(2))
        assertNil(ns.Slots.Spell(3))
    end)

    it("reports nothing moved when it lands where it started", function()
        local ns = loggedIn()
        filled(ns, { "Rejuvenation" })

        assertFalse(ns.Slots.Move(1, 1))
        assertEqual("Rejuvenation", ns.Slots.Spell(1))
    end)

    it("refuses a slot outside the range, and changes nothing", function()
        local ns = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch" })

        assertFalse(ns.Slots.Move(0, 1))
        assertFalse(ns.Slots.Move(1, ns.Slots.MAX + 1))
        assertFalse(ns.Slots.Move(nil, 1))

        assertEqual("Rejuvenation", ns.Slots.Spell(1), "left alone")
    end)

    it("leaves every slot accounted for, none lost or duplicated", function()
        local ns = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch", "Regrowth", "Thorns" })

        ns.Slots.Move(2, 4)

        local seen = {}
        for index = 1, ns.Slots.MAX do
            local spell = ns.Slots.Spell(index)
            if spell then
                assertNil(seen[spell], spell .. " appears once")
                seen[spell] = true
            end
        end
        assertEqual("Healing Touch", ns.Slots.Spell(4))
    end)
end)
