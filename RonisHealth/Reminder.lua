-- Roni's Health - the reminder window: a small card at the top of the screen
-- with what to do, one line on why, and "More" for the longer explanation.
local ADDON, ns = ...

local WIDTH, PAD, ICON = 400, 12, 36
local TEXT_W = WIDTH - PAD * 3 - ICON
local EYE_SECONDS = 20

local cards = {}

local function Sound(name, fallback)
    if not ns.db.sound or not PlaySound then return end
    local id = (SOUNDKIT and SOUNDKIT[name]) or fallback
    pcall(PlaySound, id, "Master")
end

---------------------------------------------------------------------------
-- Stack: cards hang below a movable anchor, in the order they appeared
---------------------------------------------------------------------------
local anchor = CreateFrame("Frame", "RonisHealthAnchor", UIParent)
anchor:SetSize(WIDTH, 1)
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)

local function PlaceAnchor()
    anchor:ClearAllPoints()
    local p = ns.db.pos
    if p then
        anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    else
        anchor:SetPoint("TOP", UIParent, "TOP", 0, -110)
    end
end

local order = {}

local function Restack()
    local y = 0
    for _, kind in ipairs(order) do
        local c = cards[kind]
        c:ClearAllPoints()
        c:SetPoint("TOP", anchor, "TOP", 0, -y)
        y = y + c:GetHeight() + 6
    end
end

local function StartDrag(card)
    anchor:StartMoving()
    card.dragging = true
end

local function StopDrag(card)
    if not card.dragging then return end
    card.dragging = nil
    anchor:StopMovingOrSizing()
    local left, top = anchor:GetLeft(), anchor:GetTop()
    if left and top then ns.db.pos = { x = left, y = top } end
    PlaceAnchor()
    Restack()
end

---------------------------------------------------------------------------
-- Card
---------------------------------------------------------------------------
local function Text(card, font)
    local fs = card:CreateFontString(nil, "OVERLAY", font)
    fs:SetWidth(TEXT_W)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    return fs
end

local function Button(card, label, width, onClick)
    local b = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- Lay the texts out top to bottom and size the card to fit.
local function Layout(card)
    local x = PAD * 2 + ICON
    local y = PAD
    local function Put(fs, gap)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
        y = y + fs:GetStringHeight() + (gap or 4)
    end
    if card.reason:GetText() and card.reason:GetText() ~= "" then
        card.reason:Show()
        Put(card.reason, 4)
    else
        card.reason:Hide()
    end
    Put(card.title, 6)
    if card.nag:GetText() and card.nag:GetText() ~= "" then
        card.nag:Show()
        Put(card.nag, 6)
    else
        card.nag:Hide()
    end
    Put(card.action, 6)
    if card.why:GetText() and card.why:GetText() ~= "" then
        card.why:Show()
        Put(card.why, 8)
    else
        card.why:Hide()
    end
    if card.expanded then
        card.more:Show()
        Put(card.more, 8)
    else
        card.more:Hide()
    end
    y = math.max(y, PAD + ICON + 8)
    if card.dash and card.dash:IsShown() then
        card.dash:ClearAllPoints()
        card.dash:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
        y = y + card.dash:GetHeight() + 10
    end
    local bx = PAD
    for _, b in ipairs(card.buttons) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", card, "TOPLEFT", bx, -y)
        bx = bx + b:GetWidth() + 6
    end
    card:SetHeight(y + 22 + PAD)
    Restack()
end

-- While the eye countdown runs, input means you are looking at the screen:
-- each second with a key press, mouse click, cursor move or walking adds
-- 2 seconds back, never past 20. The click on Start itself does not count.
local EYE_ADD, CURSOR_MOVE = 2, 30
local watcher, touched, cursorX, cursorY
local keysOK -- keys are watched only if they still reach the game

local function Touched() touched = true end

local function WatchInput(on)
    if not watcher then
        watcher = CreateFrame("Frame", nil, UIParent)
        watcher:SetScript("OnKeyDown", Touched)
        watcher:SetScript("OnEvent", Touched)
        keysOK = watcher.SetPropagateKeyboardInput
            and pcall(watcher.SetPropagateKeyboardInput, watcher, true) or false
        watcher:Hide()
    end
    touched = false
    if on then
        cursorX, cursorY = GetCursorPosition()
        if keysOK then watcher:EnableKeyboard(true) end
        -- pcall: an event this client does not know must not stop the countdown
        pcall(watcher.RegisterEvent, watcher, "GLOBAL_MOUSE_DOWN")
        pcall(watcher.RegisterEvent, watcher, "PLAYER_STARTED_MOVING")
        watcher:Show()
    else
        pcall(watcher.UnregisterEvent, watcher, "GLOBAL_MOUSE_DOWN")
        pcall(watcher.UnregisterEvent, watcher, "PLAYER_STARTED_MOVING")
        watcher:EnableKeyboard(false)
        watcher:Hide()
    end
