local addonName, ns = ...

-- The five rows, their order, and the frame you drag to put them somewhere.

local Group = {}
ns.Group = Group

local PARTY = { "party1", "party2", "party3", "party4" }
-- Room for one line of numbers: the time left under a row's icons. A second
-- copy's number, over the next row's icons, shares that line. Room for both
-- (30) was tried and spread the rows too far apart.
local ROW_GAP = ns.Row.TIMER_GAP + ns.Row.TIMER_HEIGHT

--- The gap between two rows: that line of numbers, or more where the unit
-- frames the rows draw need it to clear each other.
function Group.RowGap()
    return math.max(ROW_GAP, ns.Row.FRAME_HEIGHT - ns.Row.HEIGHT)
end

-- Range has no event. Five times a second is fast enough to be useful and slow
-- enough to cost nothing; it is the only polling in the addon.
local RANGE_INTERVAL = 0.2

local DEFAULT_ANCHOR = { point = "CENTER", x = 0, y = -200 }

ns.AddDefaults({
    anchor = {
        point = DEFAULT_ANCHOR.point,
        x = DEFAULT_ANCHOR.x,
        y = DEFAULT_ANCHOR.y,
    },
    bar = {
        -- On by default: icons beside the party frames is what people
        -- picture when they ask for this, and Row.Attached drops back to the
        -- standalone bar by itself on a UI with no frames to hang from.
        attached = true,
        -- Clear of the frame rather than flush against it. The space to the
        -- right of a party frame is also where its buffs and debuffs draw,
        -- so these are settings rather than constants.
        --
        -- 30 arrived as one player's preference while saved variables did not
        -- persist, but it stands on the reason above rather than on that, so
        -- it stays as the default now saving works.
        attachX = 30,
        attachY = 0,
        -- On, because most healers do heal themselves.
        --
        -- This was false for as long as saved variables did not persist on
        -- the client being developed against: with nothing remembered between
        -- sessions the default *is* the setting, so it had to be one player's
        -- preference rather than what suits a new install. Saving works now,
        -- so it goes back to the general case and anyone who wants their own
        -- row hidden can turn it off and have that remembered.
        showSelf = true,
        -- On: in a raid, party1-4 are your own subgroup, and a healer told
        -- to look after their group still wants those rows.
        showInRaid = true,
    },
})

local anchor
local rows = {}

-- The party's rows hang under this rather than straight under the anchor, so
-- that hiding it in a raid takes theirs and leaves yours (see
-- applyRaidDriver). It draws nothing and sits exactly over the anchor.
local partyHolder

-- Faint enough not to compete with the rows drawn over it, visible enough
-- that the drag region reads as a thing you can grab rather than empty air.
local ANCHOR_BACKDROP_ALPHA = 0.12

--- Move the anchor to wherever the database currently says. Shared by the
-- initial placement, the deferred reset, and the drag-position save, so
-- there is exactly one place that turns db.anchor into a real SetPoint.
local function repositionAnchor()
    if anchor then
        anchor:ClearAllPoints()
        anchor:SetPoint(ns.db.anchor.point, ns.db.anchor.x, ns.db.anchor.y)
    end
end

-- Nothing secure may be written in combat: not a spell attribute, not showing
-- or hiding a button, not moving a row, because moving a row moves the secure
-- buttons inside it. Rather than attempt it and put an error in the player's
-- face, hold the change and do it the moment the fight ends. ForeverPanel's
-- ChatKeys.Apply holds its bindings the same way.
local pending = false

-- Set when Build was asked for during combat and could not run. Row.Create
-- writes secure attributes the same way ApplySpells does, so the whole build
-- -- not just the spells -- has to wait for the fight to end. Declared next
-- to pending, not further down with the rest of the queue, because Build
-- (above the queue in this file) has to be able to set both.
local buildPending = false

