-- Roni's ItemPedia - "Your set" on the Boosts page: one food, one weapon
-- stone or oil, and the elixirs and scrolls that stack (never two on the
-- same stat), at a spending level:
--   Budget      only what is nearly free at your level
--   Best value  an upgrade when its extra points are worth its extra cost
--   Max         the strongest one on sale for each slot
--   Luxury      Max plus everything else that stacks (health, armor...)
--               and a flask from level 50
-- Items get points for the stats your spec uses (our own weights: about one
-- point per attack power, spell damage or healing, more for Strength and
-- Agility, 4.5 per point of weapon damage). Cost is per hour of buff.
local _, ns = ...

local Bo = ns.Boosts
local B = ns.Browse
local UI = ns.UI
local N = B.N
local FD = B.FIELD
local ID, SUB, REQ, STATS = FD.ID, FD.SUB, FD.REQ, FD.STATS

local TIERS = { "budget", "value", "max", "luxury" }
local TIER_LABEL = { budget = "Budget", value = "Best value", max = "Max", luxury = "Luxury" }
local TIER_TIP = {
    budget = "Only what is nearly free at your level.",
    value = "Upgrades when the extra points are worth the extra silver at your level.",
    max = "The strongest one on sale for each slot.",
    luxury = "Max, plus everything else that stacks (health, armor, regeneration) and a flask from level 50.",
}

---------------------------------------------------------------------------
-- Specs and stat weights (points per stat point, or per 1% for chances)
---------------------------------------------------------------------------
local MELEE = { [4] = 2, [3] = 2, [38] = 1, [200] = 4.5, [31] = 12, [32] = 12, [7] = 0.4, [50] = 0.03 }
local AGI_MELEE = { [3] = 2.2, [4] = 1.6, [38] = 1, [200] = 4.5, [31] = 12, [32] = 12, [7] = 0.4, [50] = 0.03 }
local TANK = { [7] = 1.5, [50] = 0.12, [12] = 1.5, [3] = 1.2, [4] = 1.2, [38] = 0.5, [200] = 2, [13] = 12,
    [14] = 10, [46] = 1 }
local HUNTER = { [3] = 2.2, [39] = 1, [38] = 0.3, [5] = 0.4, [31] = 12, [32] = 12, [7] = 0.4, [43] = 1 }
local function Caster(schools)
    local w = { [42] = 1, [45] = 1, [5] = 0.5, [6] = 0.3, [43] = 1.5, [7] = 0.3, [32] = 10, [31] = 10, [0] = 0.03 }
    for _, s in ipairs(schools) do w[s] = 0.9 end
    return w
end
local HEALER = { [41] = 1, [45] = 1, [5] = 0.6, [6] = 0.5, [43] = 2, [7] = 0.3, [32] = 8, [0] = 0.04 }
local FERAL = { [3] = 2, [4] = 2, [38] = 1, [202] = 1, [31] = 12, [32] = 12, [7] = 0.5, [50] = 0.05 }

local SPECS = {
    WARRIOR = { { "Arms / Fury", MELEE }, { "Protection", TANK } },
    ROGUE   = { { "Combat", AGI_MELEE } },
    PALADIN = { { "Retribution", MELEE }, { "Holy", HEALER }, { "Protection", TANK } },
    SHAMAN  = { { "Enhancement", MELEE }, { "Elemental", Caster({ 85, 86, 87 }) }, { "Restoration", HEALER } },
    HUNTER  = { { "Ranged", HUNTER } },
    DRUID   = { { "Feral", FERAL }, { "Balance", Caster({ 86, 89 }) }, { "Restoration", HEALER } },
    MAGE    = { { "Fire / Frost", Caster({ 85, 87, 89 }) } },
    WARLOCK = { { "Affliction / Destruction", Caster({ 88, 85 }) } },
    PRIEST  = { { "Shadow", Caster({ 88 }) }, { "Holy", HEALER } },
}
Bo.SPECS = SPECS

