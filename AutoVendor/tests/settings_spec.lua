local helpers = require("helpers")

local function loggedIn()
    local ns, env = helpers.loadAddon()
    helpers.login(env)
    return ns, env
end

--- Logged in with the page on screen, as the options window shows it.
local function opened()
    local ns, env = loggedIn()
    ns.SettingsPanel.panel:Show()
    return ns, env, ns.SettingsPanel
end

--- The rows the page is showing, top to bottom: rows are kept for reuse, so
-- one hidden is not part of the list.
local function shownRows(panel)
    local rows = {}
    for _, row in ipairs(panel.rows) do
        if row.frame:IsShown() then
            rows[#rows + 1] = row
        end
    end
    return rows
end

local function shownNames(panel)
    local names = {}
    for _, row in ipairs(shownRows(panel)) do
        names[#names + 1] = row.label:GetText()
    end
    return table.concat(names, ", ")
end

local function hasText(frame, pattern)
    for _, fontString in ipairs(frame.fontStrings or {}) do
        if tostring(fontString:GetText()):find(pattern) then
            return true
        end
    end
    return false
end

describe("the settings page", function()
    it("is a page in the game's options, named AutoVendor", function()
        local _, env = loggedIn()
        assertEqual("AutoVendor", env.__settingsCategory.name)
    end)

    it("opens from /av settings", function()
        local _, env = loggedIn()
        helpers.command(env, "settings")
        assertEqual("category-id", env.__openedCategory)
    end)

    it("is in /av's help", function()
        local _, env = loggedIn()
        helpers.command(env, "help")
        assertMatch("/av settings", helpers.printed(env))
    end)

    it("heads the page with AutoVendor's own logo, not the tiled icon", function()
        local _, _, panel = opened()
        assertEqual("Interface\\AddOns\\AutoVendor\\logo", panel.logo:GetTexture())
    end)

    it("shows the version from the addon's metadata", function()
        local _, _, panel = opened()
        assertTrue(hasText(panel.content, "^Version 9%.9%.9$"))
    end)

    it("says what AutoVendor does", function()
        local _, _, panel = opened()
        assertTrue(hasText(panel.content, "grey"))
    end)

    it("is not built until it is first shown", function()
        local ns = loggedIn()
        assertNil(ns.SettingsPanel.logo)
    end)

    it("says so on a client without a settings panel", function()
        local ns, env = helpers.loadAddon()
        env.Settings = nil
        helpers.login(env)
        helpers.command(env, "settings")
        assertMatch("no settings panel", helpers.printed(env))
    end)
end)

--- Click a checkbox the way the player does: the tick flips, then OnClick.
local function click(checkbox)
    checkbox:SetChecked(not checkbox:GetChecked())
    checkbox.scripts.OnClick(checkbox)
end

describe("the page's switches", function()
    it("are all ticked to begin with", function()
        local _, _, panel = opened()
        assertTrue(panel.sell:GetChecked())
        assertTrue(panel.repair:GetChecked())
        assertTrue(panel.undercut:GetChecked())
        assertTrue(panel.deals:GetChecked())
    end)

    it("turn the Vendor deals tab off and on again", function()
        local ns, _, panel = opened()
        click(panel.deals)
        assertFalse(ns.db.deals)
        click(panel.deals)
        assertTrue(ns.db.deals)
    end)

    it("turn repairs off and on again", function()
        local ns, _, panel = opened()
        click(panel.repair)
        assertFalse(ns.db.repair)
        click(panel.repair)
        assertTrue(ns.db.repair)
    end)

    it("turn selling off and on again", function()
        local ns, _, panel = opened()
        click(panel.sell)
        assertFalse(ns.db.sell)
        click(panel.sell)
        assertTrue(ns.db.sell)
    end)

    it("turn undercutting off and on again", function()
        local ns, _, panel = opened()
        click(panel.undercut)
        assertFalse(ns.db.undercut)
        click(panel.undercut)
        assertTrue(ns.db.undercut)
    end)

    it("are labelled with what they do", function()
        local _, _, panel = opened()
        assertTrue(hasText(panel.repair, "^Repair my gear at merchants that can$"))
        assertTrue(hasText(panel.sell, "^Sell grey items and my junk list$"))
        assertTrue(hasText(panel.undercut, "^Post auctions one copper under the cheapest$"))
        assertTrue(hasText(panel.deals, "^A Vendor deals tab at the auction house$"))
    end)

    it("follow /av repair, /av sell, /av undercut and /av deals while the page is open", function()
        local _, env, panel = opened()
        helpers.command(env, "repair")
        assertFalse(panel.repair:GetChecked())
        helpers.command(env, "sell")
        assertFalse(panel.sell:GetChecked())
        helpers.command(env, "undercut")
        assertFalse(panel.undercut:GetChecked())
        helpers.command(env, "deals")
        assertFalse(panel.deals:GetChecked())
    end)

    it("show what was saved before a reload", function()
        local _, env = loggedIn()
        helpers.command(env, "repair")
        local ns = helpers.reload(env)
        ns.SettingsPanel.panel:Show()
        assertFalse(ns.SettingsPanel.repair:GetChecked())
        assertTrue(ns.SettingsPanel.sell:GetChecked())
    end)
end)

describe("the page's least profit slider", function()
    it("hangs under the Vendor deals box, at 50 copper to begin with", function()
        local ns, _, panel = opened()

        assertEqual("OptionsSliderTemplate", panel.minProfit.template)
        assertEqual(ns.Deals.StepOf(50), panel.minProfit:GetValue())
        assertEqual("Least profit for a vendor deal: 50c", panel.minProfitLabel:GetText())
    end)

    it("sets the least profit when dragged", function()
        local ns, _, panel = opened()

        panel.minProfit:Drag(ns.Deals.StepOf(200))

        assertEqual(200, ns.db.dealsMinProfit)
        assertEqual("Least profit for a vendor deal: 2s", panel.minProfitLabel:GetText())
    end)

    it("follows a change made on the auction house tab", function()
        local ns, _, panel = opened()

        ns.Deals.SetMinProfit(1000)

        assertEqual(ns.Deals.StepOf(1000), panel.minProfit:GetValue())
        assertEqual("Least profit for a vendor deal: 10s", panel.minProfitLabel:GetText())
    end)
end)

--- What `widget` is first anchored to, and how far below it.
local function anchor(widget)
    local point = widget.points[1]
    return point[2], point[3], point[5]
end

describe("the page's layout", function()
    -- Each part hangs from the one above it, so a description that wraps to
    -- another line pushes the rest down instead of running into it.
    it("puts the switches under the description, then the list's heading under them", function()
        local _, _, panel = opened()
        local to, where, y = anchor(panel.sell)
        assertEqual(panel.hint, to)
        assertEqual("BOTTOMLEFT", where)
        assertEqual(-16, y)
        assertEqual(panel.sell, (anchor(panel.repair)))
        assertEqual(panel.repair, (anchor(panel.undercut)))
        assertEqual(panel.undercut, (anchor(panel.deals)))
        assertEqual(panel.deals, (anchor(panel.minProfitLabel)))
        assertEqual(panel.minProfitLabel, (anchor(panel.minProfit)))
        assertEqual(panel.minProfit, (anchor(panel.minimap)))
        assertEqual(panel.minimap, (anchor(panel.heading)))
    end)

    it("puts the list just under its heading", function()
        local ns, env = loggedIn()
        helpers.command(env, "keep 3300")
        helpers.command(env, "keep 7073")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        local to, where, y = anchor(panel.rows[1].frame)
        assertEqual(panel.heading, to)
        assertEqual("BOTTOMLEFT", where)
        assertTrue(y <= -8 and y >= -10, "a small gap under the heading")
        local _, _, second = anchor(panel.rows[2].frame)
        assertTrue(second < y, "the second row below the first")
        assertEqual(panel.heading, (anchor(panel.empty)))
    end)
end)

describe("the page's kept items", function()
    it("says nothing is kept, and how to keep something", function()
        local _, _, panel = opened()
        assertEqual("", shownNames(panel))
        assertTrue(panel.empty:IsShown())
        assertMatch("/av keep", panel.empty:GetText())
        assertMatch("Shift%-click", panel.empty:GetText())
    end)

    it("lists every kept item by name, in name order", function()
        local ns, env = loggedIn()
        helpers.command(env, "keep 3300")
        helpers.command(env, "keep 7073")
        ns.SettingsPanel.panel:Show()
        assertEqual("Broken Fang, Rabbit's Foot", shownNames(ns.SettingsPanel))
        assertFalse(ns.SettingsPanel.empty:IsShown())
    end)

    it("sells an item again from its row's button, as /av unkeep does", function()
        local ns, env = loggedIn()
        helpers.command(env, "keep 3300")
        helpers.command(env, "keep 7073")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        local fang = shownRows(panel)[1]
        fang.button.scripts.OnClick(fang.button)

        assertFalse(ns.Keep.Has(7073))
        assertTrue(ns.Keep.Has(3300))
        assertMatch("No longer keeping %[Broken Fang%]%.", helpers.printed(env))
        assertEqual("Rabbit's Foot", shownNames(panel))
    end)

    it("says nothing is kept once the last one is sold again", function()
        local ns, env = loggedIn()
        helpers.command(env, "keep 7073")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        local row = shownRows(panel)[1]
        row.button.scripts.OnClick(row.button)

        assertEqual("", shownNames(panel))
        assertTrue(panel.empty:IsShown())
    end)

    it("follows /av keep and /av unkeep while the page is open", function()
        local _, env, panel = opened()
        helpers.command(env, "keep " .. env.__link(7073))
        assertEqual("Broken Fang", shownNames(panel))
        helpers.command(env, "keep 3300")
        assertEqual("Broken Fang, Rabbit's Foot", shownNames(panel))
        helpers.command(env, "unkeep 7073")
        assertEqual("Rabbit's Foot", shownNames(panel))
    end)

    it("shows what was kept since it was last open", function()
        local ns, env, panel = opened()
        panel.panel:Hide()
        ns.db.keep[1411] = "Withered Staff"
        panel.panel:Show()
        assertEqual("Withered Staff", shownNames(panel))
    end)
end)

--- The junk list's names the page is showing, top to bottom.
local function shownJunk(panel)
    local names = {}
    for _, row in ipairs(panel.junkRows) do
        if row.frame:IsShown() then
            names[#names + 1] = row.label:GetText()
        end
    end
    return table.concat(names, ", ")
end

describe("the page's junk list", function()
    it("says nothing is always sold, and how to add something", function()
        local _, _, panel = opened()
        assertEqual("", shownJunk(panel))
        assertTrue(panel.junkEmpty:IsShown())
        assertEqual("Nothing is always sold. Click an item in your bags below to add it.", panel.junkEmpty:GetText())
        assertTrue(hasText(panel.content, "^Always sold$"))
    end)

    it("lists every listed item by name, in name order", function()
        local ns, env = loggedIn()
        helpers.command(env, "junk 117")
        helpers.command(env, "junk 2589")
        ns.SettingsPanel.panel:Show()
        assertEqual("Linen Cloth, Tough Jerky", shownJunk(ns.SettingsPanel))
        assertFalse(ns.SettingsPanel.junkEmpty:IsShown())
    end)

    it("stops selling an item from its row's button, as /av unjunk does", function()
        local ns, env = loggedIn()
        helpers.command(env, "junk 2589")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        local row = panel.junkRows[1]
        assertEqual("Stop selling", row.button:GetText())
        row.button.scripts.OnClick(row.button)

        assertFalse(ns.Junk.Has(2589))
        assertMatch("No longer selling %[Linen Cloth%]%.", helpers.printed(env))
        assertEqual("", shownJunk(panel))
        assertTrue(panel.junkEmpty:IsShown())
    end)

    it("follows /av junk and /av unjunk while the page is open", function()
        local _, env, panel = opened()
        helpers.command(env, "junk 2589")
        assertEqual("Linen Cloth", shownJunk(panel))
        helpers.command(env, "unjunk 2589")
        assertEqual("", shownJunk(panel))
    end)

    it("hangs under the keep list, however long that is", function()
        local ns, env = loggedIn()
        helpers.command(env, "keep 3300")
        helpers.command(env, "keep 7073")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        local to, where, y = anchor(panel.junkHeading)
        assertEqual(panel.rows[2].frame, to)
        assertEqual("BOTTOMLEFT", where)
        assertEqual(-12, y)

        helpers.command(env, "unkeep 3300")
        helpers.command(env, "unkeep 7073")
        assertEqual(panel.empty, (anchor(panel.junkHeading)))
    end)

    it("puts its rows just under its heading, in a box of their own", function()
        local ns, env = loggedIn()
        helpers.command(env, "junk 2589")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        local to, where, y = anchor(panel.junkScroll)
        assertEqual(panel.junkHeading, to)
        assertEqual("BOTTOMLEFT", where)
        assertEqual(-8, y)
        local row, top, rowY = anchor(panel.junkRows[1].frame)
        assertEqual(panel.junkScroll.scrollChild, row)
        assertEqual("TOPLEFT", top)
        assertEqual(0, rowY)
        assertEqual(panel.junkHeading, (anchor(panel.junkEmpty)))
    end)
end)

--- `count` white items of their own on the junk list, ids from 5001, named
-- so they sort in that order.
local function manyJunk(ns, env, count)
    for index = 1, count do
        local id = 5000 + index
        env.__items[id] = { name = string.format("Item %02d", index), quality = 1, price = 1 }
        ns.Junk.Add(id, env.__items[id].name)
    end
end

--- A turn of the mouse wheel over `frame`: 1 up, -1 down.
local function wheel(frame, delta)
    frame.scripts.OnMouseWheel(frame, delta)
end

describe("a long junk list", function()
    it("shows eight rows and scrolls the rest inside its box", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 10)

        local scroll = panel.junkScroll
        assertEqual("UIPanelScrollFrameTemplate", scroll.template)
        assertEqual(panel.content, scroll.parent)
        assertEqual(scroll.scrollChild, panel.junkRows[10].frame.parent)
        assertEqual(8 * 24, scroll:GetHeight())
        assertEqual(10 * 24, scroll.scrollChild:GetHeight())
        assertTrue(scroll.ScrollBar:IsShown(), "a scroll bar for the rows out of sight")
    end)

    it("fits its box to the rows, with no scroll bar, at eight or fewer", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 3)

        assertEqual(3 * 24, panel.junkScroll:GetHeight())
        assertFalse(panel.junkScroll.ScrollBar:IsShown())

        manyJunk(ns, env, 8)
        assertEqual(8 * 24, panel.junkScroll:GetHeight())
        assertFalse(panel.junkScroll.ScrollBar:IsShown())
    end)

    it("stops the page growing past eight rows", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 8)
        local eight = panel.content:GetHeight()

        manyJunk(ns, env, 12)

        assertEqual(eight, panel.content:GetHeight())
    end)

    it("puts the bags under its box", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 10)

        local point = panel.bagsHeading.points[#panel.bagsHeading.points]
        assertEqual(panel.junkScroll, point[2])
        assertEqual("BOTTOMLEFT", point[3])
    end)

    it("hides its box while the list is empty", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 2)
        assertTrue(panel.junkScroll:IsShown())

        ns.Junk.Remove(5001)
        ns.Junk.Remove(5002)

        assertFalse(panel.junkScroll:IsShown())
        assertTrue(panel.junkEmpty:IsShown())
        assertEqual(panel.junkEmpty, (anchor(panel.bagsHeading)))
    end)

    it("scrolls two rows a turn of the wheel, and no further than its end", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 11)
        local scroll = panel.junkScroll

        wheel(scroll, -1)
        assertEqual(48, scroll:GetVerticalScroll())
        wheel(scroll, -1)
        assertEqual(72, scroll:GetVerticalScroll(), "three rows out of sight, and no more")
        wheel(scroll, 1)
        assertEqual(24, scroll:GetVerticalScroll())
        wheel(scroll, 1)
        assertEqual(0, scroll:GetVerticalScroll())
    end)

    it("hands the wheel on to the page at either end", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 10)
        local scroll = panel.junkScroll
        local turns = {}
        panel.scroll:SetScript("OnMouseWheel", function(_, delta)
            turns[#turns + 1] = delta
        end)

        wheel(scroll, 1)
        assertEqual("1", table.concat(turns, " "), "at the top, up scrolls the page")
        assertEqual(0, scroll:GetVerticalScroll())

        wheel(scroll, -1)
        wheel(scroll, -1)
        assertEqual("1 -1", table.concat(turns, " "), "at the bottom, down scrolls the page")
        assertEqual(48, scroll:GetVerticalScroll())
    end)

    it("hands every turn of the wheel to the page while it all fits", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 3)
        local turns = 0
        panel.scroll:SetScript("OnMouseWheel", function()
            turns = turns + 1
        end)

        wheel(panel.junkScroll, -1)

        assertEqual(1, turns)
        assertEqual(0, panel.junkScroll:GetVerticalScroll())
    end)

    it("keeps its place as items come off, as far as the list still reaches", function()
        local ns, env, panel = opened()
        manyJunk(ns, env, 10)
        local scroll = panel.junkScroll
        wheel(scroll, -1)
        assertEqual(48, scroll:GetVerticalScroll())

        ns.Junk.Remove(5010)
        assertEqual(24, scroll:GetVerticalScroll())
        assertTrue(scroll.ScrollBar:IsShown())

        ns.Junk.Remove(5009)
        assertEqual(0, scroll:GetVerticalScroll())
        assertFalse(scroll.ScrollBar:IsShown())
    end)

    it("lists every item on the page itself on a client without the scroll template", function()
        local ns, env = helpers.loadAddon()
        env.__missingTemplates.UIPanelScrollFrameTemplate = true
        helpers.login(env)
        local panel = ns.SettingsPanel
        panel.panel:Show()
        manyJunk(ns, env, 10)

        assertNil(panel.junkScroll)
        assertEqual(panel.panel, panel.junkRows[10].frame.parent)
        local to, where = anchor(panel.junkRows[1].frame)
        assertEqual(panel.junkHeading, to)
        assertEqual("BOTTOMLEFT", where)
        assertEqual("Item 01, Item 02, Item 03, Item 04, Item 05, Item 06, Item 07, Item 08, Item 09, Item 10",
            shownJunk(panel))
    end)