--- Run whatever combat is currently holding back. Cheap to call on spec --
-- Build returns immediately once the anchor exists, and ApplyAll re-checks
-- combat itself -- so both PLAYER_REGEN_ENABLED and PLAYER_ENTERING_WORLD
-- (which can arrive after a loading screen that swallowed the regen event)
-- call this rather than duplicating the build-then-apply order between them.
local function runPending()
    if buildPending and Group.Build() then
        Group.RefreshAll()
    end

    if pending then
        -- Covers a deferred /ch reset or drag-stop as well as a deferred
        -- ApplyAll: repositioning to whatever db.anchor already holds is a
        -- harmless no-op when nothing moved the anchor, and is exactly the
        -- move a reset or drag needs when something did. Guarded the same
        -- way Group.Build and Group.ApplyAll guard themselves, unlike those
        -- two this call had no check of its own: PLAYER_ENTERING_WORLD can
        -- fire while still in combat (the whole reason it also calls this),
        -- and SetPoint on the anchor moves every row of secure buttons
        -- hanging off it.
        if not (InCombatLockdown and InCombatLockdown()) then
            repositionAnchor()
        end
        Group.ApplyAll()
    end
end

--- The five units in display order. A function rather than a constant,
-- because where your own row sits is the player's choice.
function Group.Units()
    local units = {}

    if not (ns.db and ns.db.bar.selfBottom) then
        units[#units + 1] = "player"
    end

    for _, unit in ipairs(PARTY) do
        units[#units + 1] = unit
    end

    if ns.db and ns.db.bar.selfBottom then
        units[#units + 1] = "player"
    end

    return units
end

function Group.Rows()
    return rows
end

function Group.Anchor()
    return anchor
end

-- Whether the anchor stands behind a bar just now, and whether it is being
-- dragged.
local anchorInUse = false
local moving = false

--- Give the mouse to the anchor, for a drag, or to the unit frames lying
-- over it, whose clicks target. Out of combat only.
local function setGrab(grab)
    anchor:EnableMouse(grab)
    for _, row in pairs(rows) do
        row.targetButton:EnableMouse(not grab)
    end
    if not grab then
        anchor.background:SetAlpha(0)
    end
end

--- Let the anchor take the mouse only while Ctrl is held. It lies under
-- every row, in all the gaps between the icons, so a click that just missed
-- one used to pick the whole bar up; and what it takes, the game world does
-- not get. Never in combat, where the client refuses the change, nor halfway
-- through a drag, which would then never hear the button let go.
local function updateGrab()
    if not anchor or moving or (InCombatLockdown and InCombatLockdown()) then
        return
    end

    local grab = anchorInUse and not ns.db.bar.locked
        and IsControlKeyDown ~= nil and IsControlKeyDown() and true or false
    setGrab(grab)
end

local function createAnchor()
    anchor = CreateFrame("Frame", "ClickHealAnchor", UIParent)
    -- Real height comes from Group.Layout, which always runs right after
    -- this (from Build); this starting size only matters for the instant
    -- before that first Layout call.
    anchor:SetSize(ns.Row.CurrentWidth("party1"), ns.Row.HEIGHT)

    local background = anchor:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(1, 1, 1, ANCHOR_BACKDROP_ALPHA)
    -- Only while it can be dragged, with the cursor on it: the game's own
    -- party frames have nothing behind them.
    background:SetAlpha(0)
    anchor.background = background
    anchor:SetScript("OnEnter", function()
        background:SetAlpha(1)
    end)
    anchor:SetScript("OnLeave", function()
        background:SetAlpha(0)
    end)

    repositionAnchor()
    anchor:SetMovable(true)
    anchor:EnableMouse(false)
    anchor:RegisterForDrag("LeftButton")

    anchor:SetScript("OnDragStart", function(self)
        if ns.db.bar.locked then
            return
        end

        if InCombatLockdown and InCombatLockdown() then
            -- StartMoving repositions every row hanging off this frame --
            -- rows full of secure buttons -- which the client refuses in
            -- combat the same as any other secure change.
            ns.Print("Cannot move the frame in combat.")
            return
        end

        moving = true
        self:StartMoving()
    end)

    anchor:SetScript("OnDragStop", function(self)
        moving = false
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint(1)
        ns.db.anchor.point = point or DEFAULT_ANCHOR.point
        ns.db.anchor.x = x or DEFAULT_ANCHOR.x
        ns.db.anchor.y = y or DEFAULT_ANCHOR.y
        updateGrab()
    end)

    local keys = CreateFrame("Frame")
    keys:RegisterEvent("MODIFIER_STATE_CHANGED")
    -- The last moment before the client locks the anchor for the fight.
    keys:RegisterEvent("PLAYER_REGEN_DISABLED")
    keys:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            if InCombatLockdown and InCombatLockdown() then
                return
            end
            if moving then
                anchor:GetScript("OnDragStop")(anchor)
            end
            setGrab(false)
            return
        end
        updateGrab()
    end)

    partyHolder = CreateFrame("Frame", "ClickHealPartyRows", anchor)
    partyHolder:SetAllPoints(anchor)
end

--- Build the anchor and one row per unit. Out of combat only: Row.Create's
-- SetAttribute is refused mid-fight the same as anything ApplyAll queues,
-- and PLAYER_LOGIN genuinely can fire while the player is fighting -- a
-- /reload during a pull, or reconnecting after a disconnect mid-fight.
-- Returns true once the rows exist (now, or from an earlier call), false
-- when the build was held for later -- the same contract as ApplyAll.
function Group.Build()
    if anchor then
        return true
    end

    if InCombatLockdown and InCombatLockdown() then
        -- pending is armed here too, not left for the caller to arm: the
        -- rows this build will eventually create start with no spell
        -- attributes at all, so whoever finishes the build later must also
        -- apply, whether they reached Build through the login handler or
        -- called it directly.
        buildPending = true
        pending = true
        return false
    end

    -- Cleared only here, after the check above: creating the anchor is what
    -- satisfies the guard just above it, so it must not happen until we know
    -- the row loop below is actually about to run.
    buildPending = false
    ns.Row.SyncSize()
    createAnchor()

    -- Every unit gets a row, including ones nobody is standing in. They are
    -- built now because they cannot be built later: creating a frame with
    -- secure buttons is one more thing the client refuses mid-fight.
    for _, unit in ipairs(Group.Units()) do
        local row = ns.Row.Create(unit, unit == "player" and anchor or partyHolder)
        rows[unit] = row

        if RegisterUnitWatch then
            RegisterUnitWatch(row)
        end
    end

    Group.Layout()
    return true
end

--- Stack the rows under the anchor, in the configured order, and size the
-- anchor to match.
--
-- A unit that is not in the party is skipped here, not just left for
-- RegisterUnitWatch to hide: hiding a row does not free its slot in the
-- stack, so with selfBottom on -- where your own row is always last -- a
-- two-person party used to lay out party1, party2, [hidden], [hidden],
-- player, leaving your row floating below a gap where the absent party
-- members would have gone. Skipping them keeps the visible rows contiguous.
--- Hang each row off its unit's own Blizzard frame.
--
-- The anchor stays shown even though nothing of it is drawn: the rows are
-- its children, and hiding a frame hides everything under it, so hiding the
-- anchor here would take every row -- icons included -- with it. Its
-- backdrop is hidden instead, and its mouse turned off so an invisible
-- rectangle cannot be dragged around by accident.
--
-- A unit whose frame is missing keeps whatever position it had. That is the
-- ordinary case for party2-4 in a small group, not a failure: those rows are
-- hidden by RegisterUnitWatch anyway, so where they sit does not matter.
-- How many deferred passes a single layout is allowed to ask for before it
-- gives up. Bounded because a frame that is never coming would otherwise
-- queue a retry on every pass, for ever. Reset whenever something happens
-- that could plausibly have created the frames.
-- Seconds to wait before each successive retry. Backing off rather than
-- repeating: the first version fired all its tries inside five frames, about
-- eighty milliseconds, which is no wait at all for a UI that is still
-- building itself. This covers the first eight seconds after login and then
-- stops, so a UI that will never have party frames is not left queueing
-- passes for the rest of the session.
local RELAYOUT_DELAYS = { 0, 0.1, 0.25, 0.5, 1, 2, 4 }
local relayoutStep = 0
local relayoutQueued = false

--- Ask for one more layout pass shortly, because a frame we wanted was not
-- there yet.
--
-- Blizzard builds its party frames in its own handler for GROUP_ROSTER_UPDATE
-- -- the same event this addon watches -- and nothing orders the two. At
-- login ours runs first, finds no PartyMemberFrame1, and has nothing to hang
-- that row off. A pass on the next frame finds it.
local function scheduleRelayout()
    local delay = RELAYOUT_DELAYS[relayoutStep + 1]
    if relayoutQueued or not delay then
        return
    end
    if not (C_Timer and C_Timer.After) then
        return
    end

    relayoutQueued = true
    relayoutStep = relayoutStep + 1

    C_Timer.After(delay, function()
        relayoutQueued = false
        -- Laying out moves rows full of secure buttons, which is refused
        -- mid-fight. The next roster event or regen-enabled will come back
        -- to it; there is nothing worth queueing here.
        if not (InCombatLockdown and InCombatLockdown()) then
            Group.Layout()
        end
    end)
end

local function hangRow(row, frame)
    row:SetPoint("LEFT", frame, "RIGHT", ns.db.bar.attachX, ns.db.bar.attachY)
end

--- Hang each row off its unit's own Blizzard frame. Returns true if some
-- frame was missing and the layout is worth repeating.
local function layoutAttached()
    anchor.background:Hide()
    anchorInUse = false
    updateGrab()

    local missing = false
    local y = 0

    for _, unit in ipairs(Group.Units()) do
        local row = rows[unit]
        local frame = ns.Anchors.For(unit)

        if row then
            row:ClearAllPoints()

            if frame then
                hangRow(row, frame)
            else
                -- Not skipped. A row is given no point at all when it is
                -- built -- Layout is what places it -- and a frame with no
                -- points does not render, so skipping one here made it
                -- vanish rather than leave it where it was. It goes on the
                -- bar instead: somewhere visible beats nowhere, and
                -- RegisterUnitWatch keeps it hidden anyway unless the unit
                -- is really there.
                row:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, y)
                y = y - (ns.Row.HEIGHT + Group.RowGap())
                missing = true
            end
        end
    end

    return missing
end

--- Whether the party's rows are hidden right now for being in a raid.
-- applyRaidDriver (further down) has the game do the hiding; this is for the
-- bar's stacking, which must not keep a slot for a row nobody can see.
local function partyHiddenInRaid()
    if ns.db.bar.showInRaid or not IsInRaid then
        return false
    end
    return ns.Guarded(function() return not not IsInRaid() end, false)
end

function Group.Layout()
    if not anchor then
        return
    end

    -- In a raid the party's rows may be asked to stand on the bar while your
    -- own stays on your frame: attached, but only for you.
    local attached = ns.Row.Attached()
    local onlyYours = attached and ns.Row.RaidBlock()

    if attached and not onlyYours then
        if layoutAttached() then
            scheduleRelayout()
        else
            -- Everything found its frame, so the next time one goes missing
            -- gets a full set of tries rather than the remains of this one.
            relayoutStep = 0
        end
        return
    end

    if onlyYours and rows.player then
        rows.player:ClearAllPoints()
        hangRow(rows.player, ns.Anchors.For("player"))
    end

    local y = 0
    local placed = 0
    local partyHidden = partyHiddenInRaid()

    for _, unit in ipairs(Group.Units()) do
        local row = rows[unit]
        -- A suppressed row has no buttons left to show, and a party row in
        -- a raid may be hidden, so giving either a slot in the stack would
        -- leave a gap the height of a row.
        if row and ns.Row.Exists(unit) and not ns.Row.Suppressed(unit)
            and not (partyHidden and unit ~= "player")
            and not (onlyYours and unit == "player") then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, y)
            y = y - (ns.Row.HEIGHT + Group.RowGap())
            placed = placed + 1
        end
    end

    -- The anchor is the whole draggable region, so it must cover the stack
    -- it is actually holding -- placed, not #Group.Units() -- or dragging
    -- would be grabbing a strip sized for rows that are not there.
    local rowCount = math.max(placed, 1)
    -- Width from what the rows are showing, not from the slot maximum: the
    -- anchor is the visible backdrop as well as the drag handle, so sized to
    -- the maximum it would trail empty space past the last icon.
    anchor:SetSize(
        ns.Row.CurrentWidth("party1"),
        rowCount * ns.Row.HEIGHT + (rowCount - 1) * Group.RowGap()
    )

    -- The unit frames are taller than a row, so the first and the last stand
    -- out over the anchor's ends. The part that can be grabbed, and the
    -- backdrop, reach as far as they do.
    local over = math.max(0, (ns.Row.FRAME_HEIGHT - ns.Row.HEIGHT) / 2)
    anchor:SetHitRectInsets(0, 0, -over, -over)
    anchor.background:ClearAllPoints()
    anchor.background:SetPoint("TOPLEFT", 0, over)
    anchor.background:SetPoint("BOTTOMRIGHT", 0, -over)

    -- rowCount holds the anchor at one row's height even when it stacked
    -- nothing, so that there is still something to grab. The backdrop must
    -- not follow it there: drawn over that empty strip it is a pale
    -- rectangle sitting in the middle of the screen holding nothing, which
    -- reads as a stray texture rather than as a drag handle.
    anchor.background:SetShown(placed > 0)

    -- The attached layout may have put the drag handle away. It comes back
    -- with the bar, except where the bar is only the party's and nobody else
    -- is in your raid group: an unseen strip would just swallow clicks.
    anchorInUse = placed > 0 or not onlyYours
    updateGrab()
