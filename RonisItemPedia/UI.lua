-- Roni's ItemPedia - the window. Layout follows Factoriopedia: a browse list on
-- the left, the inspected item on the right split into sections, clickable
-- icons everywhere and back/forward history. Skinned with WoW fonts/borders.
local ADDON, ns = ...

local WHITE    = "Interface\\Buttons\\WHITE8X8"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local FW, FH   = 780, 520
local PAD      = 10
local LW       = 252                 -- left panel width
local RW       = FW - LW - PAD * 2 - 8  -- right panel width
local CW       = RW - 32             -- detail content width
local SEARCH_LIMIT = 100               -- most search results shown from all items
local COLS     = 5                   -- left grid columns
local CELL     = 42                  -- left grid cell (slot 38 + gap)
local LIST_HEAD = 20                 -- group header above a run of the grid (Boosts)
local TABS     = { "Bags", "Quests", "Recent", "Browse", "Boosts" }

local UI = { stack = {}, pos = 0, sections = {}, nsec = 0, listSlots = {} }
ns.UI = UI

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function Flat(f, bg, edge)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
end

local function QualityColor(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

---------------------------------------------------------------------------
-- Item slot (the square icon button used everywhere)
---------------------------------------------------------------------------
local function Slot_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.link or self.tipLink then
        GameTooltip:SetHyperlink(self.link or self.tipLink)
    elseif self.label then
        GameTooltip:SetText(self.label, 1, 1, 1)
    end
    if self.extra then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(self.extra, 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end

local function Slot_OnClick(self, button)
    if not self.link then return end
    if IsModifiedClick("CHATLINK") then
        local spell = self.link:match("^spell:(%d+)")
        local full
        if spell then
            full = C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(tonumber(spell))
        else
            full = select(2, ns.GetItemInfo(self.link))
        end
        local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
        if full and insert then insert(full) end
    elseif button == "LeftButton" and self.navigable then
        ns.Open(self.link)
    end
end

function ns.CreateSlot(parent, size)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(size, size)
    Flat(b, { 0.05, 0.05, 0.05 }, { 0.3, 0.3, 0.3 })
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 2, -2)
    hl:SetPoint("BOTTOMRIGHT", -2, 2)
    hl:SetColorTexture(1, 1, 1, 0.18)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", Slot_OnEnter)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnClick", Slot_OnClick)
    b.navigable = true
    return b
end

local function SetBorder(b, q, selected)
    if selected then
        b:SetBackdropBorderColor(1, 0.82, 0, 1)
    elseif q and q >= 2 then
        local r, g, bl = QualityColor(q)
        b:SetBackdropBorderColor(r, g, bl, 0.9)
    else
        b:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
    end
end

-- quality: pass it to skip asking the server (the browser lists hundreds of
-- items the client may not have cached)
function ns.SetSlot(b, link, count, extra, selected, quality)
    b.link, b.tipLink, b.label, b.extra = link, nil, nil, extra
    b.icon:SetTexture(ns.GetItemIcon(ns.ItemID(link)) or QUESTION)
    local q = quality or select(3, ns.GetItemInfo(link))
    if q == nil and ns.ItemMeta then q = select(2, ns.ItemMeta(ns.ItemID(link))) end
    SetBorder(b, q, selected)
    b.count:SetText((count and count ~= 1) and count or "")
    b:Show()
end

-- For spells that create no item (enchants): spell tooltip. Navigable ones
-- open the spell's own page (profession recipes).
function ns.SetSlotSpell(b, spellID, extra, navigable, selected)
    local name, icon = ns.SpellInfo(spellID)
    b.link = navigable and ("spell:" .. spellID) or nil
    b.tipLink, b.label, b.extra = "spell:" .. spellID, name, extra
    b.icon:SetTexture(icon or QUESTION)
    SetBorder(b, nil, selected)
    b.count:SetText("")
    b:Show()
end

---------------------------------------------------------------------------
-- Detail sections (pooled panels with their own pooled children)
---------------------------------------------------------------------------
local Section = {}

function Section:Reset()
    for _, t in ipairs(self.texts) do t:Hide() end
    for _, s in ipairs(self.slots) do s:Hide() end
    for _, x in ipairs(self.texs) do x:Hide() end
    for _, b in ipairs(self.btns) do b:Hide() end
    for _, a in ipairs(self.areas) do a:Hide() end
    for _, b in ipairs(self.tbtns or {}) do b:Hide() end
    self.nt, self.ns, self.nx, self.nb, self.na, self.ntb = 0, 0, 0, 0, 0, 0
end

local QUEST_STATUS_TIP = {
    done = "Completed", ready = "Ready to turn in", active = "In your quest log", todo = "Not done",
}