end)

--- A label's colour, "r g b", rounded to two places.
local function colour(label)
    local r, g, b = label:GetTextColor()
    if not r then
        return "none"
    end
    return string.format("%.2f %.2f %.2f", r, g, b)
end

describe("an item on the page's lists", function()
    it("shows the item's icon beside its name", function()
        local ns, env = loggedIn()
        helpers.command(env, "junk 2589")
        helpers.command(env, "keep 3300")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        assertEqual(1000 + 2589, panel.junkRows[1].icon:GetTexture())
        assertEqual(1000 + 3300, panel.rows[1].icon:GetTexture())
        assertEqual("Linen Cloth", panel.junkRows[1].label:GetText())
    end)

    it("writes its name in its quality's colour, as the bags do", function()
        local ns, env = loggedIn()
        helpers.command(env, "junk 6070")
        helpers.command(env, "keep 3300")
        local panel = ns.SettingsPanel
        panel.panel:Show()

        assertEqual("0.12 1.00 0.00", colour(panel.junkRows[1].label))
        assertEqual("0.62 0.62 0.62", colour(panel.rows[1].label))
    end)

    it("takes the colour of the item a reused row now shows", function()
        local ns, env = opened()
        helpers.command(env, "junk 6070")
        helpers.command(env, "unjunk 6070")
        env.__uncached[2589] = true
        helpers.command(env, "junk 2589")

        assertEqual("1.00 1.00 1.00", colour(ns.SettingsPanel.junkRows[1].label))
    end)

    it("colours the name once the client has described the item", function()
        local ns, env = loggedIn()
        env.__uncached[6070] = true
        helpers.command(env, "junk 6070")
        ns.SettingsPanel.panel:Show()
        local label = ns.SettingsPanel.junkRows[1].label
        assertEqual("1.00 1.00 1.00", colour(label))

        env.__uncached[6070] = nil
        helpers.fire(env, "GET_ITEM_INFO_RECEIVED", 6070, true)
        env.__runAllTimers()

        assertEqual("0.12 1.00 0.00", colour(label))
    end)

    it("shows the item's tooltip on hover, and hides it after", function()
        local ns, env = loggedIn()
        helpers.command(env, "junk 2589")
        ns.SettingsPanel.panel:Show()
        local item = ns.SettingsPanel.junkRows[1].item

        item.scripts.OnEnter(item)
        assertEqual(2589, env.GameTooltip.itemID)
        assertEqual(item, env.GameTooltip.owner)
        assertTrue(env.GameTooltip:IsShown())

        item.scripts.OnLeave(item)
        assertFalse(env.GameTooltip:IsShown())
    end)

    it("shows its icon and colour on the older client too", function()
        local ns, env = helpers.loadAddon()
        helpers.legacy(env)
        helpers.login(env)
        helpers.command(env, "junk 6070")
        ns.SettingsPanel.panel:Show()

        assertEqual(1000 + 6070, ns.SettingsPanel.junkRows[1].icon:GetTexture())
        assertEqual("0.12 1.00 0.00", colour(ns.SettingsPanel.junkRows[1].label))
    end)
end)

