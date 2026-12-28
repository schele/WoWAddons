local addonName, ns = ...

-- One unit's row: a name, a health bar, and the secure buttons that cast on
-- that unit. The buttons are the only part the client treats as special, and
-- the only thing we ever do to them is write attributes.

local Row = {}
ns.Row = Row

-- The unit frame a row on ClickHeal's own bar draws: Blizzard's party frame,
-- from its own art. Its size and every place in it are the ones Blizzard
-- gives them on Forever (PartyMemberFrameTemplate, and the Camelot
-- PartyMemberFrame.lua), so the pieces meet as they do there. A little bigger
-- than Blizzard's, to have room for both numbers on a bar.
local FRAME_WIDTH = 120
local FRAME_BOX = 53
local FRAME_SCALE = 1.1
local FRAME_ART = "UI-HUD-UnitFrame-Party-PortraitOn"
local PORTRAIT = { x = 7, y = -6, size = 37 }
local NAME = { x = 48, y = -7, width = 66, height = 12 }
local HEALTH = { x = 47, y = -20, width = 70, height = 10, maskX = 17, maskY = -17 }
local POWER = { x = 44, y = -31, width = 74, height = 7, maskX = 16, maskY = -26 }
-- "7240 / 7248" in the bars' font is wider than the bar at full size.
local AMOUNT_SCALE = 0.76

-- What Group leaves for each of these frames, top to top.
Row.FRAME_HEIGHT = 54
-- Blizzard's own action buttons are 36; this is smaller because five rows of
-- these stack beside five unit frames rather than sitting alone at the foot
-- of the screen. The bounds are what a spell icon still reads at, and what
-- fits beside a unit frame without swamping it.
Row.DEFAULT_BUTTON_SIZE = 24
Row.MIN_BUTTON_SIZE = 12
Row.MAX_BUTTON_SIZE = 48

--- The icon size in force, as a whole number inside the bounds.
--
-- Clamped here rather than trusted from the database: the slider cannot
-- produce a bad value, but a saved variable edited by hand can, and a row
-- sized from a negative number is a frame the client complains about.
local function buttonSize()
    local size = math.floor(
        tonumber(ns.db and ns.db.bar and ns.db.bar.iconSize)
            or Row.DEFAULT_BUTTON_SIZE
    )

    if size < Row.MIN_BUTTON_SIZE then
        return Row.MIN_BUTTON_SIZE
    elseif size > Row.MAX_BUTTON_SIZE then
        return Row.MAX_BUTTON_SIZE
    end

    return size
end

-- Read by AuraSlots, which spaces the numbers over and under each icon by
-- it. From the setting, never from a button: with the game's aura
-- containers hanging off a button, 1.60.1 answers its GetHeight with a
-- secret number, and sums on that raise.
Row.ButtonSize = buttonSize

-- The numbers counting a cooldown down on an icon. The game's own are made
-- for an action button, and on these icons ran over the ones beside them.
-- One font for every button, as high as this share of the icon.
local COOLDOWN_FONT = "ClickHealCooldownFont"
local COOLDOWN_FONT_SHARE = 0.45
local cooldownFont

--- Fit the cooldown numbers to the icon size in force. Guarded: a client
-- that refuses keeps its own numbers.
local function sizeCooldownFont()
    ns.Guarded(function()
        cooldownFont = cooldownFont or CreateFont(COOLDOWN_FONT)
        local file = GameFontHighlightSmall:GetFont()
        cooldownFont:SetFont(file, math.floor(buttonSize() * COOLDOWN_FONT_SHARE + 0.5), "OUTLINE")
    end)
end

local BUTTON_GAP = 4
local PADDING = 4

-- The box the number under an icon is written in: room for "38 m" in the
-- small font, and for the font's own height.
local TIMER_WIDTH = 40
local TIMER_HEIGHT = 14

-- How far that box sits from the icon: under it, and over it for a second
-- copy of the same buff.
local TIMER_GAP = 3

-- Read by AuraSlots, which lays the game's numbers out in the same boxes.
Row.TIMER_WIDTH = TIMER_WIDTH
Row.TIMER_HEIGHT = TIMER_HEIGHT
Row.TIMER_GAP = TIMER_GAP

-- The gold frame a button shows under the cursor: how thick, whatever the
-- icon size, and its four edges as the pair of corners each runs between.
-- `across` marks the top and bottom, which are sized by height.
local HOVER_BORDER = 2
local HOVER_SIDES = {
    { "TOPLEFT", "TOPRIGHT", across = true },
    { "BOTTOMLEFT", "BOTTOMRIGHT", across = true },
    { "TOPLEFT", "BOTTOMLEFT" },
    { "TOPRIGHT", "BOTTOMRIGHT" },
}

-- Read by AuraSlots, whose blinking dispel frame sits on the same edges.
Row.HOVER_BORDER = HOVER_BORDER
Row.HOVER_SIDES = HOVER_SIDES

-- Exported because the row's width, the gap a hidden button gives back and
-- Group's own arithmetic all have to agree on it, and because a test that
-- restates it as a literal stops agreeing the moment it changes.
Row.BUTTON_GAP = BUTTON_GAP

-- Where the button strip begins: past the unit frame and a gap. Create and
-- WIDTH both anchor on this so they cannot drift
-- apart the way they did when WIDTH counted its own, separate offset.
local BUTTONS_START = math.ceil(FRAME_WIDTH * FRAME_SCALE) + PADDING * 2



--- Whether rows hang off Blizzard's own unit frames rather than off a bar of
-- ours.
--
-- Both halves have to hold: the player asked for it, and this UI actually
-- has the frames to hang from. Asking for the attached layout cannot conjure
-- frames that raid-style party frames or a unit-frame addon have taken away,
-- so the answer is no whenever they are gone, and everything downstream --
-- widths, button offsets, Group's layout -- follows from this one question.
--
-- With a unit, the answer for that unit's row alone: in a raid the party's
-- rows can stand in a block of their own while yours stays on your frame.
function Row.Attached(unit)
    if not (ns.db and ns.db.bar and ns.db.bar.attached) then
        return false
    end
    if unit and unit ~= "player" and Row.RaidBlock() then
        return false
    end
    return ns.Anchors.Available()
end

--- Whether the party's rows are to stand on ClickHeal's own bar right now,
-- names and health included, because the player asked to see them in a raid
-- and is in one. The game's party frames, which would show both, are for a
-- party.
function Row.RaidBlock()
    if not (ns.db and ns.db.bar and ns.db.bar.showInRaid and IsInRaid) then
        return false
    end
    return ns.Guarded(function() return not not IsInRaid() end, false)
end

--- Whether this unit's row is switched off, buttons and all.
--
-- Only the player's, and only by choice. A healer watching the party rather
-- than themselves has a row beside their own frame they never click, sitting
-- where their eyes go first.
--
-- The row is kept and emptied rather than never built: rows can only be
-- created out of combat, so a row that does not exist is one the setting
-- could not bring back mid-fight.
function Row.Suppressed(unit)
    if unit ~= "player" then
        return false
    end

    return (ns.db and ns.db.bar and ns.db.bar.showSelf) == false
end

-- Where the button strip begins inside a row. Attached, Blizzard's frame is
-- already showing the name and health, so ours are hidden and there is
-- nothing for the buttons to start after.
local function buttonsStart(unit)
    return Row.Attached(unit) and 0 or BUTTONS_START
end

