local helpers = require("helpers")

local FILES = { "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "Row.lua" }
local FILES_WITH_GROUP = { "ClickHeal.lua", "Anchors.lua", "Spells.lua", "Slots.lua", "Row.lua", "Group.lua" }

local function loggedIn()
    local ns, env = helpers.loadAddon(FILES)
    helpers.login(ns, env)
    return ns, env
end

--- Group.lua is what turns a drop's Slots.Set into a written attribute (it is
-- the only thing that knows to wait for combat to end), so the drag-and-drop
-- tests need it loaded alongside Row -- unlike the rest of this file, which
-- tests Row in isolation.
local function loggedInWithGroup()
    local ns, env = helpers.loadAddon(FILES_WITH_GROUP)
    helpers.login(ns, env)
    return ns, env
end

describe("building a row", function()
    it("builds every slot the maximum allows, not just the ones in use", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        assertEqual(ns.Slots.MAX, #row.buttons)
    end)

    it("makes every button a secure action button", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        assertEqual("SecureActionButtonTemplate", row.buttons[1].template)
    end)

    it("binds every button to the unit, once and for all", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party2", env.UIParent)

        for index = 1, ns.Slots.MAX do
            local attrs = helpers.attrs(row.buttons[index])
            assertEqual("spell", attrs.type, "button " .. index .. " casts a spell")
            assertEqual("party2", attrs.unit, "button " .. index .. " is bound to party2")
        end
    end)

    it("gives the row itself a unit attribute for RegisterUnitWatch", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party3", env.UIParent)

        assertEqual("party3", row:GetAttribute("unit"))
    end)

    it("starts with every button hidden, since no spell is applied yet", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        assertFalse(row.buttons[1]:IsShown())
    end)

    it("gives the health bar a texture, or it draws nothing at all", function()
        -- SetStatusBarColor tints whatever texture is set; a StatusBar with
        -- none set draws nothing, so the row would show a name, an empty
        -- gap, and the icons.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        assertEqual("Interface\\TargetingFrame\\UI-StatusBar", row.health:GetStatusBarTexture())
    end)

    it("gives each button its slot index and an icon texture", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        for index = 1, ns.Slots.MAX do
            assertEqual(index, row.buttons[index].slot)
            assertTrue(row.buttons[index].icon ~= nil, "button " .. index .. " has an icon")
        end
    end)

    it("frames every button in gold while the cursor is on it", function()
        -- The action bar's glow was too faint to tell whether the cursor was
        -- on a button at all. Four gold edges in the HIGHLIGHT layer, which
        -- the client shows on mouseover by itself, and 2 pixels thick.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        for index = 1, ns.Slots.MAX do
            local button = row.buttons[index]
            assertNil(button.highlightTexture, "button " .. index .. " has no glow over the gold")
            assertEqual(4, #button.hoverBorder, "button " .. index .. " has four edges")
            for _, edge in ipairs(button.hoverBorder) do
                assertEqual("HIGHLIGHT", edge.drawLayer)
                assertEqual(1, edge.colorTexture[1])
                assertEqual(0.82, edge.colorTexture[2])
                assertEqual(0, edge.colorTexture[3])
                assertTrue(edge.width == 2 or edge.height == 2, "2 pixels thick")
            end
        end
    end)

    it("never registers a button for drag, only for receiving one", function()
        -- RegisterForDrag is for STARTING a drag; wiring it on a button whose
        -- left-click casts a spell risks the drag swallowing that click.
        -- OnReceiveDrag alone is what a drop needs.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        assertNil(row.buttons[1].dragRegistered)
    end)

    it("reaches at least as far as the last button's right edge", function()
        -- WIDTH is Group's layout arithmetic; if it falls short here, every
        -- row Group tiles later has its last button overhanging the next.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)
        local lastButton = row.buttons[ns.Slots.MAX]

        local _, x = lastButton:GetPoint()
        local rightEdge = x + lastButton:GetWidth()

        assertTrue(
            ns.Row.WIDTH >= rightEdge,
            string.format("Row.WIDTH (%d) must reach the last button's right edge (%d)", ns.Row.WIDTH, rightEdge)
        )
    end)
end)

describe("applying spells", function()
    it("writes the spell a slot holds", function()
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)
        assertEqual("Regrowth", helpers.attrs(row.buttons[1]).spell)
    end)

    it("never rewrites the unit while doing so", function()
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)
        assertEqual("party1", helpers.attrs(row.buttons[1]).unit)
    end)

    it("shows only the configured number of buttons", function()
        local ns, env = loggedIn()
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(2, "Rejuvenation")
        ns.Slots.Set(3, "Remove Curse")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)
        assertTrue(row.buttons[1]:IsShown())
        assertTrue(row.buttons[2]:IsShown())
        assertFalse(row.buttons[3]:IsShown(), "slot 3 is past the count")
    end)

    it("hides an empty slot inside the count", function()
        -- A button that looks pressable and does nothing is the same failure
        -- as one wired to a spell that does not exist.
        local ns, env = loggedIn()
        ns.charDb.slots = 3
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(3, "Remove Curse")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)
        assertFalse(row.buttons[2]:IsShown())
    end)

    it("clears the spell attribute of a slot that was emptied", function()
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        ns.Slots.Set(1, "")
        ns.Row.ApplySpells(row)

        assertNil(helpers.attrs(row.buttons[1]).spell)
    end)

    it("shows the spell's own icon", function()
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)

        assertEqual(136085, row.buttons[1].icon:GetTexture())
        assertTrue(row.buttons[1].icon:IsShown())
    end)

    it("hides a slot holding a spell the player has not learned", function()
        -- The bar is a row of icons, and a spell the client will not draw an
        -- icon for has nothing to put there. Hiding it is also what keeps the
        -- icons that remain sitting together.
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Tranquility")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)

        assertFalse(row.buttons[1]:IsShown())
        assertNil(helpers.attrs(row.buttons[1]).spell, "and it must not stay castable")
    end)

    it("closes the gap a hidden slot leaves, rather than laying out around it", function()
        -- Buttons are created at a fixed offset per slot index, so a hidden
        -- slot in the middle would otherwise leave a hole.
        local ns, env = loggedIn()
        ns.charDb.slots = 3
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(2, "Tranquility")
        ns.Slots.Set(3, "Remove Curse")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)

        assertFalse(row.buttons[2]:IsShown())

        local _, firstX = row.buttons[1]:GetPoint()
        local _, thirdX = row.buttons[3]:GetPoint()
        assertEqual(
            row.buttons[1]:GetWidth() + ns.Row.BUTTON_GAP,
            thirdX - firstX,
            "slot 3 must sit where slot 2 would have been"
        )
    end)

    it("puts Frost Armor on your own row only, with no gap on the party's", function()
        -- Frost Armor goes on the caster whichever row is clicked, so on a
        -- party member's row it would only look like it does something for
        -- them.
        local ns, env = loggedIn()
        env.units.player.class = "MAGE"
        env.__spells["Arcane Intellect"] = true
        env.__spells["Frost Armor"] = true
        ns.charDb.slots = 3
        ns.Slots.Set(1, "Arcane Intellect")
        ns.Slots.Set(2, "Frost Armor")
        ns.Slots.Set(3, "Remove Curse")
        local theirs = ns.Row.Create("party1", env.UIParent)
        local mine = ns.Row.Create("player", env.UIParent)

        ns.Row.ApplySpells(theirs)
        ns.Row.ApplySpells(mine)

        assertFalse(theirs.buttons[2]:IsShown(), "not on the party's row")
        assertNil(helpers.attrs(theirs.buttons[2]).spell, "and not castable there")
        local _, firstX = theirs.buttons[1]:GetPoint()
        local _, thirdX = theirs.buttons[3]:GetPoint()
        assertEqual(theirs.buttons[1]:GetWidth() + ns.Row.BUTTON_GAP, thirdX - firstX,
            "slot 3 must sit where slot 2 would have been")

        assertTrue(mine.buttons[2]:IsShown(), "on your own")
        assertEqual("Frost Armor", helpers.attrs(mine.buttons[2]).spell)
    end)

    it("leaves Innervate off the row of someone without mana, with no gap", function()
        local ns, env = loggedIn()
        env.__spells["Innervate"] = true
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Innervate")
        ns.Slots.Set(2, "Rejuvenation")
        local row = ns.Row.Create("party1", env.UIParent)

        for class, shown in pairs({ WARRIOR = false, ROGUE = false, DRUID = true, PRIEST = true }) do
            env.units.party1.class = class
            ns.Row.ApplySpells(row)
            assertEqual(shown, row.buttons[1]:IsShown(), class)
            assertEqual(shown and "Innervate" or nil, row.buttons[1]:GetAttribute("spell"), class)
            assertTrue(row.buttons[2]:IsShown(), class)
            local _, x = row.buttons[2]:GetPoint(1)
            local _, first = row.buttons[1]:GetPoint(1)
            if not shown then
                assertEqual(first, x, class .. ": the next button closes up")
            end
        end

        -- A client that will not say the class yet costs nobody the button.
        env.units.party1.class = nil
        ns.Row.ApplySpells(row)
        assertTrue(row.buttons[1]:IsShown())
    end)

    it("leaves a resurrection off your own row, with no gap where it was", function()
        -- Rebirth and Revive cannot target the caster, so on your own row
        -- Remove Curse moves up next to Regrowth.
        local ns, env = loggedIn()
        env.__spells["Rebirth"] = true
        env.__spellTextures["Rebirth"] = 136080
        ns.charDb.slots = 3
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(2, "Rebirth")
        ns.Slots.Set(3, "Remove Curse")
        local row = ns.Row.Create("player", env.UIParent)

        ns.Row.ApplySpells(row)

        assertFalse(row.buttons[2]:IsShown())
        assertNil(helpers.attrs(row.buttons[2]).spell, "and it must not stay castable")

        local _, firstX = row.buttons[1]:GetPoint()
        local _, thirdX = row.buttons[3]:GetPoint()
        assertEqual(
            row.buttons[1]:GetWidth() + ns.Row.BUTTON_GAP,
            thirdX - firstX,
            "slot 3 must sit where slot 2 would have been"
        )
    end)

    it("still offers a resurrection on a party member's row", function()
        local ns, env = loggedIn()
        env.__spells["Revive"] = true
        env.__spellTextures["Revive"] = 132132
        ns.Slots.Set(1, "Revive")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)

        assertTrue(row.buttons[1]:IsShown())
        assertEqual("Revive", helpers.attrs(row.buttons[1]).spell)
    end)

    it("does not size your row for a resurrection it left off the end", function()
        local ns, env = loggedIn()
        env.__spells["Revive"] = true
        env.__spellTextures["Revive"] = 132132
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(2, "Revive")
        local mine = ns.Row.Create("player", env.UIParent)
        local theirs = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(mine)
        ns.Row.ApplySpells(theirs)

        assertTrue(mine:GetWidth() < theirs:GetWidth(), "one button narrower")
    end)

    it("keeps a known spell visible even when its icon cannot be looked up", function()
        -- Whether a button appears is decided by whether the player knows the
        -- spell, never by whether an icon lookup happened to succeed. On a
        -- client with no texture API at all the second rule would empty the
        -- whole bar, which is the one outcome that leaves a healer with
        -- nothing to click.
        local ns, env = loggedIn()
        env.C_Spell.GetSpellTexture = nil
        ns.Slots.Set(1, "Regrowth")
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)

        assertTrue(row.buttons[1]:IsShown())
        assertEqual("Regrowth", helpers.attrs(row.buttons[1]).spell)
        assertEqual(
            "Interface\\Icons\\INV_Misc_QuestionMark",
            row.buttons[1].icon:GetTexture()
        )
    end)

    it("gives back exactly the width of a button it stops showing", function()
        -- Measured as a difference rather than against a computed total, so
        -- this says what it means -- a hidden button costs the row its own
        -- width -- without restating Row.WIDTH's arithmetic and agreeing
        -- with itself.
        local ns, env = loggedIn()
        ns.charDb.slots = 3
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(2, "Rejuvenation")
        ns.Slots.Set(3, "Remove Curse")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        local threeButtons = row:GetWidth()

        ns.Slots.Set(2, "Tranquility")
        ns.Row.ApplySpells(row)

        assertEqual(
            threeButtons - (row.buttons[1]:GetWidth() + ns.Row.BUTTON_GAP),
            row:GetWidth()
        )
    end)

    it("hides the icon for an empty slot", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.ApplySpells(row)

        assertFalse(row.buttons[1].icon:IsShown())
    end)

    it("applies the standard border crop to every button's icon", function()
        -- The idiom every action bar uses: without it, a default spell icon's
        -- own border shows up doubled, next to this button's.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        assertEqual(
            "0.07, 0.93, 0.07, 0.93",
            table.concat(row.buttons[1].icon.texCoord, ", ")
        )
    end)

    -- PreClick's click-suppression trick nils `type` out for the span of one
    -- click. If PostClick ever left it that way -- a stranded stash, present
    -- or future -- a button that can never cast again is the worst outcome
    -- this addon has, and every ApplyAll is a free chance to notice and fix it.
    it("restores a stranded type attribute on a slot holding a spell", function()
        local ns, env = loggedIn()
        ns.Slots.Set(1, "Regrowth")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        row.buttons[1]:SetAttribute("type", nil)
        ns.Row.ApplySpells(row)

        assertEqual("spell", helpers.attrs(row.buttons[1]).type)
    end)

    it("restores a stranded type attribute on an empty slot too", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        row.buttons[1]:SetAttribute("type", nil)
        ns.Row.ApplySpells(row)

        assertEqual("spell", helpers.attrs(row.buttons[1]).type)
    end)