end

-- true once per second at most: was there any input since the last check?
local function InputSinceLastSecond()
    local x, y = GetCursorPosition()
    local moved = math.abs(x - cursorX) + math.abs(y - cursorY) > CURSOR_MOVE
    cursorX, cursorY = x, y
    local any = touched or moved
    touched = false
    return any
end

local function Close(card)
    if card.countdown then WatchInput(false) end
    card.countdown = nil
    card:Hide()
    for i, k in ipairs(order) do
        if k == card.kind then table.remove(order, i) break end
    end
    Restack()
end

local function FinishEye(card)
    Sound("READY_CHECK", 8960)
    ns.Done("eye")
    Close(card)
end

-- The eye card counts its 20 seconds down on the main button.
local function CountDown(card, token)
    if card.countdown ~= token or not card:IsShown() then return end
    if InputSinceLastSecond() then
        card.remaining = math.min(EYE_SECONDS, card.remaining + EYE_ADD)
        card.primary:SetText(("Look away... %d (+%d)"):format(card.remaining, EYE_ADD))
        C_Timer.After(1, function() CountDown(card, token) end)
        return
    end
    card.remaining = card.remaining - 1
    if card.remaining <= 0 then
        FinishEye(card)
        return
    end
    card.primary:SetText(("Look away... %d"):format(card.remaining))
    C_Timer.After(1, function() CountDown(card, token) end)
end

local function Primary(card)
    if card.kind == "eye" then
        if card.countdown then return end
        card.countdown = {}
        card.remaining = EYE_SECONDS
        card.primary:SetText(("Look away... %d"):format(card.remaining))
        card.primary:Disable()
        card.why:SetText("Touching the keyboard or mouse adds 2 seconds.")
        Layout(card)
        WatchInput(true)
        local token = card.countdown
        C_Timer.After(1, function() CountDown(card, token) end)
    else
        local lo, hi, rounds = ns.RepsFor(card.ctx and card.ctx.window)
        ns.Done("squat", rounds > 1 and hi * rounds or lo)
        Close(card)
    end
end

-- The frame, look, icon and texts every card shares.
local function Shell(kind)
    local card = CreateFrame("Frame", "RonisHealthCard_" .. kind, UIParent, "BackdropTemplate")
    card.kind = kind
    card:SetWidth(WIDTH)
    card:SetFrameStrata("DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", StartDrag)
    card:SetScript("OnDragStop", StopDrag)
    card:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = false, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    card:SetBackdropColor(0.05, 0.07, 0.06, 0.95)
    card:SetBackdropBorderColor(0.31, 0.82, 0.55, 1)

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -PAD)
    icon:SetTexture(ns.TEXT[kind].icon)
    card.icon = icon

    card.reason = Text(card, "GameFontHighlightSmall")
    card.reason:SetTextColor(0.31, 0.82, 0.55)
    card.reason:SetText("")
    card.title = Text(card, "GameFontNormalLarge")
    card.nag = Text(card, "GameFontHighlight")
    card.nag:SetTextColor(1, 0.55, 0.2)
    card.nag:SetText("")
    card.action = Text(card, "GameFontHighlight")
    card.why = Text(card, "GameFontDisableSmall")
    card.more = Text(card, "GameFontHighlightSmall")
    return card
end

local function Build(kind)
    local card = Shell(kind)
    card.primary = Button(card, "", 132, function() Primary(card) end)
    card.snooze = Button(card, "Snooze", 70, function()
        if card.ctx and card.ctx.early then ns.NotNow(kind) else ns.Snooze(kind) end
        Close(card)
    end)
    card.skip = Button(card, "Skip", 56, function()
        ns.Skip(kind)
        Close(card)
    end)
    card.moreButton = Button(card, "More", 64, function()
        card.expanded = not card.expanded
        card.moreButton:SetText(card.expanded and "Less" or "More")
        Layout(card)
    end)
    card.buttons = { card.primary, card.snooze, card.skip, card.moreButton }

    card:Hide()
    cards[kind] = card
    return card
end