--- How wide a row must be to carry `count` buttons: everything up to the
-- button strip, then the strip. It reaches the last button's right edge and
-- no further -- there is no gap after the final button, only between two.
local function widthFor(count, unit)
    local start = buttonsStart(unit)
    if count < 1 then
        -- Never zero: a row with no buttons is hidden anyway, and a frame
        -- sized zero is a thing the client has opinions about.
        return math.max(start, 1)
    end
    return start + count * (buttonSize() + BUTTON_GAP) - BUTTON_GAP
end

--- Recompute the exported HEIGHT and WIDTH from the icon size now in force.
--
-- These stay values rather than becoming functions because Group reads them
-- from half a dozen places, including before a row has been through
-- ApplySpells. This is what keeps them true once the size setting moves;
-- Group calls it before it lays anything out.
function Row.SyncSize()
    Row.HEIGHT = buttonSize() + 2
    Row.WIDTH = widthFor(ns.Slots.MAX)
end

-- Once now, so HEIGHT and WIDTH exist before anything reads them. WIDTH is
-- the widest a row can be at the current icon size; what one actually
-- measures is Row.CurrentWidth below, and it is usually narrower.
Row.SyncSize()

-- How far a row fades when clicking it would achieve nothing.
local DIM = 0.35

-- How far an icon darkens when its own spell cannot reach this row's unit.
local RANGE_DIM = 0.4

-- How far an icon darkens, on top of going grey, when the player cannot pay
-- for its spell. The same depth as range: both say "not now", and the grey is
-- what tells this one apart from it. Read by AuraSlots, which greys a copy
-- of an icon by as much while a stronger rank of its buff is on someone.
local NO_MANA_DIM = 0.4
Row.NO_MANA_DIM = NO_MANA_DIM

-- How far an icon darkens when its spell needs a buff on the target that is
-- not there: Swiftmend with no Rejuvenation or Regrowth to consume. Range's
-- depth, and plain dark like range, because it says the same "not on them,
-- not now". Read by AuraSlots, whose copy of the icon is added onto one
-- darkened by exactly this much and must add up to the plain icon.
local NEEDS_DIM = RANGE_DIM
Row.NEEDS_DIM = NEEDS_DIM

-- The standard action-bar crop: default spell icons carry their own border
-- baked in, and without trimming it every button looks wrong next to this
-- one's. Read by AuraSlots too, whose copy of an icon must line up with it.
local ICON_CROP = { 0.07, 0.93, 0.07, 0.93 }
Row.ICON_CROP = ICON_CROP

-- How far a timer greys when the buff under it is somebody else's cast. Far
-- enough to read as the quieter of two numbers side by side, not so far that
-- it stops being legible against a spell icon.
local OTHERS_DIM = 0.55
Row.OTHERS_DIM = OTHERS_DIM

-- The number over an icon, for a second copy of a buff, is green -- the
-- game's own green, GREEN_FONT_COLOR -- so it reads apart from the white
-- one under the icon a few pixels away.
local OVER_COLOUR = { 0.1, 1, 0.1 }

--- The colour of a number: white under the icon, green over it, and either
-- one dimmed by OTHERS_DIM when somebody else cast that copy.
function Row.TimerColour(over, theirs)
    local r, g, b = 1, 1, 1
    if over then
        r, g, b = OVER_COLOUR[1], OVER_COLOUR[2], OVER_COLOUR[3]
    end

    if theirs then
        return r * OTHERS_DIM, g * OTHERS_DIM, b * OTHERS_DIM
    end
    return r, g, b
end

-- Blizzard's own stand-in for a spell it will not draw. Reached only when
-- the player knows the spell but the icon lookup came back empty, so that a
-- client with no texture API costs the picture rather than the button.
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

--- Whether a slot's spell earns a button. A slot past the configured count
-- has no spell as far as its caller is concerned, so one test covers both
-- reasons a button might not appear.
local function hasButton(spell)
    return spell ~= nil and ns.Spells.IsKnown(spell)
end

--- How many buttons a row shows: the configured slots, less any holding a
-- spell this player has not learned yet. ApplySpells counts the same thing
-- as it goes; this answers it for callers that need the number before a row
-- has been through it -- Group, sizing the frame the rows sit on.
function Row.VisibleCount()
    local shown = 0
    for index = 1, ns.Slots.Count() do
        if hasButton(ns.Slots.Spell(index)) then
            shown = shown + 1
        end
    end
    return shown
end

--- How wide `unit`'s row measures as things currently stand.
function Row.CurrentWidth(unit)
    return widthFor(Row.VisibleCount(), unit)
end

--- Store a spell in a slot and apply it -- the body shared by a drag-and-drop
-- and a click-to-place assignment (see Row.Create), so the two paths cannot
-- drift apart.
local function assignSpellToSlot(slot, name)
    local _, message = ns.Slots.Set(slot, name)
    ClearCursor()

    if ns.Group then
        ns.Group.ApplyAll()
    end

    -- The settings panel's own box for this slot still shows whatever was
    -- there before this assignment; left alone, it stores that stale text
    -- back over the drop or click the next time it loses focus. The `spells`
    -- setting in Slots.lua applies the mirror image of this on its own
    -- change, for the same reason.
    if ns.SettingsPanel then
        ns.SettingsPanel.Refresh()
    end

    if message then
        ns.Print(message)
    end
end

--- Take what is on the cursor, if it is a spell, into `slot` -- shared by a
-- drop on a button and a drop or click on the cover over one that cannot be
-- cast, so what they do with the cursor stays the same. Returns whether it
-- was a spell: anything else is left exactly where it was.
local function receiveCursorSpell(slot)
    local name = ns.Spells.CursorSpell()
    if not name then
        return false
    end

    assignSpellToSlot(slot, name)
    return true
end

--- The game's own tooltip for the spell a button casts: rank, mana cost,
-- range, cast time and what it does, as the spellbook shows it.
--
-- For the rank the button casts, not the top one. A row for a low-level party
-- member casts a lower rank by its ID, and its cost is what the player is
-- about to pay -- and what decides whether the button is dimmed.
--
-- Hung off the button, never off the cover that sometimes sits over it: both
-- fill the same space, and one owner means the cursor crossing from one to the
-- other is not a different tooltip.
--
-- Nothing here is secure, so it comes up in combat as well. Guarded all the
-- way through: a tooltip is a nicety, and a raise out of a mouseover script
-- is an error on the screen of someone mid-fight.
--
-- Placed where the game places its own buttons' tooltips -- the corner of the
-- screen -- and not beside the icon. Beside it, the tooltip lay over the rest
-- of the row, and with it the next buttons a healer was about to click.

-- Where that corner is, for a client with no default anchor to ask: the
-- game's own margins, which its container frames are laid out against.
local FALLBACK_OFFSET_X = 13
local FALLBACK_OFFSET_Y = 70

--- Hang the tooltip off `button` and put it in the default place.
--
-- Asked of the game rather than worked out, so it follows whatever the player
-- or another addon has done to where tooltips go. Its call is guarded, since a
-- tooltip is a nicety; failing that the corner is worked out here.
local function anchorSpellTooltip(button)
    if GameTooltip_SetDefaultAnchor
        and pcall(GameTooltip_SetDefaultAnchor, GameTooltip, button) then
        return
    end

    GameTooltip:SetOwner(button, "ANCHOR_NONE")
    GameTooltip:SetPoint(
        "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT",
        -((CONTAINER_OFFSET_X or 0) + FALLBACK_OFFSET_X),
        CONTAINER_OFFSET_Y or FALLBACK_OFFSET_Y
    )
