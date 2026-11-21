-- Roni's ItemPedia - boosts: the consumables and enchants worth using at a
-- class and level. Items of the same kind form a family (armor kits,
-- sharpening stones, wizard oils, agility elixirs, healing potions,
-- "Wrist - Stamina" enchants...). For each family that suits the class the
-- Boosts tab shows the strongest one usable at the level, the weaker (and
-- usually cheaper) ones below it and the next one to come. Item pages get
-- an "Alternatives" section with the whole family and its prices.
-- Uses the item browser's records (Browse.lua, Data/ItemBrowse.lua).
local ADDON, ns = ...

local Bo = {}
ns.Boosts = Bo
local B = ns.Browse
local UI = ns.UI

local F, Has, N = B.F, B.Has, B.N
local FD = B.FIELD
local ID, CLASS, SUB, ILVL, REQ, FLAGS, V1, V2, STATS =
    FD.ID, FD.CLASS, FD.SUB, FD.ILVL, FD.REQ, FD.FLAGS, FD.V1, FD.V2, FD.STATS

---------------------------------------------------------------------------
-- Classes and the stats that help them
---------------------------------------------------------------------------
local CLASS_IDS = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11,
}
local CLASS_WORDS = {}
for file in pairs(CLASS_IDS) do CLASS_WORDS[file:lower()] = file end

local function ClassLabel(file)
    local t = LOCALIZED_CLASS_NAMES_MALE
    return (t and t[file]) or (file:sub(1, 1) .. file:sub(2):lower())
end

local STAT_NAME = {
    [0] = "Mana", [1] = "Health", [3] = "Agility", [4] = "Strength", [5] = "Intellect", [6] = "Spirit",
    [7] = "Stamina", [12] = "Defense", [13] = "Dodge", [14] = "Parry", [15] = "Block", [31] = "Hit",
    [32] = "Crit", [36] = "Haste", [37] = "Weapon Skill", [38] = "Attack Power", [39] = "Ranged Attack Power",
    [41] = "Healing", [42] = "Spell Damage", [43] = "Mana per 5 sec.", [45] = "Spell Power",
    [46] = "Health per 5 sec.", [47] = "Spell Penetration", [48] = "Block Value", [50] = "Armor",
    [51] = "Fire Resistance", [52] = "Frost Resistance", [53] = "Holy Resistance", [54] = "Shadow Resistance",
    [55] = "Nature Resistance", [56] = "Arcane Resistance",
    [84] = "Holy Spell Damage", [85] = "Fire Spell Damage", [86] = "Nature Spell Damage",
    [87] = "Frost Spell Damage", [88] = "Shadow Spell Damage", [89] = "Arcane Spell Damage",
    [117] = "Fishing", [127] = "Attack Power vs Demons", [131] = "Attack Power vs Beasts",
    [200] = "Weapon Damage", [201] = "Movement Speed", [202] = "Feral Attack Power",
}
-- Buff and enchant amounts that are a chance, not points
local PERCENT = { [13] = true, [14] = true, [15] = true, [31] = true, [32] = true, [36] = true, [201] = true }
-- Situational stats: never a family's main stat
local SIDE_STAT = { [47] = true, [117] = true, [127] = true, [131] = true, [201] = true }

local function Stats(...)
    local t = {}
    for i = 1, select("#", ...) do
        for _, s in ipairs((select(i, ...))) do t[s] = true end
    end
    return t
end
local MELEE  = { 1, 3, 4, 7, 31, 32, 37, 38, 50, 200 }
local CASTER = { 0, 1, 5, 6, 7, 42, 43, 45, 50 }
local CLASS_STATS = {
    WARRIOR = Stats(MELEE, { 12, 13, 14, 15, 48 }),
    ROGUE   = Stats(MELEE, { 13 }),
    PALADIN = Stats(MELEE, CASTER, { 12, 15, 41, 48, 84 }),
    SHAMAN  = Stats(MELEE, CASTER, { 15, 41, 48, 85, 86, 87 }),
    HUNTER  = Stats({ 0, 1, 3, 5, 7, 31, 32, 38, 39, 43, 50 }), -- weapon damage: scopes only
    DRUID   = Stats({ 1, 3, 4, 7, 13, 31, 38, 50, 202 }, CASTER, { 41, 86, 89 }),
    MAGE    = Stats(CASTER, { 85, 87, 89 }),
    WARLOCK = Stats(CASTER, { 85, 88 }),
    PRIEST  = Stats(CASTER, { 41, 84, 88 }),
}
-- side stats that make a family worth it on their own (caster upkeep)
local CASTER_SIDE = { [0] = true, [5] = true, [6] = true, [41] = true, [42] = true, [43] = true, [45] = true }
local MANA_USER = { PALADIN = true, HUNTER = true, SHAMAN = true, DRUID = true, MAGE = true, WARLOCK = true, PRIEST = true }
local RANGED_USER = { WARRIOR = true, ROGUE = true, HUNTER = true }