end)

describe("dropping a spell onto a button", function()
    it("stores the dropped spell in the button's slot, applies it, and clears the cursor", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        env.__cursor = { "spell", 5, "spell" }

        row.buttons[2].scripts.OnReceiveDrag(row.buttons[2])

        assertEqual("Regrowth", ns.Slots.Spell(2))
        assertEqual("Regrowth", helpers.attrs(row.buttons[2]).spell)
        assertNil(env.__cursor)
    end)

    it("does nothing at all, and leaves the cursor alone, for a non-spell drop", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        env.__cursor = { "item", 6948 }

        row.buttons[2].scripts.OnReceiveDrag(row.buttons[2])

        assertEqual("Healing Touch", ns.Slots.Spell(2), "the seeded spell is untouched")
        assertTrue(env.__cursor ~= nil, "the item is still on the cursor")
    end)

    it("prints the unlearned-spell warning that Slots.Set returns", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        env.__cursor = { "spell", 7, "spell" }

        row.buttons[3].scripts.OnReceiveDrag(row.buttons[3])

        assertEqual("Tranquility", ns.Slots.Spell(3))
        assertMatch("Tranquility", helpers.printed(env))
    end)

    it("stores the spell during combat but leaves the attribute unwritten until combat ends", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")

        env.__setCombat(true)
        env.__cursor = { "spell", 5, "spell" }
        row.buttons[2].scripts.OnReceiveDrag(row.buttons[2])

        assertEqual("Regrowth", ns.Slots.Spell(2), "stored despite combat")
        assertEqual(
            "Healing Touch",
            helpers.attrs(row.buttons[2]).spell,
            "not written yet -- the seeded spell is still there while combat is active"
        )

        env.__setCombat(false)

        assertEqual(
            "Regrowth",
            helpers.attrs(row.buttons[2]).spell,
            "applied the moment combat ends"
        )
    end)
end)

describe("clicking a spell onto a button", function()
    -- Most players assign a spell by clicking it in the spellbook, then
    -- clicking the button, not by dragging it. That is an ordinary click,
    -- which PreClick/PostClick intercept: nil the secure `type` attribute
    -- out for this one click, then restore it once the click has passed.

    it("assigns the spell and suppresses the cast when the cursor holds one", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        local button = row.buttons[2]
        env.__cursor = { "spell", 5, "spell" }

        button.scripts.PreClick(button)
        assertNil(button:GetAttribute("type"), "the secure handler must not cast on this click")

        button.scripts.PostClick(button)

        assertEqual("spell", button:GetAttribute("type"), "restored for the next real click")
        assertEqual("Regrowth", ns.Slots.Spell(2))
        assertEqual("Regrowth", helpers.attrs(button).spell)
    end)

    it("casts normally and assigns nothing when the cursor is empty", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        local button = row.buttons[2]
        env.__cursor = nil

        button.scripts.PreClick(button)
        assertEqual("spell", button:GetAttribute("type"), "an ordinary click must still be able to cast")

        button.scripts.PostClick(button)

        assertEqual("spell", button:GetAttribute("type"))
        assertEqual("Healing Touch", ns.Slots.Spell(2), "the seeded spell is untouched")
    end)

    it("casts normally and assigns nothing when the click lands during combat", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        local button = row.buttons[2]

        env.__setCombat(true)
        env.__cursor = { "spell", 5, "spell" }

        button.scripts.PreClick(button)
        assertEqual(
            "spell",
            button:GetAttribute("type"),
            "attributes cannot be written in combat, so the click must cast normally"
        )

        button.scripts.PostClick(button)

        assertEqual("spell", button:GetAttribute("type"))
        assertEqual("Healing Touch", ns.Slots.Spell(2), "nothing was assigned")
    end)

    it("clears the stash so a later ordinary click cannot replay the assignment", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        local button = row.buttons[3]
        -- Slot 7 is "Tranquility", unlearned, so a successful assignment
        -- prints a warning -- which is what makes a replay observable: the
        -- stored value would be identical either way, but a second print
        -- would not be.
        env.__cursor = { "spell", 7, "spell" }

        button.scripts.PreClick(button)
        button.scripts.PostClick(button)
        local _, firstCount = helpers.printed(env):gsub("Tranquility", "Tranquility")

        -- A second, ordinary click: nothing on the cursor this time. If the
        -- stash from the first click were still set, PostClick would find it
        -- and replay the assignment -- and its warning -- a second time.
        env.__cursor = nil
        button.scripts.PreClick(button)
        button.scripts.PostClick(button)
        local _, secondCount = helpers.printed(env):gsub("Tranquility", "Tranquility")

        assertEqual(firstCount, secondCount, "the warning must not print a second time")
        assertEqual("spell", button:GetAttribute("type"))
    end)

    it("clears the stash even if the shared assignment throws, before a later combat click can exploit it", function()
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        local button = row.buttons[3]
        -- Slot 7 is "Tranquility", unlearned, so assignSpellToSlot reaches
        -- its last call site, ns.Print(message) -- the one this test makes
        -- throw. Everything before it (Slots.Set, ClearCursor, ApplyAll,
        -- SettingsPanel.Refresh) has already run by the time it fires.
        env.__cursor = { "spell", 7, "spell" }

        button.scripts.PreClick(button)
        assertEqual("Tranquility", button.pendingAssign)

        local originalPrint = env.print
        env.print = function() error("boom") end

        local ok = pcall(button.scripts.PostClick, button)
        env.print = originalPrint

        assertFalse(ok, "the forced error must actually have propagated out of PostClick")
        assertNil(button.pendingAssign, "the stash must not survive the throw")
        assertEqual("Tranquility", ns.Slots.Spell(3), "Slots.Set itself had already run before the throw")

        -- A later, ordinary click landing mid-fight must find nothing left
        -- to exploit: no attribute write, no assignment.
        env.__setCombat(true)
        env.__cursor = nil
        local typeBefore = button:GetAttribute("type")

        button.scripts.PreClick(button)
        button.scripts.PostClick(button)

        assertEqual(typeBefore, button:GetAttribute("type"), "no attribute write happened")
        assertEqual("Tranquility", ns.Slots.Spell(3), "no further assignment ran")
    end)

    it("PostClick's own combat guard refuses to act, and still clears the stash", function()
        -- Contrived: PreClick already refuses to stash anything while in
        -- combat, so PostClick should never see a stash and be in combat at
        -- the same time from any path the addon itself takes. It must not
        -- lean on that alone.
        local ns, env = loggedInWithGroup()
        local row = helpers.rowFor(ns, "party1")
        local button = row.buttons[2]

        button.pendingAssign = "Regrowth"
        env.__setCombat(true)
        local typeBefore = button:GetAttribute("type")

        button.scripts.PostClick(button)

        assertEqual(typeBefore, button:GetAttribute("type"), "no attribute write in combat")
        assertNil(button.pendingAssign, "the stash is cleared regardless")
        assertEqual("Healing Touch", ns.Slots.Spell(2), "no assignment ran")
    end)
end)

