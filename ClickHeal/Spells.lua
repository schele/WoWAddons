local addonName, ns = ...

-- What this client knows about a spell: its icon, whether it is learned, and
-- what a spellbook drag or a cursor pickup actually names. Everything here is
-- a pure lookup against the client's spell APIs -- no frame, no row, no
-- layout -- which is what lets this file answer "what spell is that" without
-- Row.lua or Slots.lua needing their own, separate guess at the same thing.

local Spells = {}
ns.Spells = Spells

--- The spell's own icon, defensively: the namespaced call if this client has
-- it, the old global if it does not, nil if neither does. A spike against
-- this addon's 1.60 Classic beta target found GetSpellInfo and
-- GetSpellBookItemName gone, moved into C_Spell and C_SpellBook, while
-- C_SpellBook's namespaced call still worked -- so the namespaced route is
-- the likely one, but trying both means we do not have to be right about it.
function Spells.Texture(spellName)
    if type(spellName) ~= "string" or spellName == "" then
        return nil
    end

    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spellName)
    end

    if GetSpellTexture then
        return GetSpellTexture(spellName)
    end

    return nil
end

--- A spell's name from whatever identifies it -- a spellID or the name
-- itself -- tried through whichever API this client has. Both
-- C_Spell.GetSpellInfo and the old GetSpellInfo accept either kind of
-- argument, which is what lets this one helper serve both CursorSpell's
-- spellID route below and IsKnown's by-name check.
local function nameFromSpellInfo(identifier)
    if not identifier then
        return nil
    end

    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(identifier)
        if type(info) == "table" and type(info.name) == "string" then
            return info.name
        end
    end

    if GetSpellInfo then
        local name = GetSpellInfo(identifier)
        if type(name) == "string" then
            return name
        end
    end

    return nil
end

--- A spell name from a spellbook (index, bookType) pair, tried the same way.
local function nameFromBook(index, bookType)
    if not index then
        return nil
    end

    if C_SpellBook and C_SpellBook.GetSpellBookItemName then
        local name = C_SpellBook.GetSpellBookItemName(index, bookType)
        if type(name) == "string" then
            return name
        end
    end

    if GetSpellBookItemName then
        local name = GetSpellBookItemName(index, bookType)
        if type(name) == "string" then
            return name
        end
    end

    return nil
end

-- The resurrections: spells for the dead alone. Nobody casts them on
-- themselves, so a button for one on your own row only ever fails.
-- Soulstone Resurrection is left off: it goes on the living, and a warlock
-- can stone themselves.
local RESURRECTIONS = {
    ["Rebirth"] = true,
    ["Revive"] = true,
    ["Resurrection"] = true,
    ["Redemption"] = true,
    ["Ancestral Spirit"] = true,
}

--- Whether a spell raises the dead.
function Spells.IsResurrection(spellName)
    return RESURRECTIONS[spellName] == true
end

-- Spells that go on the caster whoever is targeted: a button for one on a
-- party member's row would cast it on you, and only look as if it did
-- something for them. A mage keeps an armor up, and its timer on your own
-- row shows when to cast it again.
local SELF_ONLY = {
    ["Frost Armor"] = true,
    ["Ice Armor"] = true,
    ["Mage Armor"] = true,
}

--- Whether a spell can only be cast on yourself.
function Spells.IsSelfOnly(spellName)
    return SELF_ONLY[spellName] == true
end

-- What each cure removes, by the dispel type the game gives a debuff. The
-- names are the game's own ("Curse", not "curse"): the aura container
-- matches them against the debuff, and a misspelling would match nothing.
local DISPELS = {
    ["Remove Curse"] = { "Curse" },
    ["Remove Lesser Curse"] = { "Curse" },
    ["Abolish Poison"] = { "Poison" },
    ["Cure Poison"] = { "Poison" },
    ["Abolish Disease"] = { "Disease" },
    ["Cure Disease"] = { "Disease" },
    ["Dispel Magic"] = { "Magic" },
    ["Purify"] = { "Poison", "Disease" },
    ["Cleanse"] = { "Poison", "Disease", "Magic" },
}

--- The dispel types a spell removes, as a set: { Curse = true }. Nil for a
-- spell that removes none. A fresh table each time, so a caller can keep or
-- change it without changing what the next caller is told.
function Spells.DispelTypes(spellName)
    local names = DISPELS[spellName]
    if not names then
        return nil
    end

    local types = {}
    for _, name in ipairs(names) do
        types[name] = true
    end
    return types
end

-- What a spell needs on its target before the game will cast it there, by
-- the names of the buffs any one of which will do. Swiftmend consumes a
-- Rejuvenation or a Regrowth, and with neither on someone it fails.
--
-- Anybody's copy counts here, another druid's as well as yours. That is
-- vanilla's rule; Forever's has not been checked in game. Counting a copy
-- the game would refuse lights a button that then fails, and leaving one
-- out would darken a button that works: the second costs a healer a heal
-- they had, which is the worse of the two, as with range.
local NEEDS = {
    ["Swiftmend"] = { "Rejuvenation", "Regrowth" },
}

--- The buffs `spellName` needs on its target, one of which will do, as a
-- list of names: { "Rejuvenation", "Regrowth" }. Nil for a spell that needs
-- nothing there. A fresh table each time, as with DispelTypes.
function Spells.NeedsAura(spellName)
    local names = NEEDS[spellName]
    if not names then
        return nil
    end

    local copy = {}
    for index, name in ipairs(names) do
        copy[index] = name
    end
    return copy
end

-- Spells that only give mana back, worth nothing to someone with none.
local MANA_ONLY = {
    ["Innervate"] = true,
}

-- The classes with no mana. By class rather than by what their power bar
-- shows, since a druid in Bear Form has rage there and mana all the same.
local NO_MANA_CLASSES = { WARRIOR = true, ROGUE = true }

--- Whether `unit` is of a class without mana. False while the client will
-- not say, so nobody loses a button they may need.
local function hasNoMana(unit)
    return ns.Guarded(function()
        local _, class = UnitClass(unit)
        return NO_MANA_CLASSES[class] == true
    end, false)
end

--- Whether a spell belongs on `unit`'s row at all, by its nature rather than
-- by range or state: false for a resurrection aimed at the player, for a
-- spell only for yourself aimed at anyone else, and for one that only gives
-- mana back aimed at someone with none.
function Spells.CastableOn(spellName, unit)
    if MANA_ONLY[spellName] and hasNoMana(unit) then
        return false
    end
    if unit == "player" then
        return not Spells.IsResurrection(spellName)
    end
    return not Spells.IsSelfOnly(spellName)