end

function Group.RefreshAll()
    for _, row in pairs(rows) do
        ns.Row.Refresh(row)
    end
end

--- Redraw every row's cooldown sweeps.
--
-- Every row, not the row that was clicked: a cooldown belongs to the player,
-- so one cast puts that spell on cooldown on all five rows at once. Updating
-- only the row that was clicked would leave the other four showing a spell
-- as ready that is not.
function Group.RefreshCooldowns()
    for _, row in pairs(rows) do
        ns.Row.RefreshCooldowns(row)
    end
end

local function refreshUnit(unit)
    local row = rows[unit]
    if row then
        ns.Row.Refresh(row)
    end
end

ns.RegisterCommand("lock", "Stop the frame being dragged", function()
    ns.db.bar.locked = not ns.db.bar.locked
    ns.Print(ns.db.bar.locked and "Frame locked." or "Frame unlocked.")
end)

ns.RegisterCommand("reset", "Put the frame back in the middle", function()
    ns.db.anchor.point = DEFAULT_ANCHOR.point
    ns.db.anchor.x = DEFAULT_ANCHOR.x
    ns.db.anchor.y = DEFAULT_ANCHOR.y

    if InCombatLockdown and InCombatLockdown() then
        -- The database is written either way; only the actual SetPoint --
        -- which moves every row hanging off the anchor, rows full of secure
        -- buttons -- waits, through the same pending queue ApplyAll uses.
        pending = true
        ns.Print("Frame will move to the middle once combat ends.")
    else
        repositionAnchor()
        ns.Print("Frame back in the middle.")
    end
end)

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("UNIT_HEALTH")
watcher:RegisterEvent("UNIT_MAXHEALTH")
watcher:RegisterEvent("UNIT_CONNECTION")
watcher:RegisterEvent("PLAYER_FLAGS_CHANGED")
watcher:RegisterEvent("GROUP_ROSTER_UPDATE")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:RegisterEvent("SPELL_UPDATE_COOLDOWN")
watcher:RegisterEvent("SPELLS_CHANGED")
watcher:RegisterEvent("UNIT_LEVEL")
watcher:RegisterEvent("UNIT_PORTRAIT_UPDATE")
watcher:RegisterEvent("PORTRAITS_UPDATED")