describe("the page's scrolling", function()
    it("puts the whole page inside the scroll frame", function()
        local _, _, panel = opened()
        assertEqual(panel.content, panel.scroll.scrollChild)
        assertEqual(panel.content, panel.hint.parent)
        assertEqual(panel.content, panel.logo.parent)
    end)

    it("grows by a row for each listed item", function()
        local _, env, panel = opened()
        helpers.command(env, "junk 2589")
        local one = panel.content:GetHeight()
        helpers.command(env, "junk 117")
        local two = panel.content:GetHeight()
        assertTrue(one > 0, "a height is set")
        assertEqual(24, two - one)
    end)
end)

describe("closing the page", function()
    -- Opening a page by command leaves the client queued to fall back to the
    -- game menu when it closes, which is not where the player came from.
    it("does not leave the game menu behind", function()
        local ns, env = loggedIn()
        ns.OpenSettings()
        env.SettingsPanel.scripts.OnHide(env.SettingsPanel)
        env.GameMenuFrame:Show()
        assertFalse(env.GameMenuFrame:IsShown(), "gone before a frame is drawn")
    end)

    it("leaves the game menu alone when the player opened the page from it", function()
        local ns, env = loggedIn()
        ns.OpenSettings()
        env.SettingsPanel.scripts.OnHide(env.SettingsPanel)
        env.__runTimers()

        env.SettingsPanel.scripts.OnHide(env.SettingsPanel)
        env.GameMenuFrame:Show()
        env.__runTimers()
        assertTrue(env.GameMenuFrame:IsShown(), "left where the client put it")
    end)
end)