end

--- Whether the player has switched the spell tooltips off. Only an explicit
-- false counts, as with Row.Suppressed: nothing stored is a setting never
-- asked, not one answered no.
local function tooltipsOff()
    return (ns.db and ns.db.bar and ns.db.bar.showTooltips) == false
end

local function showSpellTooltip(button)
    local spell = button.spellName
    if not (GameTooltip and spell) or tooltipsOff() then
        return
    end

    ns.Guarded(function()
        anchorSpellTooltip(button)

        -- By ID where the button has one: the ID it casts if it casts a lower
        -- rank, else the highest rank known, which is what a cast by name
        -- casts. The text is what a client with no ID, or one that will not
        -- show a spell by it, still gets.
        local cast = button:GetAttribute("spell")
        local id = type(cast) == "number" and cast or ns.Spells.SpellID(spell)
        local shown = id and GameTooltip.SetSpellByID
            and pcall(GameTooltip.SetSpellByID, GameTooltip, id)
        if not shown then
            GameTooltip:SetText(spell)
        end

        GameTooltip:Show()
    end)
end

--- Take the tooltip down, if it is still this button's and the cursor has
-- really left.
--
-- Not while the cursor is still over the button: the cover over it fills the
-- same space, and moving from one to the other leaves one frame and enters
-- the other without leaving the spot. Not when the tooltip has become
-- somebody else's either, which is theirs to hide.
local function hideSpellTooltip(button)
    if not GameTooltip then
        return
    end

    local keep = ns.Guarded(function()
        return GameTooltip:IsOwned(button) == false or button:IsMouseOver()
    end, false)

    if not keep then
        GameTooltip:Hide()
    end
end

-- Diagnostic scaffolding, off unless `/ch debug` turns it on.
--
-- A secure button that will not cast gives nothing away from outside the
-- game: the client's handler reads the attributes, then either acts or
-- silently declines, and logs neither. These hooks bracket that moment so a
-- single click says where it stopped.
--
--   OnMouseDown fires whenever the frame receives the mouse at all.
--   PreClick fires only once the click matches RegisterForClicks and OnClick
--   runs -- the same instant the secure handler reads `type`.
--
-- So neither line printing means the mouse never reached the button; the
-- first without the second means the click arrived but was not a registered
-- click type; both printing, with the attributes reading correctly, means
-- the handler itself declined.
local debugging = false

local function debugClick(button, stage, detail)
    if not debugging then
        return
    end

    ns.Print(string.format(
        "%s slot %s (%s) type=%s spell=%s unit=%s",
        stage,
        tostring(button.slot),
        tostring(detail),
        tostring(button:GetAttribute("type")),
        tostring(button:GetAttribute("spell")),
        tostring(button:GetAttribute("unit"))
    ))
end

ns.RegisterCommand("debug", "Trace what happens when a button is clicked", function()
    debugging = not debugging
    ns.Print(debugging and "Click tracing on. Click a spell button."
        or "Click tracing off.")
end)

-- Enum.PowerType.Mana, named in case the enum is missing.
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0

-- What a power bar can show, by the game's own token: the number to ask for
-- it by, its name in Blizzard's art, and a colour for a client without that.
local POWERS = {
    MANA = { kind = MANA, art = "Mana", colour = { 0.2, 0.4, 1 } },
    RAGE = { kind = 1, art = "Rage", colour = { 0.8, 0.1, 0.1 } },
    ENERGY = { kind = 3, art = "Energy", colour = { 0.9, 0.8, 0.1 } },
}

-- Asked only when the client will not say what someone uses.
local CLASS_POWERS = { WARRIOR = POWERS.RAGE, ROGUE = POWERS.ENERGY }

--- Whether the client has an atlas by this name: a missing one draws nothing.
local function hasAtlas(name)
    return ns.Guarded(function()
        return C_Texture.GetAtlasInfo(name) ~= nil
    end, false)
end

--- Fill `bar` with Blizzard's art, or with a plain texture in `colour`.
local function paintBar(bar, atlas, colour)
    if hasAtlas(atlas) then
        bar:SetStatusBarTexture(atlas)
        bar:SetStatusBarColor(1, 1, 1)
    else
        -- A StatusBar with no texture draws nothing at all. This is
        -- Blizzard's own default one.
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetStatusBarColor(colour[1], colour[2], colour[3])
    end
end

--- A frame `above` levels over `parent`. Guarded: a client that will not
-- give the level leaves the one it chose.
local function layer(kind, parent, above)
    local frame = CreateFrame(kind, nil, parent)
    ns.Guarded(function()
        frame:SetFrameLevel(parent:GetFrameLevel() + above)
    end)
    return frame
end

--- A bar at `place` in the unit frame, with its number on `top`.
local function createBar(unitFrame, top, place, above)
    local bar = layer("StatusBar", unitFrame, above)
    bar:SetPoint("TOPLEFT", unitFrame, "TOPLEFT", place.x, place.y)
    bar:SetSize(place.width, place.height)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)

    -- The font of the numbers on the game's own unit frames.
    bar.text = top:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    bar.text:SetPoint("CENTER", bar, "CENTER")
    ns.Guarded(function()
        bar.text:SetTextScale(AMOUNT_SCALE)
    end)
    return bar
end

--- Round `texture` off with a mask from Blizzard's art. Left square where
-- the client has no such art or refuses.
local function maskWith(owner, texture, atlas, place)
    if not hasAtlas(atlas) then
        return
    end
    ns.Guarded(function()
        local mask = owner:CreateMaskTexture()
        mask:SetAtlas(atlas, true)
        place(mask)
        texture:AddMaskTexture(mask)
    end)
end

--- Draw Blizzard's party frame on `row`: a round portrait, the name over a
-- green health bar, and a power bar under it.
--
-- In Blizzard's own order, from the back: the portrait, the frame's art over
-- its edge, both bars over the art, cut to its shape, and the words on top.
-- The art is dark where the bars go: over the health bar it dimmed the green.
local function createUnitFrame(row)
    local unitFrame = CreateFrame("Frame", nil, row)
    unitFrame:SetSize(FRAME_WIDTH, FRAME_BOX)
    unitFrame:SetScale(FRAME_SCALE)
    unitFrame:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.unitFrame = unitFrame

    local top = layer("Frame", unitFrame, 4)
    top:SetAllPoints(unitFrame)

    row.portrait = unitFrame:CreateTexture(nil, "BACKGROUND")
    row.portrait:SetPoint("TOPLEFT", PORTRAIT.x, PORTRAIT.y)
    row.portrait:SetSize(PORTRAIT.size, PORTRAIT.size)
    maskWith(unitFrame, row.portrait, "CircleMask", function(mask)
        mask:SetAllPoints(row.portrait)
    end)

    row.health = createBar(unitFrame, top, HEALTH, 3)
    paintBar(row.health, FRAME_ART .. "-Bar-Health", { 0.1, 0.7, 0.1 })
    maskWith(row.health, row.health:GetStatusBarTexture(), FRAME_ART .. "-Bar-Health-Mask", function(mask)
        mask:SetPoint("TOPLEFT", unitFrame, "TOPLEFT", HEALTH.maskX, HEALTH.maskY)
    end)

    local art = layer("Frame", unitFrame, 2)
    art:SetAllPoints(unitFrame)
    row.art = art:CreateTexture(nil, "ARTWORK")
    row.art:SetPoint("TOPLEFT", 1, -2)
    if hasAtlas(FRAME_ART) then
        row.art:SetAtlas(FRAME_ART, true)
    end

    row.power = createBar(unitFrame, top, POWER, 3)
    paintBar(row.power, FRAME_ART .. "-Bar-Mana", POWERS.MANA.colour)
    row.power.shows = POWERS.MANA
    maskWith(row.power, row.power:GetStatusBarTexture(), FRAME_ART .. "-Bar-Mana-Mask", function(mask)
        mask:SetPoint("TOPLEFT", unitFrame, "TOPLEFT", POWER.maskX, POWER.maskY)
    end)

    row.name = top:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("TOPLEFT", NAME.x, NAME.y)
    row.name:SetSize(NAME.width, NAME.height)
    row.name:SetJustifyH("LEFT")

    -- A click anywhere on the frame targets the person, as on the game's own.
    -- Secure, so it works in combat, and a child of the unit frame, so it is
    -- hidden with it beside Blizzard's frames. Group takes the mouse off it
    -- while Ctrl is held, for the drag that moves the bar. The release only:
    -- this template acts on every edge it is registered for.
    local click = CreateFrame("Button", "ClickHealTarget" .. row.unit, unitFrame, "SecureUnitButtonTemplate")
    click:SetAllPoints(unitFrame)
    click:RegisterForClicks("LeftButtonUp")
    click:SetAttribute("unit", row.unit)
    click:SetAttribute("*type1", "target")
    click:EnableMouse(true)
    row.targetButton = click