describe("refreshing a row", function()
    it("shows the unit's name", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        assertEqual("Borgir", row.name:GetText())
    end)

    it("scales the health bar to the unit's maximum", function()
        local ns, env = loggedIn()
        env.units.party1.health = 30
        env.units.party1.healthMax = 120
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        local low, high = row.health:GetMinMaxValues()
        assertEqual(0, low)
        assertEqual(120, high)
        assertEqual(30, row.health:GetValue())
    end)

    it("writes the hit points on the health bar", function()
        local ns, env = loggedIn()
        env.units.party1.health = 30
        env.units.party1.healthMax = 120
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        assertEqual("30 / 120", row.health.text:GetText())
    end)

    it("shows mana, with its number, under the health bar", function()
        local ns, env = loggedIn()
        env.units.party2.mana, env.units.party2.manaMax = 300, 500
        local row = ns.Row.Create("party2", env.UIParent)

        ns.Row.Refresh(row)
        assertEqual(300, row.power:GetValue())
        assertEqual("300 / 500", row.power.text:GetText())
    end)

    it("shows rage or energy for someone without mana, health as tall as ever", function()
        local ns, env = loggedIn()
        env.C_Texture = { GetAtlasInfo = function() return {} end }
        env.units.party1.power = { kind = 1, token = "RAGE", current = 20, max = 100 }
        local warrior = ns.Row.Create("party1", env.UIParent)
        local mage = ns.Row.Create("party2", env.UIParent)

        ns.Row.Refresh(warrior)
        ns.Row.Refresh(mage)
        assertEqual("20 / 100", warrior.power.text:GetText())
        assertEqual("UI-HUD-UnitFrame-Party-PortraitOn-Bar-Rage", warrior.power:GetStatusBarTexture())
        assertEqual(mage.health:GetHeight(), warrior.health:GetHeight())

        env.units.party1.power = { kind = 3, token = "ENERGY", current = 60, max = 100 }
        ns.Row.Refresh(warrior)
        assertEqual("UI-HUD-UnitFrame-Party-PortraitOn-Bar-Energy", warrior.power:GetStatusBarTexture())
    end)

    it("shows a druid's mana in Bear Form, not the rage", function()
        local ns, env = loggedIn()
        env.units.player.mana, env.units.player.manaMax = 300, 500
        env.units.player.power = { kind = 1, token = "RAGE", current = 20, max = 100 }
        local row = ns.Row.Create("player", env.UIParent)

        ns.Row.Refresh(row)
        assertEqual("300 / 500", row.power.text:GetText())
    end)

    it("targets the person when their unit frame is clicked", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party2", env.UIParent)
        local click = row.targetButton

        assertEqual("SecureUnitButtonTemplate", click.template)
        assertEqual("party2", click:GetAttribute("unit"))
        assertEqual("target", click:GetAttribute("*type1"))
        assertEqual("LeftButtonUp", table.concat(click.clickRegistrations, " "))
        assertTrue(click:GetParent() == row.unitFrame, "gone when the frame is")
        assertTrue(click.mouseEnabled)
    end)

    it("draws no unit frame on a row beside Blizzard's own", function()
        local ns, env = loggedIn()
        ns.db.bar.attached = true
        local row = ns.Row.Create("party2", env.UIParent)
        ns.Row.ApplySpells(row)

        ns.Row.Refresh(row)
        assertFalse(row.unitFrame:IsShown())
    end)

    it("survives a client that will not say how much mana there is", function()
        local ns, env = loggedIn()
        function env.UnitPowerMax() return env.__secret() end
        local mage = ns.Row.Create("party2", env.UIParent)
        local warrior = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(mage)
        ns.Row.Refresh(warrior)
        assertEqual("MANA", mage.power.shows.art:upper())
        assertEqual("RAGE", warrior.power.shows.art:upper())
        assertEqual("", mage.power.text:GetText())
    end)

    it("uses Blizzard's art, with a green health bar and a class-coloured name", function()
        local ns, env = loggedIn()
        env.C_Texture = { GetAtlasInfo = function() return {} end }
        local row = ns.Row.Create("party2", env.UIParent)

        ns.Row.Refresh(row)
        assertEqual("UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health", row.health:GetStatusBarTexture())
        assertTrue(row.name.textColor ~= nil)
    end)

    it("leaves a full-strength row alone", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        assertEqual(1, row:GetAlpha())
    end)
end)

describe("dimming a row you cannot usefully click", function()
    -- Clicking a heal on someone dead or out of range burns a global cooldown
    -- and returns nothing at all.

    it("dims a dead unit", function()
        local ns, env = loggedIn()
        env.units.party1.dead = true
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        -- The row's fade and the button's together: a dead unit's heals are
        -- faded one by one, so their resurrection can stay bright.
        assertTrue(row:GetAlpha() * row.buttons[1]:GetAlpha() < 1)
    end)

    it("dims an offline unit", function()
        local ns, env = loggedIn()
        env.units.party1.connected = false
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        assertTrue(row:GetAlpha() < 1)
    end)

    it("dims a unit out of range", function()
        local ns, env = loggedIn()
        env.units.party1.inRange = false
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        assertTrue(row:GetAlpha() < 1)
    end)

    it("brightens again when the unit comes back into range", function()
        local ns, env = loggedIn()
        env.units.party1.inRange = false
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.Refresh(row)

        env.units.party1.inRange = true
        ns.Row.Refresh(row)

        assertEqual(1, row:GetAlpha())
    end)

    it("treats a unit that cannot be range-checked as reachable", function()
        -- UnitInRange returns false, false -- not "false, true" -- for a unit
        -- the client cannot range-check at all, notably "player" while solo.
        -- That is "unknown", not "out of range", and must not read as one.
        local ns, env = loggedIn()
        env.units.party1.checkedRange = false
        local row = ns.Row.Create("party1", env.UIParent)

        ns.Row.Refresh(row)
        assertEqual(1, row:GetAlpha())
    end)

    it("survives a unit that is not there at all", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party4", env.UIParent)
        -- Only the UnitExists guard returning early leaves these alone; any
        -- code path past it would reset them to (0, 1) and 0.
        row.health:SetMinMaxValues(0, 999)
        row.health:SetValue(555)

        ns.Row.Refresh(row)

        assertEqual("", row.name:GetText())
        local low, high = row.health:GetMinMaxValues()
        assertEqual(0, low)
        assertEqual(999, high, "the guard must return before touching the health bar")
        assertEqual(555, row.health:GetValue())
    end)
end)

describe("a resurrection on a dead unit's row", function()
    -- A dead unit's heals do nothing, so they fade -- but a resurrection is
    -- the one spell that does something now, and fading it with the rest
    -- hides the button the healer is reaching for.
    local function withRevive(env, ns)
        env.__spells["Revive"] = true
        env.__spellTextures["Revive"] = 132132
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Rejuvenation")
        ns.Slots.Set(2, "Revive")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    -- How bright a button looks: the row's fade and its own, together.
    local function shown(row, index)
        return row:GetAlpha() * row.buttons[index]:GetAlpha()
    end

    it("stays bright while the heals beside it fade", function()
        local ns, env = loggedIn()
        local row = withRevive(env, ns)
        env.units.party1.dead = true

        ns.Row.Refresh(row)

        assertEqual(1, shown(row, 2), "Revive")
        assertTrue(shown(row, 1) < 1, "Rejuvenation")
    end)

    it("fades the name and health bar with the heals", function()
        local ns, env = loggedIn()
        local row = withRevive(env, ns)
        env.units.party1.dead = true

        ns.Row.Refresh(row)

        assertTrue(row:GetAlpha() * row.unitFrame:GetAlpha() < 1, "name")
        assertTrue(row.health:GetParent() == row.unitFrame, "health")
    end)

    it("is judged by its own reach, not by the row's", function()
        -- UnitInRange measures a heal's reach. Whether the resurrection
        -- reaches is its own spell's question, answered on its icon.
        local ns, env = loggedIn()
        local row = withRevive(env, ns)
        env.units.party1.dead = true
        env.units.party1.inRange = false

        ns.Row.Refresh(row)

        assertEqual(1, shown(row, 2))
    end)

    it("darkens its icon when the resurrection cannot reach the body", function()
        local ns, env = loggedIn()
        local row = withRevive(env, ns)
        env.units.party1.dead = true
        env.__spellRanges["Revive:party1"] = false

        ns.Row.Refresh(row)

        assertTrue(row.buttons[2].icon.vertexColor[1] < 1)
    end)

    it("fades with everything else for someone offline", function()
        local ns, env = loggedIn()
        local row = withRevive(env, ns)
        env.units.party1.dead = true
        env.units.party1.connected = false

        ns.Row.Refresh(row)

        assertTrue(shown(row, 2) < 1)
    end)

    it("gives the heals back once they are raised", function()
        local ns, env = loggedIn()
        local row = withRevive(env, ns)
        env.units.party1.dead = true
        ns.Row.Refresh(row)

        env.units.party1.dead = false
        ns.Row.Refresh(row)

        assertEqual(1, shown(row, 1), "Rejuvenation")
        assertEqual(1, shown(row, 2), "Revive")
        assertEqual(1, row.unitFrame:GetAlpha())
        assertEqual(1, row.health:GetAlpha())
    end)

    it("covers every class's resurrection, and nothing cast on the living", function()
        local ns = loggedIn()

        for _, spell in ipairs({ "Rebirth", "Revive", "Resurrection", "Redemption", "Ancestral Spirit" }) do
            assertTrue(ns.Spells.IsResurrection(spell), spell)
        end
        -- A warlock stones the living, so it is no help to the dead.
        assertFalse(ns.Spells.IsResurrection("Soulstone Resurrection"))
        assertFalse(ns.Spells.IsResurrection("Rejuvenation"))
        assertFalse(ns.Spells.IsResurrection(nil))
    end)
end)

