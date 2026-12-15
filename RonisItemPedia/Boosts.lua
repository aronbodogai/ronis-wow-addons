-- Roni's ItemPedia - boosts: the consumables and enchants worth using at a
-- class and level. Items of the same kind form a family (armor kits,
-- sharpening stones, wizard oils, agility elixirs, healing potions,
-- "Wrist - Stamina" enchants, water breathing elixirs and other utility
-- items...). For each family that suits the class the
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
local ID, CLASS, SUB, ILVL, REQ, FLAGS, V1, V2, V3, STATS =
    FD.ID, FD.CLASS, FD.SUB, FD.ILVL, FD.REQ, FD.FLAGS, FD.V1, FD.V2, FD.V3, FD.STATS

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
    [210] = "All Stats", -- ours: the same amount of all five attributes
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
local MELEE  = { 1, 3, 4, 7, 31, 32, 36, 37, 38, 50, 200 }
local CASTER = { 0, 1, 5, 6, 7, 42, 43, 45, 50 }
local CLASS_STATS = {
    WARRIOR = Stats(MELEE, { 12, 13, 14, 15, 48 }),
    ROGUE   = Stats(MELEE, { 13 }),
    PALADIN = Stats(MELEE, CASTER, { 12, 15, 41, 48, 84 }),
    SHAMAN  = Stats(MELEE, CASTER, { 15, 41, 48, 85, 86, 87 }),
    HUNTER  = Stats({ 0, 1, 3, 5, 7, 31, 32, 36, 38, 39, 43, 50 }), -- weapon damage: scopes only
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
    { key = "explosive", label = "Explosives" },
    { key = "restore", label = "Healing and mana" },
    { key = "util",    label = "Utility" },
}
local GROUP_ORDER = {}
for i, g in ipairs(GROUPS) do GROUP_ORDER[g.key] = i end

