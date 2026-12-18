local helpers = require("helpers")

--- Logged in, with `setup(env)` run first: saved settings go in there, as
-- the client reads them before ADDON_LOADED.
local function loggedIn(setup, options)
    local ns, env = helpers.loadAddon(nil, options)
    if setup then setup(env) end
    helpers.login(ns, env)
    return ns, env
end

local function settingFor(ns, store, key)
    for _, setting in ipairs(ns.settings) do
        if setting.store == store and setting.key == key then
            return setting
        end
    end
end

local function printed(env)
    return table.concat(env.__printed, "\n")
end

describe("the stance bar", function()
    it("is left alone by default", function()
        local _, env = loggedIn()
        assertEqual(env.UIParent, env.StanceBar:GetParent())
        assertTrue(env.StanceBar:IsVisible())
    end)

    it("is hidden at login when saved hidden", function()
        local _, env = loggedIn(function(env)
            env.ForeverPanelCharDB = { hideStanceBar = true }
        end)
        assertFalse(env.StanceBar:IsVisible())
    end)

    it("stays hidden when the game shows it again", function()
        local ns, env = loggedIn()
        ns.StanceBar.SetHidden(true)
        env.StanceBar:Hide()
        env.StanceBar:Show() -- a form change, or Edit Mode opening
        assertFalse(env.StanceBar:IsVisible())
    end)

    it("turned off while the game shows it, comes back at the next /reload", function()
        local ns, env = loggedIn()
        ns.StanceBar.SetHidden(true)
        ns.StanceBar.SetHidden(false)
        -- Put back on screen from here, its OnShow would run the game's
        -- bar layout from addon code (WoWUIBugs #888).
        assertFalse(env.StanceBar:IsVisible(), "still hidden until the reload")
        assertFalse(ns.charDb.hideStanceBar)
        assertMatch("/reload", printed(env))

        local _, after = loggedIn(function(fresh)
            fresh.ForeverPanelCharDB = env.ForeverPanelCharDB
        end)
        assertTrue(after.StanceBar:IsVisible(), "back after the reload")
    end)

    it("turned off while the game has it hidden, goes back under UIParent at once", function()
        local ns, env = loggedIn()
        ns.StanceBar.SetHidden(true)
        env.StanceBar:Hide() -- the game hides it, as for a vehicle's bar
        ns.StanceBar.SetHidden(false)
        assertEqual(env.UIParent, env.StanceBar:GetParent())
        env.StanceBar:Show() -- the game's own Update, later
        assertTrue(env.StanceBar:IsVisible())
    end)

    it("never makes the game lay out its bars from our code", function()
        local ns, env = loggedIn(function(env)
            env.ForeverPanelCharDB = { hideStanceBar = true }
        end)
        ns.StanceBar.SetHidden(false)
        ns.StanceBar.SetHidden(true)
        env.__inCombat = true
        ns.StanceBar.SetHidden(false)
        env.__inCombat = false
        helpers.fire(env, "PLAYER_REGEN_ENABLED")
        assertEqual(0, env.__barLayouts)
    end)

    it("says nothing in a fight when there is nothing to change", function()
        local _, env = loggedIn(function(env)
            env.__inCombat = true -- a /reload mid-fight
        end)
        assertNil(printed(env):match("stance bar"))
    end)

    it("in combat, waits for the fight to end", function()
        local ns, env = loggedIn()
        env.__inCombat = true
        ns.StanceBar.SetHidden(true)
        assertTrue(env.StanceBar:IsVisible(), "untouched mid-fight")
        assertMatch("when this fight ends", printed(env))
        env.__inCombat = false
        helpers.fire(env, "PLAYER_REGEN_ENABLED")
        assertFalse(env.StanceBar:IsVisible())
    end)

    it("in combat, saves the choice at once", function()
        local ns, env = loggedIn()
        env.__inCombat = true
        ns.StanceBar.SetHidden(true)
        assertTrue(ns.charDb.hideStanceBar)
    end)

    it("leaves a stance bar parented elsewhere alone", function()
        local ns, env = loggedIn()
        local other = env.CreateFrame("Frame")
        env.StanceBar:SetParent(other)
        ns.StanceBar.SetHidden(false)
        assertEqual(other, env.StanceBar:GetParent())
    end)

    it("does nothing on a client without a stance bar", function()
        local ns = loggedIn(function(env)
            env.StanceBar = nil
            env.ForeverPanelCharDB = { hideStanceBar = true }
        end)
        ns.StanceBar.SetHidden(false)
    end)
end)

describe("the stance bar's switch", function()
    it("is saved for this character, not the account", function()
        local ns, env = loggedIn()
        ns.SetSettingValue(settingFor(ns, "char", "hideStanceBar"), true)
        assertTrue(env.ForeverPanelCharDB.hideStanceBar)
        assertNil(env.ForeverPanelDB.char)
        assertFalse(env.StanceBar:IsVisible())
    end)

    it("sits with the other tweaks to the game's own UI", function()
        local ns = loggedIn()
        local setting = settingFor(ns, "char", "hideStanceBar")
        assertEqual("extras", setting.section)
        assertEqual("Hide the stance bar", setting.name)
    end)

    it("is not offered on Classic Era, which has no such bar", function()
        local ns = loggedIn(nil, { client = "classic" })
        assertNil(settingFor(ns, "char", "hideStanceBar"))
    end)
end)