watcher:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_LEVEL" then
        -- Which rank a row casts depends on its person's level, and a party
        -- member who levels up can take a higher one. Only for someone a
        -- row is for; ApplyAll holds it for the fight to end.
        if rows[unit] then
            Group.ApplyAll()
        end
        return
    end

    if event == "UNIT_PORTRAIT_UPDATE" or event == "PORTRAITS_UPDATED" then
        for rowUnit, row in pairs(rows) do
            if not unit or unit == rowUnit then
                ns.Row.RefreshPortrait(row)
            end
        end
        return
    end

    if event == "SPELLS_CHANGED" then
        -- Which buttons exist at all depends on what the player knows, so
        -- learning a spell changes the bar's shape -- and its width. ApplyAll
        -- is what redraws both, and holds it for combat to end if it has to.
        Group.ApplyAll()
        return
    end

    if event == "SPELL_UPDATE_COOLDOWN" then
        -- Carries no unit, and wants none: this is the one event here that
        -- is about the player's spells rather than about somebody's health.
        Group.RefreshCooldowns()
        return
    end

    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- Names and classes change wholesale, so no single row is enough.
        Group.RefreshAll()
        for _, row in pairs(rows) do
            ns.Row.RefreshPortrait(row)
        end

        -- So do the people behind each unit token, and the game's aura
        -- containers only re-read a unit when one of its auras changes.
        if ns.AuraSlots then
            for _, row in pairs(rows) do
                ns.AuraSlots.Refresh(row)
            end
        end

        -- A roster change is also when Layout's contiguous stack can need
        -- reshuffling (a unit appearing or vanishing). ApplyAll is what
        -- knows to hold that re-stack, and the spell attributes it also
        -- reasserts, for combat to end -- RefreshAll alone never re-runs
        -- Layout at all.
        Group.ApplyAll()

        if event == "PLAYER_ENTERING_WORLD" then
            -- The one other point, besides regen-enabled, where a build or
            -- apply held by combat is worth retrying -- entering the world
            -- always follows combat ending, even on the runs where the
            -- regen-enabled event itself does not reach us.
            runPending()
        end
    elseif unit then
        refreshUnit(unit)
    end