local DRINK_SUB = 50 -- ours: alcohol with a buff, apart from the food subclass
local BUFF_GROUP = { [1] = "potion", [2] = "elixir", [3] = "elixir", [4] = "scroll", [5] = "food", [DRINK_SUB] = "food" }
local BUFF_NOUN = { [1] = "potions", [2] = "elixirs", [3] = "flasks", [4] = "scrolls", [5] = "food", [DRINK_SUB] = "drinks" }
-- consumable subclass -> label by what it restores (1 health, 2 mana, 3 both)
local RESTORE = {
    [1] = { "Healing potions", "Mana potions", "Rejuvenation potions" },
    [5] = { "Food", "Drinks", "Food and drink" },
    [7] = { "Bandages" },
}
-- Utility effects: the v3 mask of items flagged UTILITY (tools/gen_item_browse.js UT)
local UTIL = {
    { 1, "Water Breathing" }, { 2, "Water Walking" }, { 4, "Slow Fall" }, { 8, "Invisibility" },
    { 16, "Detect Invisibility" }, { 32, "Detect Stealth" }, { 64, "Swim Speed" }, { 128, "Speed" },
    { 256, "Free Action" }, { 512, "Physical Immunity" }, { 1024, "Immunity" },
    { 32768, "Detect Undead" }, { 65536, "Detect Demons" }, { 131072, "Fear Immunity" },
    { 262144, "Damage Absorb" }, { 524288, "Holy Protection" }, { 1048576, "Fire Protection" },
    { 2097152, "Nature Protection" }, { 4194304, "Frost Protection" }, { 8388608, "Shadow Protection" },
    { 16777216, "Arcane Protection" },
}
local CURES = { { 16384, "Magic" }, { 8192, "Curse" }, { 4096, "Disease" }, { 2048, "Poison" } }
-- "Water Breathing", "Cure Disease and Poison"
local function UtilText(mask)
    local parts, cures = {}, {}
    for _, u in ipairs(UTIL) do
        if Has(mask, u[1]) then parts[#parts + 1] = u[2] end
    end
    for _, c in ipairs(CURES) do
        if Has(mask, c[1]) then cures[#cures + 1] = c[2] end
    end
    if #cures > 0 then
        local last = table.remove(cures)
        parts[#parts + 1] = "Cure " .. (#cures > 0 and (table.concat(cures, ", ") .. " and ") or "") .. last
    end
    return table.concat(parts, ", ")
end
Bo.UtilText = UtilText
-- consumable subclass -> what to call them; anything else is "items"
local UTIL_NOUN = { [1] = "potions", [2] = "elixirs", [3] = "flasks", [4] = "scrolls", [5] = "food" }

local function WeaponSlots(slots) -- one-hand, two-hand or ranged weapon (0: any weapon)
    return slots == 0 or Has(slots, 512) or Has(slots, 1024) or Has(slots, 4096)
end

-- Highest stat (ties: lower stat ID) and its value
local ALL_STATS = 210
local ATTRIBUTES = { 3, 4, 5, 6, 7 }

-- All five attributes by the same amount ("Enchant Chest - Stats"): that
-- amount, else nil
local function AllStats(list)
    local v
    for _, a in ipairs(ATTRIBUTES) do
        local found
        for i = 1, #list, 2 do
            if list[i] == a then found = list[i + 1] end
        end
        if not found or (v and found ~= v) then return nil end
        v = found
    end
    return v
end

local function MainStat(r)
    local list = r[STATS]
    if type(list) ~= "table" then return nil end
    local all = AllStats(list)
    if all then return ALL_STATS, all end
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
    if stat == ALL_STATS then return AllStats(list) or 0 end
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

-- What a Use: does besides stats (Data/ItemBrowse.lua LoadUseEffects):
-- { category, categorySeconds, ownSeconds, damageMin, damageMax,
--   damageOverTime, schoolMask, powerType, powerMin, powerMax, tags }.
-- Items in one category share its cooldown: 24 the explosives, 1153 runes
-- and Thistle Tea (apart from the potions), 4 the potions.
local CAT_EXPLOSIVE, CAT_RUNE = 24, 1153
local TAG = { STUN = 1, SELF = 2, BURN = 4, SUMMON = 8, FEAR = 16 }
local SCHOOL = { [1] = "Physical", [2] = "Holy", [4] = "Fire", [8] = "Nature", [16] = "Frost", [32] = "Shadow",
    [64] = "Arcane" }
local POWER = { [0] = "mana", [1] = "rage", [3] = "energy" }
-- families of the explosives, by what they do
local USE_LABEL = {
    ["x:dmg"] = "Dynamite", ["x:stun"] = "Bombs and grenades", ["x:burn"] = "Mana bombs",
    ["x:self"] = "Sapper charges", ["x:summon"] = "Sheep and mines", ["x:fear"] = "Scare bombs",
    ["r:mana"] = "Mana runes", ["r:energy"] = "Energy drinks", ["p:rage"] = "Rage potions",
    ["p:energy"] = "Energy potions", ["p:dmg"] = "Damage potions",
}

local useData
local function UseOf(id)
    if not useData then useData = ns.LoadUseEffects and ns.LoadUseEffects() or {} end
    return useData[id]
end
Bo.UseOf = UseOf

local function Num(n)
    return tostring(math.floor(n + 0.5))
end

local function Seconds(s)
    if s >= 60 and s % 60 == 0 then return math.floor(s / 60) .. " min" end
    return s .. " sec"
end
Bo.Seconds = Seconds

-- "340-460 Fire and a stun; own 5 min cooldown"
local function UseText(u)
    if not u then return "" end
    local parts = {}
    local school = SCHOOL[u[7] or 0] or "magic"
    if Has(u[11] or 0, TAG.BURN) then
        parts[#parts + 1] = "burns " .. Num(u[4]) .. "-" .. Num(u[5]) .. " mana"
    elseif (u[5] or 0) > 0 then
        parts[#parts + 1] = (u[4] == u[5] and Num(u[5]) or (Num(u[4]) .. "-" .. Num(u[5]))) .. " " .. school
    end
    if (u[6] or 0) > 0 then parts[#parts + 1] = "+" .. Num(u[6]) .. " " .. school .. " over time" end
    if (u[8] or -1) >= 0 and (u[10] or 0) > 0 then
        parts[#parts + 1] = (u[9] == u[10] and Num(u[10]) or (Num(u[9]) .. "-" .. Num(u[10]))) .. " " .. (POWER[u[8]] or "power")
    end
    local tags = u[11] or 0
    if Has(tags, TAG.STUN) then parts[#parts + 1] = "a stun" end
    if Has(tags, TAG.SELF) then parts[#parts + 1] = "hurts you too" end
    if Has(tags, TAG.SUMMON) then parts[#parts + 1] = "places a device" end
    if Has(tags, TAG.FEAR) then parts[#parts + 1] = "enemies flee" end
    local text = table.concat(parts, ", ")
    if (u[3] or 0) > (u[2] or 0) then text = text .. "; own " .. Seconds(u[3]) .. " cooldown" end
    return text
end
Bo.UseText = UseText

-- Family key and group of an item by its Use: data. Explosives and runes go
-- by their category whatever else they do; rage, energy and damage potions
-- only when nothing else places them (`late`).
local function UseFamily(r, late)
    local u = UseOf(r[ID])
    if not u then return nil end
    local cat, tags = u[1] or 0, u[11] or 0
    if cat == CAT_EXPLOSIVE then
        -- the Explosives subclass, and devices that deal damage (Portable Bronze
        -- Mortar); scrolls, Magic Dust and alarms share the lock but are no bombs
        if r[CLASS] ~= 0 or not (r[SUB] == 0 or (r[SUB] == 14 and (u[5] or 0) > 0)) then return nil end
        local k = Has(tags, TAG.BURN) and "burn" or Has(tags, TAG.SELF) and "self"
            or Has(tags, TAG.STUN) and "stun" or (u[5] or 0) > 0 and "dmg"
            or Has(tags, TAG.SUMMON) and "summon" or Has(tags, TAG.FEAR) and "fear"
        if k then return "x:" .. k, "explosive" end
        return nil
    end
    if cat == CAT_RUNE then
        if u[8] == 0 and (u[10] or 0) > 0 then return "r:mana", "potion" end
        if u[8] == 3 then return "r:energy", "potion" end
        return nil
    end
    if late and r[CLASS] == 0 then
        if u[8] == 1 then return "p:rage", "potion" end
        if u[8] == 3 then return "p:energy", "potion" end
        if (u[5] or 0) > 0 or (u[6] or 0) > 0 then return "p:dmg", "potion" end
    end
end

-- strength of an item by its Use: data (damage, power), else nil
local function UseStrength(r)
    local u = UseOf(r[ID])
    if not u then return nil end
    local s = ((u[4] or 0) + (u[5] or 0)) / 2 + (u[6] or 0) + ((u[9] or 0) + (u[10] or 0)) / 2
    return s > 0 and s or nil
end

-- Made for and by one class, and bound to who made it: rogue poisons are
-- bind on pickup since build 71309. Not on the auction house, but the
-- rogue makes them, so they stay in Boosts and cost their reagents.
local function SelfMade(id, r)
    local req = r and r[FD.REQUIRES]
    return ns.madeBy[id] ~= nil and type(req) == "table" and (req[1] or 0) > 0
end
Bo.SelfMade = SelfMade

-- What the reagents of one recipe cost, per item made. Second value:
-- false when some reagent has no price (the cost is then a minimum).
local function ReagentCost(idx)
    local rc = idx and ns.Recipe(idx)
    if not rc then return nil, false end
    local total, complete = 0, true
    for _, rg in ipairs(rc.reagents) do
        local p = B.Price({ rg[1] })
        if p then total = total + p * rg[2] else complete = false end
    end
    if total == 0 then return nil, false end
    return math.floor(total / math.max(1, rc.min or 1) + 0.5), complete
end
Bo.ReagentCost = ReagentCost

-- Head, shoulder and leg enchants from quests and reputation (Arcanums,
-- Zandalar signets, Argent Dawn mantles, Naxxramas guards): bound, never
-- on sale, yet the only way to enchant those slots.
local function BoundEnchant(r)
    if r.spell or not (r[CLASS] == 12 or r[CLASS] == 15) then return false end
    local slots = N(r, V1)
    return Has(N(r, FLAGS), F.ENCHANT) and (Has(slots, 1) or Has(slots, 2) or Has(slots, 128))
        and not ns.IsTradable(r[ID])
end
Bo.BoundEnchant = BoundEnchant

-- The level a quest enchant is for: its quest's required level (the
-- Arcanums need no level themselves), else its item level.
local boundLevel = {}
local function BoundLevel(r)
    local id = r[ID]
    if boundLevel[id] then return boundLevel[id] end
    local lv
    for _, q in ipairs(ns.RewardQuests and ns.RewardQuests(id) or {}) do
        local req = tonumber(q.reqLevel) or tonumber(q.level)
        if req and (not lv or req < lv) then lv = req end
    end
    lv = math.max(lv or N(r, ILVL), N(r, REQ))
    if ns.HasQuestieDB and ns.HasQuestieDB() then boundLevel[id] = lv end
    return lv
end

-- Buffs you farm or earn rather than buy: bound, never on sale, but part of
-- a raid kit. Jujus (quest items in the client) count as consumables.
local EARNED = {
    [12451] = true, [12460] = true, [12458] = true, [12455] = true, [12457] = true, [12459] = true, -- Jujus
    [8410] = true, [8411] = true, [8412] = true, [8423] = true, [8424] = true, -- Blasted Lands
    [20079] = true, -- Spirit of Zanza
    [18269] = true, [18284] = true, -- Gordok Green Grog, Kreeg's Stout Beatdown (Dire Maul tribute)
}
-- Alcohol: its buff is its own, not Well Fed, so it stacks with buff food
local DRINK = {
    [20709] = true, [21114] = true, [21151] = true, -- Rumsey Rum Light, Dark, Black Label
    [18269] = true, [18284] = true, -- Gordok Green Grog, Kreeg's Stout Beatdown
    [5265] = true, [5342] = true, -- Watered-down Beer, Raptor Punch
}
local function Earned(r)
    return not r.spell and EARNED[r[ID]] or false
end
Bo.Earned = Earned
-- subclass a record is grouped by: farmed buffs stack like elixirs (one per
-- stat in the set), so they join the elixirs
local function SubOf(r)
    if not r.spell and DRINK[r[ID]] then return DRINK_SUB end
    if Earned(r) then return 2 end
    return r[SUB]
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
    if Earned(r) then class = 0 end
    local util = Has(flags, F.UTILITY) and N(r, V3) or 0
    if class == 2 or (class == 4 and util == 0) then return nil end -- gear: only gadgets (Parachute Cloak)
    local name = ns.ItemMeta(id)
    -- only what can be bought, or what the class makes itself (poisons)
    if not name or not (ns.IsTradable(id) or SelfMade(id, r) or BoundEnchant(r) or Earned(r)) then return nil end
    -- test items, and conjured ones (mages make them; no auction house)
    if name:find("%f[%w]Test%f[%W]") or name:find("^Conjured ") then return nil end
    -- explosives and runes by their shared cooldown (the client's category)
    local useKey, useGroup = UseFamily(r)
    if useKey then return useKey, "use", useGroup end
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
    local sub = SubOf(r)
    -- food with a proc that stacks with Well Fed (Dragonbreath Chili)
    if sub == 5 and Has(flags, F.PROC) and not Has(flags, F.BUFF) then return "pf", "procfood", "food" end
    -- utility: potions, elixirs... by kind; gadgets and the rest together
    local utilKey = util > 0 and ("u:" .. ((class == 0 and UTIL_NOUN[sub]) and sub or "i") .. ":" .. util)
    if class ~= 0 then
        if utilKey then return utilKey, "util", "util" end
        return nil
    end
    if Has(flags, F.BUFF) then
        local stat = MainStat(r)
        if stat then return "b:" .. sub .. ":" .. stat, "buff", BUFF_GROUP[sub] or "potion", stat end
        if not utilKey then return nil end
    end
    if utilKey then return utilKey, "util", "util" end
    if RESTORE[sub] then
        local hm = (Has(flags, F.HEALS) and 1 or 0) + (Has(flags, F.MANA) and 2 or 0)
        if hm > 0 and RESTORE[sub][hm] then return "r:" .. sub .. ":" .. hm, "restore", "restore", nil, hm end
    end
    -- rage, energy and damage potions: their Use: data
    useKey, useGroup = UseFamily(r, true)
    if useKey then return useKey, "use", useGroup end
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
    if fam.kind == "use" then return USE_LABEL[fam.key] or fam.key end
    if fam.kind == "procfood" then return "Fire breath food" end
    if fam.kind == "restore" then return RESTORE[fam.sub][fam.hm] end
    if fam.kind == "util" then
        return UtilText(fam.util) .. " " .. ((fam.cls == 0 and UTIL_NOUN[fam.sub]) or "items")
    end
    if fam.kind == "buff" then return STAT_NAME[fam.stat] .. " " .. (BUFF_NOUN[fam.sub] or "consumables") end
    -- quest enchants: by slot and stat like the formulas ("Head, Legs - Stamina")
    if fam.kind == "enh" and fam.stat and BoundEnchant(fam.members[1]) then
        return SlotText(fam.slots) .. " - " .. STAT_NAME[fam.stat]
    end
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
        -- a buff with two stats about as big (Elixir of Brute Force: 18
        -- Strength and 18 Stamina) also joins the family of the second
        local extra = {}
        if kind == "buff" and stat and stat ~= ALL_STATS then
            local main = StatOf(r, stat)
            local list = r[STATS]
            for i = 1, #list, 2 do
                local s, v = list[i], list[i + 1]
                if s ~= stat and STAT_NAME[s] and not SIDE_STAT[s] and (PERCENT[s] or false) == (PERCENT[stat] or false)
                    and v * 2 >= main then
                    extra[#extra + 1] = s
                end
            end
        end
        local entries = key and { { key, stat } } or {}
        for _, s in ipairs(extra) do entries[#entries + 1] = { "b:" .. SubOf(r) .. ":" .. s, s, true } end
        for n, entry in ipairs(entries) do
            key, stat = entry[1], entry[2]
            local fam = byKey[key]
            if not fam then
                fam = {
                    key = key, kind = kind, group = group, stat = stat, hm = hm, members = {}, strength = {},
                    sub = SubOf(r), slots = kind == "util" and 0 or N(r, V1), weapons = kind == "enh" and N(r, V2) or 0,
                    util = kind == "util" and N(r, V3) or nil, cls = r[CLASS],
                }
                fam.ranged = Has(fam.slots, 4096) and not Has(fam.slots, 512) and not Has(fam.slots, 1024)
                if kind == "use" then
                    local p = key:sub(1, 1)
                    fam.ex = p == "x" and "explosive" or p == "r" and "rune" or "potion"
                end
                byKey[key] = fam
                fams[#fams + 1] = fam
            end
            fam.members[#fam.members + 1] = r
            if entry[3] then
                fam.second = fam.second or {}
                fam.second[r] = true -- shown here too; the set counts it once
            end
            fam.stats = fam.stats or {}
            local list = r[STATS]
            if type(list) == "table" then
                for i = 1, #list, 2 do fam.stats[list[i]] = true end
            end
            -- utility: by speed when it has one (copies of Swiftness Potion
            -- tie, the cheapest wins), else by item level. Bandages go by the
            -- First Aid rank they need first: Linen to Heavy Mageweave all
            -- have item level 1.
            local speed = kind == "util" and StatOf(r, 201) or 0
            local req = kind == "restore" and r[SUB] == 7 and r[FD.REQUIRES]
            local rank = type(req) == "table" and (req[3] or 0) > 0 and (req[4] or 0) or 0
            fam.strength[r] = stat and StatOf(r, stat) or (kind == "use" and UseStrength(r)) or (speed > 0 and speed)
                or (rank * 1000 + N(r, ILVL))
            if n == 1 then
                if r.spell then bySpell[r[ID]] = fam else byItem[r[ID]] = fam end
            end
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
    if fam.kind == "util" then return true end -- everyone falls, swims and gets poisoned
    if fam.kind == "use" then return fam.key ~= "r:mana" or MANA_USER[cls] or false end
    if fam.kind == "restore" then return fam.hm ~= 2 or MANA_USER[cls] or false end
    if fam.kind == "procfood" then return (CLASS_STATS[cls] or {})[200] or false end -- melee hits
    if not WeaponsOK(fam, cls) then return false end
    local stats = CLASS_STATS[cls] or {}
    local stat = fam.stat
    if not stat then -- poisons, proc oils and proc enchants: melee weapons
        return (fam.group ~= "enchant" or WeaponSlots(fam.slots)) and stats[200] or false
    end
    if fam.ranged then return (RANGED_USER[cls] and (stat == 200 or stats[stat])) or false end
    -- health per 5 sec. (Troll's Blood): everyone has health
    if stats[stat] or stat == ALL_STATS or stat == 46 then return true end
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

-- Planning ahead (another class or level), a profession rank stands in
-- for a level like the formulas: Dense Dynamite (Engineering 250) is not
-- for a level 20. The character's own items go by its real rank.
local function ProfLevel(r)
    local req = r[FD.REQUIRES]
    local rank = type(req) == "table" and (req[3] or 0) > 0 and (req[4] or 0) or 0
    return rank > 50 and math.ceil(rank / 5) or 0
end

local function LevelOK(r, ctx)
    if BoundEnchant(r) then return BoundLevel(r) <= ctx.level end
    if r.spell then return B.SkillReq(r) <= SkillCap(ctx.level) end
    if ctx.p.anySkill and ProfLevel(r) > ctx.level then return false end
    return N(r, REQ) <= ctx.level
end
Bo.LevelOK = LevelOK

-- The level a member becomes usable at
local function UnlockLevel(r)
    if BoundEnchant(r) then return BoundLevel(r) end
    if r.spell then return math.ceil(B.SkillReq(r) / 5) end
    return math.max(N(r, REQ), ProfLevel(r))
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
    if not r.spell then
        local p = B.Price(r)
        if not p and SelfMade(r[ID], r) then return ReagentCost(ns.madeBy[r[ID]][1]) end
        return p, true
    end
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

local SKILL_LABEL = {}
for name, line in pairs(B.PROF_LINES or {}) do SKILL_LABEL[line] = name end

-- The profession rank that alone keeps the character from using r
-- (bandages need First Aid): skill line and rank, or nil.
local function SkillNeed(r, ctx)
    if r.spell or ctx.p.anySkill then return nil end
    local req = r[FD.REQUIRES]
    if type(req) ~= "table" or (req[3] or 0) == 0 then return nil end
    ctx.p.anySkill = true
    local ok = B.Usable(r, ctx.p)
    ctx.p.anySkill = nil
    if ok then return req[3], math.max(1, req[4] or 0) end
end

-- "First Aid 20" for a member held back by a profession rank
function Bo:SkillText(r)
    local req = r[FD.REQUIRES]
    if type(req) ~= "table" or (req[3] or 0) == 0 then return nil end
    return (SKILL_LABEL[req[3]] or "Skill") .. " " .. math.max(1, req[4] or 0)
end

-- Best usable member, weaker ones (cheapest of each strength), next one:
-- the next level up or, when a profession rank holds the stronger ones
-- back, the one the lowest rank opens (nextBySkill is then true).
function Bo:Pick(fam, ctx)
    local tiers, order, nextUp, bySkill, skillRank = {}, {}, nil, false, nil
    for _, r in ipairs(fam.members) do
        if UsableBy(r, ctx) then
            if LevelOK(r, ctx) then
                local s = fam.strength[r]
                if not tiers[s] then tiers[s] = {}; order[#order + 1] = s end
                tiers[s][#tiers[s] + 1] = r
            elseif #order == 0 and not bySkill and (not nextUp or UnlockLevel(r) < UnlockLevel(nextUp)) then
                nextUp = r -- stronger than anything usable now, soonest first
            end
        elseif #order == 0 and LevelOK(r, ctx) then
            local _, rank = SkillNeed(r, ctx)
            if rank and (not skillRank or rank < skillRank) then
                nextUp, bySkill, skillRank = r, true, rank
            end
        end
    end
    if #order == 0 then return nil, {}, nextUp, bySkill end
    local alts = {}
    for i = 2, #order do alts[#alts + 1] = Cheapest(tiers[order[i]]) end
    return Cheapest(tiers[order[1]]), alts, nextUp, bySkill
end

local function MatchesText(fam, text)
    if text == "" then return true end
    if fam.label:lower():find(text, 1, true) then return true end
    for _, r in ipairs(fam.members) do
        if B:Name(r):lower():find(text, 1, true) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Saved state: RonisItemPediaDB.boosts = { tier = "value", spec = { [class] = i } }
---------------------------------------------------------------------------
local function State()
    local db = ns.db
    db.boosts = type(db.boosts) == "table" and db.boosts or {}
    local st = db.boosts
    st.slots = nil -- the old slot filter panel
    return st
end
Bo.State = State

-- { fam, best, alts, nextUp, nextBySkill } for every family that suits the class.
function Bo:Picks(ctx)
    local out = {}
    for _, fam in ipairs(self:Families()) do
        if Relevant(fam, ctx.class) and MatchesText(fam, ctx.text) then
            local best, alts, nextUp, bySkill = self:Pick(fam, ctx)
            if best then out[#out + 1] = { fam = fam, best = best, alts = alts, nextUp = nextUp, nextBySkill = bySkill } end
        end
    end
    return out
end

local function Link(r) return (r.spell and "spell:" or "item:") .. r[ID] end
Bo.Link = Link

---------------------------------------------------------------------------
-- Exclusive groups: what you pick one of. A weapon has one enchant and one
-- stone, oil or poison on top of it; a chest one enchant or armor kit; you
-- have one flask, one Well Fed and one potion cooldown. Different elixirs
-- and scrolls stack (two of one kind do not).
---------------------------------------------------------------------------
local EX, EX_BY = {}, {}
local function AddEx(key, label, short, long, bit)
    local e = { key = key, label = label, short = short, long = long, bit = bit }
    EX[#EX + 1] = e
    EX_BY[key] = e
end
local KIT_SLOT = { [8] = true, [32] = true, [128] = true, [256] = true } -- chest, hands, legs, feet
AddEx("wperm", "Weapon enchant", "pick one", "one per weapon")
AddEx("wtemp", "Stone, oil or poison", "pick one", "one per weapon, on top of the enchant")
AddEx("ranged", "Ranged weapon", "pick one", "one per ranged weapon")
for _, s in ipairs(B.ENCHANT_SLOTS) do
    local bit = s[1]
    if bit ~= 512 and bit ~= 1024 and bit ~= 4096 then
        AddEx("s" .. bit, s[2] .. (KIT_SLOT[bit] and ": enchant or armor kit" or " enchant"),
            "pick one", "one per item", bit)
    end
end
AddEx("flask",   "Flask", "pick one", "one at a time")
AddEx("elixir",  "Elixirs", "these stack", "different ones stack")
AddEx("scroll",  "Scrolls", "these stack", "different ones stack")
AddEx("food",    "Well Fed food", "pick one", "one at a time")
AddEx("extrafood", "Extra food buff", "stacks", "on top of Well Fed")
AddEx("drink",   "Alcohol", "pick one", "on top of Well Fed")
AddEx("potion",  "Potions", "pick one", "shared cooldown")
AddEx("upotion", "Utility potions", "potion cooldown", "share the cooldown with the potions above")
AddEx("rune",    "Runes and Thistle Tea", "own cooldown", "own cooldown, apart from the potions")
AddEx("explosive", "Explosives", "pick one", "shared cooldown")
AddEx("util",    "Utility", "these stack", "elixirs and gadgets; different ones stack")
AddEx("bandage", "Bandages", "", "")
AddEx("eat",     "Food and drink", "", "")
AddEx("other",   "Other", "", "")
Bo.EX = EX

local BUFF_EX = { [1] = "potion", [2] = "elixir", [3] = "flask", [4] = "scroll", [5] = "food", [DRINK_SUB] = "drink" }
local RESTORE_EX = { [1] = "potion", [5] = "eat", [7] = "bandage" }
local UTIL_EX = { [1] = "upotion", [3] = "flask", [5] = "food" } -- speed food is a Well Fed

-- The groups a family belongs to (armor kits: chest, hands, legs and feet)
local function ExGroups(fam)
    if fam.kind == "use" then return { fam.ex } end
    if fam.kind == "procfood" then return { "extrafood" } end
    if fam.kind == "buff" then return { BUFF_EX[fam.sub] or "other" } end
    if fam.kind == "restore" then return { RESTORE_EX[fam.sub] or "other" } end
    if fam.kind == "util" then return { (fam.cls == 0 and UTIL_EX[fam.sub]) or "util" } end
    local perm = fam.kind == "formula" or fam.key:sub(1, 2) == "ep"
    local slots = fam.slots
    if slots == 0 or Has(slots, 512) or Has(slots, 1024) then return { perm and "wperm" or "wtemp" } end
    if Has(slots, 4096) then return { perm and "ranged" or "wtemp" } end
    if not perm then return { "other" } end
    local out = {}
    for _, e in ipairs(EX) do
        if e.bit and Has(slots, e.bit) then out[#out + 1] = e.key end
    end
    return #out > 0 and out or { "other" }
end
Bo.ExGroups = ExGroups

-- { { ex = group, rows = picks }, ... } in group order
function Bo:Grouped(picks)
    local by = {}
    for _, pk in ipairs(picks) do
        for _, key in ipairs(ExGroups(pk.fam)) do
            by[key] = by[key] or {}
            by[key][#by[key] + 1] = pk
        end
    end
    local out = {}
    for _, ex in ipairs(EX) do
        local rows = by[ex.key]
        if rows then
            table.sort(rows, function(a, b)
                if a.fam.label ~= b.fam.label then return a.fam.label < b.fam.label end
                return a.fam.key < b.fam.key
            end)
            -- the cooldown from the client data ("shared 1 min cooldown")
            local u = (ex.key == "explosive" or ex.key == "rune") and UseOf(rows[1].best[ID])
            if u and (u[2] or 0) > 0 then
                ex.long = ex.key == "explosive" and ("shared " .. Seconds(u[2]) .. " cooldown")
                    or (Seconds(u[2]) .. " cooldown, apart from the potions")
            end
            out[#out + 1] = { ex = ex, rows = rows }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Views: the Boosts tab opens on the plan ("boosts:", BoostSet.lua) and
-- has a page per kind of boost ("boosts:weapon"), picked in the left list.
---------------------------------------------------------------------------
local VIEWS = {
    { key = "weapon",  label = "Weapon",             groups = { "wperm", "wtemp", "ranged" } },
    { key = "armor",   label = "Armor enchants" },   -- every slot group
    { key = "elixir",  label = "Elixirs and flasks", groups = { "flask", "elixir" } },
    { key = "scroll",  label = "Scrolls",            groups = { "scroll" } },
    { key = "food",    label = "Food",               groups = { "food", "extrafood", "drink", "eat" } },
    { key = "potion",  label = "Potions",            groups = { "potion", "upotion", "rune" } },
    { key = "explosive", label = "Explosives",       groups = { "explosive" } },
    { key = "utility", label = "Utility",            groups = { "util" } },
    { key = "bandage", label = "Bandages",           groups = { "bandage" } },
    { key = "other",   label = "Other",              groups = { "other" } },
    { key = "bags",    label = "Bags",               custom = true }, -- Bags.lua
}
local VIEW_BY, VIEW_OF = {}, {}
for _, v in ipairs(VIEWS) do
    VIEW_BY[v.key] = v
    for _, g in ipairs(v.groups or {}) do VIEW_OF[g] = v.key end
end
for _, e in ipairs(EX) do
    if e.bit then VIEW_OF[e.key] = "armor" end
end
Bo.VIEWS, Bo.VIEW_BY = VIEWS, VIEW_BY

-- the view of a page link: nil for the plan, "weapon"... for the others
function Bo.ViewOf(link)
    local v = type(link) == "string" and link:match("^boosts:(%a+)$")
    return v and VIEW_BY[v] and v or nil
end

-- the groups of one view
function Bo:ViewGroups(picks, view)
    local out = {}
    for _, g in ipairs(self:Grouped(picks)) do
        if VIEW_OF[g.ex.key] == view then out[#out + 1] = g end
    end
    return out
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
    if fam.kind == "use" then return UseText(UseOf(r[ID])) end
    local list, parts = r[STATS], {}
    if type(list) ~= "table" then return "" end
    local function add(s, v)
        parts[#parts + 1] = "+" .. v .. (PERCENT[s] and "%" or "") .. " " .. STAT_NAME[s]
    end
    if fam.stat == ALL_STATS then
        add(ALL_STATS, StatOf(r, ALL_STATS))
        return table.concat(parts, ", ")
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

-- Bound enchants: "quest: Libram of Voracity" (long) or "quest"
local function BoundText(r, long)
    local qs = ns.RewardQuests and ns.RewardQuests(r[ID]) or {}
    if #qs == 0 then return "|cff8c8c8cbound|r" end
    if not long then return "|cffffd100quest|r" end
    return "|cffffd100quest:|r " .. qs[1].name .. (#qs > 1 and (" |cff8c8c8c+" .. (#qs - 1) .. "|r") or "")
end

local function CostText(r, long)
    if BoundEnchant(r) then return BoundText(r, long) end
    if Earned(r) then
        local qs = ns.RewardQuests and ns.RewardQuests(r[ID]) or {}
        return #qs > 0 and "|cffffd100quest|r" or "|cffffd100farm|r"
    end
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

-- One kind of boost ("boosts:weapon"): a section per group, a row per
-- family with the best one, the weaker ones and the next one.
local function DrawView(ui, ctx, view, y)
    local picks = Bo:Picks(ctx)
    -- what your set uses, to mark it
    local inSet = {}
    if Bo.BuildSet then
        local ok, set = pcall(Bo.BuildSet, Bo, ctx, Bo.Tier())
        if ok and set then
            for _, c in ipairs(set.picks) do inSet[c.r] = true end
        end
    end
    local CW, TOP = UI.CW, UI.SECTION_TOP
    local groups = Bo:ViewGroups(picks, view)
    for _, g in ipairs(groups) do
        local rows = g.rows
        local s = ui:AcquireSection(g.ex.label .. " (" .. #rows .. ")"
            .. (g.ex.long ~= "" and ("  |cff8c8c8c" .. g.ex.long .. "|r") or ""), y)
        local cy = TOP
        -- slot enchants: the bought and made ones first, then the quest ones
        -- grouped by where they come from (librams, Zandalar Tribe...)
        local ordered, srcOf = rows, {}
        if g.ex.bit and ns.RewardSource then
            local plain, bySrc, srcOrder = {}, {}, {}
            for _, pk in ipairs(rows) do
                local src = BoundEnchant(pk.best) and ns.RewardSource(pk.best[ID])
                if src then
                    srcOf[pk] = src
                    if not bySrc[src.key] then bySrc[src.key] = {}; srcOrder[#srcOrder + 1] = src.key end
                    table.insert(bySrc[src.key], pk)
                else
                    plain[#plain + 1] = pk
                end
            end
            if #srcOrder > 0 then
                ordered = plain
                for _, k in ipairs(srcOrder) do
                    for _, pk in ipairs(bySrc[k]) do ordered[#ordered + 1] = pk end
                end
            end
        end
        local lastKey
        local function SubHead(text)
            local h = s:Text("GameFontNormalSmall")
            h:SetPoint("TOPLEFT", 10, -cy)
            h:SetWidth(CW - 20)
            h:SetJustifyH("LEFT")
            h:SetWordWrap(false)
            h:SetText(text)
            cy = cy + 18
        end
        for i, pk in ipairs(ordered) do
            local fam, best = pk.fam, pk.best
            local src = srcOf[pk]
            if next(srcOf) then
                local key = src and src.key or ""
                if key ~= lastKey then
                    if i > 1 then cy = cy + 4 end
                    SubHead(src and ("|cffffd100From " .. src.title .. "|r"
                            .. (src.where and ("  |cff8c8c8c" .. src.where .. "|r") or ""))
                        or "|cffffd100Bought or made|r")
                    lastKey = key
                end
            end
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
                -- next by profession rank: "Next: at First Aid 20", labeled "Skill 20"
                local skill = e.next and pk.nextBySkill and Bo:SkillText(e.r)
                SetRecordSlot(a, e.r, skill and ("Next: at " .. skill)
                    or e.next and ("Next: at level " .. UnlockLevel(e.r)) or ("Weaker: " .. fam.label))
                local lbl = s:Text("GameFontHighlightSmall")
                lbl:SetPoint("TOP", a, "BOTTOM", 0, -1)
                lbl:SetText(skill and ("|cffff8040Skill " .. skill:match("%d+$") .. "|r")
                    or e.next and ("|cffff8040Lv " .. UnlockLevel(e.r) .. "|r") or CostText(e.r))
                x = x + ALT_SLOT + 6
            end
            local title = s:Text("GameFontNormalSmall")
            title:SetPoint("TOPLEFT", 52, -cy - 1)
            title:SetWidth(textW)
            title:SetWordWrap(false)
            title:SetText(fam.label .. (inSet[best] and "  |cff40ff40in your set|r" or "")
                .. ((#pk.alts > 0 or pk.nextUp) and "" or "  |cff8c8c8c(only one)|r"))
            local line = s:Text("GameFontHighlightSmall")
            line:SetPoint("TOPLEFT", 52, -cy - 17)
            line:SetWidth(textW)
            line:SetWordWrap(false)
            local eff = Effect(best, fam)
            local cost = src and (src.needs and ("|cff8c8c8cbring|r " .. src.needs) or ("|cffffd100quest:|r " .. src.quest.name))
                or CostText(best, true)
            line:SetText(NameText(best) .. (eff ~= "" and ("  |cff8c8c8c" .. eff .. "|r") or "") .. "  " .. cost)
            cy = cy + 48
        end
        y = UI.Finish(s, cy - 4, y)
    end
    if #groups == 0 then
        local s = ui:AcquireSection(VIEW_BY[view].label, y)
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -TOP)
        t:SetText("Nothing for this class and level" .. (ctx.text ~= "" and (" matching \"" .. ctx.text .. "\"") or "") .. ".")
        y = UI.Finish(s, TOP + 16, y)
    end
    return y
end

-- The Boosts pages: the plan ("boosts:") or one kind ("boosts:weapon").
function UI:RenderBoosts()
    local query = (ns.db.tab == "Boosts" and self.search and self.search:GetText()) or Bo.query or ""
    Bo.query = query
    local ctx = Bo:Context(query)
    local view = Bo.ViewOf(self.stack[self.pos])
    local hdr = self.hdrSlot
    hdr.link, hdr.tipLink, hdr.label, hdr.extra = nil, nil, nil, nil
    hdr.icon:SetTexture("Interface\\Icons\\INV_Potion_93")
    hdr.count:SetText("")
    hdr:Show()
    local who = "level " .. ctx.level .. " " .. ClassLabel(ctx.class)
    self.hdrName:SetTextColor(1, 0.82, 0)
    -- room for the spending and spec dropdowns on the right
    self.hdrSub:SetWidth(Bo.SUB_WIDTH)
    self.hdrSub:SetWordWrap(false)
    local y = 0
    if view == "bags" then
        self.hdrName:SetText("Bags for a " .. who)
        self.hdrSub:SetText("Bigger bags, and the ones your class and professions use")
        hdr.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
        if Bo.DrawBags then
            local ok, res = pcall(Bo.DrawBags, Bo, self, ctx, y)
            if ok and type(res) == "number" then y = res
            elseif not ok then print("|cffff8c1aRoni's ItemPedia|r: could not draw the bags: " .. tostring(res)) end
        end
    elseif view then
        self.hdrName:SetText(VIEW_BY[view].label .. " for a " .. who)
        self.hdrSub:SetText("Best first, cheaper on the right")
        y = DrawView(self, ctx, view, y)
    else
        self.hdrName:SetText("Boosts for a " .. who)
        self.hdrSub:SetText("")
        if Bo.DrawPlan then
            local ok, res = pcall(Bo.DrawPlan, Bo, self, ctx, y)
            if ok and type(res) == "number" then y = res
            elseif not ok then print("|cffff8c1aRoni's ItemPedia|r: could not draw the plan: " .. tostring(res)) end
        end
    end
    Bo:ShowBar(true)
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

---------------------------------------------------------------------------
-- Left list of the Boosts tab: the plan, then a row per kind of boost
-- with how many kinds there are for you. Drawn in place of the item grid.
---------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROW_H = 26
local PLAN_ICON = "Interface\\Icons\\INV_Potion_93"

-- { { key, label, count, icon = record } }; the plan has no key
function Bo:ListRows(query)
    self.query = query or ""
    local ctx = self:Context(self.query)
    local picks = self:Picks(ctx)
    local rows = { { label = "Your plan", sub = "set and camp" } }
    for _, v in ipairs(VIEWS) do
        local n, icon, seen = 0, nil, {}
        for _, g in ipairs(self:ViewGroups(picks, v.key)) do
            for _, pk in ipairs(g.rows) do
                if not seen[pk.fam] then
                    seen[pk.fam] = true
                    n = n + 1
                    icon = icon or pk.best
                end
            end
        end
        if v.custom then
            local row = self.BagRow and self:BagRow(ctx)
            if row then rows[#rows + 1] = row end
        elseif n > 0 then
            rows[#rows + 1] = { key = v.key, label = v.label, count = n, icon = icon }
        end
    end
    return rows
end

local function ListRow(parent, i)
    Bo.listRows = Bo.listRows or {}
    local r = Bo.listRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, parent)
    r:SetHeight(ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 0.82, 0, 0.14)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r.slot = ns.CreateSlot(r, 22)
    r.slot:SetPoint("LEFT", 2, 0)
    r.slot:EnableMouse(false)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.text:SetPoint("LEFT", r.slot, "RIGHT", 8, 0)
    r.text:SetJustifyH("LEFT")
    r.count = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.count:SetPoint("RIGHT", -6, 0)
    r.count:SetJustifyH("RIGHT")
    r.count:SetTextColor(0.55, 0.55, 0.55)
    r:SetScript("OnClick", function(self)
        ns.Open(self.view and ("boosts:" .. self.view) or "boosts:")
    end)
    Bo.listRows[i] = r
    return r
end

-- Draws the rows into the list's scroll child; returns the height used.
function Bo:DrawList(parent, width, curLink)
    local cur = self.ViewOf(curLink)
    local onPlan = curLink == "boosts:"
    self.listHead = self.listHead or parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    local head = self.listHead
    head:Hide()
    local rows = self:ListRows(UI.search and UI.search:GetText() or "")
    local y = 0
    for i, row in ipairs(rows) do
        local r = ListRow(parent, i)
        r.view = row.key
        if i == 2 then
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", 6, -y - 8)
            head:SetText("Every boost by kind")
            head:Show()
            y = y + 24
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r:SetWidth(width)
        if row.icon then
            SetRecordSlot(r.slot, row.icon)
        else
            r.slot.link, r.slot.tipLink, r.slot.extra = nil, nil, nil
            r.slot.icon:SetTexture(row.iconTex or PLAN_ICON)
            if r.slot.count then r.slot.count:SetText("") end
        end
        r.text:SetText(row.label)
        r.count:SetText(row.count and tostring(row.count) or row.sub)
        local on = (row.key == nil and onPlan) or (row.key ~= nil and row.key == cur)
        r.bg:SetShown(on)
        r.text:SetTextColor(on and 1 or 0.9, on and 0.82 or 0.9, on and 0 or 0.9)
        r:Show()
        y = y + ROW_H + 2
    end
    for i = #rows + 1, #self.listRows do self.listRows[i]:Hide() end
    return y
end

function Bo:HideList()
    for _, r in ipairs(self.listRows or {}) do r:Hide() end
    if self.listHead then self.listHead:Hide() end
end

---------------------------------------------------------------------------
-- Spending and spec dropdowns in the page header (boosts pages only)
---------------------------------------------------------------------------
local DD_W = 104
Bo.SUB_WIDTH = 200

local function OnBoostsPage()
    local link = UI.stack[UI.pos]
    return UI.frame and UI.frame:IsShown() and (link == "boosts:" or Bo.ViewOf(link) ~= nil)
end

local function Dropdown(parent, getOptions, getValue, onPick, tip)
    local d = CreateFrame("Button", nil, parent, "BackdropTemplate")
    d:SetSize(DD_W, 20)
    d:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    d:SetBackdropColor(0.12, 0.12, 0.12, 1)
    d:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
    d.text = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d.text:SetPoint("LEFT", 6, 0)
    d.text:SetPoint("RIGHT", -16, 0)
    d.text:SetJustifyH("LEFT")
    d.text:SetWordWrap(false)
    local arrow = d:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -3, -1)
    arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    local hl = d:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    d:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        B.OpenPopup(self, getOptions(), getValue(), function(v)
            onPick(v)
            if OnBoostsPage() then UI:Render() end
        end)
    end)
    d:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(tip(), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    d:SetScript("OnLeave", GameTooltip_Hide)
    d.Update = function(self)
        local v = getValue()
        for _, o in ipairs(getOptions()) do
            if o.value == v then self.text:SetText(o.text) end
        end
    end
    return d
end

function Bo:CreateBar()
    if self.bar then return end
    local right = UI.hdrName:GetParent()
    local bar = CreateFrame("Frame", nil, right)
    bar:SetSize(DD_W * 2 + 6, 20)
    bar:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -36)
    self.bar = bar
    local function Class() return Bo:Context(Bo.query or "").class end
    self.tierDrop = Dropdown(bar, function()
        local out = {}
        for _, t in ipairs(Bo.TIERS) do out[#out + 1] = { value = t, text = Bo.TIER_LABEL[t] } end
        return out
    end, function() return Bo.Tier() end, function(v) State().tier = v end, function()
        local lines = { "How much to spend on your set:" }
        for _, t in ipairs(Bo.TIERS) do
            lines[#lines + 1] = "|cffffd100" .. Bo.TIER_LABEL[t] .. "|r  " .. Bo.TIER_TIP[t]
        end
        return table.concat(lines, "\n")
    end)
    self.tierDrop:SetPoint("LEFT", 0, 0)
    self.specDrop = Dropdown(bar, function()
        local _, _, list = Bo.SpecOf(Class())
        local out = {}
        for i, s in ipairs(list) do out[#out + 1] = { value = i, text = s[1] } end
        return out
    end, function()
        local _, i = Bo.SpecOf(Class())
        return i
    end, function(v) Bo.SetSpec(Class(), v) end, function()
        return "Which stats count for your set and camp."
    end)
    self.specDrop:SetPoint("LEFT", self.tierDrop, "RIGHT", 6, 0)
end

-- show: on a boosts page
function Bo:ShowBar(show)
    if not show then
        if self.bar then self.bar:Hide() end
        return
    end
    if not (self.TIERS and UI.hdrName) then return end
    self:CreateBar()
    self.tierDrop:Update()
    self.specDrop:Update()
    self.bar:Show()
end

-- for BoostSet.lua
Bo.StatOf, Bo.STAT_NAME, Bo.PERCENT, Bo.ALL_STATS = StatOf, STAT_NAME, PERCENT, ALL_STATS
Bo.CLASS_IDS, Bo.ClassLabel, Bo.SetRecordSlot, Bo.NameText = CLASS_IDS, ClassLabel, SetRecordSlot, NameText
Bo.WeaponsOK = WeaponsOK
