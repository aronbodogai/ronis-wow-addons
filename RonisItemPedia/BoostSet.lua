-- Roni's ItemPedia - "Your set" on the Boosts page: one food, one weapon
-- stone or oil, and the elixirs and scrolls that stack (never two on the
-- same stat), at a spending level:
--   Budget      only what is nearly free at your level
--   Best value  an upgrade when its extra points are worth its extra cost
--   Max         the strongest one on sale for each slot
--   Luxury      Max plus everything else that stacks (health, armor...)
--               and a flask from level 50
-- Items get points for the stats your spec uses (Wowhead's stat weights,
-- scaled to about one point per attack power, spell damage or healing).
-- Cost is per hour of buff.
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
-- The weights come from one place: Wowhead's WoW Forever presets
-- (Data/StatWeights.lua), turned into our stat IDs and scaled so the
-- spec's main currency is worth 1 point: attack power (ranged for hunters,
-- feral for druids in cat form), spell damage for casters, healing for
-- healers, and 1.5 per Stamina for the tanks Wowhead weighs without
-- attack power. Wowhead leaves out a few stats our buffs give; those
-- get the small fill-ins marked below.
local WH_STAT = {
    [20] = 4, [21] = 3, [22] = 7, [23] = 5, [24] = 6, [37] = 38, [38] = 39, [41] = 50, [42] = 12, [43] = 48,
    [45] = 13, [46] = 14, [50] = 41, [52] = 89, [54] = 87, [56] = 86, [57] = 88, [61] = 43, [94] = 47,
    [96] = 32, [119] = 31, [123] = 45, [235] = 202,
}
local CLASS_FILE = {
    [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST", [7] = "SHAMAN",
    [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID",
}
-- Spell schools each caster class casts (fire, nature, frost, shadow, arcane)
local SCHOOLS = { MAGE = { 85, 87, 89 }, WARLOCK = { 88, 85 }, PRIEST = { 88 }, SHAMAN = { 85, 86, 87 }, DRUID = { 86, 89 } }

local function Kind(label, wh)
    if wh[50] then return "healer" end
    if wh[123] then return "caster" end
    if label:find("Tank") then return "tank" end
    if wh[38] then return "ranged" end
    return "melee"
end

local function Convert(cls, label, wh)
    local kind = Kind(label, wh)
    local base
    if kind == "healer" then base = wh[50]
    elseif kind == "caster" then base = wh[123]
    elseif kind == "ranged" then base = wh[38]
    elseif kind == "tank" and not wh[37] then base = (wh[22] or 1.5) / 1.5
    else base = wh[37] or wh[235] end
    if not base or base <= 0 then base = 1 end
    local w = {}
    for whStat, v in pairs(wh) do
        local our = WH_STAT[whStat]
        if our and v > 0 then w[our] = v / base end
    end
    -- Wowhead's spell power is spell damage too, except for healers
    if kind == "caster" then w[42] = w[45] end
    -- Fill-ins (not in Wowhead's presets):
    -- weapon damage, from the old hand-made weights (Wowhead weighs a
    -- weapon's DPS, not a stone's or oil's flat damage)
    if kind == "melee" and wh[137] then w[200] = 4.5 end
    if kind == "tank" and wh[134] then w[200] = 2 end
    -- haste counts as much as crit for physical specs
    if (kind == "melee" or kind == "ranged" or kind == "tank") and w[32] then w[36] = w[36] or w[32] end
    -- the class's other spell schools, a little under the main one
    if kind == "caster" then
        for _, school in ipairs(SCHOOLS[cls] or {}) do w[school] = w[school] or w[45] * 0.9 end
    end
    -- mana regeneration for casters and hunters (the raid presets skip it,
    -- but it counts while levelling)
    if kind == "caster" or kind == "ranged" then w[43] = w[43] or 1 end
    -- small survival values so Luxury still adds health and armor buffs
    w[7] = w[7] or (kind == "tank" and 1 or (kind == "caster" or kind == "healer") and 0.3 or 0.4)
    if kind == "caster" or kind == "healer" then w[0] = w[0] or 0.03
    else w[50] = w[50] or (kind == "tank" and 0.12 or 0.03) end
    if kind == "tank" then w[46] = w[46] or 1 end
    return { label, w, kind = kind, shield = kind == "tank" or kind == "healer" or (cls == "SHAMAN" and kind == "caster") }
end

local SPECS = {}
for classID, presets in pairs(ns.STAT_WEIGHTS or {}) do
    local cls = CLASS_FILE[classID]
    if cls then
        SPECS[cls] = {}
        for _, p in ipairs(presets) do SPECS[cls][#SPECS[cls] + 1] = Convert(cls, p[1], p[2]) end
    end
end
-- Wowhead has no paladin tank preset: use the warrior threat tank one
if SPECS.PALADIN and ns.STAT_WEIGHTS[1] then
    for _, p in ipairs(ns.STAT_WEIGHTS[1]) do
        if p[1] == "Threat Tank" then SPECS.PALADIN[#SPECS.PALADIN + 1] = Convert("PALADIN", "Protection Tank", p[2]) end
    end
end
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
    if Bo.Earned(r) then return nil end -- the ogre drinks have a vendor, but only after a tribute run
    local ah = B.Price(r)
    local vendor = ns.HasVendor and ns.HasVendor(r[ID]) and ns.BuyPrice(r[ID])
    if vendor then
        local _, count = ns.BuyPrice(r[ID])
        vendor = vendor / (count or 1)
    end
    if ah and (not vendor or ah <= vendor) then return ah, "ah" end
    if vendor then return math.floor(vendor + 0.5), "vendor" end
    -- poisons: bound to the rogue who makes them, so their reagents
    if not ah and Bo.SelfMade(r[ID], r) then
        local made = Bo.ReagentCost(ns.madeBy[r[ID]][1])
        if made then return made, "made" end
    end
end

---------------------------------------------------------------------------
-- Building the set
---------------------------------------------------------------------------
local MIN_POINTS = 5
local ClassItems -- consumables made for a class (the potions, below)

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
    if fam.kind == "buff" and g == "drink" then return "drink" end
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
                -- a two-stat elixir is a candidate once, in its main stat family
                if Bo.UsableBy(r, ctx) and Bo.LevelOK(r, ctx) and not (fam.second and fam.second[r]) then
                    local points = Points(r, w)
                    if points > 0 then
                        local dur = self:Duration(r) or (slot == "weapon" and TEMP_ENCHANT) or 3600
                        local price, source = self:BuyCost(r)
                        out[#out + 1] = {
                            r = r, fam = fam, slot = slot, points = points, price = price, source = source,
                            dur = dur, perHour = price and price * 3600 / dur or nil,
                            earned = Bo.Earned(r) or nil, -- Juju, R.O.I.D.S.: farmed, not bought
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
        else -- max, luxury: strongest on sale, or farmed (Juju)
            if c.perHour or c.earned then s = c.points end
        end
        if s and (not score or s > score or (s == score and (c.perHour or 0) < (best.perHour or 0))) then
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

local SLOT_ORDER = { food = 1, drink = 1.5, weapon = 2, flask = 4 }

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
        if c.perHour then set.perHour = set.perHour + c.perHour elseif not c.earned then set.missing = set.missing + 1 end
    end
    return set
end

-- The items an auction house scan should price: every member of the set's
-- families for your class, up to a few levels ahead, potions and explosives.
function Bo:ScanItems()
    local ctx = self:Context("")
    local seen, out = {}, {}
    for _, fam in ipairs(self:Families()) do
        local slot = SetSlot(fam)
        local g = Bo.ExGroups(fam)[1]
        local potion = fam.kind == "restore" or g == "potion" or g == "rune" or g == "explosive"
        if (slot or potion) and Bo.Relevant(fam, ctx.class) then
            for _, r in ipairs(fam.members) do
                if not r.spell and not seen[r[ID]] and N(r, REQ) <= ctx.level + 5 and Bo.UsableBy(r, ctx) then
                    seen[r[ID]] = true
                    out[#out + 1] = r[ID]
                end
            end
        end
    end
    -- enchant scrolls, armor kits and scopes, the materials of the enchants,
    -- and consumables made for your class
    local function addID(id)
        if not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    -- poisons are bound to the rogue: price what they are made of
    for _, fam in ipairs(self:Families()) do
        if Bo.Relevant(fam, ctx.class) then
            for _, r in ipairs(fam.members) do
                if not r.spell and Bo.SelfMade(r[ID], r) and N(r, REQ) <= ctx.level + 5 and Bo.UsableBy(r, ctx) then
                    local rc = ns.Recipe(ns.madeBy[r[ID]][1])
                    for _, rg in ipairs(rc and rc.reagents or {}) do addID(rg[1]) end
                end
            end
        end
    end
    for _, c in ipairs(self:UpgradeCandidates(ctx)) do
        if c.r.spell then
            local idx = ns.bySpell and ns.bySpell[c.r[ID]]
            local rc = idx and ns.Recipe(idx)
            for _, rg in ipairs(rc and rc.reagents or {}) do addID(rg[1]) end
        else
            addID(c.r[ID])
        end
    end
    for _, r in ipairs(ClassItems(ctx.class)) do
        if N(r, REQ) <= ctx.level + 5 then addID(r[ID]) end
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
    if c.slot == "drink" then return "Drink" end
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

-- one row: icon, a title line with a right-hand value, a second line; x
-- moves it right (two columns in one section)
local function PlanRow(s, cy, w, title, value, line, x)
    x = x or 0
    local b = s:Slot(26)
    b:SetPoint("TOPLEFT", x + 8, -cy)
    local t = s:Text("GameFontNormalSmall")
    t:SetPoint("TOPLEFT", x + 40, -cy - 1)
    t:SetWidth(w - 40 - 62)
    t:SetWordWrap(false)
    t:SetText(title)
    local v = s:Text("GameFontHighlightSmall")
    v:SetPoint("TOPRIGHT", s, "TOPLEFT", x + w - 8, -cy - 1)
    v:SetJustifyH("RIGHT")
    v:SetText(value)
    local l = s:Text("GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", x + 40, -cy - 14)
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
            .. "\n" .. (c.price and (Bo.ShortCoin(c.price) .. (c.source == "vendor" and " at a vendor" or c.source == "made" and " in reagents" or "") .. " each, ")
                or c.earned and "Farmed or earned, not sold: bound to you. "
                or "No price yet, ")
            .. "lasts " .. Minutes(c.dur) .. ", " .. Round(c.points) .. " points."
            .. (clash and ("\nSkip it at a camp with a " .. clash .. ": they do not stack.") or "")
        local b = PlanRow(s, cy, w,
            SlotLabel(c) .. (clash and "  |cffff8040skip at camp|r" or ""),
            c.perHour and (Bo.ShortCoin(Round(c.perHour)) .. "|cff8c8c8c/h|r")
                or c.earned and "|cffffd100farm|r" or "|cff808080no price|r",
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

    y = self:DrawUpgrades(ui, ctx, y)
    return self:DrawPotions(ui, ctx, y)
end

---------------------------------------------------------------------------
-- Enchants and upgrades: the best permanent enchant, armor kit or scope for
-- each slot, at the same spending level as your set. They cost once, so the
-- levels compare their one-time cost: Budget keeps it small, Best value
-- buys a point when it is worth about 20 hours of boost (60 at level 60).
---------------------------------------------------------------------------
-- Proc enchants have no stats; these are rough averages (Crusader: 100
-- Strength for 15 seconds about once a minute)
local PROC_EST = {
    ["Weapon - Crusader"] = { 4, 25 },
    ["Weapon - Fiery Weapon"] = { 38, 15 },
    ["Weapon - Lifestealing"] = { 38, 10 },
}
local SHIELD_CLASS = { WARRIOR = true, PALADIN = true, SHAMAN = true }

local function UpgradePoints(r, fam, w)
    local est = fam.kind == "formula" and not fam.stat and PROC_EST[fam.label]
    if est then return (w[est[1]] or 0) * est[2], true end
    return Points(r, w)
end

-- What the character holds: two-hander?, "shield" or "holdable" in the
-- off hand. Unknown (another character, an uncached item): nil.
local function Held(ctx)
    if not ctx.own or not GetInventoryItemID then return nil end
    local function loc(slot)
        local id = GetInventoryItemID("player", slot)
        return id and select(9, ns.GetItemInfo(id)) or nil
    end
    local main, off = loc(16), loc(17)
    return main and main == "INVTYPE_2HWEAPON",
        off == "INVTYPE_SHIELD" and "shield" or off == "INVTYPE_HOLDABLE" and "holdable" or off and "other" or "none"
end

-- The slot keys a family can take, given what the character holds
local function UpgradeSlots(fam, ctx, spec)
    local out = {}
    for _, g in ipairs(Bo.ExGroups(fam)) do
        if g == "wperm" then
            local two = Held(ctx)
            local fits1h = B.Has(fam.slots, 512) or fam.slots == 0
            if two == nil or (two and B.Has(fam.slots, 1024)) or (two == false and fits1h) then out[#out + 1] = g end
        elseif g == "ranged" then
            if ctx.class == "HUNTER" then out[#out + 1] = g end
        elseif g == "s2048" or g == "s16384" then
            local _, off = Held(ctx)
            local want = g == "s2048" and "shield" or "holdable"
            if off then
                if off == want then out[#out + 1] = g end
            elseif g == "s2048" then
                if SHIELD_CLASS[ctx.class] and spec.shield then out[#out + 1] = g end
            elseif spec.kind == "caster" or spec.kind == "healer" then
                out[#out + 1] = g
            end
        elseif g:match("^s%d+$") then
            out[#out + 1] = g
        end
    end
    return out
end

-- Every candidate: { r, fam, slot, points, price, complete, est }
function Bo:UpgradeCandidates(ctx)
    local spec = SpecOf(ctx.class)
    local w = spec[2]
    local out = {}
    for _, fam in ipairs(self:Families()) do
        local perm = fam.kind == "formula" or fam.key:sub(1, 3) == "ep:"
        if perm and Bo.Relevant(fam, ctx.class) and fam.label:sub(1, 6) ~= "Spell " then
            local slots = UpgradeSlots(fam, ctx, spec)
            if #slots > 0 then
                for _, r in ipairs(fam.members) do
                    if Bo.UsableBy(r, ctx) and Bo.LevelOK(r, ctx) then
                        local points, est = UpgradePoints(r, fam, w)
                        if points > 0 then
                            -- quest enchants (Arcanums, Zandalar idols) are earned, not bought
                            local bound = Bo.BoundEnchant(r)
                            local price, complete
                            if not bound then price, complete = self:Cost(r) end
                            for _, slot in ipairs(slots) do
                                out[#out + 1] = { r = r, fam = fam, slot = slot, points = points, price = price,
                                    complete = complete, est = est, bound = bound }
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

local function UpgradeBudget(level) return 8 * level * level end -- copper, once

local function ChooseOnce(cands, tier, level, budget, pointValue)
    local best, score
    for _, c in ipairs(cands) do
        local s
        if c.bound then
            s = c.points -- a quest reward costs no gold: at every spending level
        elseif tier == "budget" then
            if c.price and c.price <= budget then s = c.points end
        elseif tier == "value" then
            if c.price then s = c.points * pointValue - c.price end
            if s and s <= 0 then s = nil end
        else
            if c.price then s = c.points end
        end
        if s and (not score or s > score or (s == score and (c.price or 0) < (best.price or 0))) then
            best, score = c, s
        end
    end
    if not best and (tier == "max" or tier == "luxury") then
        for _, c in ipairs(cands) do
            if not best or c.points > best.points then best = c end
        end
    end
    return best
end

local UPGRADE_ORDER, UPGRADE_LABEL = { wperm = 1, ranged = 2 }, { wperm = "Weapon", ranged = "Ranged" }
for i, s in ipairs(B.ENCHANT_SLOTS) do
    UPGRADE_ORDER["s" .. s[1]] = UPGRADE_ORDER["s" .. s[1]] or (2 + i)
    UPGRADE_LABEL["s" .. s[1]] = s[2]
end

-- { picks = { candidate... }, cost, missing = n unpriced, tier }
function Bo:BuildUpgrades(ctx, tier)
    tier = tier or State().tier
    local min = tier == "luxury" and 0 or MIN_POINTS
    local bySlot = {}
    for _, c in ipairs(self:UpgradeCandidates(ctx)) do
        if c.points >= min then
            bySlot[c.slot] = bySlot[c.slot] or {}
            table.insert(bySlot[c.slot], c)
        end
    end
    local budget = UpgradeBudget(ctx.level)
    local pv = PointValue(ctx.level) * (ctx.level >= 60 and 60 or 20)
    local picks = {}
    for _, cands in pairs(bySlot) do
        local c = ChooseOnce(cands, tier, ctx.level, budget, pv)
        if c then picks[#picks + 1] = c end
    end
    table.sort(picks, function(a, b)
        local oa, ob = UPGRADE_ORDER[a.slot] or 99, UPGRADE_ORDER[b.slot] or 99
        if oa ~= ob then return oa < ob end
        return a.r[ID] < b.r[ID]
    end)
    local set = { picks = picks, cost = 0, missing = 0, partial = false, tier = tier }
    for _, c in ipairs(picks) do
        if c.price then
            set.cost = set.cost + c.price
            if not c.complete then set.partial = true end
        elseif not c.bound then
            set.missing = set.missing + 1
        end
    end
    return set
end

-- rows in two columns; returns the height used
local function DrawGrid(s, list, w, draw)
    local cy = UI.SECTION_TOP
    for i, e in ipairs(list) do
        local col = (i - 1) % 2
        draw(e, cy, col * (w + COL_GAP))
        if col == 1 or i == #list then cy = cy + ROW end
    end
    return cy
end

local function NothingText(s, text)
    local t = s:Text("GameFontDisableSmall")
    t:SetPoint("TOPLEFT", 10, -UI.SECTION_TOP)
    t:SetWidth(UI.CW - 20)
    t:SetText(text)
    return UI.SECTION_TOP + 20
end

function Bo:DrawUpgrades(ui, ctx, y)
    local set = self:BuildUpgrades(ctx, Bo.Tier())
    local w = math.floor((UI.CW - COL_GAP) / 2)
    local s = ui:AcquireSection("Enchants and upgrades  |cff8c8c8c" .. (set.cost > 0
        and (Bo.ShortCoin(set.cost, set.partial or set.missing > 0) .. " once, they stay") or "they stay") .. "|r", y)
    local h
    if #set.picks == 0 then
        h = NothingText(s, set.tier == "budget" and "Nothing cheap enough yet. Try Best value, or scan prices."
            or "Nothing to suggest. Scan prices at the auction house, or try another spending level.")
    else
        h = DrawGrid(s, set.picks, w, function(c, cy, x)
            local eff = c.est and "proc" or Bo.Effect(c.r, c.fam)
            local quest = c.bound and ns.RewardQuests and ns.RewardQuests(c.r[ID])[1]
            local cost = c.bound and "|cffffd100quest|r"
                or c.price and Bo.ShortCoin(c.price, not c.complete) or "|cff808080no price|r"
            local tip = c.fam.label .. (eff ~= "" and (": " .. eff) or "")
                .. "\n" .. (c.bound and ("A quest reward, bound to you" .. (quest and (": " .. quest.name) or ""))
                    or c.r.spell and ("An enchanter casts it; materials " .. (c.price and cost or "unpriced"))
                    or c.price and (cost .. " at the auction house") or "No price yet")
                .. ". Stays until you replace the item. About " .. Round(c.points) .. " points"
                .. (c.est and " (an average of the proc)" or "") .. "."
            local b = PlanRow(s, cy, w, UPGRADE_LABEL[c.slot] or "Enchant", cost,
                Bo.NameText(c.r) .. (eff ~= "" and ("  |cff8c8c8c" .. eff .. "|r") or ""), x)
            Bo.SetRecordSlot(b, c.r, tip)
        end)
    end
    return UI.Finish(s, h, y)
end

---------------------------------------------------------------------------
-- Potions: one at a time (they share a cooldown), so the best of each
-- kind: what is made for your class (rage potions for warriors), a combat
-- potion for your spec, healing and, for mana users, mana. The spending
-- level caps the price of one potion.
---------------------------------------------------------------------------
local CLASS_BITS = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128,
    WARLOCK = 256, DRUID = 1024 }
local RESOURCE = { WARRIOR = "Rage", ROGUE = "Energy", DRUID = "Rage or energy" }
local NOT_A_POTION = { "Dreamless Sleep" } -- heals only while you sleep

local function ClassCount(mask)
    local n = 0
    for _, bit in pairs(CLASS_BITS) do
        if B.Has(mask, bit) then n = n + 1 end
    end
    return n
end

-- Potions and drinks only a few classes can use (Rage Potion, Thistle Tea).
-- Only the rage and energy classes: the other class-only consumables are
-- poisons, scrolls, gadgets and an unblessed grenade.
local classItems
function ClassItems(cls)
    if not classItems then
        classItems = {}
        B:Load()
        local REQUIRES = FD.REQUIRES
        for _, r in ipairs(B.records) do
            local req = not r.spell and r[FD.CLASS] == 0 and (r[SUB] == 1 or r[SUB] == 5)
                and type(r[REQUIRES]) == "table" and r[REQUIRES][1] or 0
            if req > 0 and ClassCount(req) <= 3 and ns.IsTradable(r[ID])
                and not B:Name(r):find("Test", 1, true) then
                for c, bit in pairs(CLASS_BITS) do
                    if RESOURCE[c] and B.Has(req, bit) then
                        classItems[c] = classItems[c] or {}
                        table.insert(classItems[c], r)
                    end
                end
            end
        end
    end
    return classItems[cls] or {}
end

local function PotionBudget(level, tier)
    if tier == "budget" then return level * level end -- copper, one potion
    if tier == "value" then return 4 * level * level end
end

local function ChooseUse(cands, tier, level)
    local cap = PotionBudget(level, tier)
    local best
    for _, c in ipairs(cands) do
        local price = B.Price(c.r)
        if price and (not cap or price <= cap) then
            if not best or c.strength > best.strength or (c.strength == best.strength and price < best.price) then
                best = { r = c.r, fam = c.fam, strength = c.strength, price = price, label = c.label }
            end
        end
    end
    if not best and not cap then
        for _, c in ipairs(cands) do
            if not best or c.strength > best.strength then best = c end
        end
    end
    return best
end

-- { { label, r, fam, price, strength }... }
function Bo:BuildPotions(ctx, tier)
    tier = tier or State().tier
    local spec = SpecOf(ctx.class)
    local w = spec[2]
    local kinds = {}
    local function add(label, cands)
        local c = ChooseUse(cands, tier, ctx.level)
        if c then
            c.label = label
            kinds[#kinds + 1] = c
        end
    end
    local function ok(r)
        if not (Bo.UsableBy(r, ctx) and Bo.LevelOK(r, ctx)) then return false end
        local name = B:Name(r)
        for _, bad in ipairs(NOT_A_POTION) do
            if name:find(bad, 1, true) then return false end
        end
        return true
    end
    -- made for your class (druids: only for feral)
    if ctx.class ~= "DRUID" or spec.kind == "melee" or spec.kind == "tank" then
        local cands = {}
        for _, r in ipairs(ClassItems(ctx.class)) do
            if ok(r) then cands[#cands + 1] = { r = r, strength = N(r, FD.ILVL) } end
        end
        add(RESOURCE[ctx.class] or "For your class", cands)
    end
    local mine = {}
    for _, r in ipairs(ClassItems(ctx.class)) do mine[r] = true end
    local combat, heal, mana = {}, {}, {}
    for _, fam in ipairs(self:Families()) do
        if Bo.ExGroups(fam)[1] == "potion" and Bo.Relevant(fam, ctx.class) then
            for _, r in ipairs(fam.members) do
                if ok(r) then
                    if fam.kind == "buff" and not mine[r] then
                        local p = Points(r, w)
                        if p >= MIN_POINTS then combat[#combat + 1] = { r = r, fam = fam, strength = p } end
                    elseif fam.kind == "restore" and fam.hm == 1 then
                        heal[#heal + 1] = { r = r, fam = fam, strength = fam.strength[r] }
                    elseif fam.kind == "restore" and fam.hm == 2 then
                        mana[#mana + 1] = { r = r, fam = fam, strength = fam.strength[r] }
                    end
                end
            end
        end
    end
    add("Combat", combat)
    add("Healing", heal)
    add("Mana", mana)
    return kinds
end

function Bo:DrawPotions(ui, ctx, y)
    local kinds = self:BuildPotions(ctx, Bo.Tier())
    local w = math.floor((UI.CW - COL_GAP) / 2)
    local s = ui:AcquireSection("Potions  |cff8c8c8cone every 2 minutes, take the best of each|r", y)
    local h
    if #kinds == 0 then
        h = NothingText(s, "Nothing cheap enough yet. Try Best value, or scan prices at the auction house.")
    else
        h = DrawGrid(s, kinds, w, function(c, cy, x)
            local eff = c.fam and c.fam.kind == "buff" and Bo.Effect(c.r, c.fam) or ""
            local cost = c.price and (Bo.ShortCoin(c.price) .. "|cff8c8c8c each|r") or "|cff808080no price|r"
            local b = PlanRow(s, cy, w, c.label, cost,
                Bo.NameText(c.r) .. (eff ~= "" and ("  |cff8c8c8c" .. eff .. "|r") or ""), x)
            Bo.SetRecordSlot(b, c.r, c.label .. (c.price and ("\n" .. Bo.ShortCoin(c.price) .. " each") or "\nNo price yet")
                .. (c.label == RESOURCE[ctx.class] and ("\nOnly a few classes can use it: "
                    .. "good value for a fight or a pull.") or ""))
        end)
    end
    if not ctx.own then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -h - 2)
        t:SetText("Not your character: professions and reputation are not checked.")
        h = h + 18
    end
    return UI.Finish(s, h, y)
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