local function LinkArea_OnEnter(self)
    local row = self.row
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not row.quest then
        GameTooltip:SetText(row.name or "Creature", 1, 1, 1)
        if row.title then GameTooltip:AddLine("<" .. row.title .. ">", 0.8, 0.8, 0.8) end
        GameTooltip:AddLine("Click to see what it drops and sells.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
        return
    end
    GameTooltip:SetText(row.name or "Quest", 1, 0.82, 0)
    if row.status then GameTooltip:AddLine(QUEST_STATUS_TIP[row.status], 0.8, 0.8, 0.8) end
    if row.chainLen then
        GameTooltip:AddLine("Step " .. row.chainPos .. " of a " .. row.chainLen .. " quest chain", 0.75, 0.6, 1)
    else
        GameTooltip:AddLine("Not part of a quest chain", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine("Click to open the quest.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- Invisible button over a quest row: hover for a summary, click to open it.
function Section:LinkArea(link, row)
    self.na = self.na + 1
    local a = self.areas[self.na]
    if not a then
        a = CreateFrame("Button", nil, self)
        local hl = a:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        a:SetScript("OnEnter", LinkArea_OnEnter)
        a:SetScript("OnLeave", GameTooltip_Hide)
        a:SetScript("OnClick", function(btn) ns.Open(btn.link) end)
        self.areas[self.na] = a
    end
    a.link, a.row = link, row
    a:ClearAllPoints()
    a:Show()
    return a
end

local function MapButton_OnEnter(self)
    local row = self.row
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Show on map", 1, 1, 1)
    if row.x then
        GameTooltip:AddLine(string.format("Nearest: %s (%.1f, %.1f)", row.zone or "?", row.x, row.y), 0.8, 0.8, 0.8)
    end
    if row.quest then
        GameTooltip:AddLine("Quest giver: " .. (row.pinName or "?"), 1, 0.82, 0)
    end
    GameTooltip:AddLine("Questie pins every spawn of " .. (row.pinName or row.name) .. ".", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

-- Small map-icon button used on NPC/object rows
function Section:MapButton(row)
    self.nb = self.nb + 1
    local b = self.btns[self.nb]
    if not b then
        b = CreateFrame("Button", nil, self)
        b:SetSize(18, 18)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.25)
        b:SetScript("OnEnter", MapButton_OnEnter)
        b:SetScript("OnLeave", GameTooltip_Hide)
        b:SetScript("OnClick", function(btn) ns.ShowOnMap(btn.row) end)
        self.btns[self.nb] = b
    end
    b.row = row
    b:ClearAllPoints()
    b:Show()
    return b
end

---------------------------------------------------------------------------
-- Target-and-mark button on creature rows.
-- Targeting by name is protected, so the click itself goes to one secure
-- macro button that sits on UIParent. It is moved over the row button the
-- mouse is on, only out of combat; it is never anchored to our frames, so
-- our window stays free to move and hide in combat.
---------------------------------------------------------------------------
local SKULL = 8
local SKULL_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

-- Called by the macro after it tried to target: only says when nothing was
-- found. The name is not compared with the target's: in instances the game
-- hides unit names from addons, so the macro marks with /tm instead.
function RonisItemPedia_TargetMissing(name)
    local ok, found = pcall(UnitExists, "target")
    if ok and found == false then ns.Print(name .. " is not close enough to target.") end
end

local function TargetTip(owner, row)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText("Target and mark", 1, 1, 1)
    GameTooltip:AddLine("Targets the nearest " .. row.name .. " and puts a skull on it.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("Works out of combat, when it is close enough to see.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local overlay
local function Overlay()
    if overlay or InCombatLockdown() then return overlay end
    overlay = CreateFrame("Button", "RonisItemPediaTargetButton", UIParent, "SecureActionButtonTemplate")
    overlay:SetFrameStrata("TOOLTIP")
    overlay:RegisterForClicks("AnyUp", "AnyDown")
    overlay:SetAttribute("type", "macro")
    overlay:Hide()
    overlay:SetScript("OnEnter", function(self) if self.row then TargetTip(self, self.row) end end)
    overlay:SetScript("OnLeave", function(self)
        GameTooltip_Hide()
        if not InCombatLockdown() then self:Hide() end
    end)
    overlay:RegisterEvent("PLAYER_REGEN_DISABLED") -- still allowed here: hide before lockdown
    overlay:SetScript("OnEvent", function(self) self:Hide() end)
    return overlay
end

local function TargetButton_OnEnter(self)
    TargetTip(self, self.row)
    local o = Overlay()
    if not o or InCombatLockdown() then return end
    local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", self:GetLeft() * scale, self:GetTop() * scale)
    o:SetSize(self:GetWidth() * scale, self:GetHeight() * scale)
    o.row = self.row
    -- clear first, so a creature that is not near leaves no target to mark
    o:SetAttribute("macrotext", "/cleartarget\n/targetexact " .. self.row.name
        .. "\n/tm [exists] " .. SKULL
        .. "\n/run RonisItemPedia_TargetMissing(" .. string.format("%q", self.row.name) .. ")")
    o:Show()
end

function Section:TargetButton(row)
    self.ntb = (self.ntb or 0) + 1
    self.tbtns = self.tbtns or {}
    local b = self.tbtns[self.ntb]
    if not b then
        b = CreateFrame("Button", nil, self)
        b:SetSize(18, 18)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture(SKULL_ICON)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.25)
        b:SetScript("OnEnter", TargetButton_OnEnter)
        b:SetScript("OnLeave", GameTooltip_Hide)
        -- the secure overlay takes the click; this only runs in combat
        b:SetScript("OnClick", function() ns.Print("can't target from here in combat.") end)
        self.tbtns[self.ntb] = b
    end
    b.row = row
    b:ClearAllPoints()
    b:Show()
    return b
end

function Section:Text(font, r, g, b)
    self.nt = self.nt + 1
    local fs = self.texts[self.nt]
    if not fs then
        fs = self:CreateFontString(nil, "OVERLAY")
        self.texts[self.nt] = fs
    end
    fs:SetFontObject(font or "GameFontHighlightSmall")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:ClearAllPoints()
    fs:SetWidth(0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    fs:Show()
    return fs
end

function Section:Slot(size)
    self.ns = self.ns + 1
    local s = self.slots[self.ns]
    if not s then
        s = ns.CreateSlot(self, size)
        self.slots[self.ns] = s
    end
    s:SetSize(size, size)
    s:ClearAllPoints()
    s.navigable = true
    return s
end

function Section:Tex()
    self.nx = self.nx + 1
    local t = self.texs[self.nx]
    if not t then
        t = self:CreateTexture(nil, "ARTWORK")
        self.texs[self.nx] = t
    end
    t:ClearAllPoints()
    t:Show()
    return t
end

local function NewSection(parent)
    local s = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    Flat(s, { 0.13, 0.13, 0.13 }, { 0, 0, 0 })
    s.title = s:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    s.title:SetPoint("TOPLEFT", 8, -7)
    s.rule = s:CreateTexture(nil, "ARTWORK")
    s.rule:SetColorTexture(1, 0.82, 0, 0.25)
    s.rule:SetHeight(1)
    s.rule:SetPoint("TOPLEFT", 6, -24)
    s.rule:SetPoint("TOPRIGHT", -6, -24)
    s.texts, s.slots, s.texs, s.btns, s.areas = {}, {}, {}, {}, {}
    for k, v in pairs(Section) do s[k] = v end
    return s
end

function UI:AcquireSection(title, y)
    self.nsec = self.nsec + 1
    local s = self.sections[self.nsec]
    if not s then
        s = NewSection(self.content)
        self.sections[self.nsec] = s
    end
    s:Reset()
    s.title:SetText(title)
    s:ClearAllPoints()
    s:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
    s:SetWidth(CW)
    s:Show()
    return s
end

function UI:ReleaseSections()
    for _, s in ipairs(self.sections) do s:Hide() end
    self.nsec = 0
end

local SECTION_TOP = 32
local SECTION_GAP = 8

local function Finish(s, cy, y)
    s:SetHeight(cy + 6)
    return y + cy + 6 + SECTION_GAP
end
-- for sections drawn by Boosts.lua
UI.Finish, UI.SECTION_TOP, UI.CW = Finish, SECTION_TOP, CW

---------------------------------------------------------------------------
-- Section builders
---------------------------------------------------------------------------
local ARROW = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up"

local function MadeText(r)
    if r.max > r.min then return r.min .. "-" .. r.max end
    return r.min
end

local function DistanceText(yards)
    if yards < 1000 then return string.format("%d yd", yards) end
    return string.format("%.1fk yd", yards / 1000)
end

local function ChanceText(c)
    if c >= 10 then return string.format("%.0f%%", c) end
    if c >= 1 then return string.format("%.1f%%", c) end
    return string.format("%.2f%%", c)
end

-- Skill colours like the profession window: orange (learn), yellow, green, grey.
local function SkillText(r)
    local parts = {}
    if r.learn then parts[#parts + 1] = "|cffff8040" .. r.learn .. "|r" end
    if r.yellow then parts[#parts + 1] = "|cffffff00" .. r.yellow .. "|r" end
    if r.yellow and r.grey then parts[#parts + 1] = "|cff40c040" .. math.floor((r.yellow + r.grey) / 2) .. "|r" end
    if r.grey then parts[#parts + 1] = "|cff808080" .. r.grey .. "|r" end
    if #parts == 0 then return nil end
    return "Skill  " .. table.concat(parts, "  ")
end

-- Forever has neither global; it has the modern C_SpellBook.
local KnowsSpell = IsPlayerSpell or IsSpellKnown or (C_SpellBook and C_SpellBook.IsSpellKnown)

-- Draws "Profession - Recipe" and "reagents -> product" at cy; returns new cy.
local function DrawRecipe(s, r, cy, currentID)
    local lbl = s:Text("GameFontHighlightSmall", 0.75, 0.75, 0.75)
    lbl:SetPoint("TOPLEFT", 10, -cy)
    local title = "|cffffd100" .. r.prof .. "|r  -  " .. (ns.SpellInfo(r.spell) or ("Spell " .. r.spell))
    if KnowsSpell then
        local ok, known = pcall(KnowsSpell, r.spell)
        if ok and known then title = title .. "  |cff40ff40(known)|r" end
    end
    lbl:SetText(title)
    local skill = SkillText(r)
    if skill then
        local st = s:Text("GameFontHighlightSmall", 0.6, 0.6, 0.6)
        st:SetPoint("TOPRIGHT", -10, -cy)
        st:SetJustifyH("RIGHT")
        st:SetText(skill)
    end
    cy = cy + 16
    local x = 10
    for _, rg in ipairs(r.reagents) do
        if x > CW - 90 then x = 10; cy = cy + 40 end
        local b = s:Slot(36)
        b:SetPoint("TOPLEFT", x, -cy)
        ns.SetSlot(b, "item:" .. rg[1], rg[2], nil, rg[1] == currentID)
        x = x + 40
    end
    local arrow = s:Tex()
    arrow:SetTexture(ARROW)
    arrow:SetSize(28, 28)
    arrow:SetPoint("TOPLEFT", x, -cy - 4)
    x = x + 32
    local p = s:Slot(36)
    p:SetPoint("TOPLEFT", x, -cy)
    if r.product then
        ns.SetSlot(p, "item:" .. r.product, MadeText(r), nil, r.product == currentID)
    else
        ns.SetSlotSpell(p, r.spell, r.prof, true, currentID == "spell:" .. r.spell)
    end
    return cy + 44
end

function UI:SectionCreatedBy(id, y)
    local list = ns.madeBy[id]
    if not list then return y end
    local s = self:AcquireSection("Created by (" .. #list .. ")", y)
    local cy = SECTION_TOP
    for _, idx in ipairs(list) do
        local r = ns.Recipe(idx)
        cy = DrawRecipe(s, r, cy, id)
        cy = self:DrawLearn(s, r, cy - 4) + 4
    end
    return Finish(s, cy - 4, y)
end

-- Recipe items (patterns, plans, formulas...) show the recipe they teach.
function UI:SectionTeaches(src, id, y)
    local idx = src.teaches and ns.bySpell[src.teaches]
    if not idx then return y end
    local s = self:AcquireSection("Teaches", y)
    return Finish(s, DrawRecipe(s, ns.Recipe(idx), SECTION_TOP, id) - 4, y)
end

function UI:SectionUsedIn(id, y)
    local list = ns.usedIn[id]
    if not list then return y end
    local s = self:AcquireSection("Used in (" .. #list .. ")", y)
    local groups, order = {}, {}
    for _, idx in ipairs(list) do
        local r = ns.Recipe(idx)
        if not groups[r.prof] then
            groups[r.prof] = {}
            order[#order + 1] = r.prof
        end
        table.insert(groups[r.prof], r)
    end
    table.sort(order)
    local itemName = ns.GetItemInfo(id) or "this item"
    local cy = SECTION_TOP
    for _, prof in ipairs(order) do
        local lbl = s:Text("GameFontNormalSmall", 1, 0.82, 0)
        lbl:SetPoint("TOPLEFT", 10, -cy)
        lbl:SetText(prof .. " (" .. #groups[prof] .. ")")
        cy = cy + 16
        local x = 10
        for _, r in ipairs(groups[prof]) do
            if x > CW - 46 then x = 10; cy = cy + 40 end
            local need = 1
            for _, rg in ipairs(r.reagents) do
                if rg[1] == id then need = rg[2] end
            end
            local extra = r.prof .. " - needs " .. need .. "x " .. itemName
            local b = s:Slot(36)
            b:SetPoint("TOPLEFT", x, -cy)
            if r.product then
                ns.SetSlot(b, "item:" .. r.product, MadeText(r), extra)
            else
                ns.SetSlotSpell(b, r.spell, extra, true)
            end
            x = x + 40
        end
        cy = cy + 44
    end
    return Finish(s, cy - 4, y)
end

-- Class spells that use the item as a reagent, one row per spell name
-- (ranks of the same spell are merged).
local function ClassText(classes)
    local out = {}
    for cls in classes:gmatch("[^,]+") do
        local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls])
            or (cls:sub(1, 1) .. cls:sub(2):lower())
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
        out[#out + 1] = c and string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), name) or name
    end
    return table.concat(out, ", ")
end

function UI:SectionReagentFor(id, y)
    local list = ns.reagentFor and ns.reagentFor[id]
    if not list then return y end
    local rows, byName = {}, {}
    for _, e in ipairs(list) do
        local name = ns.SpellInfo(e.spell) or ("Spell " .. e.spell)
        local row = byName[name]
        if not row then
            row = { name = name, spell = e.spell, classes = e.classes, min = e.count, max = e.count, ranks = 0 }
            byName[name] = row
            rows[#rows + 1] = row
        end
        row.ranks = row.ranks + 1
        row.min, row.max = math.min(row.min, e.count), math.max(row.max, e.count)
    end
    table.sort(rows, function(a, b)
        if a.classes ~= b.classes then return a.classes < b.classes end
        return a.name < b.name
    end)
    local s = self:AcquireSection("Reagent for spells (" .. #rows .. ")", y)
    local cy = SECTION_TOP
    for _, r in ipairs(rows) do
        local need = r.min == r.max and r.min or (r.min .. "-" .. r.max)
        local b = s:Slot(22)
        b:SetPoint("TOPLEFT", 10, -cy)
        ns.SetSlotSpell(b, r.spell, "needs " .. need)
        local t = s:Text("GameFontHighlight")
        t:SetPoint("LEFT", b, "RIGHT", 8, 0)
        t:SetText("|cffffd100" .. r.name .. "|r  |cff8c8c8c" .. need .. "x  -|r  " .. ClassText(r.classes)
            .. (r.ranks > 1 and ("  |cff8c8c8call " .. r.ranks .. " ranks|r") or ""))
        cy = cy + 26
    end
    return Finish(s, cy, y)
end

local RANK_COLOR = { Boss = "|cffff6040", Elite = "|cffffd100", ["Rare Elite"] = "|cffc0c0ff", Rare = "|cffc0c0ff" }

local function NpcText(row)
    local t = (RANK_COLOR[row.rank] or "|cffffffff") .. row.name .. "|r"
    local meta = {}
    if row.rank then meta[#meta + 1] = row.rank end
    if row.level then meta[#meta + 1] = "Lv " .. row.level end
    if row.zone then meta[#meta + 1] = row.zone end
    if #meta > 0 then t = t .. "  |cff8c8c8c" .. table.concat(meta, "  -  ") .. "|r" end
    return t
end

local function ObjectText(row)
    return row.name .. (row.zone and ("  |cff8c8c8c" .. row.zone .. "|r") or "")
end

-- "[24] Quest name  req 20 - Zone - Giver", greyed out when already done
local QUEST_STATUS = {
    done   = "|cff1eff00(completed)|r",
    ready  = "|cff80ff80(ready to turn in)|r",
    active = "|cff66bbff(in quest log)|r",
    todo   = "|cffd06060(not done)|r",
}

local function QuestReqText(row)
    local lvl = (type(row.level) == "number" and row.level > 0) and ("[" .. row.level .. "] ") or ""
    local meta = {}
    if type(row.reqLevel) == "number" and row.reqLevel > 0 then meta[#meta + 1] = "req " .. row.reqLevel end
    if row.zone then meta[#meta + 1] = row.zone end
    if row.pinName then meta[#meta + 1] = row.pinName end
    local tail = #meta > 0 and ("  |cff8c8c8c" .. table.concat(meta, "  -  ") .. "|r") or ""
    local status = QUEST_STATUS[row.status or (row.done and "done")]
    status = status and ("  " .. status) or ""
    if row.chainLen and not row.step then
        status = status .. "  |cffc09cffchain " .. row.chainPos .. "/" .. row.chainLen .. "|r"
    end
    if row.done then
        return "|cff7f7f7f" .. lvl .. row.name .. "|r" .. status .. tail
    end
    return "|cff8c8c8c" .. lvl .. "|r|cffffd100" .. row.name .. "|r" .. status .. tail
end

function UI:SectionQuestsScanning(src, y)
    if not src.questsScanning then return y end
    local s = self:AcquireSection("Required for quests", y)
    local t = s:Text("GameFontDisableSmall")
    t:SetPoint("TOPLEFT", 10, -SECTION_TOP)
    t:SetText("Scanning the quest database...")
    return Finish(s, SECTION_TOP + 16, y)
end

-- One text row with optional chance/distance and a map button on the right.
local function DrawRow(s, text, row, cy, left)
    left = left or 10
    local l = s:Text("GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", left, -cy - 2)
    l:SetWidth(CW - 140 - left)
    l:SetWordWrap(false)
    l:SetText(text)
    -- quest rows open the quest's own page
    -- creature rows open the creature's page (what it drops and sells)
    local target = row and not row.current
        and ((row.quest and ("quest:" .. row.quest)) or (row.kind == "npc" and row.id and ("npc:" .. row.id)))
    if target then
        local a = s:LinkArea(target, row)
        a:SetPoint("TOPLEFT", left - 4, -cy)
        a:SetSize(CW - 140 - left + 8, 18)
    end

    local right = 10
    if row and row.kind and ns.CanShowOnMap(row) then
        local b = s:MapButton(row)
        b:SetPoint("TOPRIGHT", -8, -cy)
        right = 32
    end
    -- creatures you fight: target and skull them (not vendors or quest givers)
    if row and row.kind == "npc" and row.drops and row.name then
        local t = s:TargetButton(row)
        t:SetPoint("TOPRIGHT", -right + 2, -cy)
        right = right + 22
    end
    local parts = {}
    if row and row.chance then parts[#parts + 1] = "|cffffd100" .. ChanceText(row.chance) .. "|r" end
    if row and row.dist then parts[#parts + 1] = "|cff8c8c8c" .. DistanceText(row.dist) .. "|r" end
    if #parts > 0 then
        local r = s:Text("GameFontHighlightSmall")
        r:SetPoint("TOPRIGHT", -right, -cy - 2)
        r:SetJustifyH("RIGHT")
        r:SetText(table.concat(parts, "   "))
    end
end

function UI:SectionRows(title, rows, total, fmt, y)
    if #rows == 0 then return y end
    total = total or #rows
    local s = self:AcquireSection(title .. " (" .. total .. ")", y)
    local cy = SECTION_TOP
    local anyChance = false
    for _, row in ipairs(rows) do
        if row.chance then anyChance = true end
        DrawRow(s, fmt(row), row, cy)
        cy = cy + 20
    end
    if total > #rows then
        local more = s:Text("GameFontDisableSmall")
        more:SetPoint("TOPLEFT", 10, -cy)
        more:SetText("...and " .. (total - #rows) .. " more")
        cy = cy + 16
    end
    if anyChance then
        local note = s:Text("GameFontDisableSmall")
        note:SetPoint("TOPRIGHT", -10, -cy - 2)
        note:SetText("drop chance from Questie (Wowhead data)")
        cy = cy + 16
    end
    return Finish(s, cy, y)
end

local function Coins(copper)
    local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetMoneyString
    if f then return f(copper) end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

-- "5s" or "1s 20c for 5": what a vendor asks for the item
local function BuyText(id)
    local price, count = ns.BuyPrice(id)
    if not price then return nil end
    return Coins(price) .. (count > 1 and (" for " .. count) or "")
end

-- "Learn from" lines under a recipe: recipe items (with their nearest vendor),
-- or the nearest profession trainers.
function UI:DrawLearn(s, r, cy)
    local ok, src = pcall(ns.LearnSources, r)
    if not ok or type(src) ~= "table" then return cy end
    local head = s:Text("GameFontDisableSmall")
    head:SetPoint("TOPLEFT", 10, -cy)
    if src.auto then
        head:SetText("Learned automatically with " .. r.prof .. ".")
        return cy + 18
    end
    head:SetText("Learn from")
    cy = cy + 14
    for _, e in ipairs(src.items) do
        local b = s:Slot(22)
        b:SetPoint("TOPLEFT", 10, -cy)
        ns.SetSlot(b, "item:" .. e.id)
        local name, _, q = ns.GetItemInfo(e.id)
        if not name then self.waitNames[e.id] = true end
        local hex = GetItemQualityColor and select(4, GetItemQualityColor(q or 1)) or "ffffffff"
        local text = "|c" .. hex .. (name or ("Item " .. e.id)) .. "|r"
        local row
        if e.vendor then
            row = e.vendor
            local price = BuyText(e.id)
            if price then text = text .. "  |cffffffff" .. price .. "|r" end
            text = text .. "  |cff8c8c8c-|r  Sold by " .. NpcText(row)
            if e.vendorsTotal > 1 then text = text .. "  |cff8c8c8c(+" .. (e.vendorsTotal - 1) .. " more)|r" end
        elseif e.dropsTotal > 0 then
            text = text .. "  |cff8c8c8c-  drops from " .. e.dropsTotal .. (e.dropsTotal == 1 and " source" or " sources") .. "|r"
        elseif e.quest then
            row = e.quest
            text = text .. "  |cff8c8c8c-|r  Quest reward: " .. QuestReqText(row)
            if e.questsTotal > 1 then text = text .. "  |cff8c8c8c(+" .. (e.questsTotal - 1) .. " more)|r" end
        end
        DrawRow(s, text, row, cy + 2, 38)
        cy = cy + 26
    end
    if src.trainer then
        if #src.trainers == 0 then
            local t = s:Text("GameFontHighlightSmall", 0.75, 0.75, 0.75)
            t:SetPoint("TOPLEFT", 10, -cy - 2)
            t:SetText(r.prof .. " trainer" .. (src.trainersScanning and "  |cff8c8c8c(finding trainers...)|r" or ""))
            cy = cy + 20
        end
        for _, row in ipairs(src.trainers) do
            local text = "|cffffffff" .. row.name .. "|r"
            if row.title then text = text .. "  |cffffd100<" .. row.title .. ">|r" end
            if row.zone then text = text .. "  |cff8c8c8c" .. row.zone .. "|r" end
            DrawRow(s, text, row, cy)
            cy = cy + 20
        end
        if (src.trainersTotal or 0) > #src.trainers then
            local more = s:Text("GameFontDisableSmall")
            more:SetPoint("TOPLEFT", 10, -cy)
            more:SetText("...and " .. (src.trainersTotal - #src.trainers) .. " more trainers")
            cy = cy + 16
        end
    end
    return cy + 4
end

function UI:SectionContainers(src, y)
    if #src.containers == 0 then return y end
    local s = self:AcquireSection("Contained in (" .. #src.containers .. ")", y)
    local cy, x = SECTION_TOP, 10
    for _, cid in ipairs(src.containers) do
        if x > CW - 46 then x = 10; cy = cy + 40 end
        local b = s:Slot(36)
        b:SetPoint("TOPLEFT", x, -cy)
        ns.SetSlot(b, "item:" .. cid)
        x = x + 40
    end
    return Finish(s, cy + 40, y)
end

local BIND = {
    [1] = ITEM_BIND_ON_PICKUP or "Binds when picked up",
    [2] = ITEM_BIND_ON_EQUIP or "Binds when equipped",
    [3] = ITEM_BIND_ON_USE or "Binds when used",
    [4] = ITEM_BIND_QUEST or "Quest Item",
}

-- Forever has the modern C_CurrencyInfo.GetCoinTextureString; the global
-- GetCoinTextureString from Classic does not exist there.
local function CoinText(copper)
    local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetMoneyString
    if f then return f(copper) end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function AuctionPrice(link)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.GetAuctionPriceByItemLink) then return nil end
    local ok, price = pcall(api.GetAuctionPriceByItemLink, ADDON, link)
    if ok and type(price) == "number" and price > 0 then return price end
end

function UI:SectionProperties(link, id, info, y)
    local _, _, q, ilvl, req, itype, isub, stack, equip, _, sell, _, _, bind = unpack(info)
    local rows = {}
    local function row(k, v, r, g, b)
        if v ~= nil and v ~= "" then rows[#rows + 1] = { k, tostring(v), r, g, b } end
    end

    if q then
        local r, g, b = QualityColor(q)
        row("Quality", _G["ITEM_QUALITY" .. q .. "_DESC"] or q, r, g, b)
    end
    if itype then row("Type", (isub and isub ~= itype) and (itype .. " / " .. isub) or itype) end
    if equip and equip ~= "" then row("Slot", _G[equip] or equip) end
    if ilvl and ilvl > 0 then row("Item level", ilvl) end
    if req and req > 0 then row("Requires level", req) end
    if stack then row("Stack size", stack) end
    if bind and BIND[bind] then row("Binding", BIND[bind]) end
    row("Vendor price", (sell and sell > 0) and CoinText(sell) or "Cannot be sold to vendors")
    local ah = AuctionPrice(link)
    if ah then row("Auction (Auctionator)", CoinText(ah)) end
    local bags, total = ns.GetItemCount(id) or 0, ns.GetItemCount(id, true) or 0
    row("You own", total > bags and (bags .. " in bags, " .. total .. " incl. bank") or bags)
    row("Item ID", id, 0.6, 0.6, 0.6)

    local s = self:AcquireSection("Properties", y)
    local cy = SECTION_TOP
    for _, rw in ipairs(rows) do
        local k = s:Text("GameFontHighlightSmall", 0.6, 0.6, 0.6)
        k:SetPoint("TOPLEFT", 10, -cy)
        k:SetText(rw[1])
        local v = s:Text("GameFontHighlightSmall", rw[3] or 1, rw[4] or 1, rw[5] or 1)
        v:SetPoint("TOPLEFT", 150, -cy)
        v:SetWidth(CW - 160)
        v:SetText(rw[2])
        cy = cy + math.max(16, v:GetStringHeight() + 4)
    end
    if not ns.HasQuestieDB() then
        local hint = s:Text("GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", 10, -cy - 4)
        hint:SetWidth(CW - 20)
        hint:SetJustifyH("LEFT")
        hint:SetText("Enable QuestieDB (installed with Questie) to see drops, vendors and quests.")
        cy = cy + 20
    end
    return Finish(s, cy, y)
end

local scanTip = CreateFrame("GameTooltip", "RonisItemPediaScanTip", UIParent, "GameTooltipTemplate")

local function ScanTooltip(link)
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetHyperlink(link)
    local out = {}
    for i = 2, scanTip:NumLines() do
        local L = _G["RonisItemPediaScanTipTextLeft" .. i]
        local R = _G["RonisItemPediaScanTipTextRight" .. i]
        local lt = L and L:GetText()
        local rt = R and R:IsShown() and R:GetText()
        if rt == "" then rt = nil end
        if (lt and lt ~= "") or rt then
            out[#out + 1] = {
                text = lt or "", r = { L:GetTextColor() },
                right = rt, rr = rt and { R:GetTextColor() },
            }
        end
    end
    scanTip:Hide()
    return out
end

function UI:SectionTooltip(link, y)
    local lines = ScanTooltip(link)
    if #lines == 0 then return y end
    local s = self:AcquireSection("Description", y)
    local cy = SECTION_TOP
    for _, ln in ipairs(lines) do
        local l = s:Text("GameFontHighlightSmall", ln.r[1], ln.r[2], ln.r[3])
        l:SetPoint("TOPLEFT", 10, -cy)
        l:SetWidth(ln.right and (CW - 130) or (CW - 20))
        l:SetText(ln.text)
        if ln.right then
            local r = s:Text("GameFontHighlightSmall", ln.rr[1], ln.rr[2], ln.rr[3])
            r:SetPoint("TOPRIGHT", -10, -cy)
            r:SetJustifyH("RIGHT")
            r:SetText(ln.right)
        end
        cy = cy + math.max(14, l:GetStringHeight() + 3)
    end
    return Finish(s, cy, y)
end

---------------------------------------------------------------------------
-- Window construction
---------------------------------------------------------------------------
local function NavButton(parent, kind)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(26, 26)
    local base = "Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-"
    b:SetNormalTexture(base .. "Up")
    b:SetPushedTexture(base .. "Down")
    b:SetDisabledTexture(base .. "Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    return b
end

local function MakeTab(parent, name, i)
    local w = (LW - 16 - 8) / #TABS
    local t = CreateFrame("Button", nil, parent, "BackdropTemplate")
    t:SetSize(w, 20)
    t:SetPoint("TOPLEFT", 8 + (i - 1) * (w + 4), -36)
    Flat(t, { 0.1, 0.1, 0.1 }, { 0, 0, 0 })
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.text:SetPoint("CENTER")
    t.text:SetText(name)
    t.tabName = name
    t:SetScript("OnClick", function()
        ns.db.tab = name
        if name == "Boosts" then
            ns.Open("boosts:")
        elseif name == "Quests" then
            ns.Open("quests:")
        else
            UI:RefreshList()
        end
    end)
    return t
end

---------------------------------------------------------------------------
-- Like the world map: while you move and the mouse is not over the window
-- (or one of its side panels), the window fades so you can see past it.
-- Standing still or hovering it, it is solid again.
---------------------------------------------------------------------------
local FADED, FADE_SPEED = 0.35, 4 -- alpha while moving; alpha change per second
-- Frames beside the window: hovering one keeps the window solid.
local HOVER_FRAMES = { "RonisItemPediaBrowsePanel", "RonisItemPediaCharsPanel", "RonisItemPediaPopup" }

local function PlayerMoving()
    if IsPlayerMoving then return IsPlayerMoving() and true or false end
    return (GetUnitSpeed and (GetUnitSpeed("player") or 0) > 0) or false
end

local function Hovered(f)
    if f:IsMouseOver() then return true end
    for _, name in ipairs(HOVER_FRAMES) do
        local p = _G[name]
        if p and p:IsShown() and p:IsMouseOver() then return true end
    end
    return false
end

function UI.FadeWhileMoving(f)
    local alpha = 1
    f:HookScript("OnUpdate", function(self, elapsed)
        local target = (PlayerMoving() and not Hovered(self)) and FADED or 1
        if alpha == target then return end
        local step = (elapsed or 0) * FADE_SPEED
        if alpha < target then alpha = math.min(target, alpha + step) else alpha = math.max(target, alpha - step) end
        self:SetAlpha(alpha)
    end)
    f:HookScript("OnShow", function(self)
        -- opening it while running: start solid, then fade
        alpha = 1
        self:SetAlpha(1)
    end)
end

function UI:Create()
    if self.frame then return end

    local f = CreateFrame("Frame", "RonisItemPediaFrame", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(FW, FH)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetBackdrop({
        bgFile = WHITE,
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.08, 0.08, 0.08, 0.97)
    f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    local pos = ns.db.pos
    if pos then f:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3]) else f:SetPoint("CENTER") end
    f:Hide()
    tinsert(UISpecialFrames, "RonisItemPediaFrame") -- Escape closes it
    -- Mouse buttons 4/5 go back and forward anywhere over the window. Rows,
    -- icons and scroll frames take the click before the window would see it,
    -- so listen to every mouse press while the window is open instead.
    f:SetScript("OnEvent", function(self, event, button)
        if event ~= "GLOBAL_MOUSE_DOWN" or not self:IsMouseOver() then return end
        if button == "Button4" then UI:Back() elseif button == "Button5" then UI:Forward() end
    end)
    f:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    f:SetScript("OnHide", function(self)
        pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN")
        GameTooltip:Hide()
    end)
    UI.FadeWhileMoving(f)

    -- Title bar (drag handle) -------------------------------------------------
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 6, -6)
    bar:SetPoint("TOPRIGHT", -6, -6)
    bar:SetHeight(24)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local p, _, _, x, y = f:GetPoint()
        ns.db.pos = { p, x, y }
        -- the filter panels flip sides near the screen edge
        if ns.Browse then ns.Browse:Anchor() end
    end)

    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 6, 0)
    title:SetText(ns.TITLE)
    -- the version beside it, small and grey
    local version = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    version:SetPoint("LEFT", title, "RIGHT", 6, 0)
    version:SetText(ns.Version() or "")
    self.version = version

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -1, -1)

    self.fwd = NavButton(f, "Next")
    self.fwd:SetPoint("RIGHT", close, "LEFT", -2, 0)
    self.fwd:SetScript("OnClick", function() UI:Forward() end)
    self.back = NavButton(f, "Prev")
    self.back:SetPoint("RIGHT", self.fwd, "LEFT", 0, 0)
    self.back:SetScript("OnClick", function() UI:Back() end)
    -- the title bar (a drag handle that takes the mouse) spans the whole top;
    -- keep the buttons above it so their clicks reach them
    for _, b in ipairs({ close, self.fwd, self.back }) do b:SetFrameLevel(bar:GetFrameLevel() + 2) end

    -- Factorio-style grooved drag filler between the title and the buttons
    for i, off in ipairs({ -3, 3 }) do
        local g = bar:CreateTexture(nil, "ARTWORK")
        g:SetColorTexture(i == 1 and 0.28 or 0.02, i == 1 and 0.28 or 0.02, i == 1 and 0.28 or 0.02, 1)
        g:SetHeight(2)
        g:SetPoint("LEFT", title, "RIGHT", 12, off)
        g:SetPoint("RIGHT", self.back, "LEFT", -8, off)
        local g2 = bar:CreateTexture(nil, "ARTWORK")
        g2:SetColorTexture(0.02, 0.02, 0.02, 1)
        g2:SetHeight(1)
        g2:SetPoint("TOPLEFT", g, "BOTTOMLEFT")
        g2:SetPoint("TOPRIGHT", g, "BOTTOMRIGHT")
    end

    -- Left panel: search, tabs, item grid ----------------------------------
    local left = CreateFrame("Frame", nil, f, "BackdropTemplate")
    left:SetPoint("TOPLEFT", PAD, -34)
    left:SetPoint("BOTTOMLEFT", PAD, PAD)
    left:SetWidth(LW)
    Flat(left, { 0.03, 0.03, 0.03, 0.9 }, { 0, 0, 0 })

    local search = CreateFrame("EditBox", "RonisItemPediaSearch", left, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", 14, -8)
    search:SetSize(LW - 24, 20)
    search:SetAutoFocus(false)
    search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    search.hint:SetPoint("LEFT", 2, 0)
    search.hint:SetText("Search any item: name or ID...")
    search:SetScript("OnTextChanged", function(eb)
        eb.hint:SetShown(eb:GetText() == "" and not eb:HasFocus())
        -- on the Boosts tab the search box picks the class and level of the page
        -- and on the Quests tab it searches quests too
        local page = UI.stack[UI.pos]
        if (ns.db.tab == "Boosts" and type(page) == "string" and page:match("^boosts:")) or (ns.db.tab == "Quests" and page == "quests:") then
            UI:Render()
        else
            UI:RefreshList()
        end
    end)
    search:SetScript("OnEditFocusGained", function(eb) eb.hint:Hide() end)
    search:SetScript("OnEditFocusLost", function(eb) eb.hint:SetShown(eb:GetText() == "") end)
    search:SetScript("OnEscapePressed", search.ClearFocus)
    search:SetScript("OnEnterPressed", function(eb)
        local txt = strtrim(eb:GetText())
        eb:ClearFocus()
        if tonumber(txt) then
            ns.Open("item:" .. tonumber(txt))
        elseif UI.firstResult then
            ns.Open(UI.firstResult)
        elseif txt ~= "" then
            local link = ns.Normalize(txt)
            if link then ns.Open(link) end
        end
    end)
    self.search = search

    self.tabs = {}
    local validTab = false
    for i, name in ipairs(TABS) do
        self.tabs[i] = MakeTab(left, name, i)
        if name == ns.db.tab then validTab = true end
    end
    if not validTab then ns.db.tab = TABS[1] end

    local ls = CreateFrame("ScrollFrame", "RonisItemPediaListScroll", left, "UIPanelScrollFrameTemplate")
    ls:SetPoint("TOPLEFT", 6, -62)
    ls:SetPoint("BOTTOMRIGHT", -26, 6)
    local lc = CreateFrame("Frame", nil, ls)
    lc:SetSize(LW - 32, 1)
    ls:SetScrollChild(lc)
    self.listChild = lc
    self.listEmpty = lc:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    self.listEmpty:SetPoint("TOP", 0, -20)
    self.listEmpty:SetWidth(LW - 50)
    self.listMore = lc:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    self.listMore:SetWidth(LW - 50)
    self.moreButton = CreateFrame("Button", nil, lc, "UIPanelButtonTemplate")
    self.moreButton:SetSize(160, 22)
    self.moreButton:SetScript("OnClick", function()
        ns.Browse:ShowMore()
        UI:RefreshList()
    end)
    self.moreButton:Hide()

    -- Right panel: header + scrolling sections -------------------------------
    local right = CreateFrame("Frame", nil, f, "BackdropTemplate")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    Flat(right, { 0.03, 0.03, 0.03, 0.9 }, { 0, 0, 0 })

    local hdr = ns.CreateSlot(right, 48)
    hdr:SetPoint("TOPLEFT", 8, -8)
    hdr.navigable = false
    self.hdrSlot = hdr
    self.hdrName = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    self.hdrName:SetPoint("TOPLEFT", hdr, "TOPRIGHT", 10, -4)
    self.hdrName:SetPoint("RIGHT", right, "RIGHT", -10, 0)
    self.hdrName:SetJustifyH("LEFT")
    self.hdrName:SetWordWrap(false)
    self.hdrSub = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.hdrSub:SetPoint("TOPLEFT", self.hdrName, "BOTTOMLEFT", 0, -6)
    self.hdrSub:SetTextColor(0.7, 0.7, 0.7)
    local rule = right:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(1, 0.82, 0, 0.3)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 6, -64)
    rule:SetPoint("TOPRIGHT", -6, -64)

    self.empty = right:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    self.empty:SetPoint("CENTER", 0, 20)
    self.empty:SetText("Alt + Left-Click any item\nto inspect it here.")

    local sf = CreateFrame("ScrollFrame", "RonisItemPediaDetailScroll", right, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 6, -70)
    sf:SetPoint("BOTTOMRIGHT", -26, 6)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(CW, 1)
    sf:SetScrollChild(content)
    self.scroll, self.content = sf, content
end

---------------------------------------------------------------------------
-- Left list
---------------------------------------------------------------------------
local function SortByQualityName(list)
    local meta = {}
    for _, l in ipairs(list) do
        local n, _, q = ns.GetItemInfo(l)
        meta[l] = { q or -1, n or "~" }
    end
    table.sort(list, function(a, b)
        local A, B = meta[a], meta[b]
        if A[1] ~= B[1] then return A[1] > B[1] end
        return A[2] < B[2]
    end)
end

function UI:GatherList()
    local tab, list, seen = ns.db.tab, {}, {}
    self.listExtra = {}
    self.listHeads = nil -- { [index] = group header } (Boosts)
    self.browseMore = nil
    if tab == "Browse" then
        -- every item already: the search box only narrows the filtered list
        local links, more = ns.Browse:Links(self.search:GetText())
        self.browseMore = more > 0 and more or nil
        self.searchMore = nil
        return links
    end
    local function add(link, extra)
        local id = ns.ItemID(link)
        if id and not seen[id] then
            seen[id] = true
            list[#list + 1] = link
            self.listExtra[link] = extra
        end
    end
    -- groups under a header in the list (Quests): { [link] = group } and the
    -- header of each group; search matches from elsewhere go under [0]
    local groupOf, groupHeads = {}, nil
    if tab == "Bags" then
        for bag = 0, NUM_BAG_SLOTS or 4 do
            for slot = 1, ns.GetContainerNumSlots(bag) or 0 do
                add(ns.GetContainerItemLink(bag, slot))
            end
        end
        SortByQualityName(list)
    elseif tab == "Quests" then
        -- items your current quests ask for: first the ones you could buy or
        -- be sent, then the quest items only you can get (loot, quest givers)
        local Alts = ns.Alts
        local own = {}
        local meShown = not (Alts and Alts.Key() and not Alts:Shown(Alts.Key()))
        for _, e in ipairs((meShown and ns.QuestLogItems) and ns.QuestLogItems() or {}) do
            local link, extra = "item:" .. e.id, "Needed for: " .. table.concat(e.quests, ", ")
            if ns.IsTradable(e.id) then
                add(link, extra)
                groupOf[link] = 1
            elseif ns.ItemMeta(e.id) or ns.GetItemInfo(e.id) then
                own[#own + 1] = { link, extra }
            end
        end
        for _, o in ipairs(own) do
            add(o[1], o[2])
            groupOf[o[1]] = 2
        end
        groupHeads = {
            [1] = "Tradable  |cff8c8c8cbuy or have them mailed|r",
            [2] = "Not tradable  |cff8c8c8cget them yourself|r",
            [0] = "Other items  |cff8c8c8cfrom the search|r",
        }
        -- then the tradable items your other characters' quests need
        for i, c in ipairs(Alts and Alts:List() or {}) do
            if not c.me and Alts:Shown(c.key) then
                local g = 10 + i
                groupHeads[g] = Alts:NameText(c) .. "  |cff8c8c8ctradable, for their quests|r"
                for _, e in ipairs(Alts:TradableOf(c)) do
                    local link = "item:" .. e.id
                    local extra = "Needed by " .. c.name .. " for: " .. table.concat(e.quests or {}, ", ")
                    if seen[e.id] then
                        -- already listed: name this character too
                        self.listExtra[link] = (self.listExtra[link] or "") .. "\n" .. extra
                    else
                        add(link, extra)
                        groupOf[link] = g
                    end
                end
            end
        end
    elseif tab == "Recent" then
        for _, l in ipairs(ns.db.history) do add(l) end
    end

    -- Search: matches in this tab first, then every other item in the game.
    self.searchMore = nil
    local query = strtrim(self.search:GetText() or ""):lower()
    if query ~= "" then
        local filtered = {}
        local num = tonumber(query)
        for _, l in ipairs(list) do
            local id = ns.ItemID(l)
            local n = ns.GetItemInfo(l) or (ns.ItemMeta and ns.ItemMeta(id))
            if (num and id == num) or (not num and n and n:lower():find(query, 1, true)) then
                filtered[#filtered + 1] = l
            end
        end
        list, seen = {}, {}
        for _, l in ipairs(filtered) do add(l, self.listExtra[l]) end
        if num then
            if ns.ItemMeta(num) or ns.GetItemInfo(num) then add("item:" .. num) end
        elseif ns.SearchItems then
            local ids, total = ns.SearchItems(query, SEARCH_LIMIT)
            for _, id in ipairs(ids) do add("item:" .. id) end
            if total and total > #ids then self.searchMore = total - #ids end
        end
    end
    -- a header where the group changes (the list is in group order)
    if groupHeads then
        local heads, last = {}, nil
        for i, l in ipairs(list) do
            local g = groupOf[l] or 0
            if g ~= last then heads[i], last = groupHeads[g], g end
        end
        self.listHeads = heads
    end
    return list
end

local EMPTY_TEXT = {
    Bags = "Your bags are empty.",
    Quests = "No items needed by the quests in your quest log.",
    Recent = "Items you inspect show up here.",
    Browse = "Nothing matches these filters.",
    Boosts = "Nothing for this class and level.",
}
local SEARCH_HINT = {
    Browse = "Filter these results: name or ID...",
    Boosts = "Level, class or kind: 40, mage 40, kit...",
    Quests = "Find a quest or item by name...",
}

function UI:RefreshList()
    if not (self.frame and self.frame:IsShown()) then return end
    for _, t in ipairs(self.tabs) do
        local on = t.tabName == ns.db.tab
        t:SetBackdropColor(on and 0.22 or 0.1, on and 0.22 or 0.1, on and 0.22 or 0.1, 1)
        t.text:SetTextColor(on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
    end

    local browsing = ns.db.tab == "Browse"
    local boosting = ns.db.tab == "Boosts"
    if browsing then ns.Browse:ShowPanel() else ns.Browse:HidePanel() end
    if ns.db.tab == "Quests" then ns.Alts:ShowPanel() else ns.Alts:HidePanel() end
    self.search.hint:SetText(SEARCH_HINT[ns.db.tab] or "Search any item: name or ID...")

    -- the Boosts tab lists its pages instead of items (Boosts.lua)
    if boosting then
        for _, b in ipairs(self.listSlots) do b:Hide() end
        for _, h in ipairs(self.listHeadTexts or {}) do h:Hide() end
        self.listMore:Hide()
        self.moreButton:Hide()
        self.listEmpty:Hide()
        self.firstResult = nil
        local h = ns.Boosts:DrawList(self.listChild, LW - 32, self.stack[self.pos])
        self.listChild:SetHeight(math.max(1, h))
        return
    end
    ns.Boosts:HideList()
    local list = self:GatherList()
    self.firstResult = list[1]
    local curKey = ns.LinkKey(self.stack[self.pos])
    local x0 = (LW - 32 - COLS * CELL) / 2 + 2
    local heads, nh = self.listHeads, 0
    self.listHeadTexts = self.listHeadTexts or {}
    local y, col = 0, 0
    for i, link in ipairs(list) do
        local b = self.listSlots[i]
        if not b then
            b = ns.CreateSlot(self.listChild, 38)
            self.listSlots[i] = b
        end
        -- a group header starts a new row
        if heads and heads[i] then
            if col > 0 then y, col = y + CELL, 0 end
            nh = nh + 1
            local h = self.listHeadTexts[nh]
            if not h then
                h = self.listChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                h:SetJustifyH("LEFT")
                h:SetWordWrap(false)
                h:SetWidth(LW - 40)
                self.listHeadTexts[nh] = h
            end
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", x0, -y - 4)
            h:SetText(heads[i])
            h:Show()
            y = y + LIST_HEAD
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x0 + col * CELL, -y)
        col = col + 1
        if col == COLS then y, col = y + CELL, 0 end
        local spell = link:match("^spell:(%d+)")
        if spell then
            ns.SetSlotSpell(b, tonumber(spell), nil, true, ns.LinkKey(link) == curKey)
        else
            local id = ns.ItemID(link)
            local count = ns.db.tab == "Bags" and ns.GetItemCount(id) or nil
            ns.SetSlot(b, link, count, self.listExtra and self.listExtra[link], id == curKey,
                (browsing or boosting) and ns.Browse:Quality(id) or nil)
        end
    end
    for i = #list + 1, #self.listSlots do self.listSlots[i]:Hide() end
    for i = nh + 1, #self.listHeadTexts do self.listHeadTexts[i]:Hide() end
    if col > 0 then y = y + CELL end
    self.listMore:ClearAllPoints()
    self.listMore:SetPoint("TOP", 0, -y - 4)
    self.listMore:SetText(self.searchMore and ("...and " .. self.searchMore .. " more, type more letters") or "")
    self.listMore:SetShown(self.searchMore ~= nil)
    self.moreButton:ClearAllPoints()
    self.moreButton:SetPoint("TOP", 0, -y - 2)
    self.moreButton:SetText(self.browseMore and ("Show more (" .. self.browseMore .. " left)") or "")
    self.moreButton:SetShown(self.browseMore ~= nil)
    self.listChild:SetHeight(math.max(1, y + ((self.searchMore or self.browseMore) and 28 or 0)))

    local query = self.search:GetText() or ""
    self.listEmpty:SetText((query ~= "" and not browsing and not boosting) and "No matches." or EMPTY_TEXT[ns.db.tab])
    self.listEmpty:SetShown(#list == 0)
end

---------------------------------------------------------------------------
-- Detail rendering & navigation
---------------------------------------------------------------------------
function UI:Render()
    if not self.frame then return end
    local link = self.stack[self.pos]
    self.back:SetEnabled(self.pos > 1)
    self.fwd:SetEnabled(self.pos < #self.stack)
    self:ReleaseSections()
    if link ~= self.renderedLink then
        self.scroll:SetVerticalScroll(0) -- keep scroll position on in-place refreshes
        self.renderedLink = link
    end
    self.pending = nil
    self.waitNames = {}
    -- the Boosts pages narrow the subtitle for their dropdowns
    if ns.Boosts then ns.Boosts:ShowBar(false) end
    self.hdrSub:SetWidth(0)
    self.hdrSub:SetWordWrap(true)

    if not link then
        self.hdrSlot:Hide()
        self.hdrName:SetText("")
        self.hdrSub:SetText("")
        self.empty:Show()
        self:RefreshList()
        return
    end
    self.empty:Hide()

    local spell = link:match("^spell:(%d+)")
    if spell then
        self:RenderSpell(tonumber(spell))
        self:RefreshList()
        return
    end
    if link == "boosts:" or ns.Boosts.ViewOf(link) then
        local ok, err = pcall(self.RenderBoosts, self)
        if not ok then print("|cffff8c1aRoni's ItemPedia|r: could not draw the boosts: " .. tostring(err)) end
        self:RefreshList()
        return
    end
    local quest = link:match("^quest:(%d+)")
    if quest or link == "quests:" then
        local ok, err
        if quest then ok, err = pcall(self.RenderQuest, self, tonumber(quest))
        else ok, err = pcall(self.RenderQuestList, self) end
        if not ok then print("|cffff8c1aRoni's ItemPedia|r: could not draw the quest page: " .. tostring(err)) end
        self:RefreshList()
        return
    end
    local faction = link:match("^faction:(%d+)")
    if faction then
        local ok, err = pcall(self.RenderFaction, self, tonumber(faction))
        if not ok then print("|cffff8c1aRoni's ItemPedia|r: could not draw the faction page: " .. tostring(err)) end
        self:RefreshList()
        return
    end
    local npc = link:match("^npc:(%d+)")
    if npc then
        local ok, err = pcall(self.RenderNpc, self, tonumber(npc))
        if not ok then print("|cffff8c1aRoni's ItemPedia|r: could not draw the creature page: " .. tostring(err)) end
        self:RefreshList()
        return
    end

    local id = ns.ItemID(link)
    local info = { ns.GetItemInfo(link) }
    local name, full, q = info[1], info[2], info[3]
    ns.SetSlot(self.hdrSlot, full or link)

    local loaded = name ~= nil
    if loaded then
        self.hdrName:SetText(name)
        self.hdrName:SetTextColor(QualityColor(q))
        local sub = info[7] and info[7] ~= "" and info[7] or (info[6] or "")
        if info[9] and info[9] ~= "" and _G[info[9]] then sub = sub .. "  -  " .. _G[info[9]] end
        if info[4] and info[4] > 0 then sub = sub .. "  -  Item Level " .. info[4] end
        self.hdrSub:SetText(sub)
    else
        -- The server has not sent this item yet (or never will: Questie lists
        -- some items this client does not have). Draw what we know anyway and
        -- redraw when the item info arrives.
        self.pending = id
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        local mName, mQuality = ns.ItemMeta(id)
        local fallback = mName or (ns.QuestieItemName and ns.QuestieItemName(id))
        self.hdrName:SetText(fallback or ("Item " .. id))
        if mQuality then self.hdrName:SetTextColor(QualityColor(mQuality)) else self.hdrName:SetTextColor(0.6, 0.6, 0.6) end
        self.hdrSub:SetText(mName and ("Item " .. id .. "  -  retrieving item info...")
            or ("Item " .. id .. "  -  not in the WoW: Forever item data"))
    end

    local y = 0
    local ok, src = pcall(ns.GetSources, id)
    if not ok or type(src) ~= "table" then
        src = { drops = {}, objects = {}, containers = {}, vendors = {}, quests = {} }
    end
    -- quest rows on this page, to redraw it when one of them changes status
    local questRows = {}
    for _, list in ipairs({ src.requiredFor or {}, src.quests or {} }) do
        for _, row in ipairs(list) do
            if row.quest then questRows[#questRows + 1] = row end
        end
    end
    self.questRows = { link = self.stack[self.pos], rows = questRows }
    -- One broken section must not hide the ones after it: run each in pcall
    -- and report the error once per item in chat.
    local reported = false
    local function Draw(fn, ...)
        local n = select("#", ...)
        local args = { ... }
        args[n + 1] = y
        local ok, res = pcall(fn, self, unpack(args, 1, n + 1))
        if ok and type(res) == "number" then
            y = res
        elseif not ok and not reported then
            reported = true
            print("|cffff8c1aRoni's ItemPedia|r: could not draw part of item " .. tostring(id) .. ": " .. tostring(res))
        end
    end
    Draw(self.SectionAlternatives, link)
    Draw(self.SectionCreatedBy, id)
    Draw(self.SectionTeaches, src, id)
    Draw(self.SectionUsedIn, id)
    Draw(self.SectionReagentFor, id)
    Draw(self.SectionRows, "Required for quests", src.requiredFor or {}, src.requiredForTotal, QuestReqText)
    Draw(self.SectionQuestsScanning, src)
    Draw(self.SectionRows, "Dropped by", src.drops or {}, src.dropsTotal, NpcText)
    Draw(self.SectionContainers, src)
    Draw(self.SectionRows, "Gathered from", src.objects or {}, src.objectsTotal, ObjectText)
    local price = BuyText(id)
    Draw(self.SectionRows, "Sold by", src.vendors or {}, src.vendorsTotal, NpcText)
    if price and src.vendors and #src.vendors > 0 then
        local s = self.sections[self.nsec]
        s.title:SetText(s.title:GetText() .. "  |cffffffff" .. price .. "|r")
    end
    Draw(self.SectionRows, "Quest reward", src.quests or {}, src.questsTotal, QuestReqText)
    if loaded then
        Draw(self.SectionProperties, link, id, info)
        Draw(self.SectionTooltip, full or link)
    end
    self.content:SetHeight(math.max(1, y))
    self:RefreshList()
end

-- A profession spell that makes no item (enchants): the recipe, where to
-- learn it and the spell's own description.
function UI:SectionRecipe(r, y)
    local s = self:AcquireSection("Recipe", y)
    local cy = DrawRecipe(s, r, SECTION_TOP, "spell:" .. r.spell)
    cy = self:DrawLearn(s, r, cy - 4) + 4
    return Finish(s, cy - 4, y)
end

function UI:RenderSpell(spellID)
    local name = ns.SpellInfo(spellID)
    ns.SetSlotSpell(self.hdrSlot, spellID)
    self.hdrName:SetText(name or ("Spell " .. spellID))
    self.hdrName:SetTextColor(1, 0.82, 0)
    local idx = ns.bySpell[spellID]
    local r = idx and ns.Recipe(idx)
    local sub = r and (r.prof .. (r.product and " recipe" or " formula")) or ("Spell " .. spellID)
    if r and r.learn then sub = sub .. "  -  Skill " .. r.learn end
    self.hdrSub:SetText(sub)

    local y = 0
    local function Draw(fn, ...)
        local ok, res = pcall(fn, self, ...)
        if ok and type(res) == "number" then
            y = res
        elseif not ok then
            print("|cffff8c1aRoni's ItemPedia|r: could not draw part of spell " .. spellID .. ": " .. tostring(res))
        end
    end
    if r then Draw(self.SectionRecipe, r, y) end
    Draw(function(ui) return ui:SectionAlternatives("spell:" .. spellID, y) end)
    Draw(function(ui) return ui:SectionTooltip("spell:" .. spellID, y) end)
    self.content:SetHeight(math.max(1, y))
end

---------------------------------------------------------------------------
-- Quest pages: "quest:<id>" for one quest, "quests:" for the quest search
---------------------------------------------------------------------------
local QUEST_ICON = "Interface\\GossipFrame\\AvailableQuestIcon"

local function QuestHeader(self, title, sub)
    local hdr = self.hdrSlot
    hdr.link, hdr.tipLink, hdr.label, hdr.extra = nil, nil, title, nil
    hdr.icon:SetTexture(QUEST_ICON)
    hdr.count:SetText("")
    SetBorder(hdr, nil, false)
    hdr:Show()
    self.hdrName:SetText(title)
    self.hdrName:SetTextColor(1, 0.82, 0)
    self.hdrSub:SetText(sub or "")
end

-- remembered so a quest log change can redraw the page
local function KeepQuestRows(self, ...)
    local rows = {}
    for _, list in ipairs({ ... }) do
        for _, row in ipairs(list) do
            if row.quest then rows[#rows + 1] = row end
        end
    end
    self.questRows = { link = self.stack[self.pos], rows = rows }
end

local function StepText(row)
    local text = QuestReqText(row)
    local n = "|cff8c8c8c" .. row.step .. ".|r  "
    if row.current then return "|cffffffff>|r " .. n .. text end
    return "   " .. n .. text
end

local function QuestRowsSection(self, title, rows, fmt, total, y)
    if #rows == 0 then return y end
    return self:SectionRows(title, rows, total or #rows, fmt or QuestReqText, y)
end

function UI:RenderQuest(q)
    local p = ns.QuestPage and ns.QuestPage(q)
    if not p then
        QuestHeader(self, "Quest " .. q, ns.HasQuestieDB() and "Questie doesn't know this quest."
            or "Quest pages need Questie.")
        self.questRows = nil
        self.content:SetHeight(1)
        return
    end
    local row = p.row
    local sub = {}
    if type(row.level) == "number" and row.level > 0 then sub[#sub + 1] = "Level " .. row.level end
    if type(p.minLevel) == "number" and p.minLevel > 0 then sub[#sub + 1] = "requires " .. p.minLevel end
    if row.questZone then sub[#sub + 1] = row.questZone end
    if p.repeatable then sub[#sub + 1] = "repeatable" end
    if row.status then sub[#sub + 1] = QUEST_STATUS[row.status] end
    sub[#sub + 1] = p.chain and ("|cffc09cffstep " .. p.chainPos .. " of " .. #p.chain .. " in a chain|r")
        or "|cff8c8c8cnot part of a chain|r"
    QuestHeader(self, row.name, table.concat(sub, "  -  "))

    local y = 0
    local function Draw(fn, ...)
        local n = select("#", ...)
        local args = { ... }
        args[n + 1] = y
        local ok, res = pcall(fn, self, unpack(args, 1, n + 1))
        if ok and type(res) == "number" then
            y = res
        elseif not ok then
            print("|cffff8c1aRoni's ItemPedia|r: could not draw part of quest " .. q .. ": " .. tostring(res))
        end
    end
    if p.chain then
        Draw(QuestRowsSection, "Quest chain", p.chain, StepText, nil)
    end
    Draw(self.SectionQuestRewards, p)
    Draw(self.SectionQuestGoal, p)
    local ends = {}
    if p.giver then
        p.giver.role = "Given by"
        ends[#ends + 1] = p.giver
    end
    if p.finisher then
        p.finisher.role = "Turn in to"
        ends[#ends + 1] = p.finisher
    end
    if #ends > 0 then
        Draw(self.SectionRows, "Start and turn in", ends, nil, function(r)
            return "|cff8c8c8c" .. r.role .. ":|r  " .. (r.kind == "npc" and NpcText(r) or ObjectText(r))
        end)
    end
    Draw(QuestRowsSection, p.requiresAll and "Needs all of these first" or "Needs one of these first",
        p.requires, nil, nil)
    Draw(QuestRowsSection, "Opens", p.opens, nil, nil)
    if p.zoneQuests and #p.zoneQuests > 1 then
        Draw(QuestRowsSection, "Quests in " .. (p.zoneName or "this zone"), p.zoneQuests, nil, p.zoneTotal)
    end
    KeepQuestRows(self, p.chain or {}, p.requires, p.opens, p.zoneQuests or {})
    self.content:SetHeight(math.max(1, y))
end

-- Item rewards (all of them: Questie doesn't say which are a choice) and
-- reputation.
function UI:SectionQuestRewards(p, y)
    local items = p.rewards or {}
    if #items == 0 and #p.rep == 0 and not p.rewardsScanning then return y end
    local s = self:AcquireSection("Rewards", y)
    local cy, x = SECTION_TOP, 10
    if p.rewardsScanning then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText("Reading the item database...")
        cy = cy + 18
    end
    for _, id in ipairs(items) do
        if x > CW - 46 then x = 10; cy = cy + 40 end
        local b = s:Slot(36)
        b:SetPoint("TOPLEFT", x, -cy)
        ns.SetSlot(b, "item:" .. id)
        if not ns.GetItemInfo("item:" .. id) then self.waitNames[id] = true end
        x = x + 40
    end
    if #items > 0 then cy = cy + 40 end
    if #items > 1 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText("Questie lists every reward item; some quests let you pick one.")
        cy = cy + 16
    end
    for _, r in ipairs(p.rep) do
        local t = s:Text("GameFontHighlightSmall")
        t:SetPoint("TOPLEFT", 10, -cy - 2)
        local color = r.value > 0 and "|cff1eff00+" or "|cffff4040"
        t:SetText(color .. r.value .. "|r  reputation with " .. r.name)
        cy = cy + 18
    end
    return Finish(s, cy, y)
end

-- Objective text, the items to bring and the creatures and objects involved.
function UI:SectionQuestGoal(p, y)
    if #p.text == 0 and #p.items == 0 and #p.mobs == 0 and #p.objects == 0 and not p.sourceItem
        and not p.startItem then
        return y
    end
    local s = self:AcquireSection("Objectives", y)
    local cy = SECTION_TOP
    if #p.text > 0 then
        local t = s:Text("GameFontHighlightSmall", 0.9, 0.9, 0.9)
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetWidth(CW - 20)
        t:SetText(table.concat(p.text, "\n"))
        cy = cy + math.max(14, (t:GetStringHeight() or 14)) + 8
    end
    local function Items(label, ids, counts)
        if #ids == 0 then return end
        local t = s:Text("GameFontNormalSmall")
        t:SetPoint("TOPLEFT", 10, -cy - 10)
        t:SetText(label)
        local x = 90
        for _, id in ipairs(ids) do
            local b = s:Slot(30)
            b:SetPoint("TOPLEFT", x, -cy)
            -- how many to bring: "10", or "3/10" while the quest is taken
            local c = counts and counts[id]
            local count = c and ((c[2] and (c[2] .. "/" .. c[1])) or tostring(c[1])) or nil
            local tip = c and ("Bring " .. c[1] .. (c[2] and ("  (you have " .. c[2] .. ")") or "")) or nil
            ns.SetSlot(b, "item:" .. id, count, tip)
            if not ns.GetItemInfo("item:" .. id) then self.waitNames[id] = true end
            x = x + 34
        end
        cy = cy + 36
    end
    Items("Bring", p.items, p.counts)
    Items("You get", p.sourceItem and { p.sourceItem } or {})
    Items("Started by", p.startItem and { p.startItem } or {})
    for _, r in ipairs(p.mobs) do
        DrawRow(s, "|cff8c8c8cKill:|r  " .. NpcText(r), r, cy)
        cy = cy + 20
    end
    for _, r in ipairs(p.objects) do
        DrawRow(s, "|cff8c8c8cUse:|r  " .. ObjectText(r), r, cy)
        cy = cy + 20
    end
    return Finish(s, cy, y)
end

-- The Quests tab's page: your quest log, or quests matching the search box.
function UI:RenderQuestList()
    local text = (self.search:GetText() or ""):match("^%s*(.-)%s*$")
    local rows, title, total = {}, nil, 0
    if not ns.HasQuestieDB() then
        QuestHeader(self, "Quests", "Quest pages need Questie.")
        self.questRows = nil
        self.content:SetHeight(1)
        return
    end
    if #text >= 2 or tonumber(text) then
        local ids = ns.FindQuests(text)
        total = #ids
        for k = 1, math.min(#ids, 60) do
            local r = ns.QuestPageRow(ids[k])
            if r then rows[#rows + 1] = r end
        end
        title = "Quests matching \"" .. text .. "\""
        QuestHeader(self, "Quest search", total .. " quest" .. (total == 1 and "" or "s")
            .. " for your race. Click one to open it.")
    else
        for _, q in ipairs(ns.QuestLogQuestIDs()) do
            local r = ns.QuestPageRow(q)
            if r then rows[#rows + 1] = r end
        end
        total = #rows
        title = "Your quest log"
        QuestHeader(self, "Quests", "Type in the search box to find any quest. Click one to open it.")
    end
    local y = 0
    if #rows > 0 then
        y = self:SectionRows(title, rows, total, QuestReqText, y)
    else
        local s = self:AcquireSection(title, y)
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -SECTION_TOP)
        t:SetText(#text >= 2 and "No quests match." or "Your quest log is empty.")
        y = Finish(s, SECTION_TOP + 16, y)
    end
    KeepQuestRows(self, rows)
    self.content:SetHeight(math.max(1, y))
end

---------------------------------------------------------------------------
-- Creature pages: "npc:<id>", from Alt + Left-Click on a creature in the
-- world or on its unit frame, or a click on a creature row.
---------------------------------------------------------------------------
local NPC_ICON = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
local NPC_FRIENDLY_ICON = "Interface\\Icons\\INV_Misc_Head_Human_01"

-- One icon per item; drop chance (when Questie knows it) on the icon and
-- what it is for in the tooltip. Returns the new cy.
local function ItemGrid(self, s, entries, total, cy)
    local x = 10
    for _, e in ipairs(entries) do
        if x > CW - 46 then x = 10; cy = cy + 40 end
        local b = s:Slot(36)
        b:SetPoint("TOPLEFT", x, -cy)
        local chance = e.chance and ChanceText(e.chance)
        local extra = {}
        if chance then extra[#extra + 1] = "Drop chance " .. chance .. " (Questie)" end
        if e.quests and #e.quests > 0 then extra[#extra + 1] = "For " .. table.concat(e.quests, ", ") end
        if e.droppedBy and e.droppedBy > 1 then extra[#extra + 1] = "Dropped by " .. e.droppedBy .. " creatures" end
        ns.SetSlot(b, "item:" .. e.id, chance, #extra > 0 and table.concat(extra, "\n") or nil)
        if not ns.GetItemInfo("item:" .. e.id) then self.waitNames[e.id] = true end
        x = x + 40
    end
    cy = cy + 40
    if total > #entries then
        local more = s:Text("GameFontDisableSmall")
        more:SetPoint("TOPLEFT", 10, -cy)
        more:SetText("...and " .. (total - #entries) .. " more")
        cy = cy + 16
    end
    return cy
end

-- A section of item grids: groups = { { label, entries, total }, ... };
-- groups with no items are left out, labels only when there is more than one.
function UI:SectionItemGrid(title, groups, empty, y)
    local total, shown = 0, {}
    for _, g in ipairs(groups) do
        if #g[2] > 0 then
            total = total + g[3]
            shown[#shown + 1] = g
        end
    end
    local s = self:AcquireSection(title .. " (" .. total .. ")", y)
    local cy = SECTION_TOP
    if #shown == 0 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetWidth(CW - 20)
        t:SetText(empty)
        return Finish(s, cy + 16, y)
    end
    for k, g in ipairs(shown) do
        if #groups > 1 and g[1] then
            local t = s:Text("GameFontNormalSmall")
            t:SetPoint("TOPLEFT", 10, -cy)
            t:SetWidth(CW - 20)
            t:SetText(g[1] .. "  |cff8c8c8c" .. g[3] .. "|r")
            cy = cy + 16
        end
        cy = ItemGrid(self, s, g[2], g[3], cy)
        if k < #shown then cy = cy + 4 end
    end
    return Finish(s, cy, y)
end

-- "Kill" or "Loot Fins" in front of a quest row on the creature page
local function ObjectiveText(row)
    local goal = {}
    if row.kill then goal[#goal + 1] = "Kill" end
    if row.loot and #row.loot > 0 then goal[#goal + 1] = "Loot " .. table.concat(row.loot, ", ") end
    return "|cffff9060" .. table.concat(goal, " + ") .. ":|r  " .. QuestReqText(row)
end

---------------------------------------------------------------------------
-- Faction pages: "faction:<id>", from Alt + Left-Click on a faction in the
-- Reputation window. The items that need a standing with it, by standing.
---------------------------------------------------------------------------
local STANDING_NAME = { [0] = "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local FACTION_ICON = "Interface\\Icons\\INV_Scroll_03"

function UI:RenderFaction(faction)
    local hdr = self.hdrSlot
    hdr.link, hdr.tipLink, hdr.extra = nil, nil, nil
    hdr.count:SetText("")
    SetBorder(hdr, nil, false)
    hdr.icon:SetTexture(FACTION_ICON)
    hdr:Show()
    local name = ns.FactionName(faction)
    hdr.label = name
    self.hdrName:SetText(name)
    self.hdrName:SetTextColor(1, 0.82, 0)

    -- your standing: the item data counts 0 Hated ... 7 Exalted
    local mine, into, size
    local ok, d = pcall(C_Reputation.GetFactionDataByID, faction)
    if ok and type(d) == "table" and type(d.reaction) == "number" then
        mine = d.reaction - 1
        if type(d.currentStanding) == "number" and type(d.currentReactionThreshold) == "number"
            and type(d.nextReactionThreshold) == "number" then
            into = d.currentStanding - d.currentReactionThreshold
            size = d.nextReactionThreshold - d.currentReactionThreshold
        end
    end
    if mine then
        local sub = "You are " .. (STANDING_NAME[mine] or "?")
        if into and size and size > 0 and mine < 7 then sub = sub .. string.format("  (%d / %d)", into, size) end
        self.hdrSub:SetText(sub)
    else
        self.hdrSub:SetText("You have not met this faction yet")
    end

    local items = ns.FactionItems(faction)
    local groups = {}
    for st = 7, 0, -1 do
        local list = items[st]
        if list and #list > 0 then
            local entries = {}
            for _, id in ipairs(list) do entries[#entries + 1] = { id = id } end
            local label = STANDING_NAME[st] or ("Standing " .. st)
            if mine and mine >= st then
                label = "|cff1eff00" .. label .. "|r  |cff8c8c8c(you have it)|r"
            else
                label = "|cffffd100" .. label .. "|r"
            end
            groups[#groups + 1] = { label, entries, #entries }
        end
    end
    groups[#groups + 1] = { nil, {}, 0 } -- labels even when only one standing has items
    local y = 0
    local okD, res = pcall(self.SectionItemGrid, self, "Needs this reputation", groups,
        "No item in the WoW Forever item data needs a standing with " .. name .. ".", y)
    if okD and type(res) == "number" then y = res
    elseif not okD then print("|cffff8c1aRoni's ItemPedia|r: could not draw faction " .. faction .. ": " .. tostring(res)) end
    -- who sells for this faction: rows open the vendor's page with its goods
    local okV, vendors = pcall(ns.FactionVendors, faction)
    if okV and type(vendors) == "table" and #vendors > 0 then
        local okS, res2 = pcall(self.SectionRows, self, "Vendors", vendors, #vendors, NpcText, y)
        if okS and type(res2) == "number" then y = res2 end
    end
    -- everything those vendors sell, by vendor
    local okG, goods = pcall(ns.FactionGoods, faction)
    if okG and goods == nil and ns.HasQuestieDB() then
        local s = self:AcquireSection("For sale", y)
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -SECTION_TOP)
        t:SetText("Reading what the vendors sell...")
        y = Finish(s, SECTION_TOP + 16, y)
    elseif okG and type(goods) == "table" and #goods > 0 then
        local groups = {}
        for _, g in ipairs(goods) do
            local entries = {}
            for _, id in ipairs(g[2]) do entries[#entries + 1] = { id = id } end
            local who = g[1].name .. (g[1].title and ("  |cff8c8c8c<" .. g[1].title .. ">|r") or "")
            groups[#groups + 1] = { who, entries, #entries }
        end
        groups[#groups + 1] = { nil, {}, 0 } -- vendor names even with one vendor
        local okI, res3 = pcall(self.SectionItemGrid, self, "For sale", groups, "", y)
        if okI and type(res3) == "number" then y = res3 end
    end
    self.questRows = nil
    self.content:SetHeight(math.max(1, y))
end

function UI:RenderNpc(npc)
    local hdr = self.hdrSlot
    hdr.link, hdr.tipLink, hdr.label, hdr.extra = nil, nil, nil, nil
    hdr.count:SetText("")
    SetBorder(hdr, nil, false)
    hdr:Show()
    self.hdrName:SetTextColor(1, 0.82, 0)
    local p = ns.NpcPage and ns.NpcPage(npc)
    if not p then
        hdr.icon:SetTexture(NPC_ICON)
        hdr.label = "Creature " .. npc
        self.hdrName:SetText("Creature " .. npc)
        self.hdrSub:SetText(ns.HasQuestieDB() and "Questie doesn't know this creature."
            or "Creature pages need Questie.")
        self.questRows = nil
        self.content:SetHeight(1)
        return
    end
    local row = p.row
    hdr.icon:SetTexture(row.friendly and NPC_FRIENDLY_ICON or NPC_ICON)
    hdr.label = row.name
    self.hdrName:SetText(row.name)
    if row.rank == "Boss" then self.hdrName:SetTextColor(1, 0.38, 0.25) end
    local sub = {}
    if p.title then sub[#sub + 1] = "<" .. p.title .. ">" end
    if row.level then sub[#sub + 1] = "Level " .. row.level end
    if row.rank then sub[#sub + 1] = row.rank end
    if row.zone then sub[#sub + 1] = row.zone end
    self.hdrSub:SetText(table.concat(sub, "  -  "))

    local y = 0
    local function Draw(fn, ...)
        local n = select("#", ...)
        local args = { ... }
        args[n + 1] = y
        local ok, res = pcall(fn, self, unpack(args, 1, n + 1))
        if ok and type(res) == "number" then
            y = res
        elseif not ok then
            print("|cffff8c1aRoni's ItemPedia|r: could not draw part of creature " .. npc .. ": " .. tostring(res))
        end
    end
    if p.objective and #p.objective > 0 then
        Draw(self.SectionRows, "Objective of", p.objective, nil, ObjectiveText)
    elseif p.objectiveScanning then
        local s = self:AcquireSection("Objective of", y)
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -SECTION_TOP)
        t:SetText("Scanning the quest database...")
        y = Finish(s, SECTION_TOP + 16, y)
    end
    if p.scanning then
        local s = self:AcquireSection("Drops", y)
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -SECTION_TOP)
        t:SetText("Reading the loot tables...")
        y = Finish(s, SECTION_TOP + 16, y)
    else
        local d, n = p.drops, p.dropsTotal
        local any = #d.quest + #d.own + #d.common > 0
        if any or #p.sells == 0 then
            Draw(self.SectionItemGrid, "Drops", {
                { "Quest items", d.quest, n.quest },
                { "Its own loot", d.own, n.own },
                { "Common loot (dropped by many creatures)", d.common, n.common },
            }, "Questie lists no drops for this creature.")
        end
        if #p.sells > 0 then
            Draw(self.SectionItemGrid, "Sells", { { nil, p.sells, p.sellsTotal or #p.sells } }, "")
        end
    end
    row.current = true -- no link to this same page
    Draw(self.SectionRows, "Where", { row }, nil, NpcText)
    Draw(QuestRowsSection, "Starts quests", p.starts, nil, nil)
    Draw(QuestRowsSection, "Ends quests", p.ends, nil, nil)
    KeepQuestRows(self, p.starts, p.ends, p.objective or {})
    self.content:SetHeight(math.max(1, y))
end

function ns.Open(ref)
    local link = ns.Normalize(ref)
    if not link then return end
    UI:Create()
    local cur = UI.stack[UI.pos]
    if not (cur and ns.LinkKey(cur) == ns.LinkKey(link)) then
        for i = #UI.stack, UI.pos + 1, -1 do UI.stack[i] = nil end
        UI.stack[#UI.stack + 1] = link
        if #UI.stack > 100 then table.remove(UI.stack, 1) end
        UI.pos = #UI.stack
    end
    if ns.ItemID(link) then ns.AddHistory(link) end -- Recent lists items only
    UI.frame:Show()
    UI:Render()
end

function UI:Back()
    if self.pos > 1 then
        self.pos = self.pos - 1
        self:Render()
    end
end

function UI:Forward()
    if self.pos < #self.stack then
        self.pos = self.pos + 1
        self:Render()
    end
end

function ns.Toggle()
    UI:Create()
    if UI.frame:IsShown() then
        UI.frame:Hide()
    else
        UI.frame:Show()
        UI:Render()
    end
end

---------------------------------------------------------------------------
-- Data callbacks from Core
---------------------------------------------------------------------------
-- full = true re-renders the detail view too (recipes changed); otherwise only
-- the left list refreshes (bag changes, icons/names arriving from the server).
local queued, queuedFull = false, false
function UI:OnDataChanged(full)
    if not (self.frame and self.frame:IsShown()) then return end
    queuedFull = queuedFull or full
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        local doFull = queuedFull
        queuedFull = false
        if not UI.frame:IsShown() then return end
        if doFull then UI:Render() else UI:RefreshList() end
    end)
end

function UI:OnItemInfo(itemID)
    if not (self.frame and self.frame:IsShown()) then return end
    if self.pending and self.pending == itemID then
        self:Render()
    elseif self.waitNames and self.waitNames[itemID] then
        self:OnDataChanged(true)
    else
        self:OnDataChanged(false)
    end
end

function UI:OnQuestLog()
    if ns.db and ns.db.tab == "Quests" then self:OnDataChanged(false) end
    -- redraw an item page whose quests were accepted, completed or turned in
    local qr = self.questRows
    if not (qr and self.frame and self.frame:IsShown() and qr.link == self.stack[self.pos]) then return end
    for _, row in ipairs(qr.rows) do
        if ns.QuestStatus(row.quest) ~= row.status then
            self:OnDataChanged(true)
            return
        end
    end
end