end)

function Group.Pending()
    return pending
end

-- In a raid the game puts its party frames away, and rows hanging off them
-- end up in one pile, four people's icons on one spot with no names (Alterac
-- Valley, 2026-12-25). Your own row stays beside your own frame.
local RAID_DRIVER = "[group:raid] hide; show"
local raidDriven = false

--- Hide the party's rows in a raid: when the player does not want them
-- there, and whenever they hang off Blizzard's party frames. The block asked for with
-- "Show my party in a raid" is on the bar instead, so it lifts the driver; a
-- raid formed mid-fight, before the rows can be moved there, hides them until
-- the fight ends rather than piling them up.
--
-- A state driver rather than a check in Layout: the game's secure code
-- judges it, so a group turning into a raid mid-fight hides the rows there
-- and then, where anything ClickHeal did itself would wait for the fight to
-- end. It goes on the frame the party's rows hang under, so hiding it hides
-- all four, each row's own RegisterUnitWatch is left as it was, and your own
-- row, hanging under the anchor instead, is untouched. Registering it is a
-- secure write like any other, so only ApplyAll calls this, out of combat.
local function applyRaidDriver()
    local onPartyFrames = ns.Row.Attached() and not ns.Row.RaidBlock()
    local wanted = RegisterStateDriver ~= nil and (not ns.db.bar.showInRaid or onPartyFrames)
    if wanted == raidDriven then
        return
    end
    raidDriven = wanted

    if wanted then
        RegisterStateDriver(partyHolder, "visibility", RAID_DRIVER)
    else
        UnregisterStateDriver(partyHolder, "visibility")
        -- Unregistering leaves the frame as the driver last set it, which
        -- inside a raid is hidden.
        partyHolder:Show()
    end