describe("refreshing a row on a client that treats a value as secret", function()
    -- A client can hand tainted code (ours) a "secret" value: the API call
    -- that produced it succeeds, but branching on the result -- `if x then`,
    -- `not x`, `x or y` -- raises. Lua itself has no way to build a value
    -- that raises when its truthiness is tested, so these tests stand in for
    -- that by making the stubbed API call itself raise instead. Row.Reachable
    -- (see Row.lua) routes both shapes of failure through the same pcall, so
    -- this is exercising the real fallback path even though the trigger
    -- looks different from the one the game uses.

    it("does not error, and does not dim, when UnitInRange itself raises", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)
        env.UnitInRange = function() error("secret boolean value") end

        local ok = pcall(ns.Row.Refresh, row)

        assertTrue(ok, "Refresh must not propagate the raise")
        assertEqual(1, row:GetAlpha(), "cannot tell must not read as out of range")
    end)

    it("still dims a dead unit when UnitInRange raises", function()
        -- Range being unavailable must not cost the dead/offline dimming
        -- that does not depend on it -- the whole reason dead/offline and
        -- range are checked independently in Row.Reachable.
        local ns, env = loggedIn()
        env.units.party1.dead = true
        local row = ns.Row.Create("party1", env.UIParent)
        env.UnitInRange = function() error("secret boolean value") end

        ns.Row.Refresh(row)

        assertTrue(row:GetAlpha() * row.buttons[1]:GetAlpha() < 1, "a dead unit must still dim")
    end)

    it("still dims an offline unit when UnitInRange raises", function()
        local ns, env = loggedIn()
        env.units.party1.connected = false
        local row = ns.Row.Create("party1", env.UIParent)
        env.UnitInRange = function() error("secret boolean value") end

        ns.Row.Refresh(row)

        assertTrue(row:GetAlpha() < 1, "an offline unit must still dim")
    end)

    it("does not crash when UnitHealthMax raises", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)
        env.UnitHealthMax = function() error("secret number value") end

        local ok = pcall(ns.Row.Refresh, row)

        assertTrue(ok, "Refresh must not propagate the raise")
    end)

    it("fills the row in anyway when UnitExists raises", function()
        -- Blanking a row for someone who is in fact standing there costs the
        -- healer a player they could have clicked; filling one in for someone
        -- who has left costs a stale name until the next roster event. So a
        -- unit we cannot check at all reads as present.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)
        env.UnitExists = function() error("secret boolean value") end

        local ok = pcall(ns.Row.Refresh, row)

        assertTrue(ok, "Refresh must not propagate the raise")
        assertTrue(row.name:GetText() ~= "", "the row must not blank itself")
    end)
end)

describe("which clicks a spell button asks for", function()
    it("registers for the button going down as well as coming up", function()
        -- Registered for "AnyUp" alone, these buttons did not cast at all.
        -- In-game tracing showed why: every hook fired, and the attributes
        -- read type=spell spell=Rejuvenation unit=player at click time, but
        -- only ever with down=false. The client performs the action on the
        -- press, not the release, so a button that never asks for the press
        -- hands the secure handler nothing it will act on.
        --
        -- The stub cannot reproduce that refusal -- it has no secure
        -- handler -- so this asserts the registration itself, which is the
        -- part that was wrong and the part a later tidy-up would undo.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        local registered = {}
        for _, click in ipairs(row.buttons[1].clickRegistrations or {}) do
            registered[click] = true
        end

        assertTrue(registered.AnyDown, "must ask for the press, which is what casts")
        assertTrue(registered.AnyUp, "and keep the release, for clients that act on it")
    end)
end)

describe("the cooldown sweep on a button", function()
    local function armed(env, ns, slot, spell)
        ns.Slots.Set(slot, spell)
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("draws the sweep the client reports for the button's own spell", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 100, duration = 1.5, isEnabled = true }

        ns.Row.RefreshCooldowns(row)

        local start, duration = row.buttons[1].cooldown:GetCooldownTimes()
        assertEqual(100, start)
        assertEqual(1.5, duration)
    end)

    it("counts down in numbers that fit the icon, whatever its size", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        for _, size in ipairs({ 22, 48 }) do
            ns.db.bar.iconSize = size
            ns.Row.ApplySpells(row)
            local font = env[row.buttons[1].cooldown.countdownFont]
            -- "1:38" is about 1.8 times as wide as its font is high.
            assertTrue(font.height * 1.8 <= size, "too wide at " .. size)
            assertTrue(font.height >= size / 3, "too small at " .. size)
        end
    end)

    it("clears the sweep once the spell is off cooldown", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 100, duration = 1.5, isEnabled = true }
        ns.Row.RefreshCooldowns(row)

        env.__spellCooldowns["Rejuvenation"] = nil
        ns.Row.RefreshCooldowns(row)

        local start, duration = row.buttons[1].cooldown:GetCooldownTimes()
        assertEqual(0, start, "a stale sweep would sit there for good")
        assertEqual(0, duration)
    end)

    -- A spell used and waiting for its cooldown to start: Rebirth until the
    -- dead accept it, Prowl until it ends. Drawn as nothing, a Rebirth just
    -- cast read as ready on every row until the target accepted.
    it("holds a used spell's sweep full while its cooldown waits to start", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 0, duration = 1800, isEnabled = false }

        ns.Row.RefreshCooldowns(row)

        local cooldown = row.buttons[1].cooldown
        local start, duration = cooldown:GetCooldownTimes()
        assertEqual(env.__now, start)
        assertEqual(1800, duration)
        assertTrue(cooldown.paused, "held, not counting down")
    end)

    it("takes the spell's own cooldown when the waiting one gives no length", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellIDsByName["Rejuvenation"] = 774
        env.__baseCooldowns[774] = 1800000
        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 0, duration = 0, isEnabled = false }

        ns.Row.RefreshCooldowns(row)

        local _, duration = row.buttons[1].cooldown:GetCooldownTimes()
        assertEqual(1800, duration)
        assertTrue(row.buttons[1].cooldown.paused)
    end)

    it("draws no sweep for a waiting cooldown of no known length", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 0, duration = 0, isEnabled = false }

        ns.Row.RefreshCooldowns(row)

        local _, duration = row.buttons[1].cooldown:GetCooldownTimes()
        assertEqual(0, duration)
    end)

    it("lets the sweep run once the waiting cooldown starts", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 0, duration = 1800, isEnabled = false }
        ns.Row.RefreshCooldowns(row)

        env.__spellCooldowns["Rejuvenation"] =
            { startTime = 1200, duration = 1800, isEnabled = true }
        ns.Row.RefreshCooldowns(row)

        local cooldown = row.buttons[1].cooldown
        local start, duration = cooldown:GetCooldownTimes()
        assertEqual(1200, start)
        assertEqual(1800, duration)
        assertFalse(cooldown.paused)
    end)

    it("draws no sweep when the client will not disclose the numbers", function()
        -- The live crash of 2026-09-20, which ran 37 times before it was
        -- reported. `start and duration` waved both secret numbers straight
        -- through, because a secret number is truthy; `duration > 0` was what
        -- raised, and it took out every later button on every later row.
        -- On a client with no duration object to fall back on.
        local ns, env = loggedIn()
        env.C_Spell.GetSpellCooldownDuration = nil
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellCooldowns["Rejuvenation"] = {
            startTime = env.__secret(),
            duration = env.__secret(),
            isEnabled = true,
            isActive = true,
        }

        local ok, err = pcall(ns.Row.RefreshCooldowns, row)

        assertTrue(ok, "a withheld cooldown must cost the sweep, not the "
            .. "refresh: " .. tostring(err))
        local _, duration = row.buttons[1].cooldown:GetCooldownTimes()
        assertEqual(0, duration, "and nothing may be drawn from a number it "
            .. "was never allowed to read")
    end)

    -- In combat Forever keeps every cooldown's numbers secret from addons,
    -- so a button drawn only from them read as ready all fight: Innervate,
    -- reported 2026-12-10. Whether one is running is never secret, and the
    -- game hands the length over inside an object the widget reads itself.
    it("draws a withheld cooldown from the game's own duration object", function()
        local ns, env = loggedIn()
        env.__spells["Innervate"] = true
        env.units.party1.class = "DRUID"
        local row = armed(env, ns, 1, "Innervate")
        local running = {}
        env.__cooldownDurations["Innervate"] = running
        env.__spellCooldowns["Innervate"] = {
            startTime = env.__secret(),
            duration = env.__secret(),
            isEnabled = true,
            isActive = true,
        }

        ns.Row.RefreshCooldowns(row)

        assertTrue(row.buttons[1].cooldown.cooldownDurationObject == running,
            "the sweep comes from the game's object, not the numbers")
    end)

    it("clears a withheld cooldown the game says is not running", function()
        local ns, env = loggedIn()
        env.__spells["Innervate"] = true
        env.units.party1.class = "DRUID"
        local row = armed(env, ns, 1, "Innervate")
        env.__cooldownDurations["Innervate"] = {}
        env.__spellCooldowns["Innervate"] = {
            startTime = env.__secret(),
            duration = env.__secret(),
            isEnabled = true,
            isActive = true,
        }
        ns.Row.RefreshCooldowns(row)

        env.__spellCooldowns["Innervate"].isActive = false
        ns.Row.RefreshCooldowns(row)

        local cooldown = row.buttons[1].cooldown
        assertNil(cooldown.cooldownDurationObject)
        local _, duration = cooldown:GetCooldownTimes()
        assertEqual(0, duration)
    end)

    it("holds a waiting spell full in combat, when its length is withheld", function()
        -- A Rebirth cast mid-fight, waiting for the dead to accept. The game
        -- says what a secret number is (`type` gives "number"); comparing it
        -- is what raises, and that took the held sweep with it.
        local ns, env = loggedIn()
        env.type = function(value)
            if tostring(value) == "<secret number>" then
                return "number"
            end
            return type(value)
        end
        local row = armed(env, ns, 1, "Rejuvenation")
        env.__spellIDsByName["Rejuvenation"] = 774
        env.__baseCooldowns[774] = 1800000
        env.__spellCooldowns["Rejuvenation"] = {
            startTime = env.__secret(),
            duration = env.__secret(),
            isEnabled = false,
            isActive = false,
        }

        ns.Row.RefreshCooldowns(row)

        local cooldown = row.buttons[1].cooldown
        local _, duration = cooldown:GetCooldownTimes()
        assertEqual(1800, duration, "the spell's own cooldown, held full")
        assertTrue(cooldown.paused)
    end)

    it("keeps refreshing the rest of the row past a withheld cooldown", function()
        -- The damage was never one icon. RefreshCooldowns walks every slot in
        -- one loop, so raising on slot 1 meant slots 2..8 were never reached.
        local ns, env = loggedIn()
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Rejuvenation")
        ns.Slots.Set(2, "Healing Touch")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        env.__spellCooldowns["Rejuvenation"] = {
            startTime = env.__secret(),
            duration = env.__secret(),
            isEnabled = true,
        }
        env.__spellCooldowns["Healing Touch"] =
            { startTime = 100, duration = 1.5, isEnabled = true }

        ns.Row.RefreshCooldowns(row)

        local start, duration = row.buttons[2].cooldown:GetCooldownTimes()
        assertEqual(100, start, "slot 2 is past the unreadable one and must "
            .. "still get its sweep")
        assertEqual(1.5, duration)
    end)

    it("still builds a working button when the client has no cooldown template", function()
        -- The sweep is decoration; casting is the point. This client family
        -- has already dropped APIs the addon expected, and an unknown
        -- template raises rather than returning nil, so losing the template
        -- must cost the sweep and nothing else.
        local ns, env = loggedIn()
        env.__missingTemplates["CooldownFrameTemplate"] = true

        local row = armed(env, ns, 1, "Rejuvenation")

        assertEqual("Rejuvenation", row.buttons[1]:GetAttribute("spell"))
        assertEqual("spell", row.buttons[1]:GetAttribute("type"))
        assertNil(row.buttons[1].cooldown, "no template means no sweep frame")

        local ok = pcall(ns.Row.RefreshCooldowns, row)
        assertTrue(ok, "and refreshing must not trip over its absence")
    end)