end

--- Whether this client knows the spell by name, through whichever API it
-- has -- the same defensive chain as everything else here, so there is one
-- answer to "what spell APIs does this client have" rather than a caller
-- keeping its own, separate guess. A client with neither API cannot be asked
-- at all, so this reports the spell as known rather than warn about
-- something it has no way to confirm either way.
function Spells.IsKnown(spellName)
    if type(spellName) ~= "string" or spellName == "" then
        return false
    end

    if (C_Spell and C_Spell.GetSpellInfo) or GetSpellInfo then
        return nameFromSpellInfo(spellName) ~= nil
    end

    return true
end

--- The spell ID the spellbook gives `spellName`, or nil. The highest rank
-- known, which is the one a button casting by name casts. Only a number
-- counts: the aura container matches buffs by ID, and anything else would
-- match nothing while looking as if it matched.
function Spells.SpellID(spellName)
    if type(spellName) ~= "string" or spellName == "" then
        return nil
    end

    return ns.Guarded(function()
        local id
        if C_Spell and C_Spell.GetSpellInfo then
            local info = C_Spell.GetSpellInfo(spellName)
            id = type(info) == "table" and info.spellID or nil
        elseif GetSpellInfo then
            id = select(7, GetSpellInfo(spellName))
        end
        return type(id) == "number" and id or nil
    end, nil)
end

--- What spell, if any, is on the cursor -- nil for anything else (an item, a
-- macro, an empty cursor), so a player dropping or clicking one of those can
-- carry on carrying it. GetCursorInfo's extra returns for a spell differ by
-- client: some hand back a spellID, others only a spellbook index and which
-- book it came from, so the ID route is tried first and the book route
-- second, rather than assuming which this client gives.
function Spells.CursorSpell()
    local cursorType, index, bookType, spellID = GetCursorInfo()
    if cursorType ~= "spell" then
        return nil
    end

    return nameFromSpellInfo(spellID) or nameFromBook(index, bookType)
end

--- When a spell's cooldown started and how long it runs: start, duration and
-- whether it is counting yet. `enabled` false is a spell used and waiting
-- for its cooldown to start, with start 0 and the length about to run. Nil
-- when this client has nothing to say about the spell, which a caller reads
-- as "draw nothing" rather than "ready".
--
-- The two APIs disagree about shape, not just about name: C_Spell hands back
-- a table, while the old global returned four loose values with `enabled` as
-- 1 or 0. Normalising here is the point of the function -- 0 is truthy in
-- Lua, so a caller testing the raw return would draw a sweep over exactly
-- the spell the client asked it not to.
function Spells.Cooldown(spellName)
    if type(spellName) ~= "string" or spellName == "" then
        return nil
    end

    -- Gathered into a table before it leaves the guard, because ns.Guarded is
    -- a pcall and a pcall returns one value.
    local reading = ns.Guarded(function()
        local start, duration, enabled

        if C_Spell and C_Spell.GetSpellCooldown then
            local info = C_Spell.GetSpellCooldown(spellName)
            if type(info) ~= "table" then
                return nil
            end
            start, duration = info.startTime, info.duration
            enabled = info.isEnabled ~= false
        elseif GetSpellCooldown then
            start, duration, enabled = GetSpellCooldown(spellName)
            enabled = enabled ~= 0 and enabled ~= false
        else
            return nil
        end

        -- Both numbers are compared in here rather than handed out for the
        -- caller to test, and that placement is the whole point. A number
        -- this client will not disclose is truthy and survives `or 0`, so
        -- having fetched one proves nothing about it; comparing it is what
        -- raises. Comparing both here turns "the client will not say" into a
        -- missing sweep, where doing it upstairs took the refresh down for
        -- every remaining button on every remaining row.
        -- Used, and waiting for its cooldown to start: Rebirth until the dead
        -- accept it, Prowl until it ends. The game may give no length while
        -- it waits, and then the spell's own is the one about to run.
        -- Whether the length is readable is asked on a guard of its own: in
        -- combat this client keeps it secret, and a Rebirth cast mid-fight
        -- lost its held sweep to the comparison raising.
        if not enabled then
            local readable = ns.Guarded(function()
                return type(duration) == "number" and duration > 0
            end, false)
            if not readable then
                local id = Spells.SpellID(spellName)
                local ms = id and GetSpellBaseCooldown and GetSpellBaseCooldown(id)
                duration = type(ms) == "number" and ms / 1000 or 0
            end
            if duration <= 0 then
                return nil
            end
            return { start = 0, duration = duration, enabled = false }
        end

        if not start or not duration or start < 0 or duration <= 0 then
            return nil
        end

        return { start = start, duration = duration, enabled = enabled }
    end, nil)

    if not reading then
        return nil
    end

    return reading.start, reading.duration, reading.enabled
end

--- The game's own object for a spell's running cooldown, or nil when none
-- is running or this client has no such thing.
--
-- For when Spells.Cooldown cannot answer. In combat this client keeps every
-- cooldown's start and length secret from addons, so Spells.Cooldown comes
-- back empty for a spell that is plainly cooling down, and a button with no
-- sweep reads as ready: Innervate, all fight. Whether one is running is
-- never secret (isActive), and the length comes inside a duration object
-- the cooldown widget reads for itself, so this file never touches the
-- numbers it would raise on.
function Spells.CooldownDuration(spellName)
    if type(spellName) ~= "string" or spellName == "" then
        return nil
    end

    if not (C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldownDuration) then
        return nil
    end

    return ns.Guarded(function()
        local info = C_Spell.GetSpellCooldown(spellName)
        if type(info) ~= "table" or info.isActive ~= true then
            return nil
        end
        return C_Spell.GetSpellCooldownDuration(spellName)
    end, nil)
end