end

--- Write every row's spells and re-stack the rows.
-- Returns true when it happened, false when it was held for later.
function Group.ApplyAll()
    if not anchor then
        return false
    end

    if InCombatLockdown and InCombatLockdown() then
        pending = true
        return false
    end

    pending = false
    -- Before Layout, which reads Row.HEIGHT and Row.WIDTH: the icon size is
    -- a setting, and those two are derived from it.
    ns.Row.SyncSize()
    -- A fresh set of retries: whatever prompted this apply -- a roster
    -- change, entering the world, a settings toggle -- is exactly the kind
    -- of thing that brings Blizzard's party frames into being.
    relayoutStep = 0
    -- This is the only place `pending` is ever cleared, so the reposition it
    -- was guarding belongs here too -- not just in runPending -- or whichever
    -- of ApplyAll's other callers (GROUP_ROSTER_UPDATE, a Slots.lua onChange,
    -- a Row.lua assignment) happens to be the one that clears a pending
    -- /ch reset or drag-stop discards it silently instead of performing it.
    repositionAnchor()
    Group.Layout()
    applyRaidDriver()

    -- Read once for every row: a walk of the whole spellbook.
    local ranks = ns.Spells.Ranks()
    for _, row in pairs(rows) do
        ns.Row.ApplySpells(row, ranks)
    end

    -- A button whose spell just changed is showing the sweep of the spell it
    -- used to hold, and nothing else will correct that until the next time
    -- some cooldown happens to start. Drawing them here means a spell
    -- assigned mid-cooldown looks right the instant it lands.
    Group.RefreshCooldowns()

    return true