end)

describe("dimming an icon its spell cannot reach", function()
    local function armed(env, ns, spells)
        ns.charDb.slots = #spells
        for index, spell in ipairs(spells) do
            ns.Slots.Set(index, spell)
        end
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("dims the icon of a spell that cannot reach the unit", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.__spellRanges["Rejuvenation:party1"] = false

        ns.Row.Refresh(row)

        assertTrue(row.buttons[1].icon.vertexColor[1] < 1)
    end)

    it("leaves an icon at full colour when the spell reaches", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.__spellRanges["Rejuvenation:party1"] = true

        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].icon.vertexColor[1])
    end)

    it("leaves an icon alone when the client will not say", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })

        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].icon.vertexColor[1])
    end)

    it("judges each spell separately, not the row as a whole", function()
        -- Spells differ in reach, which is the whole reason this is not the
        -- row-wide fade that dead and offline get -- those make every spell
        -- useless at once, and being out of reach does not.
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation", "Mark of the Wild" })
        env.__spellRanges["Rejuvenation:party1"] = true
        env.__spellRanges["Mark of the Wild:party1"] = false

        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].icon.vertexColor[1])
        assertTrue(row.buttons[2].icon.vertexColor[1] < 1)
    end)

    it("dims every icon of someone the client cannot see, such as outside the instance", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation", "Mark of the Wild" })
        env.units.party1.visible = false

        ns.Row.Refresh(row)

        assertTrue(row.buttons[1].icon.vertexColor[1] < 1)
        assertTrue(row.buttons[2].icon.vertexColor[1] < 1)
    end)
end)

describe("a spell button the player cannot pay for", function()
    local function armed(env, ns, spells, unit)
        ns.charDb.slots = #spells
        for index, spell in ipairs(spells) do
            ns.Slots.Set(index, spell)
        end
        local row = ns.Row.Create(unit or "party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("greys and darkens the icon, and covers the button so a click lands nowhere", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.__noMana["Rejuvenation"] = true

        ns.Row.Refresh(row)

        local button = row.buttons[1]
        assertTrue(button.icon.desaturated, "the icon is grey")
        assertTrue(button.icon.vertexColor[1] < 1, "and dark")
        assertTrue(button.blocker:IsShown(), "the cover is up")
        assertTrue(button.blocker.mouseEnabled, "and it takes the mouse")
    end)

    it("leaves the icon lit and uncovered when the player can pay", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })

        ns.Row.Refresh(row)

        local button = row.buttons[1]
        assertFalse(button.icon.desaturated)
        assertEqual(1, button.icon.vertexColor[1])
        assertFalse(button.blocker:IsShown())
    end)

    it("lights the icon again the moment the mana is back", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.__noMana["Rejuvenation"] = true
        ns.Row.Refresh(row)

        env.__noMana["Rejuvenation"] = nil
        ns.Row.Refresh(row)

        local button = row.buttons[1]
        assertFalse(button.icon.desaturated)
        assertEqual(1, button.icon.vertexColor[1])
        assertFalse(button.blocker:IsShown())
    end)

    it("judges each spell separately, as every spell has its own cost", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation", "Healing Touch" })
        env.__noMana["Healing Touch"] = true

        ns.Row.Refresh(row)

        assertFalse(row.buttons[1].blocker:IsShown())
        assertTrue(row.buttons[2].blocker:IsShown())
    end)

    it("covers the button in combat, which is when the mana runs out", function()
        -- The button itself is secure and cannot be touched in combat; the
        -- cover is a frame of ours, which can.
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.__setCombat(true)
        env.__noMana["Rejuvenation"] = true

        local ok, err = pcall(ns.Row.Refresh, row)

        assertTrue(ok, "refreshing must not raise in combat: " .. tostring(err))
        assertTrue(row.buttons[1].blocker:IsShown())

        env.__noMana["Rejuvenation"] = nil
        ok, err = pcall(ns.Row.Refresh, row)

        assertTrue(ok, "nor when the mana comes back: " .. tostring(err))
        assertFalse(row.buttons[1].blocker:IsShown())
    end)

    it("leaves the icon alone when the client will not say", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.C_Spell.IsSpellUsable = function() error("secret boolean value") end

        local ok, err = pcall(ns.Row.Refresh, row)

        assertTrue(ok, "must not raise: " .. tostring(err))
        assertFalse(row.buttons[1].icon.desaturated)
        assertFalse(row.buttons[1].blocker:IsShown())
    end)

    it("does not cover a button for any other reason its spell is unusable", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.C_Spell.IsSpellUsable = function() return false, false end

        ns.Row.Refresh(row)

        assertFalse(row.buttons[1].icon.desaturated)
        assertFalse(row.buttons[1].blocker:IsShown())
    end)

    it("asks about the rank the button casts, which costs less for a low-level party member", function()
        local ns, env = loggedIn()
        env.__learnRank(1, "Mark of the Wild", 1126, 1)
        env.__learnRank(2, "Mark of the Wild", 5232, 10)
        env.__learnRank(3, "Mark of the Wild", 6756, 20)
        env.units.party1.level = 5
        env.units.party2.level = 60
        -- Only the top rank is out of reach of the player's mana. party1's
        -- row casts rank two, by ID; party2's casts by name, which is rank
        -- three.
        env.__noMana["Mark of the Wild"] = true
        local lowRow = armed(env, ns, { "Mark of the Wild" }, "party1")
        local highRow = armed(env, ns, { "Mark of the Wild" }, "party2")

        ns.Row.Refresh(lowRow)
        ns.Row.Refresh(highRow)

        assertFalse(lowRow.buttons[1].blocker:IsShown(), "rank two is affordable")
        assertTrue(highRow.buttons[1].blocker:IsShown(), "the top rank is not")
    end)

    it("shows a button short of mana as grey and range as dark alone", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation", "Healing Touch", "Regrowth" })
        env.__spellRanges["Rejuvenation:party1"] = false
        env.__noMana["Healing Touch"] = true
        env.__spellRanges["Regrowth:party1"] = false
        env.__noMana["Regrowth"] = true

        ns.Row.Refresh(row)

        assertFalse(row.buttons[1].icon.desaturated, "out of range keeps its colour")
        assertTrue(row.buttons[1].icon.vertexColor[1] < 1)
        assertTrue(row.buttons[2].icon.desaturated, "no mana loses it")
        assertTrue(row.buttons[3].icon.desaturated, "both: grey")
        assertTrue(row.buttons[3].icon.vertexColor[1] < 1, "and dark")
    end)

    it("takes the cover down from a button whose slot empties", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.__noMana["Rejuvenation"] = true
        ns.Row.Refresh(row)

        ns.Slots.Set(1, "")
        ns.Row.ApplySpells(row)
        ns.Row.Refresh(row)

        assertFalse(row.buttons[1].blocker:IsShown())
    end)

    describe("under the cover", function()
        it("still takes a spell dropped on it, as the button does", function()
            local ns, env = loggedInWithGroup()
            local row = helpers.rowFor(ns, "party1")
            env.__noMana["Healing Touch"] = true
            ns.Row.Refresh(row)
            env.__cursor = { "spell", 5, "spell" }

            local blocker = row.buttons[2].blocker
            blocker.scripts.OnReceiveDrag(blocker)

            assertEqual("Regrowth", ns.Slots.Spell(2))
            assertNil(env.__cursor)
        end)

        it("still takes a spell clicked onto it, with no cast to hold back", function()
            local ns, env = loggedInWithGroup()
            local row = helpers.rowFor(ns, "party1")
            env.__noMana["Healing Touch"] = true
            ns.Row.Refresh(row)
            env.__cursor = { "spell", 5, "spell" }

            local blocker = row.buttons[2].blocker
            blocker.scripts.OnMouseUp(blocker, "LeftButton")

            assertEqual("Regrowth", ns.Slots.Spell(2))
            assertNil(env.__cursor)
        end)

        it("does nothing for an ordinary click, and leaves a carried item where it is", function()
            local ns, env = loggedInWithGroup()
            local row = helpers.rowFor(ns, "party1")
            env.__noMana["Healing Touch"] = true
            ns.Row.Refresh(row)
            env.__cursor = { "item", 6948 }

            local blocker = row.buttons[2].blocker
            blocker.scripts.OnMouseUp(blocker, "LeftButton")
            blocker.scripts.OnReceiveDrag(blocker)

            assertEqual("Healing Touch", ns.Slots.Spell(2))
            assertTrue(env.__cursor ~= nil, "the item is still on the cursor")
        end)
    end)