--- Whether `spellName` can currently reach `unit`: true, false, or nil when
-- this client will not say.
--
-- Per spell rather than per unit. UnitInRange answers for the unit as a
-- whole, which is both less useful -- a 40 yard heal and a melee-range
-- debuff do not have the same reach -- and, on this client, unavailable:
-- its answer comes back as a secret value that tainted code may not inspect.
-- The same may well be true here, so the call and the branch on its result
-- both sit inside ns.Guarded.
--
-- nil means "cannot tell" and is deliberately distinct from false. Telling a
-- healer a spell is out of reach when it is not costs them a cast they had.
--
-- Someone the client cannot see at all is the exception: out of reach of
-- every spell, and asked first. A party member outside the instance, or in
-- another zone, is not a target the range call can measure to, so it answers
-- nil -- and read as "cannot tell", every icon on their row stayed lit. The
-- client sees about a hundred yards around the player, past any spell's
-- reach, so not seen is out of range. Guarded on its own: a refusal there
-- leaves the question to the spell, as before.
function Spells.InRange(spellName, unit)
    if type(spellName) ~= "string" or spellName == "" or not unit then
        return nil
    end

    local unseen = ns.Guarded(function()
        return UnitIsVisible ~= nil and not UnitIsVisible(unit)
    end, false)
    if unseen then
        return false
    end

    return ns.Guarded(function()
        if C_Spell and C_Spell.IsSpellInRange then
            local result = C_Spell.IsSpellInRange(spellName, unit)
            if result == nil then
                return nil
            end
            return result and true or false
        end

        if IsSpellInRange then
            -- 1 or 0, never a boolean. 0 is truthy in Lua, so it has to be
            -- compared rather than tested.
            local result = IsSpellInRange(spellName, unit)
            if result == nil then
                return nil
            end
            return result == 1 or result == true
        end

        return nil
    end, nil)
end

--- Whether the player is short of the mana -- or whatever the spell costs --
-- to cast `spell` right now: true, false, or nil when this client will not say.
--
-- `spell` is whatever the button casts, a name or a spell ID. The two are not
-- interchangeable: a name is the top rank, and a row for a low-level party
-- member casts a lower, cheaper one by its ID. Asked about the name, that
-- button would be called unaffordable while the rank it casts is not.
--
-- Only the answer about power counts. A spell is unusable for other reasons
-- too -- a stance, a reagent, a state -- and none of them is cured by waiting
-- for mana, so none of them is a reason to take the button away.
--
-- nil is "cannot tell" and is deliberately distinct from false, as with
-- Spells.InRange, and for the same reason: this client keeps some booleans
-- secret in combat, and the answer is one that may go that way. The call and
-- the branch on its result sit inside ns.Guarded, and nil leaves the icon
-- alone. Telling a healer they cannot afford a heal they can costs a cast.
function Spells.LacksMana(spell)
    local askable = (type(spell) == "string" and spell ~= "") or type(spell) == "number"
    if not askable then
        return nil
    end

    return ns.Guarded(function()
        if C_Spell and C_Spell.IsSpellUsable then
            local usable, insufficientPower = C_Spell.IsSpellUsable(spell)
            if usable == nil then
                return nil
            end
            return insufficientPower == true or insufficientPower == 1
        end

        if IsUsableSpell then
            -- The same two answers from the old global, as booleans or as 1.
            local usable, noMana = IsUsableSpell(spell)
            if usable == nil then
                return nil
            end
            return noMana == true or noMana == 1
        end

        return nil
    end, nil)
end

-- Where the player's own spells live in the spellbook. Modern clients name
-- the bank through Enum; older ones used the string "spell". Asked rather
-- than assumed, like every other client difference in this file.
local function playerSpellBank()
    if Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player then
        return Enum.SpellBookSpellBank.Player
    end

    return BOOKTYPE_SPELL or "spell"
end

-- A spellbook has no published length on every client, but it does end: the
-- name lookup returns nothing past the last entry. Walking until it does
-- needs no API beyond the one the drag-and-drop path already relies on,
-- which is the point -- this client has already moved two spell APIs out
-- from under this addon, and enumerating is not worth a third dependency.
--
-- The cap is a guard against a client that answers for every index it is
-- ever asked about, which would otherwise be an infinite loop in the
-- settings panel.
local SPELLBOOK_LIMIT = 1000

--- Whether a spell is one you cast on a friendly target: true, false, or nil
-- when this client will not say.
--
-- This is the rule that keeps a spellbook walk from offering Attack, Dodge,
-- Armor Proficiency, Mining and every other passive and profession sitting
-- in the same book. It is asked as a general question rather than matched
-- against a list of a class's heals, because a list would have to be right
-- for every class the seed already covers and wrong the day anyone respecs.
--
-- Note which way the unknown case falls, below: a client that cannot answer
-- shows everything rather than nothing. A filter that silently empties the
-- picker is worse than one that lets a few passives through.
function Spells.IsHelpful(spellName)
    if type(spellName) ~= "string" or spellName == "" then
        return nil
    end

    return ns.Guarded(function()
        if C_Spell and C_Spell.IsSpellHelpful then
            local helpful = C_Spell.IsSpellHelpful(spellName)
            if helpful ~= nil then
                return helpful and true or false
            end
        end

        if IsHelpfulSpell then
            return IsHelpfulSpell(spellName) and true or false
        end

        return nil
    end, nil)
end

-- What each class can usefully put in a slot.
--
-- Curated, which is a reversal: IsHelpful above was meant to answer this in
-- general, and on this client it does not. Shadowmeld, Wisp Spirit, Find
-- Minerals, Quickness and Elune's Light all came back as things you could
-- cast on a party member, and a picker full of racials and tracking
-- abilities is no better than the raw spellbook it was meant to tidy.
--
-- A list is wrong the day Blizzard adds a spell; the filter was wrong today,
-- on every character. So: a list where there is one, and IsHelpful for any
-- class nobody has curated -- a long picker beats an empty one, and an
-- omission here should cost tidiness rather than the feature.
local CLASS_SPELLS = {
    DRUID = {
        "Rejuvenation", "Regrowth", "Healing Touch", "Tranquility",
        "Swiftmend", "Wild Growth", "Nourish", "Lifebloom",
        "Mark of the Wild", "Gift of the Wild", "Thorns",
        "Remove Curse", "Abolish Poison", "Cure Poison",
        "Rebirth", "Revive", "Innervate",
    },
    PRIEST = {
        "Lesser Heal", "Heal", "Greater Heal", "Flash Heal", "Renew",
        "Prayer of Healing", "Power Word: Shield",
        "Power Word: Fortitude", "Prayer of Fortitude",
        "Divine Spirit", "Prayer of Spirit",
        "Shadow Protection", "Prayer of Shadow Protection",
        "Dispel Magic", "Abolish Disease", "Cure Disease",
        "Resurrection", "Fear Ward",
    },
    PALADIN = {
        "Holy Light", "Flash of Light", "Lay on Hands", "Redemption",
        "Cleanse", "Purify", "Divine Intervention",
        "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings",
        "Blessing of Salvation", "Blessing of Light",
        "Blessing of Sanctuary", "Blessing of Freedom",
        "Blessing of Protection", "Blessing of Sacrifice",
        "Greater Blessing of Might", "Greater Blessing of Wisdom",
        "Greater Blessing of Kings", "Greater Blessing of Salvation",
        "Greater Blessing of Light", "Greater Blessing of Sanctuary",
    },
    SHAMAN = {
        "Healing Wave", "Lesser Healing Wave", "Chain Heal",
        "Cure Poison", "Cure Disease", "Ancestral Spirit",
        "Water Breathing", "Water Walking", "Lightning Shield",
    },
    MAGE = {
        "Arcane Intellect", "Arcane Brilliance", "Dampen Magic",
        "Amplify Magic", "Remove Lesser Curse", "Slow Fall",
        -- On your own row only (SELF_ONLY, above).
        "Frost Armor", "Ice Armor", "Mage Armor",
    },
    WARLOCK = {
        "Unending Breath", "Detect Invisibility", "Soulstone Resurrection",
    },
}