end

local combatWatcher = CreateFrame("Frame")
combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
combatWatcher:SetScript("OnEvent", runPending)

ns.OnLogin(function()
    local _, class = UnitClass("player")
    ns.Slots.Seed(class)

    -- Up to 0.4.4 the switch was the other way round, "Hide the party's icons
    -- in a raid".
    if ns.db.bar.hideInRaid then
        ns.db.bar.showInRaid = false
    end
    ns.db.bar.hideInRaid = nil

    -- Build arms pending itself when combat holds it, so there is nothing
    -- left to queue here: a deferred build already guarantees the apply and
    -- the refresh it also needs will follow, once runPending gets to run.
    if Group.Build() then
        Group.ApplyAll()
        Group.RefreshAll()
    end

    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(RANGE_INTERVAL, Group.RefreshAll)
    end
end)

-- Layout settings live here rather than with the rest in Slots.lua because
-- this is the file that acts on them.
ns.RegisterSetting({
    store = "bar",
    key = "attached",
    type = "checkbox",
    name = "Sit beside the party frames",
    tooltip = "Hang the icons off Blizzard's own unit frames instead of putting them on a bar of their own. Falls back to the bar if your UI has no party frames -- raid-style party frames replace them, and so do most unit-frame addons.",
    onChange = function()
        if ns.Group then ns.Group.ApplyAll() end
    end,
})

ns.RegisterSetting({
    store = "bar",
    key = "attachX",
    type = "slider",
    name = "Distance from the frame",
    tooltip = "How far right of the unit frame the icons sit. Negative puts them on the left instead.",
    -- Wide enough to clear a party frame's buffs, and negative because the
    -- left of the frame is a perfectly good place to want them.
    min = -300,
    max = 300,
    step = 1,
    onChange = function()
        if ns.Group then ns.Group.ApplyAll() end
    end,
})

ns.RegisterSetting({
    store = "bar",
    key = "attachY",
    type = "slider",
    name = "Height against the frame",
    tooltip = "How far above the middle of the unit frame the icons sit. Negative puts them below it.",
    min = -100,
    max = 100,
    step = 1,
    onChange = function()
        if ns.Group then ns.Group.ApplyAll() end
    end,
})