local function State()
    local st = Bo.State()
    st.spec = type(st.spec) == "table" and st.spec or {}
    if not TIER_LABEL[st.tier or ""] then st.tier = "value" end
    return st
end

local function SpecOf(cls)
    local list = SPECS[cls] or SPECS.WARRIOR
    local i = State().spec[cls] or 1
    if not list[i] then i = 1 end
    return list[i], i, list
end

local function Points(r, w)
    local list = r[STATS]
    if type(list) ~= "table" then return 0 end
    local p = 0
    for i = 1, #list, 2 do
        local s, v = list[i], list[i + 1]
        if s == Bo.ALL_STATS then
            for _, a in ipairs({ 3, 4, 5, 6, 7 }) do p = p + (w[a] or 0) * v end
        else
            p = p + (w[s] or 0) * v
        end
    end
    return p
end
Bo.Points = Points

---------------------------------------------------------------------------
-- Durations and prices
---------------------------------------------------------------------------
local durations
local TEMP_ENCHANT = 1800 -- stones, oils, poisons: not in the client data
function Bo:Duration(r)
    if not durations then
        durations = {}
        local flat = ns.LoadBuffDurations and ns.LoadBuffDurations() or {}
        for i = 1, #flat, 2 do durations[flat[i]] = flat[i + 1] end
    end
    return durations[r[ID]]
end

-- Cheapest of the auction house price and a vendor's (when one sells it).
-- Second value: where it comes from.
function Bo:BuyCost(r)
    if r.spell then return nil end
    local ah = B.Price(r)
    local vendor = ns.HasVendor and ns.HasVendor(r[ID]) and ns.BuyPrice(r[ID])
    if vendor then
        local _, count = ns.BuyPrice(r[ID])
        vendor = vendor / (count or 1)
    end
    if ah and (not vendor or ah <= vendor) then return ah, "ah" end
    if vendor then return math.floor(vendor + 0.5), "vendor" end
end

---------------------------------------------------------------------------
-- Building the set
---------------------------------------------------------------------------
local MIN_POINTS = 5

-- The weapon in your main hand (own character only): its subclass
local function MainHandSub()
    local id = GetInventoryItemID and GetInventoryItemID("player", 16)
    if not id then return nil end
    return select(13, ns.GetItemInfo(id))
end

-- slot key of a family in the set, or nil when it has no place there
local function SetSlot(fam)
    local groups = Bo.ExGroups(fam)
    local g = groups[1]
    if fam.kind == "buff" and g == "food" then return "food" end
    if fam.kind == "enh" and g == "wtemp" and not fam.ranged then return "weapon" end
    if fam.kind == "buff" and (g == "elixir" or g == "scroll") and fam.stat then return "stat:" .. fam.stat end
    if fam.kind == "buff" and g == "flask" then return "flask" end
end

-- Every candidate: { r, fam, slot, points, price, source, dur, perHour }
function Bo:Candidates(ctx)
    local spec = SpecOf(ctx.class)
    local w = spec[2]
    local weaponSub = ctx.own and MainHandSub() or nil
    local out = {}
    for _, fam in ipairs(self:Families()) do
        local slot = SetSlot(fam)
        if slot and Bo.Relevant(fam, ctx.class)
            and not (slot == "weapon" and weaponSub and fam.weapons ~= 0 and not B.Has(fam.weapons, 2 ^ weaponSub)) then
            for _, r in ipairs(fam.members) do
                if Bo.UsableBy(r, ctx) and Bo.LevelOK(r, ctx) then
                    local points = Points(r, w)
                    if points > 0 then
                        local dur = self:Duration(r) or (slot == "weapon" and TEMP_ENCHANT) or 3600
                        local price, source = self:BuyCost(r)
                        out[#out + 1] = {
                            r = r, fam = fam, slot = slot, points = points, price = price, source = source,
                            dur = dur, perHour = price and price * 3600 / dur or nil,
                        }
                    end
                end
            end
        end
    end
    return out
end