end

--- Draw the face of whoever stands in the row now. On its own, not in
-- Refresh: a portrait is redrawn whole, and Refresh runs five times a second.
function Row.RefreshPortrait(row)
    if SetPortraitTexture and Row.Exists(row.unit) then
        ns.Guarded(function()
            SetPortraitTexture(row.portrait, row.unit)
        end)
    end
end

--- Write "current / maximum" on a bar. Handed straight to the widget, which
-- takes numbers the client keeps secret; one that refuses leaves it blank.
local function writeAmount(bar, current, maximum)
    if not pcall(bar.text.SetFormattedText, bar.text, "%d / %d", current, maximum) then
        bar.text:SetText("")
    end
end

--- What `unit`'s power bar shows: mana for anyone who has any, a druid in
-- Bear Form too, since that is what a healer wants to know; and what they
-- use instead for a warrior or a rogue.
local function powerOf(unit)
    local _, class = UnitClass(unit)
    local byClass = CLASS_POWERS[class] or POWERS.MANA

    local hasMana = ns.Guarded(function()
        return UnitPowerMax(unit, MANA) > 0
    end, byClass == POWERS.MANA)
    if hasMana then
        return POWERS.MANA
    end

    return ns.Guarded(function()
        local _, token = UnitPowerType(unit)
        return token ~= "MANA" and POWERS[token] or byClass
    end, byClass)
end

--- Fill the power bar.
local function refreshPower(row)
    local unit, bar = row.unit, row.power
    local power = powerOf(unit)
    if bar.shows ~= power then
        bar.shows = power
        paintBar(bar, FRAME_ART .. "-Bar-" .. power.art, power.colour)
    end

    -- Whatever the client refuses, an empty bar beats a refresh that stops.
    bar.text:SetText("")
    ns.Guarded(function()
        local current, maximum = UnitPower(unit, power.kind), UnitPowerMax(unit, power.kind)
        bar:SetMinMaxValues(0, maximum)
        bar:SetValue(current)
        writeAmount(bar, current, maximum)
    end)
end

