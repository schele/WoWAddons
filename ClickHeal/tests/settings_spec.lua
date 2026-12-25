local helpers = require("helpers")

local function loggedIn()
    local ns, env = helpers.loadAddon()
    helpers.login(ns, env)
    ns.SettingsPanel.EnsureBuilt()
    return ns, env
end

local function controlFor(ns, store, key)
    for _, control in ipairs(ns.SettingsPanel.controls) do
        if control.setting.store == store and control.setting.key == key then
            return control
        end
    end
end

describe("the declared settings", function()
    it("declares one for each thing the panel offers", function()
        local ns = loggedIn()

        assertTrue(controlFor(ns, "char", "slots") ~= nil, "the count")
        assertTrue(controlFor(ns, "bar", "selfBottom") ~= nil, "where your row sits")
        assertTrue(controlFor(ns, "char", "spells") ~= nil, "the spells")
        assertTrue(controlFor(ns, "bar", "locked") ~= nil, "the lock")
        assertTrue(controlFor(ns, "bar", "attached") ~= nil, "where the icons live")
        assertTrue(controlFor(ns, "bar", "attachX") ~= nil, "how far across")
        assertTrue(controlFor(ns, "bar", "attachY") ~= nil, "how far up")
        assertTrue(controlFor(ns, "bar", "showSelf") ~= nil, "whether your own icons show")
        assertTrue(controlFor(ns, "bar", "iconSize") ~= nil, "how big the icons are")
    end)

    it("offers the spell tooltips as a switch, on by default, in the left column", function()
        local ns = loggedIn()
        local control = controlFor(ns, "bar", "showTooltips")

        assertTrue(control ~= nil, "whether hovering a button shows its spell")
        assertEqual("checkbox", control.setting.type)
        assertEqual(true, ns.db.bar.showTooltips, "on until someone turns it off")
        assertEqual(nil, control.setting.column, "the left column, with the other icon settings")
    end)

    it("lets the attach offsets go negative, so the icons can sit left of the frame", function()
        -- A slider that bottoms out at zero would only ever put the icons on
        -- one side of the unit frame.
        local ns = loggedIn()

        assertTrue(controlFor(ns, "bar", "attachX").setting.min < 0)
        assertTrue(controlFor(ns, "bar", "attachY").setting.min < 0)
    end)
end)