-- Fill a card with the current settings' texts.
local function Fill(card)
    local T = ns.TEXT[card.kind]
    local ctx = card.ctx
    card.reason:SetText(ns.WhyNow(card.kind, ctx) or "")
    card.title:SetText(T.Title(ns.db, ctx))
    card.nag:SetText(ns.Nag(card.kind) or "")
    card.action:SetText(T.Action(ns.db, ctx))
    card.why:SetText(T.why)
    card.more:SetText(T.More(ns.db) .. "\n\n" .. ns.TEXT.timing)
    card.icon:SetTexture(T.icon)
    card.primary:Enable()
    card.primary:SetText(card.kind == "eye" and "Start 20 s" or "Done")
    -- an early card (natural pause) can be turned down without touching the clock
    if ctx and ctx.early then
        card.snooze:SetText("Not now")
        card.skip:Hide()
        card.buttons = { card.primary, card.snooze, card.moreButton }
    else
        card.snooze:SetText(("Snooze %d min"):format(ns.db.snooze))
        card.skip:Show()
        card.buttons = { card.primary, card.snooze, card.skip, card.moreButton }
    end
    card.snooze:SetWidth(card.snooze:GetText():len() * 6 + 20)
end

---------------------------------------------------------------------------
-- API used by the core
---------------------------------------------------------------------------
function ns.Showing(kind)
    local c = cards[kind]
    return c and c:IsShown() or false
end