-- Turned into sets once, at load, so the walk below is a lookup per spell
-- rather than a scan of the whole list.
local CLASS_SPELL_SET = {}
for class, names in pairs(CLASS_SPELLS) do
    local set = {}
    for _, name in ipairs(names) do
        set[name] = true
    end
    CLASS_SPELL_SET[class] = set
end

--- The list for the player's class, or nil for a class nobody has curated.
local function allowedForPlayer()
    local _, class = UnitClass("player")
    return class and CLASS_SPELL_SET[class] or nil
end

--- Every distinct spell the player can cast on a friendly target, by name,
-- in alphabetical order.
--
-- Distinct matters: Classic gives each rank its own spellbook entry, so a
-- druid with three ranks of Healing Touch has three entries all named
-- "Healing Touch". A slot holds a name, and a name casts the best rank the
-- player has, so the list has no use for the other two.
function Spells.Pickable()
    local names, seen = {}, {}
    local allowed = allowedForPlayer()
    local bank = playerSpellBank()

    for index = 1, SPELLBOOK_LIMIT do
        local name = nameFromBook(index, bank)
        if not name or name == "" then
            break
        end

        -- The class list decides where there is one. Where there is not,
        -- only a definite "not helpful" excludes, so a missing API costs a
        -- tidy list rather than the whole picker.
        local wanted
        if allowed then
            wanted = allowed[name] == true
        else
            wanted = Spells.IsHelpful(name) ~= false
        end

        if wanted and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end

    table.sort(names)
    return names
end

-- How far below a rank's own level a target can be and still take it: the
-- game refuses a rank learned more than this many levels above the target.
-- Mark of the Wild learned at 20 goes on someone of 10 and up.
local RANK_LEVEL_GAP = 10

--- Every rank of every spell in the spellbook, by name: a list of
-- { id, level } from the lowest level up. Empty on a client without the
-- calls to ask.
--
-- The spellbook holds every rank, each its own entry with its own ID. The
-- spellbook window hides the lower ones unless "Show all spell ranks" is
-- ticked, but that is the window's filter (IsSpellBookItemLowRank); the
-- calls below see them all. A rank whose ID or level the client will not
-- give is left out, on a guard of its own, and costs only itself.
function Spells.Ranks()
    local ranks = {}
    if not (C_SpellBook and C_SpellBook.GetSpellBookItemInfo
        and C_Spell and C_Spell.GetSpellLevelLearned) then
        return ranks
    end

    local bank = playerSpellBank()
    for index = 1, SPELLBOOK_LIMIT do
        local info = ns.Guarded(function()
            return C_SpellBook.GetSpellBookItemInfo(index, bank)
        end, nil)
        if type(info) ~= "table" then
            break
        end

        local rank = ns.Guarded(function()
            -- The spellbook lists ranks still to be learned too. One of
            -- those within someone's reach would be a button that casts
            -- nothing, so they are left out, as Blizzard's own spellbook
            -- tells them apart.
            local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
            if info.isOffSpec or (future ~= nil and info.itemType == future) then
                return nil
            end

            local id, name = info.spellID, info.name
            local level = C_Spell.GetSpellLevelLearned(id)
            if type(name) ~= "string" or type(id) ~= "number" or type(level) ~= "number" then
                return nil
            end
            return { name = name, id = id + 0, level = level + 0 }
        end, nil)

        if rank then
            ranks[rank.name] = ranks[rank.name] or {}
            table.insert(ranks[rank.name], { id = rank.id, level = rank.level })
        end
    end

    for _, list in pairs(ranks) do
        table.sort(list, function(a, b) return a.level < b.level end)
    end
    return ranks
end