describe("the panel", function()
    it("registers itself with the game's options", function()
        local ns, env = loggedIn()
        assertTrue(env.__settingsCategory ~= nil)
    end)

    it("builds once, however often it is asked", function()
        local ns = loggedIn()
        local before = #ns.SettingsPanel.controls

        ns.SettingsPanel.EnsureBuilt()
        assertEqual(before, #ns.SettingsPanel.controls)
    end)

    it("opens from /ch settings", function()
        local ns, env = loggedIn()
        helpers.command(env, "settings")

        assertEqual("category-id", env.__openedCategory)
    end)

    -- Opening the panel this way leaves the client queued to fall back to the
    -- game menu when it closes, which is not where the player came from.
    it("does not leave the game menu behind when it closes", function()
        local ns, env = loggedIn()

        ns.OpenSettings()
        env.SettingsPanel.scripts.OnHide(env.SettingsPanel)

        -- The client would show the game menu as part of closing our panel;
        -- the backstop C_Timer.After queued above is what turns it away.
        env.__runTimers()

        assertFalse(env.GameMenuFrame:IsShown(), "turned away before a frame was drawn")
    end)

    it("leaves the game menu alone when the player opened it themselves", function()
        local ns, env = loggedIn()

        -- Open and close once through our own command, so the hook is set up
        -- and that close has already settled.
        ns.OpenSettings()
        env.SettingsPanel.scripts.OnHide(env.SettingsPanel)
        env.__runTimers()

        -- Now the panel is reached through the game menu instead: closing it
        -- must not touch the game menu, because openedByUs is false this time.
        env.GameMenuFrame:Show()
        env.SettingsPanel.scripts.OnHide(env.SettingsPanel)
        env.__runTimers()

        assertTrue(env.GameMenuFrame:IsShown(), "left where the client put it")
    end)
end)

describe("the slot count slider", function()
    it("writes through to the database", function()
        local ns = loggedIn()
        controlFor(ns, "char", "slots").widget:SetValue(6)

        assertEqual(6, ns.charDb.slots)
    end)

    it("applies the change to the rows", function()
        -- Moved to a count the bar is not already on, so the change is a
        -- real one: setting a slider to the value it already holds is not
        -- a change, and nothing downstream runs.
        local ns = loggedIn()
        ns.Slots.Set(8, "Regrowth")

        controlFor(ns, "char", "slots").widget:SetValue(8)

        assertTrue(helpers.rowFor(ns, "party1").buttons[8]:IsShown())
    end)
end)

describe("the spell table", function()
    local function slotRows(ns)
        return controlFor(ns, "char", "spells").slotRows
    end

    it("has a row for every slot the maximum allows", function()
        local ns = loggedIn()
        assertEqual(ns.Slots.MAX, #slotRows(ns))
    end)

    it("shows the spell a slot holds by name", function()
        local ns = loggedIn()
        ns.Slots.Set(4, "Regrowth")

        ns.SettingsPanel.Refresh()
        assertEqual("Regrowth", slotRows(ns)[4].label:GetText())
    end)

    it("shows that spell's own icon beside the name", function()
        -- Which spell a slot holds reads faster from its icon than from its
        -- name, the same reason the buttons themselves show icons.
        local ns = loggedIn()
        ns.Slots.Set(4, "Regrowth")

        ns.SettingsPanel.Refresh()
        assertEqual(136085, slotRows(ns)[4].icon:GetTexture())
        assertTrue(slotRows(ns)[4].icon:IsShown())
    end)

    it("leaves an empty slot blank, with no icon", function()
        local ns = loggedIn()
        ns.Slots.Set(4, "")

        ns.SettingsPanel.Refresh()
        assertEqual("", slotRows(ns)[4].label:GetText())
        assertFalse(slotRows(ns)[4].icon:IsShown())
    end)

    it("keeps showing a spell the character has not learned", function()
        -- Seeded slots can hold one, and a drop can put one there. The
        -- picker will not offer it, but the panel must still say it is what
        -- the slot holds rather than showing the row as empty.
        local ns = loggedIn()
        ns.Slots.Set(4, "Tranquility")

        ns.SettingsPanel.Refresh()
        assertEqual("Tranquility", slotRows(ns)[4].label:GetText())
    end)

    it("catches up with a spell dropped onto a button while it was open", function()
        local ns, env = loggedIn()

        local row = helpers.rowFor(ns, "party1")
        env.__cursor = { "spell", 5, "spell" }
        row.buttons[2].scripts.OnReceiveDrag(row.buttons[2])

        assertEqual("Regrowth", slotRows(ns)[2].label:GetText(),
            "the row reflects the drop immediately")
    end)
end)

describe("the two columns", function()
    local function xOf(control)
        local _, _, _, x = control.widget:GetPoint()
        return x
    end

    it("heads the right column with its registered title", function()
        local ns = loggedIn()
        assertEqual("Raid settings", ns.SettingsPanel.headings.right:GetText())
    end)

    it("puts the settings that asked for it in the right column", function()
        local ns = loggedIn()
        local left = xOf(controlFor(ns, "char", "slots"))

        assertTrue(xOf(controlFor(ns, "bar", "selfBottom")) > left,
            "where your row sits moved right")
        assertTrue(xOf(controlFor(ns, "bar", "locked")) > left,
            "the lock moved right")
        assertTrue(xOf(controlFor(ns, "bar", "showInRaid")) > left,
            "showing the party in a raid sits with the other raid settings")
    end)

    it("leaves everything else in the left column, in one line", function()
        -- A setting declaring no column must not drift: every one of these
        -- was written before columns existed.
        local ns = loggedIn()
        local left = xOf(controlFor(ns, "char", "slots"))

        for _, key in ipairs({ "attached", "attachX", "showSelf" }) do
            assertEqual(left, xOf(controlFor(ns, "bar", key)), key)
        end

        -- The spell table's widget is its first box, which sits past the
        -- gutter the row numbers are written in rather than at the column's
        -- own edge. Still the left column, just indented within it.
        assertTrue(xOf(controlFor(ns, "char", "spells")) < left + 100, "spells")
    end)

    it("starts each column at the top rather than continuing the other", function()
        -- The whole point of a column: the right one begins beside the left
        -- one, not below everything already stacked there.
        local ns = loggedIn()
        local _, _, slotsY = nil, nil, nil
        local _, _, _, _, y = controlFor(ns, "char", "slots").widget:GetPoint()
        local _, _, _, _, rightY = controlFor(ns, "bar", "selfBottom").widget:GetPoint()

        assertTrue(rightY > y - 100,
            "the right column is near the top, not far below the spell table")
    end)

    it("heads the column above the first control in it", function()
        local ns = loggedIn()
        local _, _, _, _, headingY = ns.SettingsPanel.headings.right:GetPoint()
        local _, _, _, _, firstY = controlFor(ns, "bar", "selfBottom").widget:GetPoint()

        assertTrue(headingY > firstY, "the title sits above what it titles")
    end)
end)

describe("the panel's layout", function()
    -- The hint wraps to as many lines as the font needs. Rows placed at a
    -- fixed height on the panel let its last line crowd what came next.
    it("hangs the first thing in each column off the bottom of the hint, with room to breathe", function()
        local ns = loggedIn()
        local hint = ns.SettingsPanel.hint
        local first = {
            ns.SettingsPanel.controls[1].widget,
            ns.SettingsPanel.headings.right,
        }
        if ns.SettingsPanel.headings.left then
            first[1] = ns.SettingsPanel.headings.left
        end
        for _, widget in ipairs(first) do
            local point, relativeTo, relativePoint, _, y = widget:GetPoint(1)
            assertEqual("TOPLEFT", point)
            assertTrue(relativeTo == hint, "anchored to the hint")
            assertEqual("BOTTOMLEFT", relativePoint)
            assertTrue(y <= -16, "at least 16px below the hint")
        end
    end)

    it("keeps the left column lined up with the hint, as before", function()
        local ns = loggedIn()
        local _, _, _, x = controlFor(ns, "char", "slots").widget:GetPoint(1)
        assertEqual(0, x)
    end)

    it("hangs every control off the hint", function()
        local ns = loggedIn()
        for _, control in ipairs(ns.SettingsPanel.controls) do
            local _, relativeTo = control.widget:GetPoint(1)
            assertTrue(relativeTo == ns.SettingsPanel.hint, control.setting.key)
        end
    end)
end)

describe("the panel's heading", function()
    it("shows the logo, not the AddOns list icon", function()
        -- The same cross drawn twice. icon.tga carries the tile the AddOns
        -- list needs; logo.tga is the cross alone on transparency, because a
        -- tile on a dark panel reads as a sticker pasted onto it.
        local ns = loggedIn()
        assertEqual(
            [[Interface\AddOns\ClickHeal\logo]],
            ns.SettingsPanel.logo:GetTexture()
        )
    end)

    it("builds the icon path from the addon name, not a second copy of it", function()
        -- The .toc already points at this file. A path spelled out here as
        -- well is the one that goes stale when the folder is renamed.
        local ns = loggedIn()
        assertTrue(
            ns.SettingsPanel.logo:GetTexture():find("ClickHeal", 1, true) ~= nil
        )
    end)

    it("hangs the title off the icon rather than off the panel", function()
        local ns = loggedIn()
        local point, relativeTo = ns.SettingsPanel.logo:GetPoint()

        assertEqual("TOPLEFT", point, "the icon leads the line")
        assertTrue(ns.SettingsPanel.logo:GetWidth() > 0, "and has a size to draw at")
    end)
end)

describe("picking a spell instead of typing one", function()
    local function withSpellbook()
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Rejuvenation", "Healing Touch", "Mark of the Wild" })
        -- Emptied, because the seed fills the first four slots and a slot's
        -- spell is no longer offered to the others. The uniqueness tests
        -- below put spells back deliberately.
        for index = 1, ns.Slots.MAX do
            ns.Slots.Set(index, "")
        end
        ns.SettingsPanel.EnsureBuilt()
        return ns, env
    end

    local function openOn(ns, slot)
        local control = controlFor(ns, "char", "spells")
        control.picks[slot].scripts.OnClick(control.picks[slot])
        return ns.SettingsPanel.picker
    end

    it("gives every slot row a Pick button", function()
        local ns = withSpellbook()
        local picks = controlFor(ns, "char", "spells").picks

        assertEqual(ns.Slots.MAX, #picks)
    end)

    it("drops the list down from the slot's row", function()
        local ns = withSpellbook()
        local slotRow = controlFor(ns, "char", "spells").slotRows[3]
        slotRow.bottom = 600

        local picker = openOn(ns, 3)

        local point, relativeTo, relativePoint = picker:GetPoint(1)
        assertEqual("TOPLEFT", point)
        assertTrue(relativeTo == slotRow, "hung off the row it fills")
        assertEqual("BOTTOMLEFT", relativePoint)
    end)

    it("opens the list upward from a row too near the bottom of the screen", function()
        -- Fifteen slots reach far down the page, and a list dropping from the
        -- last of them would run off the screen.
        local ns = withSpellbook()
        local slotRow = controlFor(ns, "char", "spells").slotRows[ns.Slots.MAX]
        slotRow.bottom = 40

        local picker = openOn(ns, ns.Slots.MAX)

        local point, relativeTo, relativePoint = picker:GetPoint(1)
        assertEqual("BOTTOMLEFT", point)
        assertTrue(relativeTo == slotRow)
        assertEqual("TOPLEFT", relativePoint)
    end)

    it("lists the spells the player knows, in order", function()
        local ns = withSpellbook()
        local picker = openOn(ns, 3)

        assertTrue(picker:IsShown())
        -- Entry 1 empties the slot; the spellbook starts at 2.
        assertEqual("Healing Touch", picker.buttons[2].label:GetText())
        assertEqual("Mark of the Wild", picker.buttons[3].label:GetText())
        assertEqual("Rejuvenation", picker.buttons[4].label:GetText())
    end)

    it("shows each spell's own icon beside its name", function()
        local ns = withSpellbook()
        local picker = openOn(ns, 1)

        assertTrue(picker.buttons[3].icon:IsShown())
    end)

    it("stores the spell that is clicked, on the row that opened the list", function()
        local ns = withSpellbook()
        local picker = openOn(ns, 3)

        picker.buttons[2].scripts.OnClick(picker.buttons[2])

        assertEqual("Healing Touch", ns.Slots.Spell(3))
    end)

    it("shows the new spell on the row straight away", function()
        -- Picking has to leave the panel saying what it just did; the row is
        -- the only thing that tells the player the slot took it.
        local ns = withSpellbook()
        local picker = openOn(ns, 3)

        picker.buttons[2].scripts.OnClick(picker.buttons[2])

        local row = controlFor(ns, "char", "spells").slotRows[3]
        assertEqual("Healing Touch", row.label:GetText())
        assertTrue(row.icon:IsShown(), "and its icon")
    end)

    it("closes once something is chosen", function()
        local ns = withSpellbook()
        local picker = openOn(ns, 2)

        picker.buttons[2].scripts.OnClick(picker.buttons[2])

        assertFalse(picker:IsShown())
    end)

    it("empties the slot from the first entry", function()
        local ns = withSpellbook()
        ns.Slots.Set(4, "Regrowth")
        local picker = openOn(ns, 4)

        picker.buttons[1].scripts.OnClick(picker.buttons[1])

        assertNil(ns.Slots.Spell(4))
    end)

    it("closes when the same row's button is clicked again", function()
        local ns = withSpellbook()
        local picker = openOn(ns, 5)
        assertTrue(picker:IsShown())

        openOn(ns, 5)

        assertFalse(picker:IsShown(), "a second click on an open list closes it")
    end)

    it("stays open and re-aims when a different row asks", function()
        local ns = withSpellbook()
        openOn(ns, 5)
        local picker = openOn(ns, 6)

        assertTrue(picker:IsShown())
        assertEqual(6, picker.slot)
    end)

    it("scrolls rather than hiding spells past the tenth", function()
        -- A druid's whole curated list, which is longer than the ten rows
        -- the list shows at once.
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({
            "Rejuvenation", "Regrowth", "Healing Touch", "Tranquility",
            "Mark of the Wild", "Gift of the Wild", "Thorns",
            "Remove Curse", "Abolish Poison", "Cure Poison",
            "Rebirth", "Innervate",
        })
        for index = 1, ns.Slots.MAX do
            ns.Slots.Set(index, "")
        end
        ns.SettingsPanel.EnsureBuilt()

        local picker = openOn(ns, 1)
        local firstBefore = picker.buttons[1].label:GetText()

        picker.scripts.OnMouseWheel(picker, -1)

        assertTrue(picker.buttons[1].label:GetText() ~= firstBefore, "the list moved")
    end)

    it("does not scroll past the end of the list", function()
        local ns = withSpellbook()
        local picker = openOn(ns, 1)

        for _ = 1, 20 do
            picker.scripts.OnMouseWheel(picker, -1)
        end

        assertEqual(0, picker.offset, "four entries do not fill ten rows")
    end)
end)

describe("what the picker will and will not offer", function()
    local function pickerFor(ns, slot)
        local control = controlFor(ns, "char", "spells")
        control.picks[slot].scripts.OnClick(control.picks[slot])
        return ns.SettingsPanel.picker
    end

    local function labels(picker)
        local seen = {}
        for _, button in ipairs(picker.buttons) do
            if button:IsShown() then
                seen[button.label:GetText()] = true
            end
        end
        return seen
    end

    local function ready(env, ns)
        for index = 1, ns.Slots.MAX do
            ns.Slots.Set(index, "")
        end
        ns.SettingsPanel.EnsureBuilt()
    end

    it("leaves out everything that is not cast on a friendly target", function()
        -- A spellbook is not a list of heals. Attack, Dodge, Armor
        -- Proficiency, Mining and every profession share it with them.
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch", "Attack", "Mining", "Dodge" })
        env.__spellHelpful["Attack"] = false
        env.__spellHelpful["Mining"] = false
        env.__spellHelpful["Dodge"] = false
        ready(env, ns)

        local shown = labels(pickerFor(ns, 1))

        assertTrue(shown["Healing Touch"], "the heal stays")
        assertNil(shown["Attack"])
        assertNil(shown["Mining"])
        assertNil(shown["Dodge"])
    end)

    it("shows everything when a class has no list and the client will not classify", function()
        -- Both fallbacks at once, which is the worst case: no curated list
        -- for this class and no way to ask. An empty picker is worse than
        -- one that lets a few passives through.
        local ns, env = helpers.loadAddon()
        env.units.player.class = "WARRIOR"
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch", "Attack" })
        env.C_Spell.IsSpellHelpful = nil
        ready(env, ns)

        local shown = labels(pickerFor(ns, 1))

        assertTrue(shown["Healing Touch"])
        assertTrue(shown["Attack"], "unclassified is kept, not dropped")
    end)

    it("does not offer a spell another slot already holds", function()
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch", "Rejuvenation" })
        ready(env, ns)
        ns.Slots.Set(1, "Healing Touch")

        local shown = labels(pickerFor(ns, 2))

        assertNil(shown["Healing Touch"], "already on slot 1")
        assertTrue(shown["Rejuvenation"])
    end)

    it("still offers the slot its own spell, so it reads as what it holds", function()
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch", "Rejuvenation" })
        ready(env, ns)
        ns.Slots.Set(2, "Healing Touch")

        local shown = labels(pickerFor(ns, 2))

        assertTrue(shown["Healing Touch"])
    end)

    it("offers a spell again once the slot holding it is emptied", function()
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch", "Rejuvenation" })
        ready(env, ns)
        ns.Slots.Set(1, "Healing Touch")

        for index = 1, ns.Slots.MAX do ns.Slots.Set(index, "") end

        assertTrue(labels(pickerFor(ns, 2))["Healing Touch"])
    end)
end)

describe("slot rows following the button count", function()
    local function control(ns)
        return controlFor(ns, "char", "spells")
    end

    it("shows a row for each button the bar is set to", function()
        local ns = loggedIn()
        ns.charDb.slots = 4
        ns.SettingsPanel.Refresh()

        assertTrue(control(ns).slotRows[4]:IsShown())
        assertTrue(control(ns).picks[4]:IsShown())
    end)

    it("hides the rows past it, Pick button and number with them", function()
        -- A slot past the count has nowhere to appear on the bar, so
        -- offering to fill it is offering nothing.
        local ns = loggedIn()
        ns.charDb.slots = 4
        ns.SettingsPanel.Refresh()

        assertFalse(control(ns).slotRows[5]:IsShown())
        assertFalse(control(ns).picks[5]:IsShown())
    end)

    it("brings rows back as the slider is dragged up", function()
        local ns = loggedIn()
        ns.charDb.slots = 4
        ns.SettingsPanel.Refresh()
        assertFalse(control(ns).picks[6]:IsShown())

        controlFor(ns, "char", "slots").widget:SetValue(6)

        assertTrue(control(ns).picks[6]:IsShown(), "the panel keeps up with the slider")
        assertFalse(control(ns).picks[7]:IsShown())
    end)

    it("brings rows back as the slider is dragged up, where the game draws the timers", function()
        -- On 1.60.1 the slider's ApplyAll raised before the panel redrew,
        -- so the list stayed one row short of the count it showed.
        local ns, env = helpers.loadAddon()
        env.__auraContainer = true
        helpers.login(ns, env)
        ns.SettingsPanel.EnsureBuilt()
        ns.charDb.slots = 7
        ns.SettingsPanel.Refresh()

        controlFor(ns, "char", "slots").widget:SetValue(8)

        assertTrue(control(ns).picks[8]:IsShown(), "the panel keeps up with the slider")
    end)

    it("survives the slider refreshing itself without looping", function()
        -- The slider's Refresh sets its own value, the client answers with
        -- OnValueChanged, and that onChange refreshes the panel again.
        local ns = loggedIn()

        local ok = pcall(ns.SettingsPanel.Refresh)

        assertTrue(ok, "a refresh must not start another that never ends")
    end)
end)

describe("marking the spell a slot already holds", function()
    local function openOn(ns, slot)
        local control = controlFor(ns, "char", "spells")
        control.picks[slot].scripts.OnClick(control.picks[slot])
        return ns.SettingsPanel.picker
    end

    local function entryFor(picker, name)
        for _, button in ipairs(picker.buttons) do
            if button:IsShown() and button.label:GetText() == name then
                return button
            end
        end
    end

    it("highlights the slot's current spell in the list", function()
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch", "Rejuvenation" })
        ns.SettingsPanel.EnsureBuilt()
        -- Emptied first: the seed fills slots 1-4, and a spell another slot
        -- holds is not offered, so Rejuvenation would not be in the list to
        -- check against.
        for index = 1, ns.Slots.MAX do
            ns.Slots.Set(index, "")
        end
        ns.Slots.Set(1, "Healing Touch")

        local picker = openOn(ns, 1)

        assertTrue(entryFor(picker, "Healing Touch").selected:IsShown())
        assertFalse(entryFor(picker, "Rejuvenation").selected:IsShown())
    end)

    it("marks nothing when the slot is empty", function()
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch" })
        ns.SettingsPanel.EnsureBuilt()
        for index = 1, ns.Slots.MAX do ns.Slots.Set(index, "") end

        local picker = openOn(ns, 1)

        assertFalse(entryFor(picker, "Healing Touch").selected:IsShown())
        assertFalse(entryFor(picker, "(empty this slot)").selected:IsShown(),
            "emptying a slot is an action, not a thing a slot holds")
    end)
end)


describe("the picker rows taking the mouse", function()
    -- A Button made without a template does not arrive mouse-enabled. It
    -- looks entirely correct -- right size, right place, right text -- and
    -- takes no click and shows no mouseover. Both symptoms at once, and
    -- nothing in the frame to say why.
    it("enables the mouse on every row of the list", function()
        local ns, env = helpers.loadAddon()
        helpers.login(ns, env)
        env.__learnSpells({ "Healing Touch" })
        ns.SettingsPanel.EnsureBuilt()

        local control = controlFor(ns, "char", "spells")
        control.picks[1].scripts.OnClick(control.picks[1])

        for index, button in ipairs(ns.SettingsPanel.picker.buttons) do
            assertTrue(button.mouseEnabled, "row " .. index .. " takes the mouse")
        end
    end)

    it("gives every row a highlight to show while the cursor is on it", function()
        local ns = loggedIn()
        local control = controlFor(ns, "char", "spells")
        control.picks[1].scripts.OnClick(control.picks[1])

        for _, button in ipairs(ns.SettingsPanel.picker.buttons) do
            assertEqual("HIGHLIGHT", button.highlight.drawLayer)
        end
    end)
end)

describe("closing the picker by clicking away", function()
    local function opened(ns)
        local control = controlFor(ns, "char", "spells")
        control.picks[1].scripts.OnClick(control.picks[1])
        return ns.SettingsPanel.picker
    end

    it("closes on a click on the panel behind it", function()
        -- The panel, not a frame stretched over the screen. A covering frame
        -- has to be above everything to see a click and below the list so as
        -- not to take one, and getting that wrong left the list taking no
        -- clicks at all. The panel is the list's own ancestor, so the list is
        -- always above it.
        local ns = loggedIn()
        local picker = opened(ns)
        assertTrue(picker:IsShown())

        local panel = ns.SettingsPanel.panel
        panel.scripts.OnMouseDown(panel)

        assertFalse(picker:IsShown())
    end)

    it("leaves nothing covering the screen behind it", function()
        -- What the covering frame cost: while it was up, every click on the
        -- panel went to it rather than to what was clicked.
        local ns = loggedIn()
        opened(ns)

        assertNil(ns.SettingsPanel.picker.catcher)
    end)

    it("takes the mouse on the panel so the click has somewhere to land", function()
        local ns = loggedIn()
        opened(ns)

        assertTrue(ns.SettingsPanel.panel.mouseEnabled)
    end)
end)

describe("the picker rows answering a click", function()
    it("asks for both edges, as the spell buttons do", function()
        -- This client acts on the press where others act on the release.
        -- Choosing hides the list, so the second pass finds nothing to click
        -- and only one choice is ever made.
        local ns = loggedIn()
        local control = controlFor(ns, "char", "spells")
        control.picks[1].scripts.OnClick(control.picks[1])

        local registered = {}
        for _, click in ipairs(ns.SettingsPanel.picker.buttons[1].clickRegistrations or {}) do
            registered[click] = true
        end

        assertTrue(registered.AnyDown, "the press, which is what this client acts on")
        assertTrue(registered.AnyUp)
    end)
end)

describe("dragging a slot row to reorder it", function()
    local STRIP_TOP = 500

    local function rows(ns)
        return controlFor(ns, "char", "spells").slotRows
    end

    local function filled(ns, names)
        for index = 1, ns.Slots.MAX do
            ns.Slots.Set(index, names[index] or "")
        end
        ns.SettingsPanel.Refresh()
    end

    --- Drive a whole drag: grab `from`, move the cursor over position `to`,
    -- let go. The row's own top is staged so the strip's resting geometry --
    -- read once at drag start -- works out to STRIP_TOP.
    local function dragOnto(ns, env, from, to)
        local pitch = ns.SettingsPanel.ROW_PITCH
        local row = rows(ns)[from]

        row.top = STRIP_TOP - (from - 1) * pitch
        row.scripts.OnDragStart(row)

        -- Half a row into the target, which is where a hand aiming at it
        -- would be.
        env.__cursorY = STRIP_TOP - (to - 1) * pitch - pitch / 2
        row.scripts.OnUpdate(row)

        row.scripts.OnDragStop(row)
    end

    it("takes the mouse, or there is nothing to start a drag with", function()
        local ns = loggedIn()
        for index, row in ipairs(rows(ns)) do
            assertTrue(row.mouseEnabled, "row " .. index)
            assertTrue(row.dragRegistered ~= nil, "row " .. index .. " accepts a drag")
        end
    end)

    it("moves the dragged spell to the position it was dropped on", function()
        local ns, env = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch", "Mark of the Wild" })

        dragOnto(ns, env, 3, 1)

        assertEqual("Mark of the Wild", ns.Slots.Spell(1))
        assertEqual("Rejuvenation", ns.Slots.Spell(2))
        assertEqual("Healing Touch", ns.Slots.Spell(3))
    end)

    it("shows the new order on the panel straight away", function()
        local ns, env = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch" })

        dragOnto(ns, env, 2, 1)

        assertEqual("Healing Touch", rows(ns)[1].label:GetText())
    end)

    it("puts the new order on the bar as well as in the panel", function()
        local ns, env = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch" })
        ns.Group.ApplyAll()

        dragOnto(ns, env, 2, 1)

        assertEqual(
            "Healing Touch",
            helpers.attrs(helpers.rowFor(ns, "party1").buttons[1]).spell
        )
    end)

    it("changes nothing when it is let go where it started", function()
        local ns, env = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch" })

        dragOnto(ns, env, 1, 1)

        assertEqual("Rejuvenation", ns.Slots.Spell(1))
    end)

    it("parts the other rows to leave a gap where it would land", function()
        -- The whole point of the drag: seeing the others move is what says
        -- where the one in hand is going.
        local ns, env = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch", "Mark of the Wild" })

        local pitch = ns.SettingsPanel.ROW_PITCH
        local row = rows(ns)[3]
        local before = select(5, rows(ns)[1]:GetPoint())

        row.top = STRIP_TOP - 2 * pitch
        row.scripts.OnDragStart(row)
        env.__cursorY = STRIP_TOP - pitch / 2
        row.scripts.OnUpdate(row)

        local during = select(5, rows(ns)[1]:GetPoint())
        assertTrue(during < before, "row 1 moved down to open the gap at the top")
    end)

    it("puts every row back where it belongs once the drag is over", function()
        -- The preview leaves rows somewhere that means nothing afterwards,
        -- and a drag that changes no order must leave the strip looking
        -- exactly as it did.
        local ns, env = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch", "Mark of the Wild" })

        local before = select(5, rows(ns)[1]:GetPoint())
        dragOnto(ns, env, 1, 1)

        assertEqual(before, select(5, rows(ns)[1]:GetPoint()))
    end)

    it("lifts the dragged row above the ones it passes over", function()
        local ns, env = loggedIn()
        filled(ns, { "Rejuvenation", "Healing Touch" })

        local row = rows(ns)[2]
        row.top = STRIP_TOP - ns.SettingsPanel.ROW_PITCH
        row.scripts.OnDragStart(row)

        assertTrue(row.moving, "and follows the cursor")
        assertTrue(row:GetFrameLevel() > rows(ns)[1]:GetFrameLevel())
    end)
end)

describe("working out where a dragged row would land", function()
    local function position(ns, stripTop, cursorY, count)
        return ns.SettingsPanel.DropPosition(stripTop, cursorY, 24, count)
    end

    it("reads a height as the row it falls in", function()
        local ns = loggedIn()

        assertEqual(1, position(ns, 500, 490, 6), "ten below the top is row 1")
        assertEqual(2, position(ns, 500, 470, 6))
        assertEqual(3, position(ns, 500, 450, 6))
    end)

    it("clamps to the strip rather than running off either end", function()
        local ns = loggedIn()

        assertEqual(1, position(ns, 500, 900, 6), "above the strip")
        assertEqual(6, position(ns, 500, -900, 6), "below it")
    end)

    it("says nothing when the client will not give a cursor height", function()
        local ns = loggedIn()
        assertNil(position(ns, 500, nil, 6))
        assertNil(ns.SettingsPanel.DropPosition(500, 400, 0, 6))
    end)
end)

describe("where the other rows go during a drag", function()
    it("leaves a gap at the target and keeps the rest in order", function()
        local ns = loggedIn()
        local positions = ns.SettingsPanel.PreviewPositions(3, 1, 3)

        assertNil(positions[3], "the dragged row is not theirs to place")
        assertEqual(2, positions[1], "pushed down past the gap")
        assertEqual(3, positions[2])
    end)

    it("leaves the gap at the bottom just as readily", function()
        local ns = loggedIn()
        local positions = ns.SettingsPanel.PreviewPositions(1, 3, 3)

        assertEqual(1, positions[2])
        assertEqual(2, positions[3])
    end)

    it("changes nothing when the gap is where the row already was", function()
        local ns = loggedIn()
        local positions = ns.SettingsPanel.PreviewPositions(2, 2, 3)

        assertEqual(1, positions[1])
        assertEqual(3, positions[3])
    end)
end)

describe("scrolling the settings", function()
    -- The settings outgrew the canvas the game gives the panel, and the last
    -- few fell off the bottom of it.
    it("puts every control in a scroll frame", function()
        local ns = loggedIn()
        local scroll = ns.SettingsPanel.scroll

        assertEqual("UIPanelScrollFrameTemplate", scroll.template)
        assertEqual(ns.SettingsPanel.content, scroll:GetScrollChild())
        for _, control in ipairs(ns.SettingsPanel.controls) do
            if control.widget then
                assertEqual(ns.SettingsPanel.content, control.widget:GetParent())
            end
        end
    end)

    it("makes the scroll range reach past the lowest setting", function()
        local ns = loggedIn()
        local lowest = 0
        for _, control in ipairs(ns.SettingsPanel.controls) do
            if control.widget then
                -- The vertical offset is last, whether the anchor named a
                -- relative frame or not.
                local point = { control.widget:GetPoint(1) }
                local y = point[#point]
                if type(y) == "number" then
                    lowest = math.min(lowest, y)
                end
            end
        end

        -- Those offsets are from the hint's bottom edge, and the hint itself
        -- starts 46px down the page.
        assertTrue(ns.SettingsPanel.content:GetHeight() > 46 - lowest)
    end)

    it("makes the scroll range as tall as the hint really is", function()
        -- The columns hang off the hint, so a hint that wraps to another line
        -- pushes them all down, and the scroll range has to follow.
        local ns = loggedIn()
        local panel, content = ns.SettingsPanel.panel, ns.SettingsPanel.content
        local function shownWith(height)
            ns.SettingsPanel.hint.stringHeight = height
            panel:Hide()
            panel:Show()
            return content:GetHeight()
        end
        assertEqual(50, shownWith(80) - shownWith(30), "a taller hint, a longer page")
        assertTrue(shownWith(0) > 0, "and a guess when the client will not measure it")
    end)

    it("keeps the picker out of the scroll frame, so a low row's list is not cut off", function()
        local ns = loggedIn()
        local control = controlFor(ns, "char", "spells")
        control.picks[1].scripts.OnClick(control.picks[1])

        assertEqual(ns.SettingsPanel.panel, ns.SettingsPanel.picker:GetParent())
    end)

    it("closes the picker on a click on the scrolling content", function()
        local ns = loggedIn()
        local control = controlFor(ns, "char", "spells")
        control.picks[1].scripts.OnClick(control.picks[1])

        local content = ns.SettingsPanel.content
        content.scripts.OnMouseDown(content)

        assertFalse(ns.SettingsPanel.picker:IsShown())
    end)

    it("closes the picker when the panel scrolls out from under it", function()
        local ns = loggedIn()
        local control = controlFor(ns, "char", "spells")
        control.picks[1].scripts.OnClick(control.picks[1])

        local scroll = ns.SettingsPanel.scroll
        scroll.scripts.OnVerticalScroll(scroll, 40)

        assertFalse(ns.SettingsPanel.picker:IsShown())
    end)

    it("still builds, unscrolled, on a client without the template", function()
        local ns, env = helpers.loadAddon()
        env.__missingTemplates.UIPanelScrollFrameTemplate = true
        helpers.login(ns, env)
        ns.SettingsPanel.EnsureBuilt()

        assertEqual(ns.SettingsPanel.panel, ns.SettingsPanel.content)
        assertTrue(#ns.SettingsPanel.controls > 0)
    end)
end)

describe("the invert option", function()
    it("leaves an ordinary checkbox showing the stored value as it is", function()
        local ns = loggedIn()
        local control = controlFor(ns, "bar", "locked")

        ns.db.bar.locked = true
        ns.SettingsPanel.Refresh()
        assertTrue(control.widget:GetChecked())
        ns.db.bar.locked = false
        ns.SettingsPanel.Refresh()
        assertFalse(control.widget:GetChecked())

        control.widget:SetChecked(false)
        control.widget.scripts.OnClick(control.widget)
        assertEqual(false, ns.db.bar.locked)
        control.widget:SetChecked(true)
        control.widget.scripts.OnClick(control.widget)
        assertEqual(true, ns.db.bar.locked)
    end)

    it("shows an inverted checkbox ticked while the stored value is false", function()
        local ns, env = helpers.loadAddon()
        ns.RegisterSetting({
            store = "bar", key = "locked", type = "checkbox", invert = true, name = "Unlocked",
        })
        helpers.login(ns, env)
        ns.SettingsPanel.EnsureBuilt()
        local last = ns.SettingsPanel.controls[#ns.SettingsPanel.controls]
        assertEqual("Unlocked", last.setting.name)
        ns.db.bar.locked = false
        ns.SettingsPanel.Refresh()
        assertTrue(last.widget:GetChecked(), "stored false shows ticked")

        ns.db.bar.locked = true
        ns.SettingsPanel.Refresh()
        assertFalse(last.widget:GetChecked())

        last.widget:SetChecked(true)
        last.widget.scripts.OnClick(last.widget)
        assertEqual(false, ns.db.bar.locked, "a tick stores the opposite")
    end)
end)