---------------------------------------------------------------------------
-- Families
---------------------------------------------------------------------------
local GROUPS = {
    { key = "weapon",  label = "Weapon" },
    { key = "armor",   label = "Armor" },
    { key = "enchant", label = "Enchants" },
    { key = "elixir",  label = "Elixirs and flasks" },
    { key = "scroll",  label = "Scrolls" },
    { key = "food",    label = "Buff food" },
    { key = "potion",  label = "Potions" },
    { key = "restore", label = "Healing and mana" },
}
local GROUP_ORDER = {}
for i, g in ipairs(GROUPS) do GROUP_ORDER[g.key] = i end

local BUFF_GROUP = { [1] = "potion", [2] = "elixir", [3] = "elixir", [4] = "scroll", [5] = "food" }
local BUFF_NOUN = { [1] = "potions", [2] = "elixirs", [3] = "flasks", [4] = "scrolls", [5] = "food" }
-- consumable subclass -> label by what it restores (1 health, 2 mana, 3 both)
local RESTORE = {
    [1] = { "Healing potions", "Mana potions", "Rejuvenation potions" },
    [5] = { "Food", "Drinks", "Food and drink" },
    [7] = { "Bandages" },
}
local function WeaponSlots(slots) -- one-hand, two-hand or ranged weapon (0: any weapon)
    return slots == 0 or Has(slots, 512) or Has(slots, 1024) or Has(slots, 4096)
end

-- Highest stat (ties: lower stat ID) and its value
local function MainStat(r)
    local list = r[STATS]
    if type(list) ~= "table" then return nil end
    local best, bv
    for i = 1, #list, 2 do
        local s, v = list[i], list[i + 1]
        if STAT_NAME[s] and not SIDE_STAT[s] and v > 0 and (not bv or v > bv or (v == bv and s < best)) then
            best, bv = s, v
        end
    end
    return best, bv
end

local function StatOf(r, stat)
    local list = r[STATS]
    if type(list) ~= "table" then return 0 end
    local sum = 0
    for i = 1, #list, 2 do
        if list[i] == stat then sum = sum + list[i + 1] end
    end
    return sum
end

-- "Instant Poison III" -> "Instant Poison"
local function Stem(name)
    name = name or ""
    name = name:gsub("%s+Rank%s+%d+$", ""):gsub("%s+[IVX]+$", "")
    return name
end