end)

-- Without the game's aura container -- Classic Era, and this file, which
-- loads no AuraSlots -- the row reads the buffs itself, which that client
-- allows in combat too.
describe("Swiftmend on someone with no Rejuvenation or Regrowth, read by ClickHeal", function()
    local function armed(env, ns, spells)
        env.__spells["Swiftmend"] = true
        env.__spellTextures["Swiftmend"] = 134914
        ns.charDb.slots = #spells
        for index, spell in ipairs(spells) do
            ns.Slots.Set(index, spell)
        end
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("dims the icon while there is nothing on them for it to consume", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Swiftmend" })
        env.__auras.party1 = { { name = "Mark of the Wild", expirationTime = 2800 } }

        ns.Row.Refresh(row)

        local icon = row.buttons[1].icon
        assertTrue(icon.vertexColor[1] < 1, "dark")
        assertFalse(icon.desaturated, "but not grey: that is for mana")
        assertFalse(row.buttons[1].blocker:IsShown(), "and still clickable")
    end)

    it("lights it while they carry a Rejuvenation", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Swiftmend" })
        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1012 } }

        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].icon.vertexColor[1])
    end)

    it("lights it for a Regrowth, or another druid's copy", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Swiftmend" })
        env.__auras.party1 = { { name = "Regrowth", expirationTime = 1012, caster = "party2" } }

        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].icon.vertexColor[1])
    end)

    it("dims it again once the heal over time is gone", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Swiftmend" })
        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1012 } }
        ns.Row.Refresh(row)

        env.__auras.party1 = {}
        ns.Row.Refresh(row)

        assertTrue(row.buttons[1].icon.vertexColor[1] < 1)
    end)

    it("leaves the icon lit when the client will not let the buffs be read", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Swiftmend" })
        env.C_UnitAuras.GetAuraDataByIndex = function()
            error("Auras cannot be accessed when secret while tainted by 'ClickHeal'", 0)
        end

        local ok, err = pcall(ns.Row.Refresh, row)

        assertTrue(ok, "must not raise: " .. tostring(err))
        assertEqual(1, row.buttons[1].icon.vertexColor[1])
    end)

    it("dims only Swiftmend, not the spells beside it", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation", "Swiftmend" })

        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].icon.vertexColor[1])
        assertTrue(row.buttons[2].icon.vertexColor[1] < 1)
    end)

    it("is still grey, and covered, when the player cannot pay for it", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Swiftmend" })
        env.__noMana["Swiftmend"] = true

        ns.Row.Refresh(row)

        assertTrue(row.buttons[1].icon.desaturated)
        assertTrue(row.buttons[1].blocker:IsShown())
    end)
end)

describe("the tooltip on a spell button", function()
    local function armed(env, ns, spells, unit)
        ns.charDb.slots = #spells
        for index, spell in ipairs(spells) do
            ns.Slots.Set(index, spell)
        end
        local row = ns.Row.Create(unit or "party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    local function hover(env, frame)
        env.__mouseOver = frame
        frame.scripts.OnEnter(frame)
    end

    local function leave(env, frame)
        env.__mouseOver = nil
        frame.scripts.OnLeave(frame)
    end

    it("shows the game's own tooltip for the spell the button casts", function()
        local ns, env = loggedIn()
        env.__spellIDsByName["Rejuvenation"] = 774
        local row = armed(env, ns, { "Rejuvenation" })
        local button = row.buttons[1]

        hover(env, button)

        assertTrue(env.GameTooltip.shown, "the tooltip is up")
        assertEqual(button, env.GameTooltip.owner, "hung off the button")
        assertEqual(774, env.GameTooltip.spellID)
    end)

    it("goes where the game puts its own buttons' tooltips, not over the icons beside it", function()
        -- Beside the icon it covered the rest of the row, and with it the
        -- buttons a healer was about to click next.
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        local button = row.buttons[1]

        hover(env, button)

        assertTrue(env.GameTooltip.defaultAnchored, "asked the game for its own spot")
        assertEqual("ANCHOR_NONE", env.GameTooltip.anchor)
        assertEqual(button, env.GameTooltip.owner, "still the button's")
    end)

    it("goes to the bottom right of the screen itself when the client has no default anchor", function()
        local ns, env = loggedIn()
        env.GameTooltip_SetDefaultAnchor = nil
        local row = armed(env, ns, { "Rejuvenation" })

        hover(env, row.buttons[1])

        assertTrue(env.GameTooltip.shown)
        assertEqual("ANCHOR_NONE", env.GameTooltip.anchor)
        assertEqual("BOTTOMRIGHT", env.GameTooltip.points[1][1])
        assertEqual(env.UIParent, env.GameTooltip.points[1][2])
        assertEqual("BOTTOMRIGHT", env.GameTooltip.points[1][3])
    end)

    it("still shows, in the corner, when the game's own anchor call is refused", function()
        local ns, env = loggedIn()
        env.GameTooltip_SetDefaultAnchor = function() error("blocked") end
        local row = armed(env, ns, { "Rejuvenation" })

        local ok, err = pcall(hover, env, row.buttons[1])

        assertTrue(ok, "must not raise: " .. tostring(err))
        assertTrue(env.GameTooltip.shown)
        assertEqual("BOTTOMRIGHT", env.GameTooltip.points[1][1])
    end)

    it("shows the rank the button casts, which is a lower one for a low-level party member", function()
        local ns, env = loggedIn()
        env.__learnRank(1, "Mark of the Wild", 1126, 1)
        env.__learnRank(2, "Mark of the Wild", 5232, 10)
        env.__learnRank(3, "Mark of the Wild", 6756, 20)
        env.units.party1.level = 5
        local row = armed(env, ns, { "Mark of the Wild" })

        hover(env, row.buttons[1])

        assertEqual(5232, env.GameTooltip.spellID, "rank two, not the top rank")
    end)

    it("names the spell when the client has no ID or no spell tooltip to give", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })

        hover(env, row.buttons[1])

        assertTrue(env.GameTooltip.shown)
        assertNil(env.GameTooltip.spellID)
        assertEqual("Rejuvenation", env.GameTooltip.lines[1])
    end)

    it("names the spell instead when the client refuses the spell tooltip", function()
        local ns, env = loggedIn()
        env.__spellIDsByName["Rejuvenation"] = 774
        env.GameTooltip.SetSpellByID = function() error("secret value") end
        local row = armed(env, ns, { "Rejuvenation" })

        local ok, err = pcall(hover, env, row.buttons[1])

        assertTrue(ok, "must not raise: " .. tostring(err))
        assertTrue(env.GameTooltip.shown)
        assertEqual("Rejuvenation", env.GameTooltip.lines[1])
    end)

    it("is just as available while the button is covered for want of mana", function()
        -- The cover takes the mouse, so the tooltip is the cover's to give:
        -- a dimmed button is when a healer most wants to see what it costs.
        local ns, env = loggedIn()
        env.__spellIDsByName["Rejuvenation"] = 774
        local row = armed(env, ns, { "Rejuvenation" })
        env.__noMana["Rejuvenation"] = true
        ns.Row.Refresh(row)
        local button = row.buttons[1]

        hover(env, button.blocker)

        assertTrue(env.GameTooltip.shown)
        assertEqual(774, env.GameTooltip.spellID)
        assertEqual(button, env.GameTooltip.owner, "the same owner as the button's own")
    end)

    it("goes away when the cursor does", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        hover(env, row.buttons[1])

        leave(env, row.buttons[1])

        assertFalse(env.GameTooltip.shown)
    end)

    it("stays up while the cursor crosses between the button and its cover", function()
        -- Both fill the same space, so going from one to the other is a
        -- leave and an enter for one spot on screen.
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        local button = row.buttons[1]
        hover(env, button)

        env.__mouseOver = button
        button.scripts.OnLeave(button)

        assertTrue(env.GameTooltip.shown)
    end)

    it("leaves alone a tooltip that has become somebody else's", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        hover(env, row.buttons[1])
        local other = env.UIParent
        env.GameTooltip:SetOwner(other, "ANCHOR_RIGHT")
        env.GameTooltip:Show()

        leave(env, row.buttons[1])

        assertTrue(env.GameTooltip.shown)
        assertEqual(other, env.GameTooltip.owner)
    end)

    it("comes up in combat, where a heal's cost matters most", function()
        local ns, env = loggedIn()
        env.__spellIDsByName["Rejuvenation"] = 774
        local row = armed(env, ns, { "Rejuvenation" })
        env.__setCombat(true)

        local ok, err = pcall(hover, env, row.buttons[1])

        assertTrue(ok, "must not raise in combat: " .. tostring(err))
        assertTrue(env.GameTooltip.shown)
        leave(env, row.buttons[1])
        assertFalse(env.GameTooltip.shown)
    end)

    it("is on until the player turns it off", function()
        local ns, env = loggedIn()
        assertEqual(true, ns.db.bar.showTooltips)
    end)

    it("stays down when the player has turned tooltips off, on the button and on its cover", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.__noMana["Rejuvenation"] = true
        ns.Row.Refresh(row)
        ns.db.bar.showTooltips = false

        hover(env, row.buttons[1])
        assertFalse(env.GameTooltip.shown, "the button's")

        hover(env, row.buttons[1].blocker)
        assertFalse(env.GameTooltip.shown, "the cover's")
    end)

    it("follows the switch at once, with no rebuild or reload", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })

        ns.db.bar.showTooltips = false
        hover(env, row.buttons[1])
        assertFalse(env.GameTooltip.shown)

        for _, setting in ipairs(ns.settings) do
            if setting.store == "bar" and setting.key == "showTooltips" then
                ns.SetSettingValue(setting, true)
            end
        end
        hover(env, row.buttons[1])

        assertTrue(env.GameTooltip.shown)
    end)

    it("still comes up for a saved setting from before there was one", function()
        -- Nothing stored reads as nil, which is "never asked", not "off".
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        ns.db.bar.showTooltips = nil

        hover(env, row.buttons[1])

        assertTrue(env.GameTooltip.shown)
    end)

    it("does not raise on a client with no tooltip at all", function()
        local ns, env = loggedIn()
        local row = armed(env, ns, { "Rejuvenation" })
        env.GameTooltip = nil

        local ok, err = pcall(hover, env, row.buttons[1])
        assertTrue(ok, "entering: " .. tostring(err))

        ok, err = pcall(leave, env, row.buttons[1])
        assertTrue(ok, "leaving: " .. tostring(err))
    end)