--- Build one unit's row. Called once per unit, at login, out of combat.
function Row.Create(unit, parent)
    -- Before the buttons, which take the font by name.
    sizeCooldownFont()

    local row = CreateFrame("Frame", "ClickHealRow" .. unit, parent)
    row:SetSize(Row.CurrentWidth(unit), Row.HEIGHT)
    row.unit = unit

    -- Blizzard decides whether this row is on screen, via RegisterUnitWatch,
    -- and it reads the unit from here. Group makes that call.
    row:SetAttribute("unit", unit)

    createUnitFrame(row)

    row.buttons = {}

    for index = 1, ns.Slots.MAX do
        local button = CreateFrame(
            "Button",
            -- The separator matters once slot counts grow past single digits:
            -- without it, unit "raid1" slot 11 and unit "raid11" slot 1 both
            -- name themselves ClickHealButtonraid111, clobbering a _G entry.
            string.format("ClickHealButton%s_%d", unit, index),
            row,
            "SecureActionButtonTemplate"
        )
        button:SetSize(buttonSize(), buttonSize())
        button:SetPoint(
            "LEFT",
            buttonsStart(unit) + (index - 1) * (buttonSize() + BUTTON_GAP),
            0
        )
        -- Both edges, and the press is the one that matters. Registered for
        -- "AnyUp" alone these buttons silently refused to cast: tracing a
        -- click in game showed OnMouseDown, OnMouseUp, PreClick and PostClick
        -- all firing, with type=spell spell=Rejuvenation unit=player read
        -- correctly at click time -- and always down=false. The client
        -- performs a secure action on the press, so a button that only asks
        -- for the release never gives it a pass it will act on. The release
        -- stays registered because a client configured the other way acts on
        -- that one instead, and the spare pass costs nothing: it finds an
        -- empty cursor and falls straight through.
        button:RegisterForClicks("AnyUp", "AnyDown")

        -- Fires on any mouse press the frame receives, whether or not that
        -- press is a click type this button is registered for -- which is
        -- exactly what separates "the mouse never got here" from "the click
        -- got here and was not one we asked for". See debugClick above.
        button:SetScript("OnMouseDown", function(self, mouseButton)
            debugClick(self, "OnMouseDown", mouseButton)
        end)

        button:SetScript("OnMouseUp", function(self, mouseButton)
            debugClick(self, "OnMouseUp", mouseButton)
        end)

        -- The two attributes that are written once and never again. Blizzard
        -- will not let us re-point a secure button in combat, so we never try:
        -- a button can only ever cast on the row it sits in.
        button:SetAttribute("type", "spell")
        button:SetAttribute("unit", unit)

        -- Which slot a drop onto this button should land in.
        button.slot = index

        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints(button)
        button.icon:SetTexCoord(ICON_CROP[1], ICON_CROP[2], ICON_CROP[3], ICON_CROP[4])
        button.icon:Hide()

        -- A gold frame while the cursor is on the button. The action bar's
        -- own glow was the first try, and over a bright icon it was too faint
        -- to tell whether the cursor was on anything at all. The client shows
        -- the HIGHLIGHT layer on mouseover by itself, so there is no OnEnter
        -- or OnLeave to write, and nothing to undo when the cursor leaves.
        -- The edges sit on the icon's own edge, clear of the next button.
        button.hoverBorder = {}
        for _, side in ipairs(HOVER_SIDES) do
            local edge = button:CreateTexture(nil, "HIGHLIGHT")
            edge:SetColorTexture(1, 0.82, 0, 1) -- the game's gold
            edge:SetPoint(side[1], button, side[1])
            edge:SetPoint(side[2], button, side[2])
            if side.across then
                edge:SetHeight(HOVER_BORDER)
            else
                edge:SetWidth(HOVER_BORDER)
            end
            button.hoverBorder[#button.hoverBorder + 1] = edge
        end

        -- Just below the icon rather than across it: at 22 pixels there is
        -- no room to lay a number over the art and still read either.
        button.timer = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        button.timer:SetPoint("TOP", button, "BOTTOM", 0, -TIMER_GAP)
        -- A box of its own. Left to size itself from the one point above,
        -- it stayed 1 by 1 pixel on 1.60.1 -- GetStringWidth 16.7 for "8m",
        -- GetWidth 1 -- and the number was clipped to nothing. Wider than
        -- the gap to the next icon is fine: the text is centred and short,
        -- so neighbouring boxes overlap where there is nothing to draw.
        button.timer:SetSize(TIMER_WIDTH, TIMER_HEIGHT)

        -- The same box over the icon, for a second copy of the buff: two
        -- druids' Rejuvenations, or two of your own. Empty otherwise.
        button.timerAbove = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        button.timerAbove:SetPoint("BOTTOM", button, "TOP", 0, TIMER_GAP)
        button.timerAbove:SetSize(TIMER_WIDTH, TIMER_HEIGHT)

        -- Blizzard's own cooldown widget, so the sweep is the one the action
        -- bars draw and the client animates it for us; all we ever hand it is
        -- a start and a duration.
        --
        -- Through pcall because a template is not something this client
        -- family can be trusted to have -- it has already dropped
        -- GetSpellInfo and GetSpellBookItemName out from under the addon --
        -- and an unknown template raises rather than returning nil. The sweep
        -- is decoration; casting is the point, so losing the template costs
        -- the sweep and nothing else.
        local created, cooldown = pcall(
            CreateFrame, "Cooldown", nil, button, "CooldownFrameTemplate"
        )
        if created and cooldown then
            cooldown:SetAllPoints(button)
            -- Two over the button rather than the one a child gets: the
            -- level between is where AuraSlots lays its copy of a Swiftmend
            -- icon, which the sweep has to darken like the icon under it.
            -- Guarded, as the cover's level below is.
            ns.Guarded(function()
                cooldown:SetFrameLevel(button:GetFrameLevel() + 2)
            end)
            ns.Guarded(function()
                cooldown:SetCountdownFont(COOLDOWN_FONT)
            end)
            button.cooldown = cooldown
        end


        -- RegisterForDrag is for STARTING a drag; this button's left-click
        -- already casts a spell, and registering it for drag risks a drag
        -- swallowing that click. OnReceiveDrag alone, which fires whenever
        -- something lands here regardless of who can start a drag, is all a
        -- real drag needs.
        --
        -- Anything that is not a spell -- an item, a macro, whatever else can
        -- ride a cursor -- is left exactly where it was.
        button:SetScript("OnReceiveDrag", function(self)
            receiveCursorSpell(self.slot)
        end)

        button:SetScript("OnEnter", showSpellTooltip)
        button:SetScript("OnLeave", hideSpellTooltip)

        -- A frame of ours laid over the button while the player cannot pay
        -- for its spell, so a click lands on it and goes nowhere.
        --
        -- The button is secure: in combat it cannot be hidden, disabled or
        -- re-pointed, and combat is exactly when the mana runs out. This
        -- frame is not secure, so it can be raised and lowered at any time.
        -- Being topmost and taking the mouse is the whole of how it stops
        -- the click; the button underneath never hears of it.
        --
        -- Taking the mouse also takes the gold hover frame, which is right:
        -- a button that lights up under the cursor says it will do something.
        --
        -- What it must not take is a spell being placed. Dropping one on a
        -- button, or clicking one up and then the button, is how a slot is
        -- reassigned, and a button out of mana is no less a slot. There is
        -- no cast to hold back here, as there is on the button, so a click
        -- places it as readily as a drop.
        local blocker = CreateFrame("Frame", nil, button)
        blocker:SetAllPoints(button)
        -- Above the sweep and anything else drawn on the button. Guarded
        -- because this runs at login, where a raise would cost every row:
        -- a client that will not give the level leaves the one it chose.
        ns.Guarded(function()
            blocker:SetFrameLevel(button:GetFrameLevel() + 5)
        end)
        blocker:EnableMouse(true)
        blocker:SetScript("OnReceiveDrag", function()
            receiveCursorSpell(button.slot)
        end)
        blocker:SetScript("OnMouseUp", function()
            receiveCursorSpell(button.slot)
        end)
        -- The cover takes the mouse, so the button never hears the cursor
        -- arrive: the tooltip is the cover's to raise, for the button's spell.
        blocker:SetScript("OnEnter", function()
            showSpellTooltip(button)
        end)
        blocker:SetScript("OnLeave", function()
            hideSpellTooltip(button)
        end)
        blocker:Hide()
        button.blocker = blocker

        -- Most players assign a spell by clicking it in the spellbook, then
        -- clicking the button -- an ordinary click, which the secure handler
        -- below would otherwise read as "cast this button's spell" and fire
        -- it on whoever this row is for. PreClick/PostClick wrap around
        -- every click regardless of what handles it, which is the documented
        -- way to suppress one click's cast without touching how any other
        -- click on this button is handled.
        --
        -- Not set past the click that fills it: PostClick clears it
        -- unconditionally once used, so a later ordinary click never finds a
        -- stash left over from this one.
        button.pendingAssign = nil

        button:SetScript("PreClick", function(self, mouseButton, down)
            debugClick(self, "PreClick", string.format("%s down=%s",
                tostring(mouseButton), tostring(down)))

            if InCombatLockdown and InCombatLockdown() then
                -- SetAttribute is refused outright in combat, even to nil
                -- `type` out for a single click, so a click mid-fight is left
                -- to cast normally, exactly as if nothing were picked up.
                return
            end

            local name = ns.Spells.CursorSpell()
            if not name then
                return
            end

            -- Suppress the cast this click would otherwise trigger: the
            -- secure handler reads `type` at click time, so nil-ing it here
            -- is what stops this click casting while it is placing a spell
            -- instead.
            self.pendingAssign = name
            self:SetAttribute("type", nil)
        end)

        button:SetScript("PostClick", function(self, mouseButton, down)
            debugClick(self, "PostClick", string.format("%s down=%s",
                tostring(mouseButton), tostring(down)))

            if InCombatLockdown and InCombatLockdown() then
                -- Belt-and-braces: PreClick already refuses to stash
                -- anything while in combat, so this should be unreachable
                -- from any path the addon itself takes. Clearing the stash
                -- here regardless (not just returning) is what stops this
                -- guard from stranding the exact bug it exists to prevent;
                -- neither the attribute restore nor the assignment below may
                -- run either way, since both are secure writes the client
                -- refuses outright in combat.
                self.pendingAssign = nil
                return
            end

            if not self.pendingAssign then
                return
            end

            local name = self.pendingAssign
            -- Cleared before the call below, not after: assignSpellToSlot
            -- has five call sites (Slots.Set, ClearCursor, Group.ApplyAll,
            -- SettingsPanel.Refresh, Print), four of them reaching real
            -- client widgets. If any of them throws, the stash must not
            -- survive to be found -- and acted on -- by a later, unrelated
            -- click, possibly one that lands mid-fight.
            self.pendingAssign = nil
            self:SetAttribute("type", "spell")
            assignSpellToSlot(self.slot, name)
        end)

        button:Hide()
        row.buttons[index] = button
    end

    -- The game draws this row's timers where it can, which is what keeps
    -- them counting in combat: see AuraSlots.lua. Where it cannot, the row
    -- keeps button.timer, written by RefreshAuras.
    if ns.AuraSlots then
        ns.AuraSlots.Attach(row)
    end

    return row
end

--- The row's person's level, or nil where the client does not say.
local function unitLevel(unit)
    return ns.Guarded(function()
        local level = UnitLevel(unit)
        return type(level) == "number" and level + 0 or nil
    end, nil)
end

--- Write the spell attributes and show only the slots in use.
-- Every call here is blocked once the player is in combat, so the caller is
-- responsible for not being in any. Group.ApplyAll is that caller.
--
-- `ranks` is Spells.Ranks(), asked once by a caller applying every row; a
-- row on its own asks for itself.
function Row.ApplySpells(row, ranks)
    local count = ns.Slots.Count()
    local shown = 0
    local size = buttonSize()
    sizeCooldownFont()
    ranks = ranks or ns.Spells.Ranks()
    local level = unitLevel(row.unit)

    if ns.AuraSlots then
        ns.AuraSlots.LearnRanks(ranks)
    end

    -- Resized here, not only at creation, because the icon size is a setting
    -- and the rows outlive a change to it -- they can only be built out of
    -- combat, so rebuilding them is not an option the setting has. Safe for
    -- the same reason every other write in this function is: ApplySpells
    -- runs out of combat only, and resizing a secure button is refused in it.
    row:SetHeight(Row.HEIGHT)

    -- Attached, Blizzard's frame is already showing this unit's name and
    -- health, so drawing ours would put a second copy of each right beside
    -- the first. Done here rather than at creation so the layout can change
    -- without rebuilding the rows -- which would be impossible in combat.
    if Row.Attached(row.unit) then
        row.unitFrame:Hide()
    else
        row.unitFrame:Show()
        Row.RefreshPortrait(row)
    end

    for index = 1, ns.Slots.MAX do
        local button = row.buttons[index]
        local spell = index <= count and ns.Slots.Spell(index) or nil

        -- Reasserted on every call, not assumed to still hold from
        -- creation: PreClick's click-suppression trick (above) nils this
        -- out for the span of one click, and if PostClick were ever to
        -- leave it that way -- a stranded stash from a bug, present or
        -- future -- this is what recovers it, since some ApplyAll follows
        -- shortly after anything that could go wrong. Safe here because
        -- ApplySpells, like every secure write in this file, only ever runs
        -- out of combat.
        button:SetAttribute("type", "spell")

        -- Whether the player knows the spell, never whether an icon turned
        -- up. The two nearly always agree -- both are name lookups against
        -- the spellbook -- but they fail differently: Spells.IsKnown reports
        -- a spell it cannot check at all as known, while Spells.Texture
        -- reports one it cannot check as having no icon. Deciding on the
        -- icon would empty the whole bar on a client with no texture API,
        -- which is the one outcome that leaves a healer nothing to click.
        if hasButton(spell) and not Row.Suppressed(row.unit)
            and ns.Spells.CastableOn(spell, row.unit) then
            -- The rank this person can take. The game refuses a rank
            -- learned more than ten levels above them, and casting by name
            -- casts the top one: Mark of the Wild failed on every low-level
            -- party member. So a row for someone too low for the top rank
            -- casts a lower one, by its ID, which the secure button casts as
            -- readily as a name; everyone else's casts by name, as ever.
            --
            -- The name is kept on the button, apart from what it casts:
            -- the timers, the cooldown, range and the dispel blink all ask
            -- about the spell by name.
            button.spellName = spell
            local rank = ns.Spells.RankFor(ranks, spell, level)
            button:SetAttribute("spell", rank or spell)

            -- The rank it casts, by ID either way: a stronger one on the
            -- person refuses the cast, and AuraSlots greys the icon then.
            -- Casting by name casts the top rank learned.
            local learned = ranks[spell]
            button.castID = rank or (learned and #learned > 0 and learned[#learned].id)
                or ns.Spells.SpellID(spell)

            button.icon:SetTexture(ns.Spells.Texture(spell) or UNKNOWN_ICON)
            button.icon:Show()

            -- Placed by how many buttons are already showing, not by slot
            -- index: a slot hidden in the middle would otherwise leave a
            -- hole where its button would have been. Group.Layout does the
            -- same for the rows themselves, for the same reason. Safe here
            -- because ApplySpells only ever runs out of combat, and moving
            -- a secure frame is refused in it.
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint(
                "LEFT",
                buttonsStart(row.unit) + shown * (size + BUTTON_GAP),
                0
            )
            shown = shown + 1

            button:Show()
        else
            -- Hidden rather than shown and inert, whether the slot is empty,
            -- holds a spell this player cannot cast yet, or a resurrection
            -- on your own row, which cannot target the caster. A button that
            -- looks pressable and does nothing is the worse failure, and the
            -- buttons after it close up rather than leave a hole.
            button.spellName = nil
            button.castID = nil
            button:SetAttribute("spell", nil)
            button.icon:Hide()
            button:Hide()
        end

        -- Read back off the button, so the slots follow exactly the spell
        -- it will cast: a resurrection left off your own row takes its
        -- slots with it.
        if ns.AuraSlots then
            ns.AuraSlots.SetSpell(row, index, button.spellName, button.castID)
        end
    end

    -- Narrowed to what is actually on it, so the frame behind the row stops
    -- where the last button does. Safe for the same reason every other
    -- write here is: ApplySpells only ever runs out of combat, and resizing
    -- a frame the client is watching is refused in it.
    row:SetWidth(widthFor(shown, row.unit))

    -- A button that just took a new spell, or lost its spell, must not wear
    -- the old one's cover until the next refresh comes round: a cover left on
    -- a button that can now be cast would swallow a click it should not.
    -- Likewise a Swiftmend copy left showing over a button that took another
    -- spell.
    Row.RefreshMana(row)
    Row.RefreshNeeds(row)
end


-- The secret-value guard lives in ClickHeal.lua, beside the explanation of
-- what a secret value is and why a branch on one has to be wrapped. Spells.lua
-- needs the same guard, so there is one of it rather than one per file.
local guarded = ns.Guarded

--- Whether `unit` is someone to draw a row for at all.
--
-- Guarded for the reason given above `guarded`, and note which reads need it:
-- the client keeps *booleans* secret, not numbers. A secret number survives
-- `x or 0` because a number is never falsy, so testing it reveals nothing;
-- a boolean's truthiness is the whole of its value, which is exactly what
-- the client is refusing to hand over. Every boolean return we branch on is
-- therefore a candidate, not just the one that has crashed so far.
--
-- Unknown counts as present: a row drawn for someone who has left is a stale
-- name until the next roster event, while a row withheld from someone
-- standing there is a player the healer cannot click.
function Row.Exists(unit)
    return guarded(function() return not not UnitExists(unit) end, true)
end

--- Whether clicking a heal on `unit` could land. False only when we could
-- affirmatively tell otherwise; anything we could not check at all reads as
-- reachable -- wrongly dimming a row that could in fact be healed costs a
-- healer a click they needed, which is worse than never dimming at all.
function Row.Reachable(unit)
    -- Dead/offline and range are guarded, and read, independently. If range
    -- cannot be determined at all, a dead or disconnected unit must still
    -- dim; one guard wrapping all three would let a raise on any one of
    -- them swallow a read that would otherwise have succeeded on another.
    if guarded(function() return not not UnitIsDeadOrGhost(unit) end, false) then
        return false
    end

    if not guarded(function() return not not UnitIsConnected(unit) end, true) then
        return false
    end

    -- UnitInRange's second return says whether ranging could even be
    -- checked. It comes back false for "player" while solo, among others --
    -- that is "unknown", not "out of range", so an unchecked unit counts as
    -- reachable rather than being dimmed forever.
    return guarded(function()
        local inRange, checked = UnitInRange(unit)
        return inRange or not checked
    end, true)
end

--- Whether `unit` is dead, or a ghost, and online: someone a resurrection
-- can still bring back. Guarded as Row.Reachable is, each read on its own.
-- Unknown counts as alive, so the row fades as it always has.
function Row.Raisable(unit)
    if not guarded(function() return not not UnitIsDeadOrGhost(unit) end, false) then
        return false
    end

    return guarded(function() return not not UnitIsConnected(unit) end, true)
end

--- Fade a raisable unit's row part by part rather than as a whole: the
-- name, the bar and every heal, but not a resurrection, the one button that
-- does something now. The whole-row fade would take it down with the rest,
-- since a button can be no brighter than its row. With `raisable` false,
-- everything goes back to full, and the row's own fade does the rest.
local function fadeAllButRaising(row, raisable)
    local rest = raisable and DIM or 1
    row.unitFrame:SetAlpha(rest)

    for index = 1, ns.Slots.MAX do
        local button = row.buttons[index]
        local raises = ns.Spells.IsResurrection(button.spellName)
        button:SetAlpha(raises and 1 or rest)
    end
end

--- Draw each button's cooldown sweep.
--
-- Reads the spell off the button rather than out of Slots, so the sweep can
-- only ever show the cooldown of the spell this button will actually cast.
-- By its name, which every rank shares, cooldown and all. Touches nothing
-- secure, so like Row.Refresh this is safe mid-fight, which is the only
-- time it matters.
function Row.RefreshCooldowns(row)
    for index = 1, ns.Slots.MAX do
        local cooldown = row.buttons[index].cooldown
        local spellName = row.buttons[index].spellName
        if cooldown then
            local start, duration, enabled = ns.Spells.Cooldown(spellName)

            -- No comparison here. Spells.Cooldown has already proven both
            -- numbers readable inside its guard, so anything that arrives is
            -- safe to hand straight to the widget; a `duration > 0` on this
            -- line is what the live crash of 2026-09-20 was.
            if start and enabled then
                if cooldown.Resume then
                    cooldown:Resume()
                end
                cooldown:SetCooldown(start, duration)
            elseif duration and enabled == false then
                -- Used and waiting to start, as Rebirth is until the dead
                -- accept it: held full, so the button reads as spent on
                -- every row rather than ready, until the count begins.
                cooldown:SetCooldown(GetTime(), duration)
                if cooldown.Pause then
                    cooldown:Pause()
                end
            else
                if cooldown.Resume then
                    cooldown:Resume()
                end

                -- Nothing readable, which in combat is every running
                -- cooldown: the game's own duration object draws those, the
                -- widget reading it itself. See Spells.CooldownDuration.
                local running = ns.Spells.CooldownDuration(spellName)
                local drawn = running ~= nil
                    and cooldown.SetCooldownFromDurationObject ~= nil
                    and ns.Guarded(function()
                        cooldown:SetCooldownFromDurationObject(running)
                        return true
                    end, false)

                -- A zero-length cooldown is how the widget is told to draw
                -- nothing. Without this an expired sweep would sit there
                -- for good, since nothing else ever clears one.
                if not drawn then
                    cooldown:SetCooldown(0, 0)
                end
            end
        end
    end
end

--- Darken the icon of any spell that cannot reach this row's unit.
--
-- Per button, not per row. Spells differ in reach, so fading the whole row
-- would be answering a question nobody asked -- and the row-wide fade is
-- already spoken for by dead and offline, which make every spell on the row
-- useless at once. Being out of reach of one of them does not.
--
-- Anything the client declines to answer leaves the icon at full colour. A
-- healer told a spell is out of reach when it is not loses a cast they had,
-- which is worse than never dimming at all.
function Row.RefreshRange(row)
    for index = 1, ns.Slots.MAX do
        local button = row.buttons[index]
        local spell = button.spellName

        -- Kept on the button for RefreshNeeds, which has to know.
        button.outOfReach = false
        if spell then
            -- Compared against false rather than tested, because nil here
            -- means "cannot tell" and must not dim.
            if ns.Spells.InRange(spell, row.unit) == false then
                button.outOfReach = true
                button.icon:SetVertexColor(RANGE_DIM, RANGE_DIM, RANGE_DIM)
            else
                button.icon:SetVertexColor(1, 1, 1)
            end
        end
    end
end

--- Grey out, and cover, every button whose spell the player cannot pay for.
--
-- Per button, and by what the button casts: the spell's own cost, at the
-- rank this row's person can take. Reads the attribute rather than the name
-- for that reason -- see Spells.LacksMana.
--
-- Must run after RefreshRange, which paints every icon's colour afresh and
-- would otherwise undo the darkening below. Nothing here is secure, so like
-- RefreshRange it is safe mid-fight, which is when mana runs out.
--
-- Anything the client declines to answer leaves the button as it is, lit and
-- clickable: see Spells.LacksMana.
function Row.RefreshMana(row)
    for index = 1, ns.Slots.MAX do
        local button = row.buttons[index]
        local short = false

        if button.spellName then
            -- Compared against true rather than tested, because nil here
            -- means "cannot tell" and must not dim.
            short = ns.Spells.LacksMana(button:GetAttribute("spell")) == true
        end

        -- Kept on the button for RefreshNeeds, as range is.
        button.short = short
        button.icon:SetDesaturated(short)
        if short then
            button.icon:SetVertexColor(NO_MANA_DIM, NO_MANA_DIM, NO_MANA_DIM)
        end

        -- Only on a change, so a button left alone is left alone five times
        -- a second rather than shown again.
        if button.blocker:IsShown() ~= short then
            button.blocker:SetShown(short)
        end
    end
end

--- Darken every button whose spell needs a buff on this row's person that is
-- not there: Swiftmend, with no Rejuvenation or Regrowth on them to consume.
--
-- Only a button otherwise free to cast. Out of reach or short of mana, it
-- already says so in its own way, and that is the more useful thing to say.
--
-- Where the game draws this row's buffs, it answers, because in combat 1.60.1
-- refuses ClickHeal every aura read: the icon is darkened, and the game shows
-- a copy of it over the top while one of those buffs is on them, which adds
-- the colour back (AuraSlots). The copy may show only while the button is
-- free; it would light an icon that is out of reach or grey. Elsewhere
-- ClickHeal reads the buffs itself, and darkens only on a firm no.
--
-- Must run after RefreshRange and RefreshMana, whose answers it reads off the
-- buttons and whose colours it paints over. Nothing here is secure, so it is
-- safe mid-fight, like both of them.
function Row.RefreshNeeds(row)
    local auraSlots = ns.AuraSlots
    for index = 1, ns.Slots.MAX do
        local button = row.buttons[index]
        local names = button.spellName and ns.Spells.NeedsAura(button.spellName)
        local free = names ~= nil and not button.short and not button.outOfReach
        local lit = names ~= nil and auraSlots ~= nil and auraSlots.Lights(row, index)

        if free then
            -- Compared against false rather than tested, because nil here
            -- means "cannot tell" and must not dim.
            if lit or ns.Spells.CarriesAny(row.unit, names) == false then
                button.icon:SetVertexColor(NEEDS_DIM, NEEDS_DIM, NEEDS_DIM)
            end
        end

        if auraSlots then
            auraSlots.ShowLit(row, index, free and lit)
        end
    end
end

--- How long is left, written the way the game's own buff frames write it.
--
-- One unit, never two: under a small icon "38 m" is readable and "38 m 12 s" is
-- a smear.
--
-- Exactly as SecondsToTimeAbbrev writes it, which is what the game's buff
-- icons call, so ours and the game's agree side by side on the same screen.
-- Each unit holds until 1.5 of the next -- 75 s, not 2 m -- and rounds up:
-- rounding minutes down put ours a whole minute below the game's (56 m
-- against 57 m). Seconds are cut, as the game's %d cuts them: rounding them
-- up put ours a second ahead.
local SECONDS_PER_MINUTE, SECONDS_PER_HOUR, SECONDS_PER_DAY = 60, 3600, 86400
local NEXT_UNIT_AT = 1.5

function Row.FormatDuration(seconds)
    if not seconds or seconds <= 0 then
        return ""
    end

    if seconds >= SECONDS_PER_DAY * NEXT_UNIT_AT then
        return string.format("%d d", math.ceil(seconds / SECONDS_PER_DAY))
    end

    if seconds >= SECONDS_PER_HOUR * NEXT_UNIT_AT then
        return string.format("%d h", math.ceil(seconds / SECONDS_PER_HOUR))
    end

    if seconds >= SECONDS_PER_MINUTE * NEXT_UNIT_AT then
        return string.format("%d m", math.ceil(seconds / SECONDS_PER_MINUTE))
    end

    return string.format("%d s", math.floor(seconds))
end

--- The spells this row's buttons are actually holding, in button order.
--
-- Read off the buttons rather than out of Slots, because the buttons are
-- what the timers read: a slot holding a spell this character has not
-- learned has no button at all, and reporting it would be answering for an
-- icon that is not on screen.
function Row.AssignedSpells(row)
    local spells = {}

    for index = 1, ns.Slots.MAX do
        local spell = row.buttons[index].spellName
        if spell then
            spells[#spells + 1] = spell
        end
    end

    return spells
end

--- Write one copy's time left into `label`, or empty it for no copy;
-- `over` for the label over the icon.
local function writeTimer(label, time, over)
    label:SetText(Row.FormatDuration(time and time.remaining))

    -- Compared against false rather than tested, the same way range is:
    -- nil is the client declining to say who cast it, and an unattributed
    -- buff on your own unit -- which is every buff on your own unit, on
    -- this client -- must read as yours rather than greying the row.
    label:SetTextColor(Row.TimerColour(over, time ~= nil and time.mine == false))
end

--- Write the remaining time of each button's own spell on this row's unit:
-- under the icon, and over it when the buff is on them twice.
--
-- The unit's auras are gathered once and shared across the row's buttons.
-- Asked per button instead, fifteen buttons on each of five rows refreshed
-- five times a second would be thousands of calls into the client every
-- second, nearly all of them repeats.
--
-- A number somebody else's cast put there is greyed rather than left out.
-- It is worth having -- the buff is on them, and re-casting over it buys
-- nothing -- but it is not yours, and two druids' Rejuvenations run on the
-- same target independently, so a white 7s that turns out to be another
-- druid's is a heal you thought you had. Yours goes under the icon and
-- theirs over it, as the game's own numbers are placed.
function Row.RefreshAuras(row)
    local auras = ns.Spells.HelpfulAuras(row.unit)

    -- The game draws this row's numbers, in combat too. What can still be
    -- read out of combat teaches it the IDs of other ranks and other
    -- casters' copies; button.timer stays empty, so there is one number.
    if ns.AuraSlots and ns.AuraSlots.Drawn(row) then
        ns.AuraSlots.Learn(auras)
        return
    end

    for index = 1, ns.Slots.MAX do
        local button = row.buttons[index]
        local times = ns.Spells.AuraTimes(row.unit, button.spellName, auras)

        writeTimer(button.timer, times[1], false)
        writeTimer(button.timerAbove, times[2], true)
    end
end

--- Name, colour, health and the dim state. Touches nothing secure, so this is
-- safe at any time, including mid-fight when it matters most.
function Row.Refresh(row)
    local unit = row.unit

    if not Row.Exists(unit) then
        row.name:SetText("")
        return
    end

    row.name:SetText(UnitName(unit) or "")

    local _, class = UnitClass(unit)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then
        row.name:SetTextColor(color.r, color.g, color.b)
    end

    -- UnitHealth's secret return is fine to pass straight to SetValue below
    -- -- handing a secret value onward to a widget is sanctioned, only
    -- inspecting one is not. healthMax's own comparison just below is the
    -- inspection, so it is what needs the same guard as Row.Reachable above,
    -- for the same reason: nothing guarantees a max-health return is exempt
    -- on every client just because it has been so far.
    local health = UnitHealth(unit) or 0
    local healthMax = guarded(function()
        local max = UnitHealthMax(unit) or 0
        return max > 0 and max or 1
    end, 1)
    row.health:SetMinMaxValues(0, healthMax)
    row.health:SetValue(health)
    row.health.text:SetText("")
    guarded(function()
        writeAmount(row.health, health, UnitHealthMax(unit) or 0)
    end)
    refreshPower(row)

    -- Clicking a heal on someone dead, offline or out of range burns a global
    -- cooldown and gives nothing back. Fading the row is the cheapest way to
    -- stop the hand before it does that. See Row.Reachable above for why
    -- each check behind this is guarded rather than tested plainly.
    --
    -- Someone dead who can be raised is faded part by part instead, leaving
    -- the resurrection bright, and not by UnitInRange: that is a heal's
    -- reach, and the resurrection's own shows on its icon, as every spell's
    -- does in Row.RefreshRange.
    local raisable = Row.Raisable(unit)
    fadeAllButRaising(row, raisable)
    row:SetAlpha((raisable or Row.Reachable(unit)) and 1 or DIM)

    Row.RefreshRange(row)
    Row.RefreshMana(row)
    Row.RefreshNeeds(row)
    Row.RefreshAuras(row)
end

-- Declared here rather than with Group's layout settings: this file owns the
-- size -- it clamps it, derives HEIGHT and WIDTH from it, and sizes the
-- buttons by it -- so it owns what happens when nothing has set one.
ns.AddDefaults({
    bar = {
        iconSize = Row.DEFAULT_BUTTON_SIZE,
        -- On: a heal's cost and rank are what a healer reaches for when a
        -- button is dimmed, and a switch only has to exist for the player who
        -- finds a tooltip in the way.
        showTooltips = true,
    },
})

ns.RegisterSetting({
    store = "bar",
    key = "iconSize",
    type = "slider",
    name = "Icon size",
    tooltip = "How big each spell icon is. Blizzard's own action buttons are 36; these are smaller by default because five rows of them sit beside five unit frames rather than one bar sitting alone.",
    min = Row.MIN_BUTTON_SIZE,
    max = Row.MAX_BUTTON_SIZE,
    step = 1,
    onChange = function()
        -- ApplyAll syncs the derived sizes before it lays anything out, and
        -- resizes the buttons that already exist on its way through
        -- ApplySpells.
        if ns.Group then ns.Group.ApplyAll() end
    end,
})

-- No onChange: the tooltip reads this each time the cursor arrives, so the
-- next hover already follows it, and nothing is built or applied differently.
ns.RegisterSetting({
    store = "bar",
    key = "showTooltips",
    type = "checkbox",
    name = "Show spell tooltips",
    tooltip = "Hovering a spell button shows the game's own tooltip for it: the rank it casts, its mana cost, range and cast time. Dimmed buttons show it too.",
})
