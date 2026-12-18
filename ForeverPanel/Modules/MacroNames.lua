local addonName, ns = ...

-- Macro names off the buttons of the action bars the player picks, so a bar
-- of forms can show icons only.
--
-- The game writes a macro's name with the button's Name font string's
-- SetText and never touches its alpha, so an alpha of 0 set here stays,
-- through new macros dragged on and through form changes paging the main
-- bar. Font strings are not protected: this works at once, in combat too.
--
-- Saved for the character, not the account: what is on each bar is.

ns.AddCharDefaults({ hideMacroNames = {} })

local MacroNames = {}
ns.MacroNames = MacroNames

-- Numbered as Options numbers them on Forever
-- (Blizzard_SettingsDefinitions_Frame/ActionBars.lua, branch "forever").
MacroNames.BARS = {
    { number = 1, frame = "MainActionBar" },
    { number = 2, frame = "MultiBarBottomLeft" },
    { number = 3, frame = "MultiBarBottomRight" },
    { number = 4, frame = "MultiBarRight" },
    { number = 5, frame = "MultiBarLeft" },
    { number = 6, frame = "MultiBar5" },
    { number = 7, frame = "MultiBar6" },
    { number = 8, frame = "MultiBar7" },
}

-- Bars whose names this file has hidden, so showing them again never
-- changes a bar something else has set.
local touched = {}

local function setAlpha(bar, alpha)
    local frame = _G[bar.frame]
    if not (frame and frame.actionButtons) then
        return
    end
    for _, button in ipairs(frame.actionButtons) do
        if button.Name then
            button.Name:SetAlpha(alpha)
        end
    end
end

function MacroNames.IsHidden(number)
    return (ns.charDb and ns.charDb.hideMacroNames[number]) and true or false
end

--- Make every bar's names match what is saved.
function MacroNames.Apply()
    if not ns.charDb then
        return
    end
    for _, bar in ipairs(MacroNames.BARS) do
        if MacroNames.IsHidden(bar.number) then
            setAlpha(bar, 0)
            touched[bar.number] = true
        elseif touched[bar.number] then
            setAlpha(bar, 1)
            touched[bar.number] = nil
        end
    end
end

function MacroNames.SetHidden(number, hidden)
    ns.charDb.hideMacroNames[number] = hidden and true or nil
    MacroNames.Apply()
end

-- Only on Forever's action bars, which keep their buttons in actionButtons.
local main = _G.MainActionBar
if main and main.actionButtons then
    ns.RegisterSetting({
        store = "char",
        key = "macroNames",
        type = "heading",
        section = "macronames",
        column = 2,
        name = "Hide macro names on:",
    })

    for _, bar in ipairs(MacroNames.BARS) do
        local number = bar.number
        ns.RegisterSetting({
            store = "char",
            key = "hideMacroNames" .. number,
            type = "checkbox",
            parent = "char.macroNames",
            section = "macronames",
            column = 2,
            name = "Action Bar " .. number,
            tooltip = (number == 1 and "The main bar. " or "")
                .. "Its buttons show their icons without the macro's name. Saved for this character.",
            get = function()
                return MacroNames.IsHidden(number)
            end,
            set = function(value)
                MacroNames.SetHidden(number, value)
            end,
        })
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    ns.ensureDatabase()
    MacroNames.Apply()
end)