end)

describe("hanging a row off Blizzard's unit frame", function()
    local function applied(ns, env, attached, spells)
        ns.db.bar.attached = attached
        ns.charDb.slots = #spells
        for index, spell in ipairs(spells) do
            ns.Slots.Set(index, spell)
        end
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("hides the row's own name and health bar", function()
        -- Blizzard's frame is already showing both. Ours would be a second
        -- copy of each, sitting right next to the first.
        local ns, env = loggedIn()
        local row = applied(ns, env, true, { "Rejuvenation" })

        assertFalse(row.name:IsVisible())
        assertFalse(row.health:IsVisible())
    end)

    it("shows them again on the standalone bar, which has neither", function()
        local ns, env = loggedIn()
        local row = applied(ns, env, false, { "Rejuvenation" })

        assertTrue(row.name:IsVisible())
        assertTrue(row.health:IsVisible())
    end)

    it("starts the buttons at the row's own left edge", function()
        local ns, env = loggedIn()
        local row = applied(ns, env, true, { "Rejuvenation" })

        local _, x = row.buttons[1]:GetPoint()
        assertEqual(0, x, "nothing sits to the left of the buttons any more")
    end)

    it("narrows the row to just its buttons", function()
        local ns, env = loggedIn()
        local row = applied(ns, env, true, { "Rejuvenation", "Regrowth" })

        assertEqual(
            2 * row.buttons[1]:GetWidth() + ns.Row.BUTTON_GAP,
            row:GetWidth(),
            "no room reserved for a name and bar that are not drawn"
        )
    end)

    it("stays on the bar when this UI has no unit frames to hang from", function()
        -- Raid-style party frames, or a unit-frame addon. Asking for the
        -- attached layout cannot conjure frames that are not there.
        local ns, env = loggedIn()
        ns.db.bar.attached = true
        env.PlayerFrame = nil

        assertFalse(ns.Row.Attached())
    end)
end)

describe("the remaining time under an icon", function()
    it("writes seconds, minutes, hours and days the way the game's buff frames do", function()
        -- Exactly as SecondsToTimeAbbrev does, which is what the game's buff
        -- icons call: our number sits on the same screen as the game's own
        -- for the same buff. Seconds are cut, not rounded -- rounding them up
        -- put ours a second ahead of the game's -- and each unit holds until
        -- 1.5 of the next, rounded up.
        local ns = loggedIn()

        assertEqual("6 s", ns.Row.FormatDuration(6.8), "seconds cut, as the game's %d does")
        assertEqual("75 s", ns.Row.FormatDuration(75), "still seconds under a minute and a half")
        assertEqual("89 s", ns.Row.FormatDuration(89.9))
        assertEqual("2 m", ns.Row.FormatDuration(90), "minutes from 90 seconds, rounded up")
        assertEqual("38 m", ns.Row.FormatDuration(2280), "exactly 38 minutes is 38 m, not 39 m")
        assertEqual("57 m", ns.Row.FormatDuration(56 * 60 + 30), "minutes round up")
        assertEqual("62 m", ns.Row.FormatDuration(3700), "still minutes under an hour and a half")
        assertEqual("2 h", ns.Row.FormatDuration(5400), "hours from 90 minutes")
        assertEqual("2 d", ns.Row.FormatDuration(1.5 * 86400), "days from a day and a half")
    end)

    it("gives every label a box of its own, wide enough for any number", function()
        -- Left to size itself from one anchor point, the label stayed 1 by 1
        -- pixel on 1.60.1 -- GetStringWidth 16.7 for "8m", GetWidth 1 -- and
        -- the number was clipped to nothing. Given a size, it showed.
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        for index = 1, ns.Slots.MAX do
            local timer = row.buttons[index].timer
            assertTrue(timer.width >= 30, "button " .. index .. ": room for 38 m")
            assertTrue(timer.height >= 12, "button " .. index .. ": room for the font")
        end
    end)

    it("writes nothing at all when there is nothing to count", function()
        local ns = loggedIn()

        assertEqual("", ns.Row.FormatDuration(nil))
        assertEqual("", ns.Row.FormatDuration(0))
        assertEqual("", ns.Row.FormatDuration(-5))
    end)

    it("counts down the player's own buff on that row's unit", function()
        local ns, env = loggedIn()
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Rejuvenation")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        env.__now = 1000
        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1007 } }

        ns.Row.Refresh(row)

        assertEqual("7 s", row.buttons[1].timer:GetText())
    end)

    it("leaves the icon unlabelled when the buff is not on that unit", function()
        -- Blank is the signal to click: this person does not have it.
        local ns, env = loggedIn()
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Rejuvenation")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        env.__auras.party1 = { { name = "Mark of the Wild", expirationTime = 9999 } }

        ns.Row.Refresh(row)

        assertEqual("", row.buttons[1].timer:GetText())
    end)

    it("clears a number that has run out rather than leaving it frozen", function()
        local ns, env = loggedIn()
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Rejuvenation")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        env.__now = 1000
        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1007 } }
        ns.Row.Refresh(row)

        env.__now = 1008
        ns.Row.Refresh(row)

        assertEqual("", row.buttons[1].timer:GetText())
    end)

    it("asks the client for a unit's auras once, not once per button", function()
        -- Fifteen buttons on each of five rows, five times a second, is
        -- thousands of calls into the client every second if each button
        -- asks for itself.
        local ns, env = loggedIn()
        ns.charDb.slots = 3
        ns.Slots.Set(1, "Rejuvenation")
        ns.Slots.Set(2, "Regrowth")
        ns.Slots.Set(3, "Remove Curse")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        local asked = 0
        local real = env.C_UnitAuras.GetAuraDataByIndex
        env.C_UnitAuras.GetAuraDataByIndex = function(...)
            asked = asked + 1
            return real(...)
        end

        ns.Row.RefreshAuras(row)

        assertTrue(asked <= 2, "one walk that stops at the first gap, not one per button")
    end)
end)

describe("the icon size", function()
    local function applied(ns, env, size)
        ns.db.bar.iconSize = size
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Regrowth")
        ns.Slots.Set(2, "Rejuvenation")
        ns.Row.SyncSize()
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("defaults to the size the buttons have always been", function()
        local ns = loggedIn()
        assertEqual(ns.Row.DEFAULT_BUTTON_SIZE, ns.db.bar.iconSize)
    end)

    it("sizes the buttons to it", function()
        local ns, env = loggedIn()
        local row = applied(ns, env, 32)

        assertEqual(32, row.buttons[1]:GetWidth())
        assertEqual(32, row.buttons[1]:GetHeight())
    end)

    it("resizes buttons that already exist, since rows outlive the setting", function()
        -- Rows can only be built out of combat, so rebuilding them is not
        -- something a settings change can rely on doing.
        local ns, env = loggedIn()
        local row = applied(ns, env, 22)

        ns.db.bar.iconSize = 40
        ns.Row.SyncSize()
        ns.Row.ApplySpells(row)

        assertEqual(40, row.buttons[1]:GetWidth())
    end)

    it("spaces the buttons by the new size", function()
        local ns, env = loggedIn()
        local row = applied(ns, env, 32)

        local _, first = row.buttons[1]:GetPoint()
        local _, second = row.buttons[2]:GetPoint()

        assertEqual(32 + ns.Row.BUTTON_GAP, second - first)
    end)

    it("grows the row's height and width with it", function()
        local ns, env = loggedIn()
        local small = applied(ns, env, 16)
        local narrow = small:GetWidth()
        local short = ns.Row.HEIGHT

        local big = applied(ns, env, 40)

        assertTrue(big:GetWidth() > narrow, "wider icons need a wider row")
        assertTrue(ns.Row.HEIGHT > short, "and a taller one")
    end)

    it("refuses a size outside the bounds, whatever the database says", function()
        -- A slider cannot produce one, but a saved variable edited by hand
        -- can, and a frame sized from a negative number is one the client
        -- complains about.
        local ns, env = loggedIn()

        local tiny = applied(ns, env, -50)
        assertEqual(ns.Row.MIN_BUTTON_SIZE, tiny.buttons[1]:GetWidth())

        local huge = applied(ns, env, 5000)
        assertEqual(ns.Row.MAX_BUTTON_SIZE, huge.buttons[1]:GetWidth())
    end)
end)