--- The spell ID of the rank of `spellName` to cast on someone of `level`:
-- the highest one learned no more than RANK_LEVEL_GAP levels above theirs.
-- Nil when they can take the top rank, which casting by name already
-- does -- and nil too when their level is unknown, the spell has no ranks
-- listed, or not even its first rank would take, since a rank they cannot
-- take is refused whichever rank it is.
function Spells.RankFor(ranks, spellName, level)
    local list = ranks and ranks[spellName]
    if not list or #list == 0 or type(level) ~= "number" or level <= 0 then
        return nil
    end

    local highest = level + RANK_LEVEL_GAP
    if list[#list].level <= highest then
        return nil
    end

    for position = #list, 1, -1 do
        if list[position].level <= highest then
            return list[position].id
        end
    end

    return nil
end

-- Every rank of the buffs ClickHeal offers that come in ranks, by vanilla's
-- spell IDs, lowest rank first. The game's aura container matches buffs by
-- ID, and the spellbook knows only the ranks this player has learned, so a
-- stronger Mark of the Wild from a druid of 60 matched nothing: no number,
-- and a button that read as ready and answered "A more powerful spell is
-- already active". ClickHeal used to learn such IDs by reading buffs out of
-- combat, but Forever refuses those reads too (2026-12-24).
--
-- A first guess, as vMaNGOS-era data always is here: an ID counts only once
-- the game names it as it names the spell (Spells.KnownRanks), so one that
-- is wrong, or that Forever changed, is left out rather than matching the
-- wrong buff. The Forever client named 9884, 9885, 21849, 21850, 9910, 9841
-- and 25299 as expected on 2026-12-24.
--
-- `exclusive` marks a buff a person carries once, whoever cast it: a lower
-- rank over a higher one is refused. Heals over time are not, since two
-- casters' copies run side by side, and get only their numbers.
--
-- `family` ties a buff to its `group` version, which is the same buff under
-- another name and other IDs: Gift of the Wild on someone refuses a Mark of
-- the Wild as a stronger Mark would.
local RANKED_BUFFS = {
    { exclusive = true, family = "wild", 1126, 5232, 6756, 5234, 8907, 9884, 9885 }, -- Mark of the Wild
    { exclusive = true, family = "wild", group = true, 21849, 21850 }, -- Gift of the Wild
    { exclusive = true, 467, 782, 1075, 8914, 9756, 9910 }, -- Thorns
    { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 }, -- Rejuvenation
    { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 }, -- Regrowth
    { exclusive = true, family = "fortitude", 1243, 1244, 1245, 2791, 10937, 10938 }, -- Power Word: Fortitude
    { exclusive = true, family = "fortitude", group = true, 21562, 21564 }, -- Prayer of Fortitude
    { exclusive = true, family = "spirit", 14752, 14818, 14819, 27841 }, -- Divine Spirit
    { exclusive = true, family = "shadow", 976, 10957, 10958 }, -- Shadow Protection
    { exclusive = true, family = "spirit", group = true, 27681 }, -- Prayer of Spirit
    { exclusive = true, family = "shadow", group = true, 27683 }, -- Prayer of Shadow Protection
    { 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315 }, -- Renew
    { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 }, -- Power Word: Shield
    { exclusive = true, family = "might", 19740, 19834, 19835, 19836, 19837, 19838, 25291 }, -- Blessing of Might
    { exclusive = true, family = "wisdom", 19742, 19850, 19852, 19853, 19854, 25290 }, -- Blessing of Wisdom
    { exclusive = true, family = "light", 19977, 19978, 19979 }, -- Blessing of Light
    { exclusive = true, family = "sanctuary", 20911, 20912, 20913, 20914 }, -- Blessing of Sanctuary
    { exclusive = true, 1022, 5599, 10278 }, -- Blessing of Protection
    { exclusive = true, 6940, 20729 }, -- Blessing of Sacrifice
    { exclusive = true, family = "might", group = true, 25782, 25916 }, -- Greater Blessing of Might
    { exclusive = true, family = "wisdom", group = true, 25894, 25918 }, -- Greater Blessing of Wisdom
    { exclusive = true, family = "light", group = true, 25890 }, -- Greater Blessing of Light
    { exclusive = true, family = "sanctuary", group = true, 25899 }, -- Greater Blessing of Sanctuary
    { exclusive = true, family = "intellect", 1459, 1460, 1461, 10156, 10157 }, -- Arcane Intellect
    { exclusive = true, family = "intellect", group = true, 23028 }, -- Arcane Brilliance
    { exclusive = true, 604, 8450, 8451, 10173, 10174 }, -- Dampen Magic
    { exclusive = true, 1008, 8455, 10169, 10170 }, -- Amplify Magic
}

--- What the game calls spell `id`, or nil when it will not say.
local function gameName(id)
    return ns.Guarded(function()
        local name
        if C_Spell and C_Spell.GetSpellName then
            name = C_Spell.GetSpellName(id)
        elseif GetSpellInfo then
            name = GetSpellInfo(id)
        end
        return type(name) == "string" and name ~= "" and name or nil
    end, nil)
end

--- The level the game says spell `id` is learned at, or 0.
local function levelLearned(id)
    return ns.Guarded(function()
        local level = C_Spell.GetSpellLevelLearned(id)
        return type(level) == "number" and level + 0 or 0
    end, 0)
end

-- RANKED_BUFFS by the name the game gives each, built the first time it is
-- asked for and kept: names do not change in a session.
local ranksByName

--- One entry of RANKED_BUFFS as the game confirms it: the name most of its
-- IDs answer to, and those IDs, ordered by the level the game says each is
-- learned at, which is rank order. Nil when the game names none of them.
local function confirmRanks(buff)
    local named, counts = {}, {}
    for order, id in ipairs(buff) do
        local name = gameName(id)
        if name then
            named[#named + 1] = { id = id, name = name, level = levelLearned(id), order = order }
            counts[name] = (counts[name] or 0) + 1
        end
    end

    local best
    for name, count in pairs(counts) do
        if not best or count > counts[best] then
            best = name
        end
    end
    if not best then
        return nil
    end

    local ranks = {}
    for _, rank in ipairs(named) do
        if rank.name == best then
            ranks[#ranks + 1] = rank
        end
    end
    table.sort(ranks, function(a, b)
        if a.level ~= b.level then
            return a.level < b.level
        end
        return a.order < b.order
    end)

    local ids, levels = {}, {}
    for position, rank in ipairs(ranks) do
        ids[position] = rank.id
        levels[position] = rank.level
    end
    return best, {
        name = best,
        ids = ids,
        levels = levels,
        total = #buff,
        exclusive = buff.exclusive == true,
        family = buff.family,
        group = buff.group == true,
    }
end

--- Every rank of `spellName` the game confirms, learned or not: a table of
-- `ids`, lowest rank first, `total`, how many IDs RANKED_BUFFS holds for it,
-- and `exclusive` for a buff a person carries once whoever cast it. Nil for
-- a spell without ranks here, or on a client that names no spells by ID.
function Spells.KnownRanks(spellName)
    if type(spellName) ~= "string" then
        return nil
    end

    if not ranksByName then
        local built, any = {}, false
        for _, buff in ipairs(RANKED_BUFFS) do
            local name, ranks = confirmRanks(buff)
            if name and not built[name] then
                built[name] = ranks
                any = true
            end
        end
        -- Asked again next time on a client that named nothing, rather than
        -- kept empty for the session.
        if not any then
            return nil
        end
        ranksByName = built
    end

    return ranksByName[spellName]
end

--- The same buff under its other name, as KnownRanks gives it: Gift of the
-- Wild for Mark of the Wild, and the other way round. Nil when there is none.
function Spells.OtherVersion(spellName)
    local known = Spells.KnownRanks(spellName)
    if not (known and known.family) then
        return nil
    end

    for _, other in pairs(ranksByName) do
        if other ~= known and other.family == known.family then
            return other
        end
    end
    return nil
end

--- The ranks of `spellName` stronger than `castID`, the rank a button
-- casts, as a list of IDs; nil when there are none. While one of them is on
-- somebody, casting that button on them is refused ("A more powerful spell
-- is already active"). Only for a buff a person carries once: a heal over
-- time from another caster runs beside one's own.
--
-- The buff's other version counts too, compared by the level each rank is
-- learned at: Gift of the Wild is learned at the level of the Mark it
-- equals. A group version as strong as the rank cast is listed as well,
-- since it lasts longer and there is nothing to gain by casting under it.
function Spells.StrongerRanks(spellName, castID)
    local known = Spells.KnownRanks(spellName)
    if not known or not known.exclusive or type(castID) ~= "number" then
        return nil
    end

    for position, id in ipairs(known.ids) do
        if id == castID then
            local stronger = {}
            for above = position + 1, #known.ids do
                stronger[#stronger + 1] = known.ids[above]
            end

            -- A level of 0 is one the game would not give.
            local level = known.levels[position]
            local other = level > 0 and Spells.OtherVersion(spellName) or nil
            for index, otherID in ipairs(other and other.ids or {}) do
                local otherLevel = other.levels[index]
                if otherLevel > level or (other.group and otherLevel == level) then
                    stronger[#stronger + 1] = otherID
                end
            end

            return #stronger > 0 and stronger or nil
        end
    end

    return nil
end

-- How deep to look through a unit's auras. Forty is past anything a party
-- member carries, and the walk stops at the first gap anyway; the cap only
-- matters on a client that answers for every index it is asked about.
local AURA_LIMIT = 40

-- Every helpful aura on a unit, whoever cast it. Narrowed to this player's
-- own once, and no longer: a Mark of the Wild somebody else put on someone is
-- one you do not need to re-cast, so a blank where one is running told a
-- healer to spend a global cooldown on nothing. Who cast it is still read --
-- see castByPlayer below -- because it decides how the number is drawn, not
-- whether there is one.
--
-- The PLAYER half of this filter went with that change, and would have had to
-- go anyway: /ch auras on 1.60.1, 2026-09-22 found HELPFUL|PLAYER returning 0
-- auras for "player" while plain HELPFUL returned the Mark of the Wild that
-- character had cast on themselves a minute earlier, name and expiry both
-- readable -- with the same filtered walk answering correctly for party1 in
-- the same report. The row beside your own frame was the only one in the
-- group with no numbers on it.
local AURA_FILTER = "HELPFUL"

--- Whether the client says this player cast the aura, given something that
-- fetches the caster.
--
-- A function rather than the value, because on 1.60.1 fetching it is itself
-- a thing the client refuses: `data.sourceUnit` raises where `data.name` and
-- `data.expirationTime` beside it do not. Read in the same statement as
-- those two -- which is how this shipped for one build -- it took down the
-- whole walk, for every unit and both filters, and the bar lost every number
-- it had. So the fetch and the comparison sit in one guard, and the guard is
-- per aura: an unreadable caster costs its own answer and nothing else.
--
-- Unknown is yours, whether the client stayed silent or refused outright.
-- Silence is not "somebody else cast it", and on your own unit this client is
-- silent about every aura, including the one you cast a second ago -- the
-- other reading greys the row you look at most.
local function castByPlayer(fetchSource)
    return ns.Guarded(function()
        local source = fetchSource()
        return source == nil or source == "player"
    end, true)
end

--- Every helpful aura on `unit`, by spell name: when it expires, and whether
-- this player is the one who cast it. Empty when there are none, or when the
-- client will not say.
--
-- Gathered per unit rather than asked per button: with fifteen buttons on each
-- of five rows, refreshed five times a second, asking per button would be
-- thousands of calls into the client every second for the same answers.
--
-- Guarded, like every other read here that the client might hand back as a
-- secret value -- an expiry time is exactly the sort of combat-relevant
-- number this client family has started withholding.
function Spells.HelpfulAuras(unit)
    if not unit then
        return {}
    end

    return ns.Guarded(function()
        local auras = {}

        for index = 1, AURA_LIMIT do
            local name, expires, source, spellId

            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local data = C_UnitAuras.GetAuraDataByIndex(unit, index, AURA_FILTER)
                if type(data) ~= "table" then
                    break
                end
                name, expires, spellId = data.name, data.expirationTime, data.spellId
                -- Not fetched here, and not on this line: see castByPlayer.
                source = function() return data.sourceUnit end
            elseif UnitAura then
                -- name, icon, count, dispelType, duration, expirationTime,
                -- caster, isStealable, nameplateShowPersonal, spellId
                local found, _, _, _, _, expirationTime, caster, _, _, id =
                    UnitAura(unit, index, AURA_FILTER)
                if not found then
                    break
                end
                name, expires, spellId = found, expirationTime, id
                source = function() return caster end
            else
                break
            end

            if type(name) == "string" then
                local copy = {
                    expires = expires or 0,
                    -- Judged here, where the source is still in reach: a
                    -- caller holding the gathered table has no way back to
                    -- it.
                    mine = castByPlayer(source),
                    -- Only a number the client lets us do sums on. A secret
                    -- one would raise again as a table key, on every
                    -- refresh, in AuraSlots.Learn.
                    spellId = ns.Guarded(function()
                        return type(spellId) == "number" and spellId + 0 or nil
                    end, nil),
                }

                -- The first copy the client lists answers for the buff
                -- where one answer is wanted; every copy, the first
                -- included, is kept under it in `copies`, since a buff can
                -- be on someone twice -- two druids' Rejuvenations -- and
                -- each runs out on its own.
                if auras[name] == nil then
                    copy.copies = { copy }
                    auras[name] = copy
                else
                    table.insert(auras[name].copies, copy)
                end
            end
        end

        return auras
    end, {})
end

--- Whether `unit` carries a helpful aura by any of `names`, whoever cast it:
-- true, false, or nil when the client will not say.
--
-- Not HelpfulAuras, which answers "will not say" with an empty table, the
-- same as "nothing there". Here the two must stay apart: false darkens a
-- button and nil leaves it alone, and 1.60.1 refuses every aura read in
-- combat, which is when Swiftmend is cast. That client has the game show
-- the answer instead (AuraSlots); this is for a client without the game's
-- container, which lets the buffs be read in combat too.
function Spells.CarriesAny(unit, names)
    if not unit or type(names) ~= "table" then
        return nil
    end

    local wanted = {}
    for _, name in ipairs(names) do
        wanted[name] = true
    end

    return ns.Guarded(function()
        for index = 1, AURA_LIMIT do
            local name
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local data = C_UnitAuras.GetAuraDataByIndex(unit, index, AURA_FILTER)
                if type(data) ~= "table" then
                    return false
                end
                name = data.name
            elseif UnitAura then
                name = UnitAura(unit, index, AURA_FILTER)
                if not name then
                    return false
                end
            else
                return nil
            end

            -- Inside the guard: a name the client keeps secret raises as a
            -- table key, and that is "cannot tell", not "not there".
            if wanted[name] then
                return true
            end
        end
        return false
    end, nil)
end

--- Seconds left on one copy of a buff, or nil when it never runs out, has
-- run out or cannot be read.
--
-- nil rather than 0 throughout: a slot with nothing on it and a slot whose
-- buff has just run out both mean "no number to show", and neither is worth
-- distinguishing under a 22 pixel icon.
--
-- HelpfulAuras guards the reading, not the reading's result: an expiry the
-- client will not disclose is truthy, so it rides out of that guard in the
-- table and arrives here untouched. Subtracting from it and comparing the
-- result are both things it raises on, so they belong inside a guard of
-- their own -- which costs one icon its timer instead of the refresh.
local function remainingOn(copy)
    return ns.Guarded(function()
        if copy.expires == 0 then
            return nil
        end

        local left = copy.expires - (GetTime and GetTime() or 0)
        return left > 0 and left or nil
    end, nil)
end

--- Seconds left on `spellName` on `unit` -- on the first copy the client
-- lists -- and whether this player is the one who cast it. Nil when it is
-- not there, never expires, or cannot be read.
--
-- The second return is only ever read alongside a number -- there is nothing
-- to draw in whose colour otherwise -- so every path with no aura to report
-- leaves it nil.
function Spells.AuraRemaining(unit, spellName, auras)
    if type(spellName) ~= "string" or spellName == "" then
        return nil
    end

    auras = auras or Spells.HelpfulAuras(unit)

    local aura = auras[spellName]
    if not aura then
        return nil
    end

    local remaining = remainingOn(aura)
    if not remaining then
        return nil
    end

    return remaining, aura.mine
end

--- The time left on every copy of `spellName` on `unit`, in the order the
-- numbers go on screen: yours first, then anyone else's, each in the order
-- the client lists them. A list of { remaining = seconds, mine = ... },
-- empty when the buff is not there or no copy of it can be timed.
--
-- `mine` is as HelpfulAuras gives it, and unknown counts as yours here as
-- it does there: on your own unit the client attributes nothing.
function Spells.AuraTimes(unit, spellName, auras)
    local times = {}
    if type(spellName) ~= "string" or spellName == "" then
        return times
    end

    auras = auras or Spells.HelpfulAuras(unit)

    local aura = auras[spellName]
    if not aura then
        return times
    end

    local others = {}
    for _, copy in ipairs(aura.copies or { aura }) do
        local remaining = remainingOn(copy)
        if remaining then
            local time = { remaining = remaining, mine = copy.mine }
            table.insert(copy.mine == false and others or times, time)
        end
    end

    for _, time in ipairs(others) do
        times[#times + 1] = time
    end

    return times
end

-- How many of a unit's auras the report below prints one by one. A report is
-- read in the chat frame, where a line per aura past the first handful is a
-- wall nobody scrolls back through; the count that follows them still covers
-- the whole walk.
local REPORT_LIMIT = 8

--- Render a value the client handed back, without assuming it can be
-- inspected at all.
--
-- Even tostring is an inspection as far as a secret value is concerned, so
-- the whole description happens inside a guard. A value that cannot be
-- described is itself the finding, and must not take the report down on its
-- way to being reported.
local function describe(value)
    return ns.Guarded(function()
        if value == nil then
            return "nil"
        end

        if type(value) == "string" then
            return string.format("%q", value)
        end

        return string.format("%s %s", type(value), tostring(value))
    end, "WITHHELD")
end

--- What an expiry says when you try to use it: how long is left, that it
-- never runs out, or that this client will not let tainted code do the
-- arithmetic. The third is the whole reason the report exists, and is what
-- an icon with no number under it looks like from in game.
local function describeRemaining(expires)
    return ns.Guarded(function()
        if expires == nil then
            return "-"
        end

        if expires == 0 then
            return "never"
        end

        return string.format("%.0fs", expires - (GetTime and GetTime() or 0))
    end, "WITHHELD")
end

--- One pass over `unit`'s auras under `filter`, reporting each index rather
-- than gathering them. Returns how many the client answered for.
--
-- Per index, and each read on its own guard: which index the walk stopped at,
-- and whether it stopped because the client ran out of auras or because it
-- raised, are distinctions HelpfulAuras is entitled to flatten into one empty
-- table and a report is not.
--- What the client said as it raised, as plain text. The error may be
-- anything at all, so describing it is guarded like any other value here.
local function describeError(err)
    return ns.Guarded(function() return tostring(err) end, "an error it will not describe")
end

--- Run `fn` and keep what the client raised with, where ns.Guarded rightly
-- throws it away: in a report, the reason is the finding. The second return
-- is `fn`'s result, or "raised: " and the client's words.
local function attempt(fn)
    local ok, result = pcall(fn)
    if ok then
        return true, result
    end
    return false, "raised: " .. describeError(result)
end

local function walkAuras(unit, filter, add)
    local found = 0

    for index = 1, AURA_LIMIT do
        -- A raise kept apart from nil, because nil is what an honest end of
        -- the list looks like and the two must not read the same here.
        local read, entry = pcall(function()
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local data = C_UnitAuras.GetAuraDataByIndex(unit, index, filter)
                if type(data) ~= "table" then
                    return nil
                end
                return {
                    name = data.name,
                    expires = data.expirationTime,
                    -- Described in its own guard, inside this one: the read
                    -- raises on 1.60.1, and a report that goes down on the
                    -- field it was added to investigate reports nothing at
                    -- all. See castByPlayer.
                    source = ns.Guarded(function()
                        return describe(data.sourceUnit)
                    end, "RAISED ON READ"),
                }
            end

            if UnitAura then
                local name, _, _, _, _, expires, caster = UnitAura(unit, index, filter)
                if name == nil then
                    return nil
                end
                return {
                    name = name,
                    expires = expires,
                    source = ns.Guarded(function()
                        return describe(caster)
                    end, "RAISED ON READ"),
                }
            end

            return nil
        end)

        -- With the client's own words: in combat, 1.60.1 raises on the very
        -- first read, and whether it refuses the call or a value in its
        -- answer decides which way round that there is.
        if not read then
            add("  %s #%d: the client raised on the read: %s", filter, index, describeError(entry))
            return found
        end

        if entry == nil then
            break
        end

        found = found + 1
        if found <= REPORT_LIMIT then
            -- The caster among them, because who the client says cast an
            -- aura is what decides the colour of its number: a walk
            -- whose every source reads nil is the client declining to
            -- attribute anything, which is a different world from one that
            -- names a party member.
            add("  %s #%d: name=%s source=%s expires=%s remaining=%s", filter,
                index, describe(entry.name), entry.source,
                describe(entry.expires), describeRemaining(entry.expires))
        end
    end

    return found
end

-- A label and a countdown binding for the report to try the game's route
-- with, made once and reused: a binding keeps writing into its label, so one
-- per aura per report would pile up. The label's frame stays hidden.
local probeLabel, probeBinding

local function countdownProbe()
    if not probeBinding then
        local holder = CreateFrame("Frame")
        holder:Hide()
        probeLabel = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        probeBinding = C_DurationUtil.CreateDurationTextBinding()
        -- The formatter the game's own buff buttons use.
        if C_StringUtil and C_StringUtil.CreateSecondsFormatter then
            probeBinding:SetFormatter(C_StringUtil.CreateSecondsFormatter())
        end
        probeBinding:SetFontString(probeLabel)
    end
    return probeLabel, probeBinding
end

--- One aura, asked for the way the game's own buff frames ask: by its ID,
-- for its duration object, and for a countdown the game writes into a label
-- itself, so the addon never touches the numbers. Each step on its own, so a
-- refused one names itself and the rest still answer.
local function reportInstance(unit, id, add)
    local _, data = attempt(function()
        local aura = C_UnitAuras.GetAuraDataByAuraInstanceID(unit, id)
        if type(aura) ~= "table" then
            return "nothing"
        end
        return string.format("name=%s spell=%s expires=%s",
            describe(aura.name), describe(aura.spellId), describe(aura.expirationTime))
    end)

    local gotDuration, duration = "-", nil
    if C_UnitAuras.GetAuraDuration then
        _, gotDuration = attempt(function()
            duration = C_UnitAuras.GetAuraDuration(unit, id)
            return type(duration)
        end)
    end

    local countdown = "-"
    if duration ~= nil and C_DurationUtil and C_DurationUtil.CreateDurationTextBinding then
        local _, result = attempt(function()
            local label, binding = countdownProbe()
            label:SetText("")
            binding:SetDuration(duration)
            binding:UpdateFontString()
            return describe(label:GetText())
        end)
        countdown = result
    end

    add("  #%s: %s duration=%s countdown=%s", describe(id), tostring(data), gotDuration, countdown)
end

--- The same ground by the other road: the unit's aura instance IDs, and for
-- each what reportInstance finds. In combat 1.60.1 raises on the by-index
-- walk outright, and this is the road its own buff frames still travel.
local function reportInstances(unit, add)
    if not (C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs) then
        add("  instance IDs: not in this client")
        return
    end

    local ok, ids = attempt(function()
        return C_UnitAuras.GetUnitAuraInstanceIDs(unit, AURA_FILTER)
    end)
    if not ok then
        add("  instance IDs: %s", ids)
        return
    end
    if type(ids) ~= "table" then
        add("  instance IDs: %s", describe(ids))
        return
    end

    add("  instance IDs: %d", #ids)
    for position = 1, math.min(#ids, REPORT_LIMIT) do
        reportInstance(unit, ids[position], add)
    end
end

--- What the timers can actually read on `unit`, layer by layer, as lines of
-- plain text.
--
-- Deliberately not HelpfulAuras with its answer printed. Flattening every way
-- a client can decline into one empty table is exactly right under a 22 pixel
-- icon and useless here: a blank timer looks the same whether the client
-- returned no auras at all, returned the buff under a name the slot does not
-- hold, or returned an expiry it will not let us subtract from. Those want
-- three different fixes, so the report walks the same ground keeping them
-- apart.
--
-- `spells` is what that unit's buttons are holding, so the last lines answer
-- the question actually being asked: this icon, on this person, why no
-- number.
function Spells.Report(unit, spells)
    local lines = {}
    local function add(format, ...)
        lines[#lines + 1] = string.format(format, ...)
    end

    local api = "NONE"
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        api = "C_UnitAuras"
    elseif UnitAura then
        api = "UnitAura"
    end

    add("%s: api=%s exists=%s", unit, api, tostring(
        ns.Guarded(function() return not not UnitExists(unit) end, "WITHHELD")
    ))

    add("  %s: %d aura(s)", AURA_FILTER, walkAuras(unit, AURA_FILTER, add))

    -- Asked the narrow way as well, because that is the answer this client
    -- gets wrong: on your own unit it comes back empty however many auras the
    -- walk above found. A day when it does not is a day this file can go back
    -- to letting the client do the filtering.
    add("  HELPFUL|PLAYER: %d aura(s)", walkAuras(unit, "HELPFUL|PLAYER", add))

    reportInstances(unit, add)

    local auras = Spells.HelpfulAuras(unit)
    local names = {}
    for name, aura in pairs(auras) do
        names[#names + 1] = aura.mine and name or (name .. " (not yours)")
    end
    table.sort(names)
    add("  HelpfulAuras: %d (%s)", #names, table.concat(names, ", "))

    for _, spell in ipairs(spells or {}) do
        local remaining, mine = Spells.AuraRemaining(unit, spell, auras)
        add("  %s: %s", spell, remaining
            and string.format("%.0fs%s", remaining, mine and "" or " (not yours)")
            or "no number")

        -- Vanilla's IDs are a first guess on Forever: this says which of
        -- them the game has confirmed, and so which ranks have numbers.
        local known = Spells.KnownRanks(spell)
        if known then
            add("  %s ranks the game confirms: %d of %d (%s)", spell, #known.ids, known.total,
                table.concat(known.ids, ", "))
        end
        local other = Spells.OtherVersion(spell)
        if other then
            add("  %s also counts %s (%s)", spell, other.name, table.concat(other.ids, ", "))
        end
    end

    return lines
end