-- ctx (optional): why the card shows now, see ns.WhyNow in Data/Texts.lua
function ns.ShowReminder(kind, ctx)
    if not anchor.placed then
        PlaceAnchor()
        anchor.placed = true
    end
    local card = cards[kind] or Build(kind)
    if card:IsShown() then return end
    card.expanded = false
    card.countdown = nil
    card.moreButton:SetText("More")
    card.ctx = ctx
    Fill(card)
    card:Show()
    order[#order + 1] = kind
    Layout(card)
    Sound("TELL_MESSAGE", 3081)
    if FlashClientIcon then FlashClientIcon() end
end

---------------------------------------------------------------------------
-- After a dungeon or raid: one card with what was missed inside
---------------------------------------------------------------------------
local function BuildSummary()
    local card = Shell("summary")
    card.eyeButton = Button(card, "Eye break now", 116, function(self)
        self:Disable()
        ns.ShowReminder("eye")
        card.CheckDone()
    end)
    card.squatButton = Button(card, "Squat break now", 128, function(self)
        self:Disable()
        ns.ShowReminder("squat")
        card.CheckDone()
    end)
    card.dismiss = Button(card, "Dismiss", 76, function() Close(card) end)
    -- close once every offered break has been opened
    function card.CheckDone()
        for _, b in ipairs(card.buttons) do
            if b ~= card.dismiss and b:IsEnabled() then return end
        end
        Close(card)
    end
    card:Hide()
    cards.summary = card
    return card
end

function ns.ShowSummary(trip)
    if not anchor.placed then
        PlaceAnchor()
        anchor.placed = true
    end
    local card = cards.summary or BuildSummary()
    local T = ns.TEXT.summary
    card.title:SetText(T.Title(trip))
    card.action:SetText(T.Action(trip))
    card.why:SetText(T.why)
    card.more:SetText("")
    card.expanded = false
    card.icon:SetTexture(T.icon)
    -- one button per reminder that was missed (and is still turned on)
    card.buttons = {}
    for _, kind in ipairs(ns.KINDS) do
        local b = card[kind .. "Button"]
        if (trip.missed[kind] or 0) > 0 and ns.Enabled(kind) then
            b:Enable()
            b:Show()
            card.buttons[#card.buttons + 1] = b
        else
            b:Hide()
        end
    end
    card.buttons[#card.buttons + 1] = card.dismiss
    if not card:IsShown() then
        card:Show()
        table.insert(order, 1, "summary")
    end
    Layout(card)
    Sound("TELL_MESSAGE", 3081)
    if FlashClientIcon then FlashClientIcon() end
end

---------------------------------------------------------------------------
-- Bedtime: wind-down and bedtime cards (see Bedtime.lua)
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Bedtime dashboard: today's play in four tiles, numbers counting up.
---------------------------------------------------------------------------
local TILE_GAP, TILE_H = 6, 64
local TILES = {
    { key = "played", label = "played today", color = { 1, 0.82, 0.2 } },
    { key = "reps", label = "squats", color = { 0.31, 0.82, 0.55 } },
    { key = "eye", label = "eye breaks", color = { 0.35, 0.7, 1 } },
    { key = "skipped", label = "skipped", color = { 1, 0.45, 0.3 } },
}

local function PlayedText(sec)
    local m = math.floor(sec / 60)
    if m < 60 then return ("%dm"):format(m) end
    return ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

local function TileValue(key, v)
    if key == "played" then return PlayedText(v) end
    return tostring(math.floor(v + 0.5))
end

local function BuildDash(card)
    local width = WIDTH - PAD * 2
    local tw = (width - TILE_GAP * (#TILES - 1)) / #TILES
    local dash = CreateFrame("Frame", nil, card)
    dash:SetSize(width, TILE_H + 18)
    dash.tiles = {}
    for i, def in ipairs(TILES) do
        local t = CreateFrame("Frame", nil, dash, "BackdropTemplate")
        t:SetSize(tw, TILE_H)
        t:SetPoint("TOPLEFT", dash, "TOPLEFT", (i - 1) * (tw + TILE_GAP), 0)
        t:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        local r, g, b = def.color[1], def.color[2], def.color[3]
        t:SetBackdropColor(r * 0.18, g * 0.18, b * 0.18, 0.95)
        t:SetBackdropBorderColor(r, g, b, 1)
        t.value = t:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        t.value:SetPoint("TOP", t, "TOP", 0, -10)
        t.value:SetTextColor(r, g, b)
        t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t.label:SetPoint("BOTTOM", t, "BOTTOM", 0, 9)
        t.label:SetText(def.label)
        t.key = def.key
        dash.tiles[def.key] = t
    end
    dash.line = dash:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dash.line:SetPoint("TOPLEFT", dash, "TOPLEFT", 2, -(TILE_H + 4))
    dash.line:SetWidth(width)
    dash.line:SetJustifyH("LEFT")
    return dash
end

-- One short line under the tiles.
local function DashLine(d)
    local parts = {}
    if d.squat > 0 then parts[#parts + 1] = ("%d squat set%s"):format(d.squat, d.squat == 1 and "" or "s") end
    if d.dungeons > 0 then parts[#parts + 1] = ("%d dungeon%s"):format(d.dungeons, d.dungeons == 1 and "" or "s") end
    if d.missed > 0 then parts[#parts + 1] = ("%d break%s missed inside"):format(d.missed, d.missed == 1 and "" or "s") end
    local taken = d.eye + d.squat
    local verdict
    if taken == 0 then verdict = "No breaks today. Tomorrow's a new run."
    elseif d.skipped == 0 then verdict = "No skips. Clean run."
    elseif taken >= d.skipped * 2 then verdict = "Solid day."
    else verdict = "More skips than you'd like." end
    parts[#parts + 1] = verdict
    return table.concat(parts, "  |cff888888/|r  ")
end

local COUNT_STEPS, COUNT_STEP = 12, 0.06

-- Fill the tiles, counting each number up from 0.
local function FillDash(card)
    local dash = card.dash
    local d = ns.DayStats()
    dash.line:SetText(DashLine(d))
    dash.token = {}
    local token = dash.token
    local function Step(n)
        if dash.token ~= token or not card:IsShown() then return end
        local f = n / COUNT_STEPS
        for key, t in pairs(dash.tiles) do
            t.value:SetText(TileValue(key, d[key] * f))
        end
        if n < COUNT_STEPS then C_Timer.After(COUNT_STEP, function() Step(n + 1) end) end
    end
    Step(0)
    dash:Show()
end
ns.DashText = function()
    local c = cards.bed
    if not (c and c.dash) then return nil end
    local out = {}
    for key, t in pairs(c.dash.tiles) do out[key] = t.value:GetText() end
    out.line = c.dash.line:GetText()
    return out
end

local function BuildBed()
    local card = Shell("bed")
    card.dash = BuildDash(card)
    card.ok = Button(card, "OK", 60, function()
        ns.BedtimeOK(card.variant)
        Close(card)
    end)
    card.tonight = Button(card, "Not tonight", 100, function() ns.DismissBedtime() end)
    card.buttons = { card.ok, card.tonight }
    card:Hide()
    cards.bed = card
    return card
end

function ns.BedVariant()
    local c = cards.bed
    return c and c:IsShown() and c.variant or nil
end

-- variant: "wind", "back" (out of a dungeon), "bed" or "late"; minute = time of day
function ns.ShowBedtime(variant, minute)
    if not anchor.placed then
        PlaceAnchor()
        anchor.placed = true
    end
    local card = cards.bed or BuildBed()
    local T = ns.TEXT.bed[variant]
    card.variant = variant
    card.title:SetText(T.title:format(ns.TimeText(minute)))
    card.nag:SetText(ns.Nag("bed") or "")
    card.action:SetText(T.action)
    card.why:SetText(T.why)
    card.more:SetText("")
    card.expanded = false
    if not card:IsShown() then
        card:Show()
        table.insert(order, 1, "bed")
    end
    FillDash(card)
    Layout(card)
    Sound("TELL_MESSAGE", 3081)
    if FlashClientIcon then FlashClientIcon() end
end

function ns.HideReminder(kind)
    local c = cards[kind]
    if c and c:IsShown() then Close(c) end
end

function ns.Card(kind) return cards[kind] end

function ns.ResetPosition()
    ns.db.pos = nil
    PlaceAnchor()
    Restack()
end
