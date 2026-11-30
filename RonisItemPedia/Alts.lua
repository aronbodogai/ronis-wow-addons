-- Quest items of your other characters for the Quests tab.
--
-- Every character records what its quest log asks for (RonisItemPediaDB.chars),
-- so the Quests tab can list the tradable ones of your alts too: things you
-- could buy, craft or mail them. A panel beside the window, like the Boosts
-- slot filter, picks whose items are shown (RonisItemPediaDB.questChars).
local _, ns = ...
local UI = ns.UI

local Alts = {}
ns.Alts = Alts

-- WoW Forever characters have a first name and a surname; UnitName gives
-- them as two values.
local function FullName()
    local first, surname = UnitName("player")
    if not first then return nil end
    return (surname and surname ~= "") and (first .. " " .. surname) or first, first
end

local function Key()
    local name = FullName()
    if not name then return nil end
    return name .. "-" .. (GetRealmName and GetRealmName() or "")
end
Alts.Key = Key

local function Chars()
    ns.db.chars = type(ns.db.chars) == "table" and ns.db.chars or {}
    return ns.db.chars
end

-- { [key] = true } for characters taken off the list
local function Hidden()
    ns.db.questChars = type(ns.db.questChars) == "table" and ns.db.questChars or {}
    return ns.db.questChars
end

-- Saves this character's quest items. Needs Questie (QuestLogItems reads
-- the quest objectives from it); without it the old record stays.
function Alts:Record()
    if not (ns.db and ns.HasQuestieDB and ns.HasQuestieDB() and ns.QuestLogItems) then return end
    local key = Key()
    if not key then return end
    local items = {}
    for _, e in ipairs(ns.QuestLogItems()) do
        items[#items + 1] = { id = e.id, quests = e.quests }
    end
    local _, class = UnitClass("player")
    local name, first = FullName()
    -- saved by an older version under the first name only
    local oldKey = first .. "-" .. (GetRealmName and GetRealmName() or "")
    if oldKey ~= key then
        Chars()[oldKey] = nil
        Hidden()[oldKey] = nil
    end
    Chars()[key] = {
        name = name,
        class = class,
        level = UnitLevel("player"),
        items = items,
    }
end

-- Throttled: QUEST_LOG_UPDATE comes in bursts.
local pending
function Alts:RecordSoon()
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        Alts:Record()
    end)
end

local function ClassColor(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if c and c.colorStr then return "|c" .. c.colorStr end
    return "|cffffffff"
end

-- Characters in name order: { key, name, class, level, items, me }
function Alts:List()
    local out, me = {}, Key()
    for key, c in pairs(Chars()) do
        if type(c) == "table" and type(c.items) == "table" then
            out[#out + 1] = { key = key, name = c.name or key, class = c.class, level = c.level,
                items = c.items, me = key == me }
        end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        return a.name < b.name
    end)
    return out
end

function Alts:Shown(key)
    return not Hidden()[key]
end

function Alts:NameText(c)
    return ClassColor(c.class) .. c.name .. "|r"
end

-- Tradable items another character's quests need: { { id, quests } }
function Alts:TradableOf(c)
    local out = {}
    for _, e in ipairs(c.items) do
        if type(e.id) == "number" and ns.IsTradable(e.id) then out[#out + 1] = e end
    end
    return out
end

---------------------------------------------------------------------------
-- Character panel, docked beside the window
---------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"
local PW = 238

local function Changed()
    if UI.frame and UI.frame:IsShown() then UI:RefreshList() end
end

function Alts:Anchor()
    local p, f = self.panel, UI.frame
    if not (p and f) then return end
    p:ClearAllPoints()
    local left = f:GetLeft()
    if left and left < PW + 4 then
        p:SetPoint("TOPLEFT", f, "TOPRIGHT", -2, 0)
    else
        p:SetPoint("TOPRIGHT", f, "TOPLEFT", 2, 0)
    end
end

function Alts:CreatePanel()
    if self.panel then return end
    local f = UI.frame
    local p = CreateFrame("Frame", "RonisItemPediaCharsPanel", f, "BackdropTemplate")
    self.panel = p
    p:SetSize(PW, f:GetHeight())
    p:EnableMouse(true)
    p:SetBackdrop({
        bgFile = WHITE,
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    p:SetBackdropColor(0.08, 0.08, 0.08, 0.97)
    p:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -12)
    title:SetText("Characters")
    local all = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    all:SetSize(60, 20)
    all:SetPoint("TOPRIGHT", -10, -8)
    all:SetText("All")
    all:SetScript("OnClick", function()
        ns.db.questChars = {}
        Alts:RefreshPanel()
        Changed()
    end)

    local inner = CreateFrame("Frame", nil, p, "BackdropTemplate")
    inner:SetPoint("TOPLEFT", 8, -34)
    inner:SetPoint("BOTTOMRIGHT", -8, 8)
    inner:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    inner:SetBackdropColor(0.03, 0.03, 0.03, 0.9)
    inner:SetBackdropBorderColor(0, 0, 0, 1)
    self.inner = inner
    self.checks = {}

    self.hint = inner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    self.hint:SetWidth(PW - 32)
    self.hint:SetJustifyH("LEFT")
    self:RefreshPanel()
end

function Alts:RefreshPanel()
    if not self.panel then return end
    local list = self:List()
    for i, c in ipairs(list) do
        local cb = self.checks[i]
        if not cb then
            cb = CreateFrame("CheckButton", nil, self.inner, "UICheckButtonTemplate")
            cb:SetSize(22, 22)
            cb:SetPoint("TOPLEFT", 4, -8 - (i - 1) * 22)
            local label = cb.Text or cb.text
            if label then label:SetFontObject("GameFontHighlightSmall") end
            cb:SetScript("OnClick", function(btn)
                Hidden()[btn.key] = (not btn:GetChecked()) or nil
                Changed()
            end)
            self.checks[i] = cb
        end
        cb.key = c.key
        cb:SetChecked(self:Shown(c.key))
        local n = c.me and #c.items or #self:TradableOf(c)
        local label = cb.Text or cb.text
        if label then
            label:SetText(self:NameText(c) .. (c.level and ("  |cff8c8c8c" .. c.level .. "|r") or "")
                .. (c.me and "  |cff8c8c8c(you)|r" or "") .. "  |cff8c8c8c" .. n .. " item" .. (n == 1 and "" or "s") .. "|r")
        end
        cb:Show()
    end
    for i = #list + 1, #self.checks do self.checks[i]:Hide() end
    self.hint:ClearAllPoints()
    self.hint:SetPoint("TOPLEFT", 8, -16 - #list * 22)
    self.hint:SetText(#list > 1
        and "Your alts show the tradable items their quests need. Log in once on a character to add it."
        or "Log in on your other characters once and their quest items show up here too.")
end

function Alts:ShowPanel()
    if not UI.frame then return end
    self:CreatePanel()
    self:Anchor()
    self.panel:Show()
    self:RefreshPanel()
end

function Alts:HidePanel()
    if self.panel then self.panel:Hide() end
end