-- What a point of boost for an hour is worth, in copper, at a level: what
-- you earn grows with level, so does what a boost may cost.
local function PointValue(level) return 0.08 * level * level end
local function BudgetCap(level) return 0.6 * level * level end -- copper per hour per slot

local function Choose(cands, tier, level)
    local best, score
    for _, c in ipairs(cands) do
        local s
        if tier == "budget" then
            if c.perHour and c.perHour <= BudgetCap(level) then s = c.points end
        elseif tier == "value" then
            if c.perHour then s = c.points * PointValue(level) - c.perHour end
            if s and s <= 0 then s = nil end
        else -- max, luxury: strongest on sale
            if c.perHour then s = c.points end
        end
        if s and (not score or s > score or (s == score and c.perHour < best.perHour)) then
            best, score = c, s
        end
    end
    if not best and (tier == "max" or tier == "luxury") then
        -- no prices at all for this slot: the strongest anyway
        for _, c in ipairs(cands) do
            if not best or c.points > best.points then best = c end
        end
    end
    return best
end

local SLOT_ORDER = { food = 1, weapon = 2, flask = 4 }

-- { picks = { candidate... }, points, perHour, missing = n unpriced }
function Bo:BuildSet(ctx, tier)
    tier = tier or State().tier
    local bySlot = {}
    for _, c in ipairs(self:Candidates(ctx)) do
        local min = tier == "luxury" and 0 or MIN_POINTS
        if c.points >= min and (c.slot ~= "flask" or (tier == "luxury" and ctx.level >= 50)) then
            bySlot[c.slot] = bySlot[c.slot] or {}
            table.insert(bySlot[c.slot], c)
        end
    end
    local picks = {}
    for _, cands in pairs(bySlot) do
        local c = Choose(cands, tier, ctx.level)
        if c then picks[#picks + 1] = c end
    end
    table.sort(picks, function(a, b)
        local oa, ob = SLOT_ORDER[a.slot] or 3, SLOT_ORDER[b.slot] or 3
        if oa ~= ob then return oa < ob end
        if a.points ~= b.points then return a.points > b.points end
        return a.r[ID] < b.r[ID]
    end)
    local set = { picks = picks, points = 0, perHour = 0, missing = 0, tier = tier }
    for _, c in ipairs(picks) do
        set.points = set.points + c.points
        if c.perHour then set.perHour = set.perHour + c.perHour else set.missing = set.missing + 1 end
    end
    return set
end

-- The items an auction house scan should price: every member of the set's
-- families for your class, up to a few levels ahead, and potions.
function Bo:ScanItems()
    local ctx = self:Context("")
    local seen, out = {}, {}
    for _, fam in ipairs(self:Families()) do
        local slot = SetSlot(fam)
        local potion = fam.kind == "restore" or Bo.ExGroups(fam)[1] == "potion"
        if (slot or potion) and Bo.Relevant(fam, ctx.class) then
            for _, r in ipairs(fam.members) do
                if not r.spell and not seen[r[ID]] and N(r, REQ) <= ctx.level + 5 and Bo.UsableBy(r, ctx) then
                    seen[r[ID]] = true
                    out[#out + 1] = r[ID]
                end
            end
        end
    end
    -- bigger bags and your class and profession bags (Bags.lua)
    if self.BagScanItems then
        for _, id in ipairs(self:BagScanItems()) do
            if not seen[id] then
                seen[id] = true
                out[#out + 1] = id
            end
        end
    end
    table.sort(out)
    return out
end

---------------------------------------------------------------------------
-- Drawing: the plan page ("boosts:"). Your set and the camp side by side,
-- the total and the price age in the page header, a short note below.
---------------------------------------------------------------------------
local function SlotLabel(c)
    if c.slot == "food" then return "Food" end
    if c.slot == "weapon" then return "Weapon" end
    if c.slot == "flask" then return "Flask" end
    return Bo.STAT_NAME[c.fam.stat] or "Elixir"
end

local function Minutes(sec)
    if sec >= 3600 and sec % 3600 == 0 then return (sec / 3600) .. " h" end
    if sec >= 60 then return math.floor(sec / 60 + 0.5) .. " min" end
    return sec .. " s"
end

local COL_GAP = 8
local ROW = 32
local BASIC_FIRE = 3

local function Round(x) return math.floor(x + 0.5) end

-- one row: icon, a title line with a right-hand value, a second line
local function PlanRow(s, cy, w, title, value, line)
    local b = s:Slot(26)
    b:SetPoint("TOPLEFT", 8, -cy)
    local t = s:Text("GameFontNormalSmall")
    t:SetPoint("TOPLEFT", 40, -cy - 1)
    t:SetWidth(w - 40 - 62)
    t:SetWordWrap(false)
    t:SetText(title)
    local v = s:Text("GameFontHighlightSmall")
    v:SetPoint("TOPRIGHT", -8, -cy - 1)
    v:SetJustifyH("RIGHT")
    v:SetText(value)
    local l = s:Text("GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", 40, -cy - 14)
    l:SetWidth(w - 48)
    l:SetWordWrap(false)
    l:SetText(line)
    return b, t
end

local function DrawSetColumn(self, s, ctx, set, w, campStat)
    local TOP = UI.SECTION_TOP
    local cy = TOP
    if #set.picks == 0 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetWidth(w - 20)
        t:SetText(set.tier == "budget" and "Nothing cheap enough yet. Try Best value, or scan prices at the auction house."
            or "Nothing to suggest. Scan prices at the auction house, or try another spending level.")
        return cy + 44
    end
    for _, c in ipairs(set.picks) do
        local eff = Bo.Effect(c.r, c.fam)
        local clash = c.slot:sub(1, 5) == "stat:" and campStat[c.fam.stat]
        local tip = c.fam.label .. (eff ~= "" and (": " .. eff) or "")
            .. "\n" .. (c.price and (Bo.ShortCoin(c.price) .. (c.source == "vendor" and " at a vendor" or "") .. " each, ")
                or "No price yet, ")
            .. "lasts " .. Minutes(c.dur) .. ", " .. Round(c.points) .. " points."
            .. (clash and ("\nSkip it at a camp with a " .. clash .. ": they do not stack.") or "")
        local b = PlanRow(s, cy, w,
            SlotLabel(c) .. (clash and "  |cffff8040skip at camp|r" or ""),
            c.perHour and (Bo.ShortCoin(Round(c.perHour)) .. "|cff8c8c8c/h|r") or "|cff808080no price|r",
            Bo.NameText(c.r) .. (eff ~= "" and ("  |cff8c8c8c" .. eff .. "|r") or ""))
        Bo.SetRecordSlot(b, c.r, tip)
        cy = cy + ROW
    end
    if set.missing > 0 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText(set.missing .. " without a price, not in the total")
        cy = cy + 16
    end
    return cy
end

local function CampEffect(stats)
    local parts = {}
    for stat, v in pairs(stats) do
        parts[#parts + 1] = "+" .. v .. (Bo.PERCENT[stat] and "%" or "") .. " " .. (Bo.STAT_NAME[stat] or "?")
    end
    table.sort(parts)
    return table.concat(parts, ", ")
end

local function DrawCampColumn(self, s, camp, w)
    local cy = UI.SECTION_TOP
    if #camp == 0 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText("No camp feature helps this spec.")
        return cy + 20
    end
    for i, c in ipairs(camp) do
        if i == BASIC_FIRE + 1 then
            local t = s:Text("GameFontDisableSmall")
            t:SetPoint("TOPLEFT", 10, -cy - 2)
            t:SetText("Bigger campfires hold more:")
            cy = cy + 18
        end
        local top = i <= BASIC_FIRE
        local eff = CampEffect(c.stats)
        local b, title = PlanRow(s, cy, w,
            c.f.name,
            c.cost and Bo.ShortCoin(c.cost, not c.complete) or "|cff808080no price|r",
            (top and "" or "|cff8c8c8c") .. "about " .. eff .. (top and "" or "|r"))
        if not top then title:SetTextColor(0.6, 0.6, 0.6) end
        ns.SetSlot(b, "item:" .. c.f.item, nil, c.f.buff .. " for an hour: about " .. eff .. ".\nCrafted with "
            .. c.f.prof .. (c.cost and (", " .. Bo.ShortCoin(c.cost, not c.complete) .. " an hour") or "") .. ". "
            .. Round(c.points) .. " points for you.")
        cy = cy + ROW
    end
    return cy
end

function Bo:DrawPlan(ui, ctx, y)
    local set = self:BuildSet(ctx, Bo.Tier())
    local camp = self:Camp(ctx)
    local CW = UI.CW
    local w = math.floor((CW - COL_GAP) / 2)
    -- the total and how old the prices are, beside the dropdowns
    local at = ns.db.ahScan and ns.db.ahScan.time
    ui.hdrSub:SetText((#set.picks > 0 and (Bo.ShortCoin(Round(set.perHour)) .. " an hour, " .. Round(set.points)
        .. " points") or "No set yet") .. "  |cff8c8c8c" .. (at and ("prices " .. ns.AhScan:Age(at) .. " old")
        or "no price scan") .. "|r")

    -- stats the camp features on a Basic Campfire give: a scroll or elixir
    -- of the same stat does not stack
    local campStat = {}
    for i, c in ipairs(camp) do
        if i <= BASIC_FIRE then
            for stat in pairs(c.stats) do campStat[stat] = c.f.name end
        end
    end

    local left = ui:AcquireSection("Your set  |cff8c8c8c" .. (#set.picks > 0
        and (Bo.ShortCoin(Round(set.perHour)) .. " an hour") or "") .. "|r", y)
    left:SetWidth(w)
    local right = ui:AcquireSection("Camp  |cff8c8c8ca campfire holds " .. BASIC_FIRE .. "|r", y)
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", ui.content, "TOPLEFT", w + COL_GAP, -y)
    right:SetWidth(w)
    local h = math.max(DrawSetColumn(self, left, ctx, set, w, campStat), DrawCampColumn(self, right, camp, w))
    UI.Finish(left, h, y)
    y = UI.Finish(right, h, y)

    local note = ui:AcquireSection("How it works", y)
    local t = note:Text("GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", 10, -UI.SECTION_TOP)
    t:SetWidth(CW - 20)
    t:SetTextColor(0.7, 0.7, 0.7)
    t:SetText("|cffffd100Your set|r: one food, one weapon buff, and elixirs and scrolls that never raise the "
        .. "same stat. Well Fed goes on death; stones and oils stay. Hover an item for its price and duration.\n"
        .. "|cffffd100Camp|r: sit by a campfire for a minute for every feature's buff for an hour, lost on death. "
        .. "A camp buff does not stack with the class buff it copies, nor with a scroll or elixir of the same stat. "
        .. "Amounts below level 60 are estimates.\n"
        .. "|cffffd100Prices|r: press Scan boost prices at the auction house."
        .. (ctx.own and "" or "\nNot your character: professions and reputation are not checked."))
    return UI.Finish(note, UI.SECTION_TOP + (ctx.own and 84 or 98), y)
end

---------------------------------------------------------------------------
-- Camp features. A campfire holds features (Basic 3, Journeyman 5, Expert
-- 10); sitting at it for a minute gives every feature's buff for an hour,
-- lost on death. Each tier 1 feature is crafted by a profession and gives a
-- copy of a class buff, which does not stack with that class buff nor with
-- a scroll or elixir of the same stat. From the client data (craft spells
-- 1229432-1230656 and the "Boosted ..." buffs next to them); amounts are
-- the level 60 ones, scaled down by level as an estimate.
---------------------------------------------------------------------------
local CAMP = {
    { item = 279960, name = "Lodestone", prof = "Mining", buff = "Boosted Attack Power", stats = { [38] = 90 },
      reagents = { { 2835, 1 }, { 2840, 1 } } },
    { item = 279944, name = "Sharpening Wheel", prof = "Blacksmithing", buff = "Extra Strength", stats = { [4] = 34 },
      reagents = { { 2835, 1 }, { 2840, 1 } } },
    { item = 279968, name = "First Aid Kit", prof = "First Aid", buff = "Boosted Stamina", stats = { [7] = 56 },
      reagents = { { 1251, 3 }, { 159, 1 } } },
    { item = 279972, name = "Faction Banner", prof = "Tailoring", buff = "Boosted Intellect", stats = { [5] = 25 },
      reagents = { { 2996, 1 }, { 2320, 1 } } },
    { item = 279962, name = "Incense Candle", prof = "Herbalism", buff = "Boosted Spirit", stats = { [6] = 32 },
      reagents = { { 2447, 1 }, { 765, 1 } } },
    { item = 279979, name = "Camp Chair", prof = "Skinning", buff = "Boosted Critical Chance", stats = { [32] = 2 },
      reagents = { { 2318, 3 }, { 4470, 2 } }, flat = true },
    { item = 279967, name = "Fish Bowl", prof = "Fishing", buff = "Boosted Stats (+8%)", stats = { [210] = "pct8" },
      reagents = { { 6291, 1 }, { 3371, 1 } } },
    { item = 279956, name = "Mana Well", prof = "Alchemy", buff = "Boosted Mana Regeneration", stats = { [43] = 29 },
      reagents = { { 2447, 1 }, { 3371, 1 } } },
    { item = 279976, name = "Enchanted Lute", prof = "Enchanting", buff = "Boosted Stats", stats = { [210] = 13, [50] = 308 },
      reagents = { { 4470, 1 }, { 10940, 1 } } },
}
Bo.CAMP = CAMP

-- Stats a feature gives at a level: { [stat] = amount }
local function CampStats(f, level)
    local scale = math.min(1, level / 60)
    local out = {}
    for stat, v in pairs(f.stats) do
        if v == "pct8" then
            -- 8% of the attributes, about 20 + 1.5 per level each
            out[stat] = math.floor(0.08 * (20 + 1.5 * level) + 0.5)
        elseif f.flat then
            out[stat] = v
        else
            out[stat] = math.max(1, math.floor(v * scale + 0.5))
        end
    end
    return out
end

local function CampCost(f)
    local own = B.Price({ f.item })
    if own then return own, true end
    local total, complete = 0, true
    for _, rg in ipairs(f.reagents) do
        local p = B.Price({ rg[1] })
        if not p and ns.HasVendor and ns.HasVendor(rg[1]) then p = ns.BuyPrice(rg[1]) end
        if p then total = total + p * rg[2] else complete = false end
    end
    return total > 0 and total or nil, complete
end

-- Features ranked by points for the spec: { f, stats, points, cost, complete }
function Bo:Camp(ctx)
    local w = SpecOf(ctx.class)[2]
    local out = {}
    for _, f in ipairs(CAMP) do
        local stats = CampStats(f, ctx.level)
        local p = 0
        for stat, v in pairs(stats) do
            if stat == Bo.ALL_STATS then
                for _, a in ipairs({ 3, 4, 5, 6, 7 }) do p = p + (w[a] or 0) * v end
            else
                p = p + (w[stat] or 0) * v
            end
        end
        if p > 0 then
            local cost, complete = CampCost(f)
            out[#out + 1] = { f = f, stats = stats, points = p, cost = cost, complete = complete }
        end
    end
    table.sort(out, function(a, b) return a.points > b.points end)
    return out
end

---------------------------------------------------------------------------
-- For the header dropdowns (Boosts.lua)
---------------------------------------------------------------------------
Bo.TIERS, Bo.TIER_LABEL, Bo.TIER_TIP, Bo.SpecOf = TIERS, TIER_LABEL, TIER_TIP, SpecOf
function Bo.Tier() return State().tier end
function Bo.SetSpec(cls, i) State().spec[cls] = i end
