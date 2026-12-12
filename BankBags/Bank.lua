local addonName, ns = ...

-- Keeping a copy of the bank. The server sends a bank's contents only while
-- a banker is open, so BankBags saves them then -- when it opens, and after
-- every change while it is open -- and the window shows the copy anywhere.
-- Saved variables are per account, so each character's copy is kept, under
-- "<realm>-<name>".

local Bank = {}
ns.Bank = Bank

ns.AddDefaults({
    characters = {},
    realmNames = {}, -- realm ID -> its name, for a client that keeps the name to itself
})

-- The keyring, wherever this client numbers it: -2 on Classic, -1 on Forever.
local KEYRING = (Enum and Enum.BagIndex and Enum.BagIndex.Keyring) or KEYRING_CONTAINER

--- The main bank's container, or nil on a client without one. Classic keeps
-- its bank at -1. Forever has none, its bank is all tabs, and there -1 is the
-- keyring. The game's own list of containers says which; a client without
-- that list is an older Classic one. Never the keyring.
local function mainBank()
    local bags = Enum and Enum.BagIndex
    local main
    if bags then
        main = bags.Bank
    else
        main = BANK_CONTAINER or -1
    end
    if main ~= nil and main == KEYRING then
        return nil
    end
    return main
end

-- The containers, numbered as the game's own bank frame numbers them: the
-- main bank, where there is one, then the bank bags after every bag the
-- character wears (a reagent bag too, on clients that have one). The bags not
-- from Enum.BagIndex: on a client whose enum is laid out for another, it
-- would skip a bank bag.
local MAIN = mainBank()
local FIRST_BAG = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
local LAST_BAG = FIRST_BAG + (NUM_BANKBAGSLOTS or 6) - 1
local SAVE_DELAY = 0.3 -- seconds of changes gathered into one save

local atBank = false

local function named(text)
    return type(text) == "string" and text ~= ""
end

local function playerName()
    return UnitName and UnitName("player") or "Unknown"
end

local function realmID()
    local id = GetRealmID and ns.Guarded(GetRealmID)
    if type(id) == "number" and id > 0 then
        return id
    end
    return nil
end

--- The one realm a character of this name is saved on, or nil when none or
-- several are.
local function savedRealmOf(name)
    local found
    for _, character in pairs(ns.db and ns.db.characters or {}) do
        if type(character) == "table" and character.name == name and named(character.realm) then
            if found and found ~= character.realm then
                return nil
            end
            found = character.realm
        end
    end
    return found
end

--- The realm played on, by name. Forever stopped telling addons in build
-- 71037 (2026-11-20): GetRealmName() gives "". There it is the name the game
-- gave before, remembered under the realm's ID, or the realm this character's
-- own earlier copy is saved on; "" when neither is known.
function Bank.Realm()
    local name = GetRealmName and GetRealmName()
    local id = realmID()
    local names = ns.db and ns.db.realmNames
    if not named(name) then
        name = (id and names and names[id]) or savedRealmOf(playerName()) or ""
    end
    if id and names and named(name) then
        names[id] = name
    end
    return name
end

--- The key a character's copy is kept under: "<realm>-<name>".
function Bank.CharacterKey()
    return Bank.Realm() .. "-" .. playerName()
end

local function numSlots(container)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(container) or 0
    end
    if GetContainerNumSlots then
        return GetContainerNumSlots(container) or 0
    end
    return 0
end

