local helpers = require("helpers")

-- Logged in with a minimap on screen, which the stub does not have.
-- `saved` is AutoVendorDB as the client loads it.
local function withMinimap(saved)
    local ns, env = helpers.loadAddon(saved)
    env.Minimap = env.CreateFrame("Frame", nil, env.UIParent)
    env.Minimap:SetSize(140, 140)
    helpers.login(env)
    return ns, env
end

-- The game's options window, as far as a click needs it: closed to begin
-- with, and opening a category shows the window with that category's page.
local function withOptionsWindow()
    local ns, env = withMinimap()
    env.Settings.OpenToCategory = function()
        env.SettingsPanel:Show()
        env.__settingsCategory.frame:Show()
    end
    return ns, env
end

local function click(button)
    button.scripts.OnClick(button, "LeftButton")
end

describe("the minimap button's geometry", function()
    local ns = helpers.loadAddon()

    it("puts angle 0 to the right and 90 at the top", function()
        local x, y = ns.MinimapButton.PositionFor(0, 80)
        assertNear(80, x)
        assertNear(0, y)
        x, y = ns.MinimapButton.PositionFor(90, 80)
        assertNear(0, x)
        assertNear(80, y)
    end)

    it("turns a cursor offset back into an angle between 0 and 360", function()
        assertNear(0, ns.MinimapButton.AngleFor(10, 0))
        assertNear(90, ns.MinimapButton.AngleFor(0, 10))
        assertNear(225, ns.MinimapButton.AngleFor(-10, -10))
    end)
end)

describe("the minimap button", function()
    it("sits on the minimap's rim with AutoVendor's own logo", function()
        local ns, env = withMinimap()
        local button = ns.MinimapButton.Button()

        assertEqual(env.Minimap, button:GetParent())
        assertEqual("Interface\\AddOns\\AutoVendor\\logo", button.icon:GetTexture())
        assertTrue(button:IsShown())
    end)

    it("starts clear of the other addons' buttons", function()
        -- Theirs sit from 125 to 325 degrees round the rim.
        local ns = withMinimap()
        assertEqual(345, ns.db.minimap.angle)
    end)

    it("is not made on a client without a minimap", function()
        local ns, env = helpers.loadAddon()
        helpers.login(env)
        assertNil(ns.MinimapButton.Button())
    end)

    it("opens the settings page on a click, and closes it on the next", function()
        local ns, env = withOptionsWindow()
        local button = ns.MinimapButton.Button()

        click(button)
        assertTrue(env.SettingsPanel:IsShown())
        assertTrue(env.__settingsCategory.frame:IsShown(), "on AutoVendor's own page")

        click(button)
        assertFalse(env.SettingsPanel:IsShown())

        click(button)
        assertTrue(env.SettingsPanel:IsShown(), "and opens it again after that")
    end)

    it("turns the options window to its own page when another addon's is up", function()
        local ns, env = withOptionsWindow()
        env.SettingsPanel:Show()

        click(ns.MinimapButton.Button())

        assertTrue(env.SettingsPanel:IsShown())
        assertTrue(env.__settingsCategory.frame:IsShown())
    end)

    it("slides round the rim after the cursor while dragged, and remembers where", function()
        local ns, env = withMinimap()
        local button = ns.MinimapButton.Button()

        button.scripts.OnDragStart(button)
        env.__cursorX, env.__cursorY = 0, 50
        button.scripts.OnUpdate(button)
        button.scripts.OnDragStop(button)

        assertNear(90, ns.db.minimap.angle)
        assertNil(button.scripts.OnUpdate, "stops following once dropped")
    end)

    it("says what it does under the mouse", function()
        local ns, env = withMinimap()
        local button = ns.MinimapButton.Button()

        button.scripts.OnEnter(button)

        assertEqual("AutoVendor", env.GameTooltip.lines[1])
        assertMatch("open or close the settings", env.GameTooltip.lines[2])
    end)
end)

describe("/av minimap", function()
    it("hides the button, says how to bring it back, and remembers", function()
        local ns, env = withMinimap()

        helpers.command(env, "minimap")

        assertFalse(ns.MinimapButton.Button():IsShown())
        assertTrue(ns.db.minimap.hide)
        assertMatch("/av minimap brings it back", helpers.printed(env))
    end)

    it("shows it again the second time", function()
        local ns, env = withMinimap()
        helpers.command(env, "minimap")
        helpers.command(env, "minimap")

        assertTrue(ns.MinimapButton.Button():IsShown())
        assertFalse(ns.db.minimap.hide)
    end)

    it("is in /av's help", function()
        local _, env = withMinimap()
        helpers.command(env, "help")
        assertMatch("/av minimap", helpers.printed(env))
    end)

    it("stays hidden after a reload", function()
        local _, env = withMinimap()
        helpers.command(env, "minimap")

        local ns = withMinimap(env.AutoVendorDB)

        assertFalse(ns.MinimapButton.Button():IsShown())
    end)
end)

describe("the minimap checkbox", function()
    local function opened(saved)
        local ns, env = withMinimap(saved)
        ns.SettingsPanel.panel:Show()
        return ns, env, ns.SettingsPanel
    end

    local function tick(box, checked)
        box:SetChecked(checked)
        box.scripts.OnClick(box)
    end

    it("is on the page, ticked while the button shows", function()
        local _, _, panel = opened()
        assertTrue(panel.minimap ~= nil, "the box is on the page")
        assertTrue(panel.minimap:GetChecked())
    end)

    it("is labelled with what it does", function()
        local _, _, panel = opened()
        local label = panel.minimap.fontStrings[1]
        assertEqual("Show the minimap button", label:GetText())
    end)

    it("starts unticked when the button was hidden", function()
        local ns, _, panel = opened({ minimap = { hide = true } })
        assertFalse(panel.minimap:GetChecked())
        assertFalse(ns.MinimapButton.Button():IsShown())
    end)

    it("hides the button at once when unticked, and remembers", function()
        local ns, _, panel = opened()
        tick(panel.minimap, false)

        assertFalse(ns.MinimapButton.Button():IsShown())
        assertTrue(ns.db.minimap.hide)
    end)

    it("shows the button again when ticked", function()
        local ns, _, panel = opened()
        tick(panel.minimap, false)
        tick(panel.minimap, true)

        assertTrue(ns.MinimapButton.Button():IsShown())
        assertFalse(ns.db.minimap.hide)
    end)

    it("follows /av minimap while the page is open", function()
        local _, env, panel = opened()

        helpers.command(env, "minimap")
        assertFalse(panel.minimap:GetChecked())

        helpers.command(env, "minimap")
        assertTrue(panel.minimap:GetChecked())
    end)
end)
