local helpers = require("helpers")

local PATTERN = { link = "|cff1eff00|Hitem:21542::|h[Pattern: Winter Boots]|h|r", count = 1, icon = 1, quality = 2 }
local VEST = { link = "|cffffffff|Hitem:2300::|h[Embossed Vest]|h|r", count = 1, icon = 2, quality = 1 }

local TOOLTIPS = {
    [PATTERN.link] = { { leftText = "Pattern: Winter Boots" }, { leftText = "Rugged Leather (4), Rune Thread" } },
    [VEST.link] = { { leftText = "Embossed Vest" }, { leftText = "Chest", rightText = "Leather" } },
}

local function known(env)
    env.__items[21542] = { name = "Pattern: Winter Boots" }
    env.__items[2300] = { name = "Embossed Vest" }
end

-- The game's tooltip data, counting how often it is asked for.
local function withTooltipData(env, tooltips)
    env.__tooltipCalls = 0
    env.C_TooltipInfo = {
        GetHyperlink = function(link)
            env.__tooltipCalls = env.__tooltipCalls + 1
            return { lines = tooltips[link] or {} }
        end,
    }
end

describe("searching an item's tooltip", function()
    local function loaded()
        local ns, env = helpers.loggedIn()
        known(env)
        withTooltipData(env, TOOLTIPS)
        return ns, env
    end

    it("finds a pattern by a reagent in its tooltip", function()
        local ns = loaded()
        assertTrue(ns.Window.Matches(PATTERN.link, "leather"))
    end)

    it("finds armour by the type on the tooltip's right side", function()
        local ns = loaded()
        assertTrue(ns.Window.Matches(VEST.link, "LEATHER"))
    end)

    it("does not match what neither the name nor the tooltip says", function()
        local ns = loaded()
        assertFalse(ns.Window.Matches(VEST.link, "rune"))
    end)

    it("reads each tooltip once", function()
        local ns, env = loaded()
        ns.Window.Matches(PATTERN.link, "l")
        ns.Window.Matches(PATTERN.link, "le")
        assertEqual(1, env.__tooltipCalls)
    end)

    it("reads again an item the client had not loaded yet", function()
        local ns, env = helpers.loggedIn()
        local tooltips = {}
        withTooltipData(env, tooltips)
        assertFalse(ns.Window.Matches(VEST.link, "leather"))
        known(env)
        tooltips[VEST.link] = TOOLTIPS[VEST.link]
        assertTrue(ns.Window.Matches(VEST.link, "leather"))
    end)

    it("lights a slot when its item arrives during a search", function()
        local ns, env = helpers.loggedIn()
        local tooltips = {}
        withTooltipData(env, tooltips)
        ns.db.characters["Stormwind-Carl"] = {
            name = "Carl", realm = "Stormwind", class = "DRUID", saved = env.__now,
            containers = { { id = -1, name = "Bank", size = 8, slots = { VEST } } },
        }
        ns.Window.Open()
        local frame = ns.Window.Frame()
        frame.search:SetText("leather")
        frame.search.scripts.OnTextChanged(frame.search)
        assertEqual(0.25, frame.slots[1].alpha)
        known(env)
        tooltips[VEST.link] = TOOLTIPS[VEST.link]
        helpers.fire(env, "GET_ITEM_INFO_RECEIVED", 2300, true)
        assertEqual(1, frame.slots[1].alpha)
    end)

    it("reads a hidden tooltip on a client without tooltip data", function()
        local ns, env = helpers.loggedIn()
        known(env)
        local create = env.CreateFrame
        function env.CreateFrame(kind, name, parent, template)
            local made = create(kind, name, parent, template)
            if name == "BankBagsScanTooltip" then
                function made:SetOwner() end
                function made:ClearLines() end
                function made:NumLines() return 1 end
                function made:SetHyperlink()
                    env.BankBagsScanTooltipTextLeft1 = { GetText = function() return "Chest" end }
                    env.BankBagsScanTooltipTextRight1 = { GetText = function() return "Leather" end }
                end
            end
            return made
        end
        assertTrue(ns.Window.Matches(VEST.link, "leather"))
    end)
end)