-- What a slot holds: its link, count, icon and quality; nil when empty.
local function slotItem(container, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(container, slot)
        if info and info.hyperlink then
            return { link = info.hyperlink, count = info.stackCount or 1, icon = info.iconFileID, quality = info.quality }
        end
        return nil
    end
    if GetContainerItemInfo then
        local icon, count, _, quality, _, _, link = GetContainerItemInfo(container, slot)
        if link then
            return { link = link, count = count or 1, icon = icon, quality = quality }
        end
    end
    return nil
end

-- A bank bag's own item, from the inventory slot it sits in: its link and icon.
local function bagItem(container)
    local slot
    if C_Container and C_Container.ContainerIDToInventoryID then
        slot = C_Container.ContainerIDToInventoryID(container)
    elseif ContainerIDToInventoryID then
        slot = ContainerIDToInventoryID(container)
    end
    if not slot then
        return nil
    end
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    local icon = GetInventoryItemTexture and GetInventoryItemTexture("player", slot)
    return link, icon
end

local function readContainer(container, name)
    local size = numSlots(container)
    if size <= 0 then
        return nil
    end
    local copy = { id = container, name = name, size = size, slots = {} }
    for slot = 1, size do
        copy.slots[slot] = slotItem(container, slot)
    end
    return copy
end

-- On a client with bank tabs, each tab is a container like a bank bag, and
-- its "bag" is a placeholder item, "Character Bank Tab Bag (DNT)": DNT, do not
-- translate, is Blizzard's mark on a name no player was meant to see. A tab's
-- real name and icon come from C_Bank, where the client has it: tab ID ->
-- { name, icon }.
local function tabData()
    local tabs = {}
    if not (C_Bank and C_Bank.FetchPurchasedBankTabData) then
        return tabs
    end
    local character = (Enum and Enum.BankType and Enum.BankType.Character) or 0
    local ok, list = pcall(C_Bank.FetchPurchasedBankTabData, character)
    if not (ok and type(list) == "table") then
        return tabs
    end
    for _, tab in ipairs(list) do
        if type(tab) == "table" and tab.ID then
            tabs[tab.ID] = tab
        end
    end
    return tabs
end

local function isPlaceholder(name)
    return name ~= nil and name:find("(DNT)", 1, true) ~= nil
end

-- BankBags' own art for a tab with no icon of its own (tools/draw-icons.mjs).
local TAB_ICON = "Interface\\AddOns\\BankBags\\tab"
-- INV_Misc_QuestionMark: what a tab wears until the player picks an icon,
-- and beside a heading it reads as a texture that failed to load.
local QUESTION_MARK = 134400

--- The icon the player chose for a tab, or nil when they have chosen none.
local function chosenIcon(tab)
    local icon = tab and tab.icon
    if icon == nil or icon == 0 or icon == "" or icon == QUESTION_MARK then
        return nil
    end
    if type(icon) == "string" and icon:lower():find("questionmark", 1, true) then
        return nil
    end
    return icon
end

--- Whether a saved container is a bank tab rather than the main bank or a
-- bank bag. A copy saved since tabs were marked says so. An older one is told
-- by what a tab never has: a bag item of its own, which every bank bag has
-- and the main bank, Classic's, is spared by its place.
function Bank.IsTab(container)
    if container.tab ~= nil then
        return container.tab == true
    end
    return container.link == nil and container.id ~= MAIN
end

--- The bank as it is: the main bank, then each bank bag or tab that has slots.
function Bank.Read()
    local tabs = tabData()
    local containers = {}
    local tabCount = 0
    for container = FIRST_BAG, LAST_BAG do
        local link, icon = bagItem(container)
        local name = link and link:match("%[(.-)%]")
        local copy = readContainer(container, name or "Bag")
        if copy then
            copy.link, copy.icon = link, icon
            local tab = tabs[container]
            if tab or isPlaceholder(name) then
                -- Named as the game's bank names it: what the player called the
                -- tab, or its number. The placeholder item has nothing to say.
                tabCount = tabCount + 1
                copy.name = (tab and type(tab.name) == "string" and tab.name ~= "" and tab.name)
                    or ("Tab " .. tabCount)
                copy.icon = chosenIcon(tab) or TAB_ICON
                copy.link = nil
                copy.tab = true
            end
            table.insert(containers, copy)
        end
    end

    local main = MAIN and readContainer(MAIN, "Bank")
    if main then
        table.insert(containers, 1, main)
    end
    return containers
end

--- Save the bank, if it is open: anywhere else it reads as empty.
function Bank.Save()
    if not (atBank and ns.db) then
        return false
    end
    local key = Bank.CharacterKey()
    local character = ns.db.characters[key] or {}
    character.name = UnitName and UnitName("player") or character.name
    character.realm = Bank.Realm()
    if UnitClass then
        local _, class = UnitClass("player")
        character.class = class or character.class
    end
    character.containers = Bank.Read()
    character.saved = time and time() or 0
    ns.db.characters[key] = character
    if ns.Window and ns.Window.Refresh then
        ns.Window.Refresh()
    end
    if ns.Tracker then
        ns.Tracker.Redraw()
    end
    return true
end

-- Changes at the bank come in bursts (a bag moved fires several): one save,
-- a moment after the last.
local savePending = false
local function saveSoon()
    if savePending then
        return
    end
    if not (C_Timer and C_Timer.After) then
        Bank.Save()
        return
    end
    savePending = true
    C_Timer.After(SAVE_DELAY, function()
        savePending = false
        Bank.Save()
    end)
end

--- The saved characters: the one played first, then the rest by key.
function Bank.Characters()
    local own = Bank.CharacterKey()
    local keys = {}
    for key in pairs(ns.db.characters) do
        table.insert(keys, key)
    end
    table.sort(keys, function(a, b)
        if (a == own) ~= (b == own) then
            return a == own
        end
        return a < b
    end)
    return keys
end

function Bank.Get(key)
    return ns.db.characters[key]
end

--- A saved bank, counted: { byName = { [name] = n }, byID = { [itemID] = n } }.
-- Empty for a character with no bank saved.
function Bank.Counts(key)
    local counts = { byName = {}, byID = {} }
    local character = ns.db and ns.db.characters[key]
    for _, container in ipairs(character and character.containers or {}) do
        for slot = 1, container.size or 0 do
            local item = container.slots[slot]
            local link = item and item.link
            if link then
                local name, id = link:match("%[(.-)%]"), tonumber(link:match("|Hitem:(%d+)"))
                local n = item.count or 1
                if name then counts.byName[name] = (counts.byName[name] or 0) + n end
                if id then counts.byID[id] = (counts.byID[id] or 0) + n end
            end
        end
    end
    return counts
end

--- The other characters on this realm whose bank is saved, the ones mail can
-- reach, by name: each { key, name }.
function Bank.Others()
    local realm = Bank.Realm()
    local own = Bank.CharacterKey()
    local others = {}
    for key, character in pairs(ns.db and ns.db.characters or {}) do
        local theirRealm = character.realm or key:match("^(.*)%-[^%-]*$")
        if key ~= own and theirRealm == realm then
            table.insert(others, { key = key, name = character.name or key:match("%-([^%-]*)$") })
        end
    end
    table.sort(others, function(a, b) return a.name < b.name end)
    return others
end

--- Forget the saved characters with this name, or this "<realm>-<name>",
-- ignoring case. Returns how many.
function Bank.Forget(name)
    local wanted = name:lower()
    local forgotten = 0
    for key, character in pairs(ns.db.characters) do
        if key:lower() == wanted or (character.name and character.name:lower() == wanted) then
            ns.db.characters[key] = nil
            forgotten = forgotten + 1
        end
    end
    return forgotten
end

--- Forget exactly the character kept under "<realm>-<name>".
function Bank.ForgetKey(key)
    ns.db.characters[key] = nil
    if ns.Window and ns.Window.Refresh then
        ns.Window.Refresh()
    end
    if ns.Tracker then
        ns.Tracker.Redraw()
    end
    if ns.SettingsPanel then
        ns.SettingsPanel.Refresh()
    end
end

ns.RegisterCommand("forget", "Forget a character's saved bank: /bb forget <name>", function(rest)
    if rest == "" then
        ns.Print("Whose bank? /bb forget <name>")
        return
    end
    if Bank.Forget(rest) == 0 then
        ns.Print("No saved bank for " .. rest .. ".")
    else
        ns.Print("Forgot " .. rest .. "'s bank.")
    end
    if ns.Window and ns.Window.Refresh then
        ns.Window.Refresh()
    end
    if ns.Tracker then
        ns.Tracker.Redraw()
    end
    if ns.SettingsPanel then
        ns.SettingsPanel.Refresh()
    end
end)

local function isBankContainer(container)
    return (MAIN ~= nil and container == MAIN) or (container and container >= FIRST_BAG and container <= LAST_BAG)
end

-- Forever's build 71037 hid the realm's name, and the BankBags then saved
-- each character's next visit under "-<name>", beside their copy under
-- "<realm>-<name>", so the dropdown listed them twice. Each such copy is
-- folded into the character's own, the newer kept, where the realm is known:
-- the one played on, or the one realm the name is saved on. The realm's name
-- is learned under its ID first, for characters new to BankBags.
ns.OnLogin(function()
    Bank.Realm()
    local characters = ns.db.characters
    local nameless = {}
    for key, character in pairs(characters) do
        if type(character) == "table" and not named(character.realm) and key:sub(1, 1) == "-" then
            table.insert(nameless, key)
        end
    end
    for _, key in ipairs(nameless) do
        local character = characters[key]
        local name = character.name or key:sub(2)
        local realm = (name == playerName()) and Bank.Realm() or savedRealmOf(name)
        if named(realm) then
            local target = realm .. "-" .. name
            local kept = characters[target]
            if not kept or (character.saved or 0) > (kept.saved or 0) then
                character.realm = realm
                characters[target] = character
            end
            characters[key] = nil
        end
    end
end)

-- An earlier BankBags read Forever's keyring as the main bank, and a copy it
-- saved keeps the keys under "Bank" until that character next visits a
-- banker. Dropped from every saved bank, so neither the window nor the counts
-- show keys as banked.
ns.OnLogin(function()
    if KEYRING == nil or KEYRING == MAIN then
        return
    end
    for _, character in pairs(ns.db.characters) do
        local containers = type(character) == "table" and character.containers
        if type(containers) == "table" then
            for index = #containers, 1, -1 do
                local container = containers[index]
                if type(container) == "table" and container.id == KEYRING then
                    table.remove(containers, index)
                end
            end
        end
    end
end)

local handlers = {
    BANKFRAME_OPENED = function()
        atBank = true
        Bank.Save()
        if ns.Tracker then
            pcall(ns.Tracker.ListForBank)
        end
    end,
    BANKFRAME_CLOSED = function()
        -- A change just made is saved now, while the bank can still be read.
        if savePending then
            Bank.Save()
        end
        atBank = false
    end,
    PLAYERBANKSLOTS_CHANGED = function() saveSoon() end,
    PLAYERBANKBAGSLOTS_CHANGED = function() saveSoon() end,
    BAG_UPDATE = function(container)
        if atBank and isBankContainer(container) then
            saveSoon()
        end
    end,
}

local events = CreateFrame("Frame")
for event in pairs(handlers) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, ...)
    local handler = handlers[event]
    if handler then
        handler(...)
    end
end)