local function SlotText(mask)
    if mask == 0 then return "Weapon" end
    local parts = {}
    for _, s in ipairs(B.ENCHANT_SLOTS) do
        local skip = s[1] == 1024 and Has(mask, 512) -- "Weapon" covers two-handers too
        if Has(mask, s[1]) and not skip then parts[#parts + 1] = s[2] end
    end
    return table.concat(parts, ", ")
end

-- Family key, kind, group, main stat and (restores) what it restores.
local function Classify(r)
    local flags = N(r, FLAGS)
    if r.spell then
        local stat = MainStat(r)
        if stat then return "f:" .. N(r, V1) .. ":" .. stat, "formula", "enchant", stat end
        return "fn:" .. N(r, V1) .. ":" .. B:Name(r), "formula", "enchant" -- Crusader, Fiery...
    end
    local class, id = r[CLASS], r[ID]
    if class == 2 or class == 4 then return nil end
    local name = ns.ItemMeta(id)
    if not name or not ns.IsTradable(id) then return nil end -- only what can be bought
    -- test items, and conjured ones (mages make them; no auction house)
    if name:find("%f[%w]Test%f[%W]") or name:find("^Conjured ") then return nil end
    if Has(flags, F.ENCHANT) or Has(flags, F.TEMP_ENCHANT) then
        local stat = MainStat(r)
        local slots = N(r, V1)
        if Has(flags, F.ENCHANT) and name:find("^Enchant ") then
            -- enchant scrolls join the formula that makes them
            if stat then return "f:" .. slots .. ":" .. stat, "formula", "enchant", stat end
            return "fn:" .. slots .. ":" .. name, "formula", "enchant"
        end
        local group = WeaponSlots(slots) and "weapon" or "armor"
        local tail = stat and tostring(stat) or ("n:" .. Stem(ns.ItemMeta(id)))
        local kind = Has(flags, F.ENCHANT) and "ep" or "et"
        return kind .. ":" .. slots .. ":" .. N(r, V2) .. ":" .. tail, "enh", group, stat
    end
    if class ~= 0 then return nil end
    local sub = r[SUB]
    if Has(flags, F.BUFF) then
        local stat = MainStat(r)
        if not stat then return nil end
        return "b:" .. sub .. ":" .. stat, "buff", BUFF_GROUP[sub] or "potion", stat
    end
    if RESTORE[sub] then
        local hm = (Has(flags, F.HEALS) and 1 or 0) + (Has(flags, F.MANA) and 2 or 0)
        if hm > 0 and RESTORE[sub][hm] then return "r:" .. sub .. ":" .. hm, "restore", "restore", nil, hm end
    end
end

-- Longest run of words most names share ("Light Armor Kit", "Heavy Armor
-- Kit" -> "Armor Kit"); nil when there is none worth showing. "Most": all of
-- two names, 60% of more (one odd name must not spoil "Wizard Oil").
local STOP = { ["of"] = true, ["the"] = true, ["-"] = true, ["a"] = true }
local function CommonWords(names)
    if #names == 1 then return names[1] end
    local need = #names <= 2 and #names or math.ceil(#names * 0.6)
    local best, bestLen = nil, 0
    for c = 1, math.min(3, #names) do
        local words = {}
        for w in names[c]:gmatch("%S+") do words[#words + 1] = w end
        for len = #words, bestLen + 1, -1 do
            for i = 1, #words - len + 1 do
                local meaningful = false
                for j = i, i + len - 1 do
                    if not STOP[words[j]:lower()] then meaningful = true end
                end
                if meaningful and len > bestLen then
                    local run = " " .. table.concat(words, " ", i, i + len - 1) .. " "
                    local count = 0
                    for k = 1, #names do
                        if (" " .. names[k] .. " "):find(run, 1, true) then count = count + 1 end
                    end
                    if count >= need then best, bestLen = run:sub(2, -2), len end
                end
            end
        end
    end
    return best
end

local function Label(fam)
    if fam.kind == "formula" then
        if fam.stat then return SlotText(fam.slots) .. " - " .. STAT_NAME[fam.stat] end
        return (B:Name(fam.members[1]):gsub("^Enchant ", ""))
    end
    if fam.kind == "restore" then return RESTORE[fam.sub][fam.hm] end
    if fam.kind == "buff" then return STAT_NAME[fam.stat] .. " " .. (BUFF_NOUN[fam.sub] or "consumables") end
    local names = {}
    for i, r in ipairs(fam.members) do names[i] = B:Name(r) end
    return CommonWords(names)
        or (fam.stat and (STAT_NAME[fam.stat] .. " (" .. SlotText(fam.slots) .. ")"))
        or names[1]
end

-- All families, strongest member first. Built once.
function Bo:Families()
    if self.families then return self.families end
    B:Load()
    local fams, byKey, byItem, bySpell = {}, {}, {}, {}
    for _, r in ipairs(B.records) do
        local key, kind, group, stat, hm = Classify(r)
        if key then
            local fam = byKey[key]
            if not fam then
                fam = {
                    key = key, kind = kind, group = group, stat = stat, hm = hm, members = {}, strength = {},
                    sub = r[SUB], slots = N(r, V1), weapons = kind == "enh" and N(r, V2) or 0,
                }
                fam.ranged = Has(fam.slots, 4096) and not Has(fam.slots, 512) and not Has(fam.slots, 1024)
                byKey[key] = fam
                fams[#fams + 1] = fam
            end
            fam.members[#fam.members + 1] = r
            fam.stats = fam.stats or {}
            local list = r[STATS]
            if type(list) == "table" then
                for i = 1, #list, 2 do fam.stats[list[i]] = true end
            end
            fam.strength[r] = stat and StatOf(r, stat) or N(r, ILVL)
            if r.spell then bySpell[r[ID]] = fam else byItem[r[ID]] = fam end
        end
    end
    for _, fam in ipairs(fams) do
        local s = fam.strength
        table.sort(fam.members, function(a, b)
            if s[a] ~= s[b] then return s[a] > s[b] end
            if N(a, ILVL) ~= N(b, ILVL) then return N(a, ILVL) > N(b, ILVL) end
            return a[ID] < b[ID]
        end)
        fam.label = Label(fam) or "?"
    end
    -- two families with one name ("Scroll of Imbue" fire and frost): add the stat
    local seen = {}
    for _, fam in ipairs(fams) do
        local k = fam.group .. "|" .. fam.label
        seen[k] = (seen[k] or 0) + 1
    end
    for _, fam in ipairs(fams) do
        if seen[fam.group .. "|" .. fam.label] > 1 and fam.stat and fam.kind ~= "formula" then
            fam.label = fam.label .. " (" .. STAT_NAME[fam.stat] .. ")"
        end
    end
    table.sort(fams, function(a, b)
        if a.group ~= b.group then return GROUP_ORDER[a.group] < GROUP_ORDER[b.group] end
        if a.label ~= b.label then return a.label < b.label end
        return a.key < b.key
    end)
    self.families, self.byItem, self.bySpell = fams, byItem, bySpell
    return fams
end

-- The family of an item or formula link, and its record.
function Bo:FamilyOf(link)
    self:Families()
    local spell = type(link) == "string" and link:match("^spell:(%d+)")
    local fam = spell and self.bySpell[tonumber(spell)] or self.byItem[ns.ItemID(link) or -1]
    if not fam then return nil end
    local id = spell and tonumber(spell) or ns.ItemID(link)
    for _, r in ipairs(fam.members) do
        if r[ID] == id and (r.spell or false) == (spell and true or false) then return fam, r end
    end
    return fam
end

---------------------------------------------------------------------------
-- Who it is for: the player, or a class and level from the search box
---------------------------------------------------------------------------
-- "40", "mage", "mage 40", "warrior 30 kit": class and level words are
-- taken out, the rest narrows the families by name.
function Bo:Context(query)
    local _, myClass = UnitClass("player")
    local myLevel = UnitLevel("player") or 1
    local cls, level, words = nil, nil, {}
    for w in (query or ""):lower():gmatch("%S+") do
        local n = tonumber(w)
        if n and n >= 1 and n <= 100 and not level then
            level = math.floor(n)
        elseif CLASS_WORDS[w] and not cls then
            cls = CLASS_WORDS[w]
        else
            words[#words + 1] = w
        end
    end
    cls = cls or myClass or "WARRIOR"
    level = level or myLevel
    local own = cls == myClass and level == myLevel
    local p
    if own then
        p = B.ReadPlayer()
    else
        p = {
            classID = CLASS_IDS[cls] or 0, raceID = 0, skills = {}, skillCache = {}, anySkill = true,
            weapons = B.SetOf(B.WEAPON_OK[cls]), armor = B.SetOf(B.ARMOR_OK[cls]),
        }
        if cls == myClass then p.raceID = select(3, UnitRace("player")) or 0 end
    end
    p.level = level
    return { class = cls, level = level, own = own, p = p, text = table.concat(words, " ") }
end

local function WeaponsOK(fam, cls)
    if fam.weapons == 0 then return true end
    for _, sub in ipairs(B.WEAPON_OK[cls] or {}) do
        if Has(fam.weapons, 2 ^ sub) then return true end
    end
    return false
end

-- Does this kind of boost help the class at all?
local function Relevant(fam, cls)
    if fam.kind == "restore" then return fam.hm ~= 2 or MANA_USER[cls] or false end
    if not WeaponsOK(fam, cls) then return false end
    local stats = CLASS_STATS[cls] or {}
    local stat = fam.stat
    if not stat then -- poisons, proc oils and proc enchants: melee weapons
        return (fam.group ~= "enchant" or WeaponSlots(fam.slots)) and stats[200] or false
    end
    if fam.ranged then return (RANGED_USER[cls] and (stat == 200 or stats[stat])) or false end
    if stats[stat] then return true end
    -- a side stat that helps (mana oil: healing first, but mana per 5 for mages)
    for s in pairs(fam.stats or {}) do
        if CASTER_SIDE[s] and stats[s] then return true end
    end
    return false
end
Bo.Relevant = Relevant

-- Enchanting formulas have no level: an enchanter with up to 5 skill per
-- character level (the skill cap while levelling) is "your level".
local function SkillCap(level) return math.max(50, level * 5) end

local function LevelOK(r, ctx)
    if r.spell then return B.SkillReq(r) <= SkillCap(ctx.level) end
    return N(r, REQ) <= ctx.level
end
Bo.LevelOK = LevelOK

-- The level a member becomes usable at
local function UnlockLevel(r)
    if r.spell then return math.ceil(B.SkillReq(r) / 5) end
    return N(r, REQ)
end
Bo.UnlockLevel = UnlockLevel

local function UsableBy(r, ctx)
    if r.spell then return true end -- an enchanter applies it
    return B.Usable(r, ctx.p)
end
Bo.UsableBy = UsableBy

-- Auction price in copper; formulas cost their reagents. Second value:
-- false when some reagent has no price (the cost is then a minimum).
function Bo:Cost(r)
    if not r.spell then return B.Price(r), true end
    local idx = ns.bySpell[r[ID]]
    local rc = idx and ns.Recipe(idx)
    if not rc then return nil, false end
    local total, complete = 0, true
    for _, rg in ipairs(rc.reagents) do
        local p = B.Price({ rg[1] })
        if p then total = total + p * rg[2] else complete = false end
    end
    if total == 0 then return nil, false end
    return total, complete
end

local function Cheapest(list)
    local best, bp = list[1], nil
    for _, r in ipairs(list) do
        local p = Bo:Cost(r)
        if p and (not bp or p < bp) then best, bp = r, p end
    end
    return best
end

-- Best usable member, weaker ones (cheapest of each strength), next one.
function Bo:Pick(fam, ctx)
    local tiers, order, nextUp = {}, {}, nil
    for _, r in ipairs(fam.members) do
        if UsableBy(r, ctx) then
            if LevelOK(r, ctx) then
                local s = fam.strength[r]
                if not tiers[s] then tiers[s] = {}; order[#order + 1] = s end
                tiers[s][#tiers[s] + 1] = r
            elseif #order == 0 and (not nextUp or UnlockLevel(r) < UnlockLevel(nextUp)) then
                nextUp = r -- stronger than anything usable now, soonest first
            end
        end
    end
    if #order == 0 then return nil, {}, nextUp end
    local alts = {}
    for i = 2, #order do alts[#alts + 1] = Cheapest(tiers[order[i]]) end
    return Cheapest(tiers[order[1]]), alts, nextUp
end

local function MatchesText(fam, text)
    if text == "" then return true end
    if fam.label:lower():find(text, 1, true) then return true end
    for _, r in ipairs(fam.members) do
        if B:Name(r):lower():find(text, 1, true) then return true end
    end
    return false
end

-- { fam, best, alts, nextUp } for every family that suits the class.
function Bo:Picks(ctx)
    local out = {}
    for _, fam in ipairs(self:Families()) do
        if Relevant(fam, ctx.class) and MatchesText(fam, ctx.text) then
            local best, alts, nextUp = self:Pick(fam, ctx)
            if best then out[#out + 1] = { fam = fam, best = best, alts = alts, nextUp = nextUp } end
        end
    end
    return out
end

local function Link(r) return (r.spell and "spell:" or "item:") .. r[ID] end
Bo.Link = Link

-- Left list of the Boosts tab: the best pick of each family.
function Bo:Links(query)
    self.query = query or ""
    local ctx = self:Context(self.query)
    local links, extra = {}, {}
    for _, pk in ipairs(self:Picks(ctx)) do
        local link = Link(pk.best)
        links[#links + 1] = link
        local t = pk.fam.label .. ": best at level " .. ctx.level
        if #pk.alts > 0 then t = t .. ", " .. #pk.alts .. " weaker and cheaper" end
        if pk.nextUp then t = t .. ". Next: " .. B:Name(pk.nextUp) .. " at level " .. UnlockLevel(pk.nextUp) end
        extra[link] = t .. "."
    end
    return links, extra
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function ShortCoin(c, partial)
    if not c then return "|cff808080-|r" end
    local t
    if c >= 100000 then t = ("|cffffd100%dg|r"):format(math.floor(c / 10000 + 0.5))
    elseif c >= 10000 then t = ("|cffffd100%.1fg|r"):format(c / 10000)
    elseif c >= 100 then t = ("|cffc7c7cf%ds|r"):format(math.floor(c / 100 + 0.5))
    else t = ("|cffeda55f%dc|r"):format(c) end
    return partial and (t .. "+") or t
end
Bo.ShortCoin = ShortCoin

-- "+24 Armor, +3 Stamina": the family's stat first
local function Effect(r, fam)
    local list, parts = r[STATS], {}
    if type(list) ~= "table" then return "" end
    local function add(s, v)
        parts[#parts + 1] = "+" .. v .. (PERCENT[s] and "%" or "") .. " " .. STAT_NAME[s]
    end
    for i = 1, #list, 2 do
        if list[i] == fam.stat then add(list[i], list[i + 1]) end
    end
    for i = 1, #list, 2 do
        if list[i] ~= fam.stat and STAT_NAME[list[i]] and #parts < 2 then add(list[i], list[i + 1]) end
    end
    return table.concat(parts, ", ")
end
Bo.Effect = Effect

local function NameText(r)
    local q = r.spell and 1 or B:Quality(r[ID])
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    local hex = c and c.hex or (c and ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255)) or "|cffffffff"
    return hex .. B:Name(r) .. "|r"
end

local function SetRecordSlot(b, r, extra, selected)
    if r.spell then
        ns.SetSlotSpell(b, r[ID], extra, true, selected)
    else
        ns.SetSlot(b, "item:" .. r[ID], nil, extra, selected, B:Quality(r[ID]))
    end
end

local function CostText(r)
    local c, complete = Bo:Cost(r)
    if r.spell then return "|cff8c8c8cmats|r " .. ShortCoin(c, c and not complete) end
    return ShortCoin(c)
end

local function ReqText(r)
    if r.spell then return "skill " .. B.SkillReq(r) end
    local req = N(r, REQ)
    return req > 0 and ("Lv " .. req) or "any level"
end

local ALT_SLOT = 30
local MAX_ALTS = 3

-- The Boosts page: one row per family, grouped.
function UI:RenderBoosts()
    local query = (ns.db.tab == "Boosts" and self.search and self.search:GetText()) or Bo.query or ""
    local ctx = Bo:Context(query)
    local picks = Bo:Picks(ctx)
    local hdr = self.hdrSlot
    hdr.link, hdr.tipLink, hdr.label, hdr.extra = nil, nil, nil, nil
    hdr.icon:SetTexture("Interface\\Icons\\INV_Potion_93")
    hdr.count:SetText("")
    hdr:Show()
    self.hdrName:SetText("Boosts for a level " .. ctx.level .. " " .. ClassLabel(ctx.class))
    self.hdrName:SetTextColor(1, 0.82, 0)
    self.hdrSub:SetText("Best of each kind you can use, weaker and cheaper ones beside it."
        .. (ctx.own and "" or "  (not your character: professions and reputation are not checked)"))

    local CW, TOP = UI.CW, UI.SECTION_TOP
    local y = 0
    for _, g in ipairs(GROUPS) do
        local rows = {}
        for _, pk in ipairs(picks) do
            if pk.fam.group == g.key then rows[#rows + 1] = pk end
        end
        if #rows > 0 then
            local s = self:AcquireSection(g.label .. " (" .. #rows .. ")", y)
            local cy = TOP
            for _, pk in ipairs(rows) do
                local fam, best = pk.fam, pk.best
                local b = s:Slot(34)
                b:SetPoint("TOPLEFT", 10, -cy)
                SetRecordSlot(b, best, fam.label)
                -- the weaker ones and the next one, from the right edge
                local right = {}
                for i = 1, math.min(MAX_ALTS, #pk.alts) do right[#right + 1] = { r = pk.alts[i] } end
                if pk.nextUp then right[#right + 1] = { r = pk.nextUp, next = true } end
                local x = CW - 10 - #right * (ALT_SLOT + 6) + 6
                local textW = x - 52 - 12
                for _, e in ipairs(right) do
                    local a = s:Slot(ALT_SLOT)
                    a:SetPoint("TOPLEFT", x, -cy)
                    SetRecordSlot(a, e.r, e.next and ("Next: at level " .. UnlockLevel(e.r)) or ("Weaker: " .. fam.label))
                    local lbl = s:Text("GameFontHighlightSmall")
                    lbl:SetPoint("TOP", a, "BOTTOM", 0, -1)
                    lbl:SetText(e.next and ("|cffff8040Lv " .. UnlockLevel(e.r) .. "|r") or CostText(e.r))
                    x = x + ALT_SLOT + 6
                end
                local title = s:Text("GameFontNormalSmall")
                title:SetPoint("TOPLEFT", 52, -cy - 1)
                title:SetWidth(textW)
                title:SetWordWrap(false)
                title:SetText(fam.label .. ((#pk.alts > 0 or pk.nextUp) and "" or "  |cff8c8c8c(only one)|r"))
                local line = s:Text("GameFontHighlightSmall")
                line:SetPoint("TOPLEFT", 52, -cy - 17)
                line:SetWidth(textW)
                line:SetWordWrap(false)
                local eff = Effect(best, fam)
                line:SetText(NameText(best) .. (eff ~= "" and ("  |cff8c8c8c" .. eff .. "|r") or "")
                    .. "  " .. CostText(best))
                cy = cy + 48
            end
            y = UI.Finish(s, cy - 4, y)
        end
    end
    if #picks == 0 then
        local s = self:AcquireSection("Boosts", y)
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -TOP)
        t:SetText("Nothing for this class and level" .. (ctx.text ~= "" and (" matching \"" .. ctx.text .. "\"") or "") .. ".")
        y = UI.Finish(s, TOP + 16, y)
    end
    self.content:SetHeight(math.max(1, y))
end

local MAX_ROWS = 14

-- Item and formula pages: the rest of the family, strongest first, with
-- level, price and which one is best for you.
function UI:SectionAlternatives(link, y)
    local fam, rec = Bo:FamilyOf(link)
    if not fam or #fam.members < 2 then return y end
    local ctx = Bo:Context("")
    local best = Bo:Pick(fam, ctx)
    local members = fam.members
    -- a window of rows around this item in big families (food)
    local at = 1
    for i, r in ipairs(members) do
        if r == rec then at = i end
    end
    local first = math.max(1, math.min(at - math.floor(MAX_ROWS / 2), #members - MAX_ROWS + 1))
    local last = math.min(#members, first + MAX_ROWS - 1)
    local CW, TOP = UI.CW, UI.SECTION_TOP
    local s = self:AcquireSection("Alternatives: " .. fam.label .. " (" .. #members .. ")", y)
    local cy = TOP
    if first > 1 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText(first - 1 .. " stronger ones above")
        cy = cy + 16
    end
    for i = first, last do
        local r = members[i]
        local b = s:Slot(22)
        b:SetPoint("TOPLEFT", 10, -cy)
        SetRecordSlot(b, r, nil, r == rec)
        local ok = UsableBy(r, ctx)
        local levelOK = LevelOK(r, ctx)
        local eff = Effect(r, fam)
        local name = s:Text("GameFontHighlightSmall")
        name:SetPoint("LEFT", b, "RIGHT", 8, 0)
        name:SetWidth(CW - 40 - 150)
        name:SetWordWrap(false)
        name:SetText(NameText(r) .. (eff ~= "" and ("  |cff8c8c8c" .. eff .. "|r") or "")
            .. (r == best and "  |cff40ff40best for you|r" or "")
            .. ((not ok) and "  |cffff4040not for your class|r" or ""))
        local meta = s:Text("GameFontHighlightSmall")
        meta:SetPoint("RIGHT", s, "TOPRIGHT", -10, -cy - 11)
        meta:SetJustifyH("RIGHT")
        meta:SetText((levelOK and "|cff8c8c8c" or "|cffff8040") .. ReqText(r) .. "|r    " .. CostText(r))
        cy = cy + 26
    end
    if last < #members then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText(#members - last .. " weaker ones below")
        cy = cy + 16
    end
    return UI.Finish(s, cy, y)
end
