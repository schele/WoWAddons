-- A minimal stand-in for the WoW API, enough to load the addon outside the
-- game. Widgets record what was done to them so tests can assert on it.
--
-- The point of interest is SetAttribute, SetPoint, SetSize, Show and Hide.
-- We can never test that Blizzard casts the right spell, or actually moves a
-- frame on screen; we can test that we asked it to, and that we refused to
-- ask while a real client would have refused the ask outright.

local stub = {}

-- env is threaded through explicitly at every top-level creation site
-- (UIParent, CreateFrame, SettingsPanel, GameMenuFrame below); a child
-- widget (CreateTexture/CreateFontString further down) inherits its
-- parent's rather than needing every call site updated. refuseInCombat below
-- is the thing here that needs it, to refuse the way the real client does
-- when __inCombat is true.
local function makeWidget(kind, parent, template, env)
    env = env or (parent and parent.__env)

    local widget = {
        kind = kind,
        parent = parent,
        template = template,
        __env = env,
        points = {},
        scripts = {},
        registeredEvents = {},
        children = {},
        attributes = {},
        width = 0,
        height = 0,
        shown = true,
        text = "",
        alpha = 1,
        value = 0,
        minValue = 0,
        maxValue = 1,
        -- An EditBox grabs focus as it comes into existence in the real
        -- client, same as ForeverPanel's stub documents; that starting state
        -- is what lets ClearFocus() fire OnEditFocusLost on the first call.
        focused = (kind == "EditBox"),
    }

    -- Shared by every secure-adjacent write below (SetAttribute already had
    -- its own copy of this check; SetPoint, SetSize, Show and Hide used to
    -- have none at all). Raises, rather than silently no-op-ing or recording
    -- a flag: the real client refuses these outright in combat, loudly
    -- enough that an addon doing one anyway finds out immediately. A stub
    -- that instead just accepted the call quietly would let exactly this
    -- class of bug back in -- a frame move or a show/hide reachable from a
    -- path the addon believed was combat-safe -- the same way a
    -- too-permissive stub already has, more than once, on this branch.
    local function refuseInCombat(self, name)
        if self.__env and self.__env.__inCombat then
            error("Interface action failed because of an AddOn (" .. name .. " blocked during combat lockdown)", 3)
        end
    end

    function widget:SetPoint(...)
        refuseInCombat(self, "SetPoint")
        table.insert(self.points, { ... })
    end
    function widget:ClearAllPoints() self.points = {} end
    -- Recorded, not ignored: a frame given no points does not render, and
    -- this is how some frames are given theirs.
    function widget:SetAllPoints(relativeTo) self.allPointsTo = relativeTo or self.parent end
    function widget:GetPoint(index)
        local point = self.points[index or 1]
        if point then return table.unpack(point) end
    end

    -- Guarded like SetSize below: resizing a protected frame is refused in
    -- combat whichever call does it, and a stub that let one of the three
    -- through would hide exactly the bug the other two are here to catch.
    function widget:SetWidth(value)
        refuseInCombat(self, "SetWidth")
        self.width = value
    end
    -- A frame an aura container hangs from answers its size as a secret
    -- number (see makeAuraContainer). The fields stay plain, so a test can
    -- still read them.
    function widget:GetWidth()
        if self.__secretSize then return self.__env.__secret() end
        return self.width
    end
    function widget:SetHeight(value)
        refuseInCombat(self, "SetHeight")
        self.height = value
    end
    function widget:GetHeight()
        if self.__secretSize then return self.__env.__secret() end
        return self.height
    end
    function widget:SetSize(w, h)
        refuseInCombat(self, "SetSize")
        self.width, self.height = w, h
    end

    -- OnShow and OnHide fire here, as the client fires them, rather than
    -- being left for a test to call by hand. A frame that cleans up after
    -- itself in OnHide -- the spell picker's click catcher, for one -- is
    -- only correct if hiding actually runs it.
    function widget:Show()
        refuseInCombat(self, "Show")
        self.shown = true
        local handler = self.scripts.OnShow
        if handler then handler(self) end
    end
    function widget:Hide()
        refuseInCombat(self, "Hide")
        self.shown = false
        local handler = self.scripts.OnHide
        if handler then handler(self) end
    end
    function widget:SetShown(value) self.shown = value and true or false end
    function widget:IsShown() return self.shown end
    -- Shown, and so is every frame above it: a hidden parent takes its
    -- children off the screen without touching their own shown flag.
    function widget:IsVisible()
        if not self.shown then return false end
        if self.parent and self.parent.IsVisible then return self.parent:IsVisible() end
        return true
    end

    function widget:SetScript(name, fn) self.scripts[name] = fn end
    function widget:GetScript(name) return self.scripts[name] end
    function widget:HookScript(name, fn)
        local existing = self.scripts[name]
        self.scripts[name] = function(...)
            if existing then existing(...) end
            fn(...)
        end
    end

    function widget:RegisterEvent(event) self.registeredEvents[event] = true end
    function widget:UnregisterEvent(event) self.registeredEvents[event] = nil end
    -- Recorded because which click types a secure button asks for decides
    -- whether it casts at all. The stub cannot model the client's own
    -- refusal to act on the wrong edge, so the registration is the only
    -- thing a test can hold on to. See row_spec.
    function widget:RegisterForClicks(...) self.clickRegistrations = { ... } end
    -- Recorded, not ignored: row_spec asserts a button never calls this,
    -- since RegisterForDrag is for STARTING a drag and this addon only ever
    -- receives one (see Row.Create's OnReceiveDrag).
    function widget:RegisterForDrag(...) self.dragRegistered = { ... } end
    -- Recorded, not ignored: a frame that takes no mouse takes no click and
    -- shows no mouseover highlight, and nothing else about it looks wrong.
    function widget:EnableMouse(value) self.mouseEnabled = value ~= false end
    function widget:EnableMouseWheel() end
    function widget:SetHitRectInsets(...) self.hitRectInsets = { ... } end
    function widget:SetScale(value) self.scale = value end
    function widget:SetAtlas(name) self.atlas = name end
    function widget:SetScrollChild(child) self.scrollChild = child end
    function widget:GetScrollChild() return self.scrollChild end
    -- Driven by a test: env.__mouseOver = someFrame. The real answer depends
    -- on where the cursor is, which a test has no way to arrange.
    function widget:IsMouseOver() return self.__env.__mouseOver == self end
    -- Geometry the stub does not otherwise model. A test that needs a frame
    -- to have a top sets one: row.top = 400.
    function widget:GetTop() return self.top end
    function widget:GetBottom() return self.bottom end
    function widget:GetEffectiveScale() return self.__env.__uiScale or 1 end
    -- Recorded: whether the frame cuts its descendants off at its own edges.
    function widget:SetClipsChildren(value) self.clipsChildren = value and true or false end
    function widget:SetFrameLevel(value) self.frameLevel = value end
    function widget:GetFrameLevel() return self.frameLevel or 1 end
    function widget:SetMovable() end
    function widget:StartMoving() self.moving = true end
    function widget:StopMovingOrSizing() self.moving = false end
    function widget:SetFrameStrata() end
    function widget:SetJustifyH() end
    function widget:SetNormalTexture() end
    function widget:SetAutoFocus(value) self.autoFocus = value and true or false end

    -- Only a real focused -> unfocused transition fires the script, the way
    -- the client does. Without that check, a handler that calls ClearFocus
    -- on itself (as OnEditFocusLost's store logic must not) would recurse
    -- forever instead of running exactly once.
    function widget:ClearFocus()
        if not self.focused then
            return
        end
        self.focused = false
        local handler = self.scripts.OnEditFocusLost
        if handler then handler(self) end
    end

    function widget:SetFocus() self.focused = true end
    function widget:HighlightText() end
    function widget:SetMaxLetters() end

    -- Secure attributes are what the client acts on, so the tests assert on
    -- these rather than on anything happening. See refuseInCombat above for
    -- why this raises instead of no-op-ing.
    function widget:SetAttribute(name, value)
        refuseInCombat(self, "SetAttribute")
        self.attributes[name] = value
    end
    function widget:GetAttribute(name) return self.attributes[name] end

    function widget:SetAlpha(value) self.alpha = value end
    function widget:GetAlpha() return self.alpha end

    function widget:SetMinMaxValues(low, high) self.minValue, self.maxValue = low, high end
    function widget:GetMinMaxValues() return self.minValue, self.maxValue end
    function widget:SetValue(value)
        self.value = value
        local handler = self.scripts.OnValueChanged
        if handler then handler(self, value) end
    end
    function widget:GetValue() return self.value end
    function widget:SetValueStep() end
    function widget:SetObeyStepOnDrag() end
    function widget:SetStatusBarColor(r, g, b) self.barColor = { r, g, b } end
    function widget:SetStatusBarTexture(value) self.statusBarTexture = value end
    function widget:GetStatusBarTexture() return self.statusBarTexture end

    function widget:SetChecked(value) self.checked = value and true or false end
    function widget:GetChecked() return self.checked end

    function widget:SetText(value)
        self.text = value or ""
        local handler = self.scripts.OnTextChanged
        if handler then handler(self) end
    end
    function widget:GetText() return self.text end
    -- What the client measures a wrapped font string at; zero until a test
    -- says otherwise, as a client that has not laid the text out yet would.
    function widget:GetStringHeight() return self.stringHeight or 0 end
    function widget:GetName() return self.frameName end
    function widget:GetObjectType() return self.kind end
    function widget:SetFormattedText(format, ...) self:SetText(string.format(format, ...)) end
    function widget:SetTextColor(r, g, b) self.textColor = { r, g, b } end
    function widget:SetColorTexture(r, g, b, a) self.colorTexture = { r, g, b, a } end
    function widget:SetTexture(value) self.texture = value end
    function widget:GetTexture() return self.texture end
    function widget:SetTexCoord(...) self.texCoord = { ... } end
    function widget:SetVertexColor(r, g, b, a) self.vertexColor = { r, g, b, a } end
    -- Recorded as a boolean, like the real call: grey is how an icon says
    -- "not now" apart from range's plain darkening.
    function widget:SetDesaturated(value) self.desaturated = value and true or false end
    function widget:SetBlendMode(mode) self.blendMode = mode end

    -- An animation group belongs to the region it was made on, and each
    -- animation to its group: the aura container walks that chain to decide
    -- whether a group handed to it is the slot frame's own. An animation
    -- with no target set plays on its group's region, as the client's does.
    function widget:CreateAnimationGroup()
        local group = makeWidget("AnimationGroup", self)
        group.animations = {}
        function group:SetLooping(value) self.looping = value end
        function group:CreateAnimation(animationKind)
            local animation = makeWidget(animationKind or "Animation", self)
            function animation:SetFromAlpha(value) self.fromAlpha = value end
            function animation:SetToAlpha(value) self.toAlpha = value end
            function animation:SetDuration(value) self.duration = value end
            function animation:GetTarget() return self.target or group.parent end
            table.insert(self.animations, animation)
            return animation
        end
        return group
    end

    -- Recorded as plain fields rather than behind a getter: the real
    -- GetHighlightTexture hands back a Texture object, not the path, so a
    -- stub accessor returning the path would be teaching a test something
    -- the client does not do.
    function widget:SetHighlightTexture(value, blend)
        self.highlightTexture = value
        self.highlightBlend = blend
    end

    -- The client animates the sweep itself; all an addon ever does is hand
    -- it a start and a duration, so that pair is the whole observable state.
    function widget:SetCooldown(start, duration)
        self.cooldownStart = start
        self.cooldownDuration = duration
        self.cooldownDurationObject = nil
    end
    -- The other way in: the game's own duration object, read by the widget
    -- itself, for a cooldown whose numbers the client keeps from addons. It
    -- replaces whatever was drawn before, as SetCooldown does.
    function widget:SetCooldownFromDurationObject(duration)
        self.cooldownDurationObject = duration
        self.cooldownStart, self.cooldownDuration = nil, nil
    end
    function widget:GetCooldownTimes()
        return self.cooldownStart, self.cooldownDuration
    end
    function widget:SetHideCountdownNumbers() end
    function widget:SetCountdownFont(name)
        if type(env[name]) ~= "table" then error("no font object " .. tostring(name), 2) end
        self.countdownFont = name
    end
    -- A sweep held where it is, and let run again.
    function widget:Pause() self.paused = true end
    function widget:Resume() self.paused = false end

    -- The draw layer is recorded because it is not merely cosmetic: the
    -- client shows and hides anything in the HIGHLIGHT layer on mouseover by
    -- itself, so the layer is the whole of how a hover effect works.
    function widget:CreateTexture(name, layer)
        local texture = makeWidget("Texture", self)
        texture.drawLayer = layer
        table.insert(self.children, texture)
        return texture
    end

    function widget:CreateFontString()
        local fontString = makeWidget("FontString", self)
        table.insert(self.children, fontString)
        return fontString
    end

    function widget:GetParent() return self.parent end
    function widget:SetParent(value) self.parent = value end

    function widget:Fire(event, ...)
        local handler = self.scripts.OnEvent
        if handler then handler(self, event, ...) end
    end

    return widget
end

stub.makeWidget = makeWidget

function stub.newEnv()
    local env = setmetatable({}, { __index = _G })

    env.__frames = {}
    env.__printed = {}
    env.__watched = {}
    env.__inCombat = false
    env._G = env

    env.UIParent = makeWidget("Frame", nil, nil, env)

    -- The tooltip, hidden to begin with: whose it is, which spell it shows,
    -- and the text it was given where it had no spell to show.
    --
    -- Show and Hide are its own and never refused in combat. The stub's
    -- general rule is for protected frames, and a tooltip is not one: it is
    -- raised under the cursor in the middle of a fight, which is when a healer
    -- most wants to know what a heal costs.
    env.GameTooltip = makeWidget("GameTooltip", env.UIParent, nil, env)
    env.GameTooltip.shown = false
    function env.GameTooltip:SetOwner(owner, anchor)
        self.owner, self.anchor, self.lines, self.spellID = owner, anchor, {}, nil
        self.points, self.defaultAnchored = {}, false
    end
    -- Placed by hand after an ANCHOR_NONE owner, as the game does it. Not
    -- refused in combat, for the reason Show and Hide are not.
    function env.GameTooltip:SetPoint(...) table.insert(self.points, { ... }) end
    -- The game's own call for where its action buttons' tooltips go: the
    -- bottom right of the screen, or wherever the player or an addon has
    -- moved the default to. Recorded rather than imitated, so a test can tell
    -- "asked the game" from "worked out the same corner itself".
    function env.GameTooltip_SetDefaultAnchor(tooltip, parent)
        tooltip:SetOwner(parent, "ANCHOR_NONE")
        tooltip:SetPoint("BOTTOMRIGHT", env.UIParent, "BOTTOMRIGHT", -13, 70)
        tooltip.defaultAnchored = true
    end
    function env.GameTooltip:IsOwned(frame) return self.owner == frame end
    function env.GameTooltip:SetSpellByID(spellID) self.spellID = spellID end
    function env.GameTooltip:SetText(text) self.lines = { text } end
    function env.GameTooltip:Show() self.shown = true end
    function env.GameTooltip:Hide() self.shown = false end

    -- Blizzard's own unit frames, which the attached layout hangs rows off.
    -- A test staging a UI without them -- raid-style party frames are on, or
    -- a unit-frame addon has replaced them -- clears the ones it cares about:
    --   env.PlayerFrame = nil
    -- Blizzard's unit frames, in the shape the target client actually has:
    -- the player frame at a global of its own, the party frames as fields of
    -- a container, and each health bar as a field rather than a global.
    --
    -- The pre-10.x names -- PartyMemberFrame1, PlayerFrameHealthBar -- are
    -- deliberately absent. `/ch anchors` on the target client reports both
    -- missing, and offering them here is exactly how this stub would let the
    -- addon depend on names that are not there. A test covering an older
    -- client adds them itself.
    env.PlayerFrame = makeWidget("Frame", env.UIParent, nil, env)
    env.PlayerFrame.healthBar = makeWidget("StatusBar", env.PlayerFrame, nil, env)

    env.PartyFrame = makeWidget("Frame", env.UIParent, nil, env)
    for index = 1, 4 do
        local frame = makeWidget("Frame", env.PartyFrame, nil, env)
        frame.healthBar = makeWidget("StatusBar", frame, nil, env)
        env.PartyFrame["MemberFrame" .. index] = frame
    end

    -- Where the cursor is, in raw pixels, which is what the real call
    -- answers in. A test drags by moving this between handler calls.
    env.__cursorY = 0
    function env.GetCursorPosition() return 0, env.__cursorY end

    env.SlashCmdList = {}
    env.OKAY = "Okay"

    function env.print(...)
        local pieces = {}
        for index = 1, select("#", ...) do
            pieces[index] = tostring((select(index, ...)))
        end
        table.insert(env.__printed, table.concat(pieces, " "))
    end

    --- Test helper: templates this client does not have. The real client
    -- raises on an unknown template rather than returning nil, and this
    -- client family has already dropped GetSpellInfo and GetSpellBookItemName
    -- out from under the addon, so a template going missing is a case the
    -- addon has to survive -- which means the stub has to be able to stage it.
    env.__missingTemplates = {}

    -- Blizzard's aura container (Blizzard_AuraContainer), which 1.60.1 has
    -- and older clients do not: off unless a test turns it on with
    --   env.__auraContainer = true
    -- Modelled on what /ch probe found in game on 2026-09-27. The slot's
    -- frame runs initializeFrame as it is made -- through securecallfunction
    -- in the client, so an error there is reported, not raised to the caller
    -- -- and SetDurationText refuses a label that is not that frame or one of
    -- its descendants. A test stages a refused AddAuraSlot with
    --   env.__auraSlotError = "the client's words"
    env.__auraContainer = false

    -- The flow layout's enums (Blizzard_SharedXMLBase/AnchorUtil.lua), which
    -- an aura container lays out its groups' frames by.
    env.AnchorUtil = {
        FlowLayoutAxis = { Horizontal = 0, Vertical = 1 },
        FlowDirection = { Left = -1, Right = 1, Up = 1, Down = -1 },
    }

    local function isDescendant(object, owner)
        local parent = object and object.parent
        while parent do
            if parent == owner then
                return true
            end
            parent = parent.parent
        end
        return false
    end

    -- The client copies what it is handed (securecopy), so a test can never
    -- see a later change to a table the addon keeps.
    local function copy(source)
        if type(source) ~= "table" then
            return source
        end
        local result = {}
        for key, value in pairs(source) do
            result[key] = copy(value)
        end
        return result
    end

    --- One of the game's aura frames (CustomAuraButtonTemplate), as a slot or
    -- a group hands them out.
    local function makeAuraButton(container)
        local frame = makeWidget("AuraButton", container, "CustomAuraButtonTemplate", env)
        -- A Button with OnEnter and OnClick of its own
        -- (Blizzard_AuraButton.xml), so it takes the mouse unless told not to.
        frame.mouseEnabled = true

        function frame:SetDurationText(label, textOptions)
            if label ~= self and not isDescendant(label, self) then
                error("bad object in function call (must be the owner or "
                    .. "a direct or indirect descendant of owner)", 2)
            end
            self.durationText, self.durationOptions = label, textOptions
        end

        -- Played by the game as the frame comes on screen, and stopped as it
        -- goes. Refused, as the client refuses it, for a group that is not
        -- the frame's own: Blizzard_CustomAuraButton.
        frame.shownAnimations = {}
        function frame:AddAuraShownAnimation(group)
            if not isDescendant(group, self) then
                error("bad object in function call (must be a direct or "
                    .. "indirect descendant of owner)", 2)
            end
            table.insert(self.shownAnimations, group)
        end

        -- Textures the game colours by the dispel type of the aura it
        -- shows. The same ownership rule, and only a Texture.
        frame.dispelTextures = {}
        function frame:AddDispelTypeTexture(texture, textureOptions)
            if not isDescendant(texture, self) then
                error("bad object in function call (must be a direct or "
                    .. "indirect descendant of owner)", 2)
            end
            if texture.kind ~= "Texture" then
                error("bad object in function call (expected object type 'Texture')", 2)
            end
            table.insert(self.dispelTextures, { texture = texture, options = copy(textureOptions) })
        end

        return frame
    end

    -- How many frames a group makes the moment it is added, before any aura
    -- needs one: CustomAuraContainerConstants.FrameCreationBatchSize.
    local GROUP_BATCH = 10

    local function makeAuraContainer(parent, template)
        local container = makeWidget("AuraContainer", parent, template, env)
        container.slots = {}
        container.groups = {}
        container.groupOrder = {}
        container.filterWrites = 0
        container.refreshes = 0

        function container:SetUnit(unit) self.unit = unit end

        -- A frame the container hangs from answers its size as a secret
        -- number from then on: 1.60.1 raised "attempt to perform arithmetic
        -- on a secret number value" on ClickHeal's button:GetHeight() + 0.5
        -- once the timers' containers hung off the button (General.log,
        -- 2026-11-10), every time spells were applied after login.
        local setPoint = container.SetPoint
        function container:SetPoint(point, relativeTo, ...)
            if type(relativeTo) == "table" then
                relativeTo.__secretSize = true
            end
            return setPoint(self, point, relativeTo, ...)
        end

        -- Counted: the container re-reads its unit on its own only when one
        -- of that unit's auras changes, so a test can see a refresh asked for.
        function container:UpdateAllAuras() self.refreshes = self.refreshes + 1 end

        function container:AddAuraSlot(key, filterString, options)
            if env.__auraSlotError then
                error(env.__auraSlotError, 2)
            end
            options = options or {}

            local slot = makeAuraButton(self)
            slot.key, slot.filterString = key, filterString
            slot.candidateFilters = copy(options.candidateFilters)
            slot.enabled = true

            -- While auras are secret the client closes a slot's frame, and
            -- what is in it, to addons as soon as initializeFrame is done:
            --   env.__aurasSecret = true
            local open = true
            local createTexture = slot.CreateTexture
            function slot:CreateTexture(...)
                local texture = createTexture(self, ...)
                local setTexture = texture.SetTexture
                function texture:SetTexture(...)
                    if env.__aurasSecret and not open then
                        error("access denied while auras are secret", 2)
                    end
                    return setTexture(self, ...)
                end
                return texture
            end

            self.slots[key] = slot
            if options.initializeFrame then
                pcall(options.initializeFrame, slot)
            end
            open = false
            return slot
        end

        -- A group shows as many of its matching auras as maxFrameCount
        -- allows, each on a frame of its own, and the game places those
        -- frames itself with the container's flow layout. A test stages a
        -- refused AddAuraGroup with
        --   env.__auraGroupError = "the client's words"
        function container:AddAuraGroup(key, filterString, options)
            if env.__auraGroupError then
                error(env.__auraGroupError, 2)
            end
            options = options or {}

            local group = {
                key = key,
                filterString = filterString,
                candidateFilters = copy(options.candidateFilters),
                maxFrameCount = options.maxFrameCount or math.huge,
                layout = copy(options.layout) or {},
                enabled = true,
                frames = {},
            }
            self.groups[key] = group
            table.insert(self.groupOrder, group)

            -- Made up front, hidden until an aura needs one, each through
            -- initializeFrame as a slot's frame is.
            for index = 1, GROUP_BATCH do
                local frame = makeAuraButton(self)
                frame.shown = false
                group.frames[index] = frame
                if options.initializeFrame then
                    pcall(options.initializeFrame, frame)
                end
            end
        end

        function container:GetAuraGroupFrameCount(key) return #self.groups[key].frames end
        function container:GetAuraGroupFrame(key, index) return self.groups[key].frames[index] end

        function container:SetAuraGroupEnabled(key, enabled)
            self.groups[key].enabled = enabled and true or false
        end

        function container:SetAuraGroupCandidateFilters(key, filters)
            self.filterWrites = self.filterWrites + 1
            self.groups[key].candidateFilters = copy(filters)
        end

        function container:SetAuraGroupLayout(key, layout)
            self.groups[key].layout = copy(layout) or {}
        end

        -- The container's flow layout, starting from the client's defaults
        -- (CustomAuraContainerLayoutDefaults).
        container.flow = {
            axis = env.AnchorUtil.FlowLayoutAxis.Horizontal,
            anchorPoint = "TOPLEFT",
            horizontal = env.AnchorUtil.FlowDirection.Right,
            vertical = env.AnchorUtil.FlowDirection.Down,
        }
        function container:SetFlowLayoutAxis(axis) self.flow.axis = axis end
        function container:SetFlowLayoutAnchorPoint(point) self.flow.anchorPoint = point end
        function container:SetFlowLayoutGrowthDirection(horizontal, vertical)
            self.flow.horizontal, self.flow.vertical = horizontal, vertical
        end

        --- Test helper: the game finding `counts[key]` matching auras for
        -- each group, and showing them as AnchorUtil.ApplyFlowLayout does:
        -- groups in the order they were added, each frame anchored to the
        -- container at the layout's anchor point, the cursor moving on by
        -- the frame's size and its group's elementSpacing. One line only,
        -- as nothing here sets a maximum line size. Returns the frames
        -- shown, in order. Placed directly: this is the game's own code,
        -- which combat does not stop.
        function container:__showAuras(counts)
            local flow = self.flow
            local vertical = flow.axis == env.AnchorUtil.FlowLayoutAxis.Vertical
            local direction = vertical and flow.vertical or flow.horizontal
            local cursor = 0
            local shown = {}

            for _, group in ipairs(self.groupOrder) do
                local wanted = group.enabled and math.min(counts[group.key] or 0, group.maxFrameCount) or 0
                local spacing = group.layout.elementSpacing or 0

                for index, frame in ipairs(group.frames) do
                    if index <= wanted then
                        local size = vertical
                            and (group.layout.elementHeight or frame.height)
                            or (group.layout.elementWidth or frame.width)
                        frame.points = { {
                            flow.anchorPoint, self, flow.anchorPoint,
                            vertical and 0 or cursor, vertical and cursor or 0,
                        } }
                        frame.shown = true
                        cursor = cursor + (size + spacing) * direction
                        shown[#shown + 1] = frame
                    else
                        frame.shown = false
                    end
                end
            end

            return shown
        end

        function container:GetAuraSlotFrame(key) return self.slots[key] end

        function container:SetAuraSlotEnabled(key, enabled)
            self.slots[key].enabled = enabled and true or false
        end

        function container:SetAuraSlotCandidateFilters(key, filters)
            self.filterWrites = self.filterWrites + 1
            self.slots[key].candidateFilters = copy(filters)
        end

        table.insert(env.__frames, container)
        return container
    end

    function env.CreateFrame(kind, name, parent, template)
        if template and env.__missingTemplates[template] then
            error(string.format("Couldn't find inherited node '%s'", template), 2)
        end

        if kind == "AuraContainer" then
            if not env.__auraContainer then
                error("CreateFrame: Unknown frame type 'AuraContainer'", 2)
            end
            return makeAuraContainer(parent, template)
        end

        local frame = makeWidget(kind or "Frame", parent, template, env)
        frame.frameName = name
        table.insert(env.__frames, frame)
        if name then env[name] = frame end
        return frame
    end

    -- Combat ------------------------------------------------------------
    env.GameFontHighlightSmall = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 10, "" end }
    function env.CreateFont(name)
        local font = {}
        function font:SetFont(file, height, flags)
            self.file, self.height, self.flags = file, height, flags
        end
        env[name] = font
        return font
    end

    function env.InCombatLockdown() return env.__inCombat end

    --- Test helper: enter or leave combat, firing the event the client fires.
    function env.__setCombat(inCombat)
        env.__inCombat = inCombat and true or false
        local event = inCombat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED"
        for _, frame in ipairs(env.__frames) do
            if frame.registeredEvents[event] then
                frame:Fire(event)
            end
        end
    end

    -- Units --------------------------------------------------------------
    -- Tests edit this table directly: env.units.party2.health = 30
    -- checkedRange defaults to true (a normal party member); set it false to
    -- model a unit the client cannot range-check at all, such as "player"
    -- when solo -- a real case UnitInRange signals by returning false, false.
    env.units = {
        player = { name = "Skyler", class = "DRUID", health = 100, healthMax = 100, connected = true, dead = false, inRange = true },
        party1 = { name = "Borgir", class = "WARRIOR", health = 80, healthMax = 100, connected = true, dead = false, inRange = true },
        party2 = { name = "Nimue", class = "MAGE", health = 50, healthMax = 100, connected = true, dead = false, inRange = true },
    }

    local function unit(id) return env.units[id] end
    local function u_name(id) return env.units[id] and env.units[id].name end

    function env.UnitExists(id) return unit(id) ~= nil end
    function env.UnitName(id) local u = unit(id) return u and u.name end
    function env.UnitClass(id)
        local u = unit(id)
        if not u then return nil end
        return u.class, u.class
    end
    function env.UnitHealth(id) local u = unit(id) return u and u.health or 0 end
    function env.UnitHealthMax(id) local u = unit(id) return u and u.healthMax or 0 end
    -- Nobody has mana until a test gives them some:
    --   env.units.party2.mana, env.units.party2.manaMax = 300, 500
    -- What they use instead:
    --   env.units.party1.power = { kind = 1, token = "RAGE", current = 20, max = 100 }
    function env.UnitPower(id, kind)
        local u = unit(id)
        if u and u.power and u.power.kind == kind then return u.power.current end
        return kind == 0 and u and u.mana or 0
    end
    function env.UnitPowerMax(id, kind)
        local u = unit(id)
        if u and u.power and u.power.kind == kind then return u.power.max end
        return kind == 0 and u and u.manaMax or 0
    end
    function env.UnitPowerType(id)
        local u = unit(id)
        if u and u.power then return u.power.kind, u.power.token end
        return 0, "MANA"
    end
    function env.SetPortraitTexture(texture, id) texture.portraitOf = u_name(id) end
    function env.UnitIsDeadOrGhost(id) local u = unit(id) return u and u.dead or false end
    function env.UnitIsConnected(id) local u = unit(id) return u and u.connected or false end
    function env.UnitInRange(id)
        local u = unit(id)
        if not u then return false, false end
        if u.checkedRange == false then
            return false, false
        end
        return u.inRange and true or false, true
    end
    -- Whether the client has the unit in the world around the player at
    -- all. A party member outside the instance, or in another zone, is not:
    --   env.units.party1.visible = false
    function env.UnitIsVisible(id)
        local u = unit(id)
        return u ~= nil and u.visible ~= false
    end
    -- 0 when the test gives the unit none: what the client answers for a
    -- level it does not know.
    --   env.units.party1.level = 12
    function env.UnitLevel(id)
        local u = unit(id)
        return u and u.level or 0
    end

    env.RAID_CLASS_COLORS = {
        DRUID   = { r = 1.00, g = 0.49, b = 0.04 },
        WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
        MAGE    = { r = 0.41, g = 0.80, b = 0.94 },
        PRIEST  = { r = 1.00, g = 1.00, b = 1.00 },
    }

    -- Spells --------------------------------------------------------------
    -- Everything the client "knows". A name outside this list is unknown,
    -- which is a warning rather than a refusal: a player may be configuring
    -- a spell they have not learned yet.
    env.__spells = {
        ["Regrowth"] = true,
        ["Rejuvenation"] = true,
        ["Remove Curse"] = true,
        ["Mark of the Wild"] = true,
        ["Healing Touch"] = true,
    }

    -- Arbitrary stand-ins for the icon file IDs a real client would return.
    env.__spellTextures = {
        ["Regrowth"] = 136085,
        ["Rejuvenation"] = 136081,
        ["Remove Curse"] = 135921,
        ["Mark of the Wild"] = 136078,
        -- Every real spell has an icon, so a known spell missing one here is
        -- a hole in the stub rather than a case worth modelling.
        ["Healing Touch"] = 136041,
    }

    --- A number this client refuses to disclose to tainted code.
    --
    -- The shape is the whole point, and it is not the shape the addon was
    -- written against. A secret number is *truthy*, so `if x then` and
    -- `x or 0` wave it through without touching it -- which is why a guard
    -- that only fetches a value is not a guard at all. It raises the moment
    -- anything inspects it: a comparison, or arithmetic. Lua models that
    -- exactly, through metamethods that fire on those and on nothing else.
    --
    -- This stub could not express a secret value until 2026-09-20, when a
    -- `duration > 0` on a cooldown took out every row's refresh in the live
    -- client while all 306 tests stayed green. That gap was the defect.
    function env.__secret()
        local function raise()
            error("attempt to compare a secret number value, "
                .. "while execution tainted by 'ClickHeal'", 0)
        end

        return setmetatable({}, {
            __lt = raise, __le = raise,
            __add = raise, __sub = raise, __mul = raise, __div = raise,
            __unm = raise, __mod = raise, __pow = raise, __concat = raise,
            -- Readable in a failure message, because a test that trips over
            -- one of these has to be able to say so.
            __tostring = function() return "<secret number>" end,
        })
    end

    -- What is on cooldown right now. Empty by default: a spell absent here
    -- is simply off cooldown, which is the state nearly every test wants.
    -- A test stages one with
    --   env.__spellCooldowns["Rejuvenation"] =
    --       { startTime = 100, duration = 1.5, isEnabled = true }
    -- or, for the case the client withholds,
    --   { startTime = env.__secret(), duration = env.__secret(), isEnabled = true }
    env.__spellCooldowns = {}
    -- The game's duration object for each spell's running cooldown: what
    -- C_Spell.GetSpellCooldownDuration gives. Any table will do as one; the
    -- addon never looks inside it, only hands it to the cooldown widget.
    --   env.__cooldownDurations["Innervate"] = {}
    env.__cooldownDurations = {}
    -- Each spell's own cooldown, in milliseconds, by spell ID: what
    -- GetSpellBaseCooldown gives, whatever the spell is doing now.
    env.__baseCooldowns = {}
    function env.GetSpellBaseCooldown(spellID)
        return env.__baseCooldowns[spellID] or 0, 0
    end

    -- Which spells can reach which units, keyed "<spell>:<unit>". A pair
    -- absent here reads as nil, the client's own way of saying it will not
    -- answer -- which is the common case and must never dim anything.
    --   env.__spellRanges["Rejuvenation:party1"] = false
    env.__spellRanges = {}

    -- Which spells the player cannot pay for right now, keyed by whatever the
    -- client is asked about -- a name, or a spell ID as text, since a button
    -- casting a lower rank asks by ID. A spell absent here is affordable.
    --   env.__noMana["Rejuvenation"] = true
    --   env.__noMana["5232"] = true
    env.__noMana = {}

    -- Which spells are cast on a friendly target. Only the exceptions are
    -- listed; anything absent reads as helpful, the way most of a healer's
    -- spellbook is.
    --   env.__spellHelpful["Attack"] = false
    env.__spellHelpful = {}

    -- The clock the client counts auras against. Fixed rather than real, so
    -- a test can say "this expires in seven seconds" and mean it.
    env.__now = 1000
    function env.GetTime() return env.__now end

    -- Auras the player has put on each unit, in the order the client would
    -- hand them back: env.__auras.party1 = { { name = "Rejuvenation",
    -- expirationTime = 1012 } }. An expirationTime of 0 is how the client
    -- says an aura never runs out.
    env.__auras = {}

    -- The client's own filtering, because the filter string is part of what
    -- the addon asks for and a stub that ignores it cannot tell a walk that
    -- found nothing from one that asked for the wrong thing. An aura with no
    -- caster named was cast by the player, which is what nearly every test
    -- here means by putting one on a unit.
    -- Who the client says cast an aura: the unit token it names, or nothing
    -- at all. An entry with no `caster` field was cast by the player, which
    -- is what nearly every test here means by putting one on a unit;
    -- `caster = false` is this client reporting the aura and declining to
    -- attribute it, which is what it does for every buff on your own unit.
    local function auraCaster(aura)
        if aura.caster == nil then
            return "player"
        end

        return aura.caster or nil
    end

    local function auraMatches(aura, filter)
        if not filter or not filter:find("PLAYER", 1, true) then
            return true
        end

        if aura.caster == "secret" then
            return true
        end

        return auraCaster(aura) == "player"
    end

    -- Built rather than handed straight back, so an aura the client will not
    -- attribute has no sourceUnit at all rather than a field the test left
    -- out by accident.
    --
    -- `caster = "secret"` is the fourth answer, and the one 1.60.1 gives:
    -- the field is not missing, reading it raises. Modelled as a metatable
    -- rather than a raising call, because where it raises is the point --
    -- read in the same statement as the name and the expiry it takes the
    -- whole walk with it, and no test could see that if the stub raised
    -- somewhere else.
    local function auraData(aura)
        if aura.caster == "secret" then
            return setmetatable(
                { name = aura.name, expirationTime = aura.expirationTime, spellId = aura.spellId },
                {
                    __index = function(_, key)
                        if key == "sourceUnit" then
                            error("attempt to read a secret value, while "
                                .. "execution tainted by 'ClickHeal'", 0)
                        end
                        return nil
                    end,
                }
            )
        end

        return {
            name = aura.name,
            expirationTime = aura.expirationTime,
            sourceUnit = auraCaster(aura),
            spellId = aura.spellId,
        }
    end

    env.C_UnitAuras = {
        -- Indexed over what the filter leaves, not over the whole list: the
        -- client hands back a contiguous run of whatever was asked for, and
        -- a walk that stops at the first gap depends on that.
        GetAuraDataByIndex = function(unit, index, filter)
            local list = env.__auras[unit]
            if not list then
                return nil
            end

            local seen = 0
            for _, aura in ipairs(list) do
                if auraMatches(aura, filter) then
                    seen = seen + 1
                    if seen == index then
                        return auraData(aura)
                    end
                end
            end

            return nil
        end,
    }

    -- A numeric spellID -> name lookup, standing in for the shape some
    -- clients hand GetCursorInfo back with for a spellbook drag.
    env.__spellIDs = {
        [8936] = "Rejuvenation",
    }

    -- A spellbook (index, bookType) -> name lookup, standing in for the shape
    -- other clients hand GetCursorInfo back with instead.
    env.__spellbook = {
        ["spell:5"] = "Regrowth",
        -- Known by ID/index but not by name, the way a spell a player has
        -- learned but never typed into the settings panel would look.
        ["spell:7"] = "Tranquility",
    }

    -- This env models the target client the spike found: namespaced APIs
    -- only, with GetSpellInfo, GetSpellTexture and GetSpellBookItemName gone
    -- entirely (not merely shadowed by the same data, which could never tell
    -- a test "the namespaced branch ran" from "the legacy one did, and
    -- happened to agree"). A fallback test removes the namespaced piece it
    -- means to test and adds the legacy global back itself, from the same
    -- __spellTextures/__spellIDs/__spellbook tables above, e.g.:
    --   env.C_Spell.GetSpellTexture = nil
    --   env.GetSpellTexture = function(name) return env.__spellTextures[name] end
    -- The spell ID a name looks up to, for a test that needs a number: the
    -- aura container matches buffs by ID. Empty by default, which leaves a
    -- lookup by name answering with the name, as it always has here.
    --   env.__spellIDsByName["Rejuvenation"] = 774
    env.__spellIDsByName = {}

    -- What the game calls a spell, by ID, for any spell the client knows of,
    -- learned or not; nil for an ID it does not have. Empty by default.
    --   env.__spellNames[9885] = "Mark of the Wild"
    env.__spellNames = {}

    env.C_Spell = {
        GetSpellTexture = function(name) return env.__spellTextures[name] end,
        GetSpellName = function(spellID) return env.__spellNames[spellID] end,
        -- The real call accepts a spellID or a name; both __spellIDs and
        -- __spells are checked so this one stub serves CursorSpell's ID
        -- route and Spells.IsKnown's by-name check alike.
        GetSpellInfo = function(identifier)
            local name = env.__spellIDs[identifier]
            if not name and env.__spells[identifier] then
                name = identifier
            end
            if not name then return nil end
            return { name = name, spellID = env.__spellIDsByName[identifier] or identifier }
        end,
        -- A table, where the old global returned four loose values. That
        -- difference is the whole reason Spells.Cooldown exists.
        GetSpellCooldown = function(name)
            return env.__spellCooldowns[name]
        end,
        GetSpellCooldownDuration = function(name)
            return env.__cooldownDurations[name]
        end,
        -- A boolean, where the old global returned 1, 0 or nil.
        IsSpellInRange = function(name, unit)
            return env.__spellRanges[tostring(name) .. ":" .. tostring(unit)]
        end,
        -- Two booleans: whether the spell can be cast right now, and whether
        -- the reason it cannot is power. A spell can be unusable for other
        -- reasons, so the second is the only one that means "no mana".
        IsSpellUsable = function(identifier)
            if env.__noMana[tostring(identifier)] then
                return false, true
            end
            return true, false
        end,
        -- The real call answers for every spell it knows, so this defaults
        -- to true and a test marks the exceptions. Passives, attacks and
        -- professions are the exceptions -- and they share the spellbook
        -- with the heals, which is the whole reason the picker filters.
        IsSpellHelpful = function(name)
            local known = env.__spellHelpful[name]
            if known ~= nil then
                return known
            end
            return true
        end,
    }

    -- The bank the player's own spells sit in. A number on modern clients,
    -- reached through Enum; the string "spell" on older ones.
    env.Enum = env.Enum or {}
    env.Enum.SpellBookSpellBank = { Player = 0, Pet = 1 }
    -- How the aura container draws a texture handed to AddDispelTypeTexture.
    env.Enum.CustomAuraButtonDispelTypeTextureStyle = {
        Border = 0, BorderWithIcon = 1, Icon = 2, PreserveAsset = 3, CustomAsset = 4,
    }

    --- Test helper: put spells in the spellbook at consecutive indices, the
    -- way a character who has learned them would have them. Names repeat
    -- freely -- that is what ranks look like.
    function env.__learnSpells(names)
        for index, name in ipairs(names) do
            env.__learnSpellAt(index, name)
        end
    end

    --- Test helper: one spell at a chosen index, for covering the gaps a
    -- walk has to stop at.
    function env.__learnSpellAt(index, name)
        env.__spellbook[tostring(env.Enum.SpellBookSpellBank.Player) .. ":" .. index] = name
        env.__spells[name] = true
    end

    -- Each spellbook entry's own spell ID, and the level each ID is learned
    -- at. Classic gives every rank its own entry and its own ID; the
    -- spellbook window hides the lower ones, the calls below do not.
    env.__spellbookIDs = {}
    env.__spellLevels = {}

    --- Test helper: one rank of a spell at a chosen index, with its own ID
    -- and the level it is learned at.
    function env.__learnRank(index, name, spellID, level)
        env.__learnSpellAt(index, name)
        env.__spellbookIDs[tostring(env.Enum.SpellBookSpellBank.Player) .. ":" .. index] = spellID
        env.__spellLevels[spellID] = level
    end

    -- What kind of entry each is. The spellbook lists spells still to be
    -- learned as well, as FutureSpell; a test marks one with
    --   env.__futureSpells["0:4"] = true
    env.Enum.SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 }
    env.__futureSpells = {}

    env.C_SpellBook = {
        GetSpellBookItemName = function(index, bookType)
            return env.__spellbook[tostring(bookType) .. ":" .. tostring(index)]
        end,
        -- A table, as the namespaced call gives; nothing past the last entry.
        GetSpellBookItemInfo = function(index, bank)
            local key = tostring(bank) .. ":" .. tostring(index)
            local name = env.__spellbook[key]
            if not name then
                return nil
            end
            local itemType = env.__futureSpells[key] and env.Enum.SpellBookItemType.FutureSpell
                or env.Enum.SpellBookItemType.Spell
            return { name = name, spellID = env.__spellbookIDs[key], subName = "", itemType = itemType }
        end,
    }

    env.C_Spell.GetSpellLevelLearned = function(spellID)
        return env.__spellLevels[spellID] or 0
    end

    -- Cursor ----------------------------------------------------------------
    -- Tests drive this directly: env.__cursor = { "spell", 5, "spell" } for a
    -- spellbook-index drag, or { "spell", nil, nil, 8936, n = 4 } for one that
    -- carries a spellID instead (the explicit n covers the hole a plain #
    -- would trip over). GetCursorInfo reports it positionally, the way the
    -- real API does; ClearCursor empties it the way a completed drop does.
    env.__cursor = nil

    function env.GetCursorInfo()
        if not env.__cursor then
            return nil
        end
        local cursor = env.__cursor
        return table.unpack(cursor, 1, cursor.n or #cursor)
    end

    function env.ClearCursor()
        env.__cursor = nil
    end

    -- Secure visibility ----------------------------------------------------
    function env.RegisterUnitWatch(frame)
        env.__watched[#env.__watched + 1] = frame
        frame.unitWatched = true
    end

    function env.UnregisterUnitWatch(frame)
        frame.unitWatched = false
    end

    -- A visibility state driver: the game's secure code shows or hides the
    -- frame by macro conditions, in combat as well, since it is the secure
    -- environment doing it. Only the conditions this addon uses are
    -- understood; any other raises, so a driver the stub cannot judge is
    -- never passed off as working. Registering one is a secure write, so it
    -- is refused in combat the way SetAttribute is.
    --
    -- env.__setRaid(true) moves the player into a raid and re-judges every
    -- driver, as the client's own manager does on its next update.
    env.__inRaid = false
    env.__drivers = {}

    function env.IsInRaid() return env.__inRaid end

    --- Test helper: press or let go of Ctrl.
    env.__ctrl = false
    function env.IsControlKeyDown() return env.__ctrl end
    function env.__setCtrl(down)
        env.__ctrl = down and true or false
        for _, frame in ipairs(env.__frames) do
            if frame.registeredEvents.MODIFIER_STATE_CHANGED then
                frame:Fire("MODIFIER_STATE_CHANGED", "LCTRL", down and 1 or 0)
            end
        end
    end

    local CONDITIONS = {
        ["group:raid"] = function() return env.__inRaid end,
    }

    local function judge(values)
        for clause in values:gmatch("[^;]+") do
            local condition, action = clause:match("^%s*%[([^%]]*)%]%s*(%S+)%s*$")
            if not condition then
                condition, action = "", clause:match("^%s*(%S+)%s*$")
            end
            local test = condition == "" and function() return true end
                or CONDITIONS[condition]
            assert(test, "the stub cannot judge [" .. condition .. "]")
            if test() then
                return action
            end
        end
    end

    local function runDriver(frame)
        local values = frame.stateDrivers.visibility
        if values then
            -- Written straight to the field: the secure manager's Show and
            -- Hide are not ours, and combat does not refuse them.
            frame.shown = judge(values) ~= "hide"
        end
    end

    function env.RegisterStateDriver(frame, state, values)
        if env.__inCombat then
            error("Interface action failed because of an AddOn (RegisterStateDriver blocked during combat lockdown)", 2)
        end
        frame.stateDrivers = frame.stateDrivers or {}
        frame.stateDrivers[state] = values
        env.__drivers[frame] = true
        runDriver(frame)
    end

    function env.UnregisterStateDriver(frame, state)
        if env.__inCombat then
            error("Interface action failed because of an AddOn (UnregisterStateDriver blocked during combat lockdown)", 2)
        end
        -- Leaves the frame as the driver last set it, as the client does.
        if frame.stateDrivers then
            frame.stateDrivers[state] = nil
        end
    end

    function env.__setRaid(inRaid)
        env.__inRaid = inRaid and true or false
        for frame in pairs(env.__drivers) do
            runDriver(frame)
        end
    end

    -- Settings -------------------------------------------------------------
    env.SettingsPanel = makeWidget("Frame", nil, nil, env)
    env.GameMenuFrame = makeWidget("Frame", nil, nil, env)
    function env.HideUIPanel(frame) if frame and frame.Hide then frame:Hide() end end

    env.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name)
            return { name = name, frame = frame, GetID = function() return "category-id" end }
        end,
        RegisterAddOnCategory = function(category) env.__settingsCategory = category end,
        OpenToCategory = function(id) env.__openedCategory = id end,
    }

    env.C_AddOns = {
        GetAddOnMetadata = function(_, field)
            return field == "Version" and "9.9.9" or nil
        end,
    }

    env.__timers = {}
    env.__tickers = {}

    env.C_Timer = {
        After = function(_, fn) table.insert(env.__timers, fn) end,
        NewTicker = function(interval, fn)
            local ticker = { interval = interval, fn = fn, Cancel = function() end }
            table.insert(env.__tickers, ticker)
            return ticker
        end,
    }

    function env.__runTimers()
        local pending = env.__timers
        env.__timers = {}
        for _, fn in ipairs(pending) do fn() end
    end

    --- Test helper: run every ticker once, the way a few seconds would.
    function env.__tick()
        for _, ticker in ipairs(env.__tickers) do ticker.fn() end
    end

    function env.hooksecurefunc(target, name, post)
        if type(target) == "string" then
            target, name, post = env, target, name
        end
        local original = target[name]
        target[name] = function(...)
            local result = original(...)
            post(...)
            return result
        end
    end

    return env
end

return stub