--- Report what the attached layout actually found, per unit.
--
-- The layout depends entirely on frames this addon does not own and cannot
-- see from outside the game: whether PartyMemberFrame1 exists yet, whether
-- it has the health bar we prefer, and where a row ended up as a result.
-- None of that is visible on screen -- a row that found nothing looks
-- exactly like one that was never built.
local function frameLabel(frame)
    if not frame then
        return "NONE"
    end

    local name = frame.GetName and frame:GetName()
    return name or "unnamed"
end

ns.RegisterCommand("anchors", "Report which unit frames the icons found", function()
    ns.Print(string.format(
        "Attached: %s (setting %s, frames available %s)",
        tostring(ns.Row.Attached()),
        tostring(ns.db.bar.attached),
        tostring(ns.Anchors.Available())
    ))

    for _, unit in ipairs(Group.Units()) do
        local row = rows[unit]
        local point, relativeTo, _, x, y

        if row then
            point, relativeTo, _, x, y = row:GetPoint(1)
        end

        -- The path as well as the widget: which candidate name answered is
        -- the thing worth knowing when nothing does, since Blizzard has
        -- moved these frames between client versions.
        local _, path = ns.Anchors.Frame(unit)
        local _, anchorPath = ns.Anchors.For(unit)

        ns.Print(string.format(
            "%s: frame=%s anchor=%s exists=%s | row %s -> %s at %s,%s shown=%s",
            unit,
            path or "NONE",
            anchorPath or "NONE",
            tostring(UnitExists and UnitExists(unit)),
            tostring(point),
            frameLabel(relativeTo),
            tostring(x),
            tostring(y),
            row and tostring(row:IsShown()) or "no row"
        ))
    end
end)

--- Report what the buff timers can actually read, per unit.
--
-- The same shape of problem as /ch anchors, one layer down: an icon with no
-- number under it says nothing about why there is none. The aura path
-- flattens "nothing of ours is on them", "it is on them under another name"
-- and "the client will not let us read the expiry" into the same blank
-- label, and only the client can tell the three apart. This asks it, and
-- prints what it said.
ns.RegisterCommand("auras", "Report what the buff timers can read on each unit", function()
    for _, unit in ipairs(Group.Units()) do
        local row = rows[unit]

        for _, line in ipairs(ns.Spells.Report(unit, row and ns.Row.AssignedSpells(row))) do
            ns.Print(line)
        end

        -- Which way this row's numbers reach the screen, because the reads
        -- above answer for ClickHeal's own way only: in combat they all
        -- fail on 1.60.1 while the game's own numbers go on counting.
        if row then
            ns.Print(string.format("  timers: %s",
                (ns.AuraSlots and ns.AuraSlots.Drawn(row))
                    and "drawn by the game (aura container)"
                    or "drawn by ClickHeal"))
            for _, line in ipairs(ns.AuraSlots and ns.AuraSlots.Report(row) or {}) do
                ns.Print(line)
            end
        end
    end
end)

ns.RegisterSetting({
    store = "bar",
    key = "showSelf",
    type = "checkbox",
    name = "Show my own icons",
    tooltip = "Turn this off to keep the party's icons but drop your own -- useful if the row beside your own frame is one you never click.",
    onChange = function()
        if ns.Group then ns.Group.ApplyAll() end
    end,
})

ns.RegisterSetting({
    store = "bar",
    key = "showInRaid",
    type = "checkbox",
    column = "right",
    name = "Show my party in a raid",
    tooltip = "In a raid, your own raid group stands in a block of its own: portraits, names, health, mana and spell buttons. Hold Ctrl and drag it where you want it. A raid formed mid-fight gets the block when the fight ends. Off, a raid shows your own row only.",
    onChange = function()
        if ns.Group then ns.Group.ApplyAll() end
    end,
})
