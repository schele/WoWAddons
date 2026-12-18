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

--- Where a control was put on the page: the last two numbers of its point.
local function offset(widget)
    local point = { widget:GetPoint(1) }
    return point[#point - 1], point[#point]
end

local function allAre(value, bar, label)
    for index, button in ipairs(bar.actionButtons) do
        assertEqual(value, button.Name:GetAlpha(), label .. " button " .. index)
    end
end

describe("macro names", function()
    it("show on every bar by default", function()
        local _, env = loggedIn()
        allAre(1, env.MainActionBar, "bar 1")
        allAre(1, env.MultiBar7, "bar 8")
    end)

    it("hide on the bar chosen, and only there", function()
        local ns, env = loggedIn()
        ns.MacroNames.SetHidden(6, true)
        allAre(0, env.MultiBar5, "bar 6")
        allAre(1, env.MultiBarBottomLeft, "bar 2")
        assertTrue(ns.MacroNames.IsHidden(6))
    end)

    it("number the bars as Options does", function()
        local ns, env = loggedIn()
        ns.MacroNames.SetHidden(1, true)
        ns.MacroNames.SetHidden(2, true)
        allAre(0, env.MainActionBar, "bar 1")
        allAre(0, env.MultiBarBottomLeft, "bar 2")
    end)

    it("are hidden at login when saved hidden", function()
        local _, env = loggedIn(function(env)
            env.ForeverPanelCharDB = { hideMacroNames = { [8] = true } }
        end)
        allAre(0, env.MultiBar7, "bar 8")
    end)

    it("come back when unticked", function()
        local ns, env = loggedIn()
        ns.MacroNames.SetHidden(6, true)
        ns.MacroNames.SetHidden(6, false)
        allAre(1, env.MultiBar5, "bar 6")
        assertNil(ns.charDb.hideMacroNames[6])
    end)

    it("hide in combat too", function()
        local ns, env = loggedIn()
        env.__inCombat = true
        ns.MacroNames.SetHidden(3, true)
        allAre(0, env.MultiBarBottomRight, "bar 3")
    end)

    it("stays hidden when the game writes a new name", function()
        local ns, env = loggedIn()
        ns.MacroNames.SetHidden(6, true)
        env.MultiBar5.actionButtons[1].Name:SetText("Cat")
        assertEqual(0, env.MultiBar5.actionButtons[1].Name:GetAlpha())
    end)

    it("leaves a bar it never hid alone", function()
        local _, env = loggedIn(function(env)
            env.MultiBarRight.actionButtons[1].Name:SetAlpha(0.5)
        end)
        assertEqual(0.5, env.MultiBarRight.actionButtons[1].Name:GetAlpha())
    end)

    it("a bar the client lacks is skipped", function()
        local ns, env = loggedIn(function(env)
            env.MultiBar7 = nil
        end)
        ns.MacroNames.SetHidden(8, true)
        ns.MacroNames.SetHidden(7, true)
        allAre(0, env.MultiBar6, "bar 7")
    end)
end)

describe("the macro names' switches", function()
    it("are one per bar, saved for this character", function()
        local ns, env = loggedIn()
        ns.SetSettingValue(settingFor(ns, "char", "hideMacroNames6"), true)
        assertTrue(env.ForeverPanelCharDB.hideMacroNames[6])
        assertNil(env.ForeverPanelDB.char)
        allAre(0, env.MultiBar5, "bar 6")
        assertTrue(ns.SettingValue(settingFor(ns, "char", "hideMacroNames6")))
        assertFalse(ns.SettingValue(settingFor(ns, "char", "hideMacroNames5")))
    end)

    it("hang under a heading in the right column", function()
        local ns = loggedIn()
        ns.Settings.EnsureBuilt()

        local heading, boxes = nil, {}
        for _, control in ipairs(ns.Settings.controls) do
            local setting = control.setting
            if setting.store == "char" and setting.key == "macroNames" then
                heading = control
            elseif setting.store == "char" and setting.key:match("^hideMacroNames%d$") then
                boxes[#boxes + 1] = control
            end
        end

        assertTrue(heading ~= nil, "a heading")
        assertEqual("Hide macro names on:", heading.widget:GetText())
        assertEqual(8, #boxes, "a box per bar")
        local headingX, headingY = offset(heading.widget)
        assertTrue(headingX >= 280, "in the right column")
        for index, box in ipairs(boxes) do
            local x, y = offset(box.widget)
            assertTrue(x > headingX, "Action Bar " .. index .. " indented under the heading")
            assertTrue(y < headingY, "Action Bar " .. index .. " below the heading")
        end
        assertEqual("Action Bar 1", boxes[1].setting.name)
        assertEqual("Action Bar 8", boxes[8].setting.name)
    end)

    it("are not offered on Classic Era", function()
        local ns = loggedIn(nil, { client = "classic" })
        assertNil(settingFor(ns, "char", "macroNames"))
        assertNil(settingFor(ns, "char", "hideMacroNames1"))
    end)
end)
