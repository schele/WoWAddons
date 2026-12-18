local addonName, ns = ...

-- The game's stance bar, hidden when the player asks. WoW Forever has no
-- switch for it; a druid who keeps forms on an action bar of their own has
-- no use for it.
--
-- Hiding it would not hold: the game shows the bar again on every form
-- change, and Edit Mode shows it while editing. So it is parented to a
-- hidden frame of ours instead. The game can show it all it likes; inside
-- something hidden, nothing appears. Nothing here touches Edit Mode's
-- SetPoint wrappers or its tables, or shows or hides the game's bars: done
-- from an addon, that has broken the bars in combat before (WoWUIBugs #888).
--
-- The bar's buttons are secure, which makes the bar protected in a fight,
-- so it is only ever moved out of combat. A change asked for in a fight is
-- saved at once and made when the fight ends.
--
-- Saved for the character, not the account: a warrior alt keeps its
-- stances.

ns.AddCharDefaults({ hideStanceBar = false })

local Stance = {}
ns.StanceBar = Stance

local hider
local waiting = false
local waitFrame

local function getHider()
    if not hider then
        hider = CreateFrame("Frame", nil, UIParent)
        hider:Hide()
    end
    return hider
end

local function waitForFightToEnd()
    if waiting then
        return
    end
    waiting = true
    ns.Print("The stance bar changes when this fight ends.")
    if not waitFrame then
        waitFrame = CreateFrame("Frame")
        waitFrame:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            waiting = false
            Stance.Apply()
        end)
    end
    waitFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

--- Make the game's stance bar match what is saved: under our hidden frame,
-- or back under UIParent if it is under ours. A bar some other addon has
-- moved elsewhere is left where it is.
--
-- A bar the game is showing is never put back on screen from here. Its
-- OnShow runs the game's own Update, which lays out the whole bottom stack
-- through Edit Mode's SetPoint wrappers; run from addon code, that taints
-- them for the session, and the main bar can vanish in combat (WoWUIBugs
-- #888). So turned off, it comes back at the next /reload, when the game
-- parents it itself, or at once if the game has it hidden just then.
function Stance.Apply()
    -- Looked up each time: the module table has the same name.
    local bar = _G.StanceBar
    if not (bar and ns.charDb) then
        return
    end
    local hide = ns.charDb.hideStanceBar
    local underUs = hider ~= nil and bar:GetParent() == hider
    if hide == underUs then
        return
    end
    if not hide and bar:IsShown() then
        ns.Print("The stance bar comes back when you /reload.")
        return
    end
    if InCombatLockdown() then
        waitForFightToEnd()
        return
    end
    bar:SetParent(hide and getHider() or UIParent)
end

function Stance.SetHidden(hidden)
    ns.charDb.hideStanceBar = hidden and true or false
    Stance.Apply()
end

-- Only where there is a bar of this shape to hide: Classic Era's is another.
if _G.StanceBar then
    ns.RegisterSetting({
        store = "char",
        key = "hideStanceBar",
        type = "checkbox",
        section = "extras",
        name = "Hide the stance bar",
        tooltip = "The game has no switch for it. Put your forms on one of the action bars instead, "
            .. "and move and size that bar in Edit Mode. Turned off, the bar comes back when you "
            .. "/reload. Saved for this character.",
        get = function()
            return (ns.charDb and ns.charDb.hideStanceBar) and true or false
        end,
        set = function(value)
            Stance.SetHidden(value)
        end,
    })
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    ns.ensureDatabase()
    Stance.Apply()
end)