describe("what a row's buttons are holding", function()
    it("lists the spells in button order", function()
        local ns, env = loggedIn()
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Rejuvenation")
        ns.Slots.Set(2, "Regrowth")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        local spells = ns.Row.AssignedSpells(row)

        assertEqual(2, #spells)
        assertEqual("Rejuvenation", spells[1])
        assertEqual("Regrowth", spells[2])
    end)

    it("leaves out a slot with no button on screen", function()
        -- A spell this character has not learned has no button, so a report
        -- listing it would be answering for an icon nobody can see.
        local ns, env = loggedIn()
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Rejuvenation")
        ns.Slots.Set(2, "Tranquility")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        local spells = ns.Row.AssignedSpells(row)

        assertEqual(1, #spells)
        assertEqual("Rejuvenation", spells[1])
    end)
end)

describe("whose cast the number under an icon is", function()
    local function rowWithRejuvenation(ns, env)
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Rejuvenation")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("counts down a buff somebody else cast, rather than leaving it blank", function()
        -- Re-casting over a Rejuvenation that is already running buys
        -- nothing, so a blank there would be asking for a wasted global.
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__now = 1000
        env.__auras.party1 =
            { { name = "Rejuvenation", expirationTime = 1007, caster = "party2" } }

        ns.Row.Refresh(row)

        assertEqual("7 s", row.buttons[1].timer:GetText())
    end)

    it("greys that number, because it is not a heal you have", function()
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__now = 1000
        env.__auras.party1 =
            { { name = "Rejuvenation", expirationTime = 1007, caster = "party2" } }

        ns.Row.Refresh(row)

        local colour = row.buttons[1].timer.textColor
        assertTrue(colour and colour[1] < 1, "somebody else's number is greyed")
    end)

    it("leaves your own number at full strength", function()
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__now = 1000
        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1007 } }

        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].timer.textColor[1])
    end)

    it("takes back the grey when the buff becomes yours again", function()
        -- Nothing else ever resets the colour, so a button that greyed once
        -- would stay grey over every cast that followed.
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__now = 1000
        env.__auras.party1 =
            { { name = "Rejuvenation", expirationTime = 1007, caster = "party2" } }
        ns.Row.Refresh(row)

        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1007 } }
        ns.Row.Refresh(row)

        assertEqual(1, row.buttons[1].timer.textColor[1])
    end)

    it("reads a buff on your own unit as yours, since this client will not say", function()
        local ns, env = loggedIn()
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Mark of the Wild")
        local row = ns.Row.Create("player", env.UIParent)
        ns.Row.ApplySpells(row)
        env.__now = 1000
        env.__auras.player =
            { { name = "Mark of the Wild", expirationTime = 3280, caster = false } }

        ns.Row.Refresh(row)

        assertEqual("38 m", row.buttons[1].timer:GetText())
        assertEqual(1, row.buttons[1].timer.textColor[1])
    end)
end)

describe("casting the rank each person can take", function()
    -- Mark of the Wild learned at 1, 10 and 20: someone at level 5 can take
    -- the second rank and no higher.
    local function withMarks(env, ns, unit, level)
        env.__learnRank(1, "Mark of the Wild", 1126, 1)
        env.__learnRank(2, "Mark of the Wild", 5232, 10)
        env.__learnRank(3, "Mark of the Wild", 6756, 20)
        env.__learnRank(4, "Rejuvenation", 774, 4)
        env.units[unit].level = level
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Mark of the Wild")
        ns.Slots.Set(2, "Rejuvenation")
        local row = ns.Row.Create(unit, env.UIParent)
        ns.Row.ApplySpells(row)
        return row
    end

    it("casts a low-level party member the highest rank they can take, by its ID", function()
        local ns, env = loggedIn()
        local row = withMarks(env, ns, "party1", 5)

        assertEqual(5232, helpers.attrs(row.buttons[1]).spell)
    end)

    it("casts by name, as ever, for someone who can take the top rank", function()
        local ns, env = loggedIn()
        local row = withMarks(env, ns, "party1", 25)

        assertEqual("Mark of the Wild", helpers.attrs(row.buttons[1]).spell)
        assertEqual("Rejuvenation", helpers.attrs(row.buttons[2]).spell)
    end)

    it("follows the person's level the next time the spells are applied", function()
        local ns, env = loggedIn()
        local row = withMarks(env, ns, "party1", 5)

        env.units.party1.level = 30
        ns.Row.ApplySpells(row)

        assertEqual("Mark of the Wild", helpers.attrs(row.buttons[1]).spell)
    end)

    it("keeps the spell's name for everything that reads it", function()
        local ns, env = loggedIn()
        local row = withMarks(env, ns, "party1", 5)
        env.__spellRanges["Mark of the Wild:party1"] = false
        env.__spellCooldowns["Mark of the Wild"] = { startTime = 100, duration = 1.5, isEnabled = true }

        ns.Row.Refresh(row)
        ns.Row.RefreshCooldowns(row)

        assertEqual("Mark of the Wild", row.buttons[1].spellName)
        assertEqual("Mark of the Wild", ns.Row.AssignedSpells(row)[1])
        assertTrue(row.buttons[1].icon.vertexColor[1] < 1, "range is asked by name")
        local _, duration = row.buttons[1].cooldown:GetCooldownTimes()
        assertEqual(1.5, duration, "the cooldown is asked by name")
    end)

    it("still knows a lower rank of a resurrection for what it is", function()
        local ns, env = loggedIn()
        env.__learnRank(1, "Rebirth", 20484, 20)
        env.__learnRank(2, "Rebirth", 20739, 30)
        env.__learnRank(3, "Rejuvenation", 774, 4)
        env.units.party1.level = 15
        env.units.party1.dead = true
        ns.charDb.slots = 2
        ns.Slots.Set(1, "Rejuvenation")
        ns.Slots.Set(2, "Rebirth")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)

        ns.Row.Refresh(row)

        assertEqual(20484, helpers.attrs(row.buttons[2]).spell)
        assertEqual(1, row:GetAlpha() * row.buttons[2]:GetAlpha(), "Rebirth stays bright on the dead")
    end)

    it("forgets the name of a button that empties", function()
        local ns, env = loggedIn()
        local row = withMarks(env, ns, "party1", 5)

        ns.Slots.Set(1, "")
        ns.Row.ApplySpells(row)

        assertNil(row.buttons[1].spellName)
    end)
end)

describe("a buff on someone twice, in ClickHeal's own numbers", function()
    -- Where the client has no aura container, as Classic Era has none,
    -- ClickHeal writes the numbers itself, and places them as the game's
    -- container does: the first under the icon, the second above it.
    local function rowWithRejuvenation(ns, env)
        ns.charDb.slots = 1
        ns.Slots.Set(1, "Rejuvenation")
        local row = ns.Row.Create("party1", env.UIParent)
        ns.Row.ApplySpells(row)
        env.__now = 1000
        return row
    end

    it("gives every button a label above its icon, in a box like the one under it", function()
        local ns, env = loggedIn()
        local row = ns.Row.Create("party1", env.UIParent)

        for index = 1, ns.Slots.MAX do
            local button = row.buttons[index]
            local point, relativeTo, relativePoint, x, y = button.timerAbove:GetPoint(1)
            assertEqual("BOTTOM", point)
            assertEqual(button, relativeTo)
            assertEqual("TOP", relativePoint)
            assertEqual(0, x)
            assertEqual(3, y, "as far above the icon as the other is below it")
            assertEqual(button.timer.width, button.timerAbove.width)
            assertEqual(button.timer.height, button.timerAbove.height)
        end
    end)

    it("writes the second copy's number above the icon", function()
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__auras.party1 = {
            { name = "Rejuvenation", expirationTime = 1007 },
            { name = "Rejuvenation", expirationTime = 1012 },
        }

        ns.Row.Refresh(row)

        assertEqual("7 s", row.buttons[1].timer:GetText())
        assertEqual(1, row.buttons[1].timer.textColor[1], "white under the icon")
        assertEqual("12 s", row.buttons[1].timerAbove:GetText())
        local colour = row.buttons[1].timerAbove.textColor
        assertEqual(0.1, colour[1], "green over it")
        assertEqual(1, colour[2])
        assertEqual(0.1, colour[3])
    end)

    it("puts yours under the icon and another caster's above it, whichever the client lists first", function()
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__auras.party1 = {
            { name = "Rejuvenation", expirationTime = 1012, caster = "party2" },
            { name = "Rejuvenation", expirationTime = 1007 },
        }

        ns.Row.Refresh(row)

        assertEqual("7 s", row.buttons[1].timer:GetText())
        assertEqual(1, row.buttons[1].timer.textColor[1], "yours, white")
        assertEqual("12 s", row.buttons[1].timerAbove:GetText())
        local colour = row.buttons[1].timerAbove.textColor
        assertEqual(0.55, colour[2], "theirs, green dimmed as grey is dimmed white")
        assertTrue(colour[1] < 0.1 and colour[3] < 0.1)
    end)

    it("leaves the space above the icon empty for a single copy", function()
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__auras.party1 = { { name = "Rejuvenation", expirationTime = 1007 } }

        ns.Row.Refresh(row)

        assertEqual("7 s", row.buttons[1].timer:GetText())
        assertEqual("", row.buttons[1].timerAbove:GetText())
    end)

    it("moves the number down when the first copy runs out", function()
        local ns, env = loggedIn()
        local row = rowWithRejuvenation(ns, env)
        env.__auras.party1 = {
            { name = "Rejuvenation", expirationTime = 1007 },
            { name = "Rejuvenation", expirationTime = 1012 },
        }
        ns.Row.Refresh(row)

        env.__now = 1008
        ns.Row.Refresh(row)

        assertEqual("4 s", row.buttons[1].timer:GetText())
        assertEqual("", row.buttons[1].timerAbove:GetText())
    end)
end)
