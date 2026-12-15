-- Roni's ItemPedia - item browser: every item in the game (and every
-- enchanting formula) in the left list, narrowed down by a filter panel
-- docked beside the window. Filters depend on the category: weapons have
-- DPS, speed and damage, armor has armor, consumables what they restore,
-- enchants their slot... Data comes from Data/ItemBrowse.lua, so items the
-- game has not cached yet are found too.
local ADDON, ns = ...

local B = { state = nil, dirty = true, shown = 0, results = {}, names = {}, lowered = {} }
ns.Browse = B

local PAGE    = 200   -- results shown at once ("Show more" adds another page)
local PW      = 238   -- panel width
local ROW     = 24
local LABEL_X = 8
local BOX_X   = 108
local BOX_W   = 34
local MAX_STATS = 3

-- Item record fields (see Data/ItemBrowse.lua)
local ID, CLASS, SUB, INV, ILVL, REQ, FLAGS, V1, V2, V3, V4, STATS, REQUIRES = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13

-- flags (tools/gen_item_browse.js)
local F = {
    USE = 1, EQUIP = 2, PROC = 4, SET = 8, ENCHANT = 16, TEMP_ENCHANT = 32,
    HEALS = 64, MANA = 128, BUFF = 256, LEARN = 512, UTILITY = 1024,
}

local function Has(mask, bit)
    return mask ~= nil and mask > 0 and math.floor(mask / bit) % 2 == 1
end

-- Records leave trailing zeros out: read numbers through this.
local function N(r, field) return r[field] or 0 end

---------------------------------------------------------------------------
-- Categories, types and slots
---------------------------------------------------------------------------
local CATS = {
    { key = "all",        label = "All items" },
    { key = "weapon",     label = "Weapons",       class = 2 },
    { key = "armor",      label = "Armor",         class = 4 },
    { key = "enchant",    label = "Enchants" },
    { key = "consumable", label = "Consumables",   class = 0 },
    { key = "recipe",     label = "Recipes",       class = 9 },
    { key = "trade",      label = "Trade Goods",   class = 7 },
    { key = "reagent",    label = "Reagents",      class = 5 },
    { key = "container",  label = "Bags",          class = 1 },
    { key = "projectile", label = "Ammo",          class = 6 },
    { key = "quiver",     label = "Quivers",       class = 11 },
    { key = "quest",      label = "Quest items",   class = 12 },
    { key = "key",        label = "Keys",          class = 13 },
    { key = "misc",       label = "Miscellaneous", class = 15 },
}
local CAT = {}
for _, c in ipairs(CATS) do CAT[c.key] = c end

local SUB_LABEL = {
    [0] = { [0] = "Consumable", "Potions", "Elixirs", "Flasks", "Scrolls", "Food & Drink", "Item Enhancement",
        "Bandages", "Other", [13] = "Draughts", [14] = "Devices", [15] = "Temporary" },
    [1] = { [0] = "Bags", "Soul Bags", "Herb Bags", "Enchanting Bags", "Engineering Bags", [6] = "Mining Bags",
        [7] = "Leatherworking Bags", [9] = "Tackle Boxes", [10] = "Cooking Bags" },
    [2] = { [0] = "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces", "Two-Handed Maces",
        "Polearms", "One-Handed Swords", "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons",
        [14] = "Miscellaneous", [15] = "Daggers", [16] = "Thrown", [17] = "Spears", [18] = "Crossbows",
        [19] = "Wands", [20] = "Fishing Poles" },
    [4] = { [0] = "Miscellaneous", "Cloth", "Leather", "Mail", "Plate", "Cosmetic", "Shields", "Librams",
        "Idols", "Totems" },
    [6] = { [2] = "Arrows", [3] = "Bullets" },
    [7] = { [0] = "Trade Goods", "Parts", "Explosives", "Devices", [5] = "Cloth", [6] = "Leather",
        [7] = "Metal & Stone", [8] = "Meat", [9] = "Herbs", [10] = "Elemental", [11] = "Other", [12] = "Enchanting" },
    [9] = { [0] = "Books", "Leatherworking", "Tailoring", "Engineering", "Blacksmithing", "Cooking", "Alchemy",
        "First Aid", "Enchanting", "Fishing" },
    [11] = { [2] = "Quivers", [3] = "Ammo Pouches" },
    [13] = { [0] = "Keys", "Lockpicks" },
    [15] = { [0] = "Junk", "Reagents", "Pets", "Holiday", "Other", "Mounts" },
}

local function SubLabel(class, sub)
    local t = SUB_LABEL[class]
    if t and t[sub] then return t[sub] end
    if C_Item and C_Item.GetItemSubClassInfo then
        local ok, name = pcall(C_Item.GetItemSubClassInfo, class, sub)
        if ok and name and name ~= "" then return name end
    end
    return "Type " .. sub
end

local ENCHANT_TYPES = {
    { value = "formula", text = "Enchanting formulas" },
    { value = "perm",    text = "Permanent (kits, arcanums...)" },
    { value = "temp",    text = "Temporary (oils, stones...)" },
}

-- Inventory types -> slot option (chest/robe and the two ranged types merge)
local SLOT_OF_INV = { [20] = 5, [26] = 15 }
local SLOT_LABEL = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist", [7] = "Legs",
    [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Finger", [12] = "Trinket", [13] = "One-Hand",
    [14] = "Shield", [15] = "Ranged", [16] = "Back", [17] = "Two-Hand", [19] = "Tabard", [21] = "Main Hand",
    [22] = "Off Hand", [23] = "Held In Off-hand", [24] = "Ammo", [25] = "Thrown", [28] = "Relic",
}
local SLOT_ORDER = { 1, 2, 3, 16, 5, 4, 19, 9, 10, 6, 7, 8, 11, 12, 13, 21, 22, 17, 14, 23, 15, 25, 28, 24 }

-- Enchant slot groups (bit mask in the data)
local ENCHANT_SLOTS = {
    { 1, "Head" }, { 8192, "Neck" }, { 2, "Shoulder" }, { 4, "Back" }, { 8, "Chest" }, { 16, "Wrist" },
    { 32, "Hands" }, { 64, "Waist" }, { 128, "Legs" }, { 256, "Feet" }, { 32768, "Finger" },
    { 512, "Weapon" }, { 1024, "Two-Hand Weapon" }, { 2048, "Shield" }, { 16384, "Off-hand" },
    { 4096, "Ranged" },
}

---------------------------------------------------------------------------
-- Stats. Each filter sums the item stats that count for it ("Spell damage"
-- also counts spell power, "Fire spell damage" both of those too).
---------------------------------------------------------------------------
local STAT_LIST = {
    { "str", "Strength", 4 }, { "agi", "Agility", 3 }, { "sta", "Stamina", 7 },
    { "int", "Intellect", 5 }, { "spi", "Spirit", 6 },
    { "ap", "Attack Power", 38 }, { "rap", "Ranged Attack Power", 39, 38 },
    { "feral", "Feral Attack Power", 202, 38 }, { "hit", "Hit", 31 }, { "crit", "Critical Strike", 32 },
    { "haste", "Haste", 36 }, { "wskill", "Weapon Skill", 37 }, { "wdmg", "Weapon Damage", 200 },
    { "sp", "Spell Power", 45 }, { "sdmg", "Spell Damage", 45, 42 }, { "heal", "Healing", 45, 41 },
    { "fire", "Fire Spell Damage", 45, 42, 85 }, { "frost", "Frost Spell Damage", 45, 42, 87 },
    { "shadow", "Shadow Spell Damage", 45, 42, 88 }, { "nature", "Nature Spell Damage", 45, 42, 86 },
    { "arcane", "Arcane Spell Damage", 45, 42, 89 }, { "holy", "Holy Spell Damage", 45, 42, 84 },
    { "mp5", "Mana per 5 sec.", 43 }, { "spen", "Spell Penetration", 47 },
    { "barmor", "Bonus Armor", 50 }, { "def", "Defense", 12 }, { "dodge", "Dodge", 13 },
    { "parry", "Parry", 14 }, { "block", "Block", 15 }, { "bv", "Block Value", 48 },
    { "hp5", "Health per 5 sec.", 46 }, { "hp", "Health", 1 }, { "mana", "Mana", 0 },
    { "rfire", "Fire Resistance", 51 }, { "rfrost", "Frost Resistance", 52 },
    { "rshadow", "Shadow Resistance", 54 }, { "rnature", "Nature Resistance", 55 },
    { "rarcane", "Arcane Resistance", 56 }, { "rholy", "Holy Resistance", 53 },
    { "fish", "Fishing", 117 }, { "beast", "Attack Power vs Beasts", 131 },
    { "demon", "Attack Power vs Demons", 127 }, { "speed", "Movement Speed", 201 },
}
local STAT = {}
for _, s in ipairs(STAT_LIST) do
    local set = {}
    for i = 3, #s do set[s[i]] = true end
    STAT[s[1]] = { key = s[1], label = s[2], set = set }
end

local function StatValue(r, stat)
    local list = r[STATS]
    if type(list) ~= "table" then return 0 end
    local sum = 0
    for i = 1, #list, 2 do
        if stat.set[list[i]] then sum = sum + list[i + 1] end
    end
    return sum
end

---------------------------------------------------------------------------
-- The player: class, race, professions, armor and weapon types
---------------------------------------------------------------------------
-- What each class can learn to use (armor subclass / weapon subclass).
local ARMOR_OK = {
    WARRIOR = { 1, 2, 3, 4, 6 }, PALADIN = { 1, 2, 3, 4, 6, 7 }, HUNTER = { 1, 2, 3 },
    ROGUE = { 1, 2 }, PRIEST = { 1 }, SHAMAN = { 1, 2, 3, 6, 9 }, MAGE = { 1 },
    WARLOCK = { 1 }, DRUID = { 1, 2, 8 },
}
local WEAPON_OK = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
    PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER  = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
    ROGUE   = { 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST  = { 4, 10, 15, 19 },
    SHAMAN  = { 0, 1, 4, 5, 10, 13, 15 },
    MAGE    = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 },
    DRUID   = { 4, 5, 10, 13, 15 },
}
local function Set(list)
    local t = {}
    for _, v in ipairs(list or {}) do t[v] = true end
    return t
end

-- English profession names -> skill line, in case the client gives no ID
local PROF_LINES = {
    Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333, Engineering = 202,
    ["First Aid"] = 129, Leatherworking = 165, Mining = 186, Tailoring = 197, Herbalism = 182,
    Skinning = 393, Fishing = 356,
}

local function ReadPlayer()
    local p = { level = UnitLevel("player") or 1, skills = {}, skillCache = {} }
    local _, classFile, classID = UnitClass("player")
    local _, _, raceID = UnitRace("player")
    p.classID, p.raceID = classID or 0, raceID or 0
    p.armor = Set(ARMOR_OK[classFile] or { 1, 2, 3, 4, 6, 7, 8, 9 })
    p.weapons = Set(WEAPON_OK[classFile] or { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18, 19 })
    if GetProfessions and GetProfessionInfo then
        local idx = { GetProfessions() }
        for k = 1, 6 do
            if idx[k] then
                local name, _, rank, _, _, _, line = GetProfessionInfo(idx[k])
                line = line or PROF_LINES[name]
                if line and rank then
                    p.skills[line] = rank
                    local parent = ns.SKILL_PARENT and ns.SKILL_PARENT[line]
                    if parent then p.skills[parent] = math.max(p.skills[parent] or 0, rank) end
                end
            end
        end
    end
    return p
end

-- Rank in any skill line: professions first, then C_SkillInfo (lockpicking,
-- riding...). 0 when the character does not have it.
local function SkillRank(p, line)
    if p.skills[line] then return p.skills[line] end
    local c = p.skillCache[line]
    if c == nil then
        c = 0
        local SI = C_SkillInfo
        if SI and SI.GetSkillLineInfoByID then
            local ok, info = pcall(SI.GetSkillLineInfoByID, line)
            if ok and type(info) == "table" then c = info.rank or info.skillRank or 0 end
        end
        p.skillCache[line] = c
    end
    return c
end

local function Standing(factionID)
    local R = C_Reputation
    if not (R and R.GetFactionDataByID) then return nil end
    local ok, data = pcall(R.GetFactionDataByID, factionID)
    if ok and type(data) == "table" and data.reaction then return data.reaction - 1 end
    return -1
end

-- Class, race, armor/weapon type, profession and reputation. Level is a
-- separate filter.
local function Usable(r, p)
    local req = r[REQUIRES]
    if type(req) == "table" then
        local cm, rm = req[1] or 0, req[2] or 0
        if cm > 0 and p.classID > 0 and not Has(cm, 2 ^ (p.classID - 1)) then return false end
        if rm < 0 then rm = rm + 4294967296 end
        if rm > 0 and p.raceID > 0 and p.raceID <= 32 and not Has(rm, 2 ^ (p.raceID - 1)) then return false end
        -- anySkill: planning for another class or level (Boosts), so the
        -- character's own professions and reputation do not count
        local skill = req[3] or 0
        if skill > 0 and not p.anySkill and SkillRank(p, skill) < math.max(1, req[4] or 0) then return false end
        local faction = req[5] or 0
        if faction > 0 and not p.anySkill then
            local s = Standing(faction)
            if s and s < (req[6] or 0) then return false end
        end
    end
    local class, sub = r[CLASS], r[SUB]
    if class == 2 then
        return sub == 14 or sub == 20 or p.weapons[sub] == true
    elseif class == 4 then
        return sub == 0 or sub == 5 or p.armor[sub] == true
    elseif class == 6 then
        if sub == 2 then return p.weapons[2] or p.weapons[18] or false end
        if sub == 3 then return p.weapons[3] or false end
    end
    return true
end

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------
function B:Load()
    if self.records then return end
    local recs = ns.LoadBrowseData and ns.LoadBrowseData() or {}
    ns.LoadBrowseData = nil -- the constructor is big; the records are all we need
    -- enchanting formulas this client has (Data/Recipes.lua), as spell records
    for _, e in ipairs(ns.LoadEnchantData and ns.LoadEnchantData() or {}) do
        local idx = ns.bySpell[e[1]]
        if idx then
            -- learn skill, or when the data has none the skill it turns yellow at
            local rc = ns.RECIPES[idx]
            local learn = ((rc[7] or 0) > 0 and rc[7]) or rc[8] or 0
            recs[#recs + 1] = {
                e[1], -1, 0, 0, 0, 0, (e[3] or 0) + F.ENCHANT, e[2] or 0, 0, 0, 0,
                type(e[4]) == "table" and e[4] or 0, { 0, 0, 333, learn },
                spell = true,
            }
        end
    end
    ns.LoadEnchantData = nil
    self.records = recs
end

-- Items that need a standing with a faction: { [standing] = { itemID, ... } }
-- with standing as in the item data (4 Friendly ... 7 Exalted), built once.
local byFaction
function ns.FactionItems(faction)
    if not byFaction then
        B:Load()
        byFaction = {}
        for _, r in ipairs(B.records or {}) do
            local q = r[REQUIRES]
            local f = type(q) == "table" and not r.spell and q[5] or 0
            if f > 0 then
                local t = byFaction[f]
                if not t then t = {}; byFaction[f] = t end
                local st = q[6] or 0
                t[st] = t[st] or {}
                table.insert(t[st], r[ID])
            end
        end
    end
    return byFaction[faction] or {}
end

function B:Name(r)
    local n = self.names[r]
    if not n then
        if r.spell then n = ns.SpellInfo(r[ID]) or ("Spell " .. r[ID])
        else n = ns.ItemMeta(r[ID]) or ("Item " .. r[ID]) end
        self.names[r] = n
    end
    return n
end

local function Quality(r)
    if r.spell then return 1 end
    return select(2, ns.ItemMeta(r[ID])) or 1
end

local function SkillReq(r)
    local q = r[REQUIRES]
    return type(q) == "table" and (q[4] or 0) or 0
end

-- [itemID] = { [profIndex] = true } for reagents, built when first needed
local usedBy
local function UsedBy(id, prof)
    if not usedBy then
        usedBy = {}
        for item, list in pairs(ns.usedIn or {}) do
            local t = {}
            for _, idx in ipairs(list) do t[ns.RECIPES[idx][2]] = true end
            usedBy[item] = t
        end
    end
    local t = usedBy[id]
    return t and t[prof] or false
end

---------------------------------------------------------------------------
-- Auction house prices from other addons: Auctionator's last scan first,
-- then TradeSkillMaster's market value. Without either addon the price
-- filter and sort are not offered.
---------------------------------------------------------------------------
local function AuctionatorAPI()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    return api and api.GetAuctionPriceByItemID and api or nil
end

local function TSMAPI()
    return TSM_API and TSM_API.GetCustomPriceValue and TSM_API or nil
end

-- "Auctionator", "TSM", "Auctionator, TSM", or nil when neither is loaded
-- (and our own boost price scan, AhScan.lua, has nothing)
function B.PriceSources()
    local a, t = AuctionatorAPI(), TSMAPI()
    local own = ns.AhScan and ns.AhScan:HasData() and "ItemPedia scan" or nil
    local list = {}
    if own then list[#list + 1] = own end
    if a then list[#list + 1] = "Auctionator" end
    if t then list[#list + 1] = "TSM" end
    return #list > 0 and table.concat(list, ", ") or nil
end

-- [itemID] = copper, or false for no price; cleared when prices change
local prices = {}

local function Price(r)
    if r.spell then return nil end
    local id = r[ID]
    local v = prices[id]
    if v == nil then
        v = false
        -- our own scan of the boost items is the freshest
        local own = ns.AhScan and ns.AhScan:Price(id)
        if own then v = own end
        local api = not v and AuctionatorAPI()
        if api then
            local ok, p = pcall(api.GetAuctionPriceByItemID, ADDON, id)
            if ok and type(p) == "number" and p > 0 then v = p end
        end
        local tsm = not v and TSMAPI()
        if tsm then
            local ok, p = pcall(tsm.GetCustomPriceValue, "dbmarket", "i:" .. id)
            if ok and type(p) == "number" and p > 0 then v = p end
        end
        prices[id] = v
    end
    return v or nil
end
B.Price = Price

-- New scan data: forget the cached prices and redo the list if it uses them.
function B:PricesChanged()
    prices = {}
    local st = ns.db and ns.db.browse
    if st and (st.priceMin or st.priceMax or st.priced or st.sort == "price") then self:Changed() end
end

-- "12", "2.5" (gold), "1g50s", "75s" or "20c" to copper; nil if not a price
local function Copper(text)
    if not text then return nil end
    text = text:lower():gsub("%s", "")
    local gold = tonumber(text)
    if gold then return math.floor(gold * 10000 + 0.5) end
    local total, parts = 0, 0
    for n, unit in text:gmatch("([%d%.]+)([gsc])") do
        local v = tonumber(n)
        if not v then return nil end
        total = total + v * (unit == "g" and 10000 or unit == "s" and 100 or 1)
        parts = parts + 1
    end
    if parts == 0 or text:gsub("[%d%.]+[gsc]", "") ~= "" then return nil end
    return math.floor(total + 0.5)
end
B.Copper = Copper

---------------------------------------------------------------------------
-- Filter state (saved in RonisItemPediaDB.browse)
---------------------------------------------------------------------------
local SORTS = {
    { key = "ilvl",    label = "Item level",     get = function(r) return N(r, ILVL) end },
    { key = "req",     label = "Required level", get = function(r) return N(r, REQ) end },
    { key = "quality", label = "Quality",        get = Quality },
    { key = "name",    label = "Name",           asc = true },
    -- items without a price go last either way
    { key = "price",   label = "AH price",       get = function(r) return Price(r) or 0 end, zeroLast = true, price = true },
    { key = "dps",     label = "DPS",            get = function(r) return N(r, V1) end, cats = { weapon = true, projectile = true } },
    { key = "speed",   label = "Speed",          get = function(r) return N(r, V2) end, cats = { weapon = true } },
    { key = "maxdmg",  label = "Max. damage",    get = function(r) return N(r, V4) end, cats = { weapon = true } },
    { key = "armor",   label = "Armor",          get = function(r) return N(r, V1) end, cats = { armor = true } },
    { key = "slots",   label = "Slots",          get = function(r) return N(r, V1) end, cats = { container = true, quiver = true } },
    { key = "skill",   label = "Skill",          get = SkillReq, cats = { recipe = true, enchant = true } },
    { key = "stat",    label = "First stat filter", stat = true },
}
local SORT = {}
for _, s in ipairs(SORTS) do SORT[s.key] = s end

local DEFAULT_SORT = { enchant = "skill", recipe = "skill", container = "slots", quiver = "slots" }

local function State()
    local db = ns.db
    db.browse = type(db.browse) == "table" and db.browse or {}
    local st = db.browse
    if not CAT[st.cat or ""] then st.cat = "all" end
    st.stats = type(st.stats) == "table" and st.stats or {}
    if not SORT[st.sort or ""] then st.sort = "ilvl" end
    return st
end

function B:Changed(now)
    self.dirty = true
    if now then
        if ns.UI.RefreshList then ns.UI:RefreshList() end
        return
    end
    if self.pending then return end
    self.pending = true
    C_Timer.After(0.25, function()
        B.pending = false
        if ns.UI.frame and ns.UI.frame:IsShown() then ns.UI:RefreshList() end
    end)
end

---------------------------------------------------------------------------
-- Filtering and sorting
---------------------------------------------------------------------------
local function Num(v) return tonumber(v) end

local function InRange(v, lo, hi)
    if lo and v < lo then return false end
    if hi and v > hi then return false end
    return true
end

function B:Matches(st, query)
    local cat = CAT[st.cat]
    local class = cat.class
    local key = cat.key
    local p = (st.usable or st.myLevel) and ReadPlayer() or nil
    local qNum = tonumber(query)
    local qText = (not qNum and query ~= "") and query or nil
    local qmin = Num(st.quality)
    local reqMin, reqMax = Num(st.reqMin), Num(st.reqMax)
    local ilvlMin, ilvlMax = Num(st.ilvlMin), Num(st.ilvlMax)
    local skillMin, skillMax = Num(st.skillMin), Num(st.skillMax)
    local dps = Num(st.dps)
    local speedMin, speedMax = Num(st.speedMin), Num(st.speedMax)
    local dmgMin, dmgMax = Num(st.dmgMin), Num(st.dmgMax)
    local armor, slots = Num(st.armor), Num(st.slots)
    local sub, slot, prof = st.sub, st.slot, Num(st.prof)
    local priceMin, priceMax = Copper(st.priceMin), Copper(st.priceMax)
    local usePrice = (priceMin or priceMax or st.priced) and B.PriceSources() ~= nil
    local need = {}
    for _, flag in ipairs({ "proc", "use", "equip", "set", "heals", "mana", "buff", "utility" }) do
        if st[flag] and B.FieldShown(flag, key) then need[#need + 1] = F[flag:upper()] end
    end
    local stats = {}
    if B.FieldShown("stats", key) then
        for _, row in ipairs(st.stats) do
            if STAT[row.stat or ""] then stats[#stats + 1] = { STAT[row.stat], Num(row.min) } end
        end
    end
    local shown = B.FieldShown

    return function(r)
        local id, flags = r[ID], N(r, FLAGS)
        local req = N(r, REQ)
        -- category and type
        if key == "enchant" then
            if r.spell then
                if sub and sub ~= "formula" then return false end
            else
                if not (Has(flags, F.ENCHANT) or Has(flags, F.TEMP_ENCHANT)) then return false end
                if sub == "formula" then return false end
                if sub == "perm" and not Has(flags, F.ENCHANT) then return false end
                if sub == "temp" and not Has(flags, F.TEMP_ENCHANT) then return false end
            end
            if slot and not Has(N(r, V1), slot) then return false end
        else
            if r.spell then return false end
            if class and r[CLASS] ~= class then return false end
            if sub and r[SUB] ~= sub then return false end
            if slot then
                local inv = r[INV]
                if (SLOT_OF_INV[inv] or inv) ~= slot then return false end
            end
        end
        -- name or ID from the search box
        if qNum and id ~= qNum then return false end
        if qText then
            local low = B.lowered[r]
            if not low then low = B:Name(r):lower(); B.lowered[r] = low end
            if not low:find(qText, 1, true) then return false end
        end
        if qmin and not r.spell and Quality(r) < qmin then return false end
        if not InRange(req, reqMin, reqMax) then return false end
        if (ilvlMin or ilvlMax) and shown("ilvl", key) and not InRange(N(r, ILVL), ilvlMin, ilvlMax) then return false end
        if (skillMin or skillMax) and shown("skill", key) and not InRange(SkillReq(r), skillMin, skillMax) then return false end
        if key == "weapon" then
            if dps and N(r, V1) < dps * 10 then return false end
            if (speedMin or speedMax) and not InRange(N(r, V2) / 1000, speedMin, speedMax) then return false end
            if dmgMin and N(r, V3) < dmgMin then return false end
            if dmgMax and N(r, V4) < dmgMax then return false end
        elseif key == "projectile" then
            if dps and N(r, V1) < dps * 10 then return false end
        elseif key == "armor" then
            if armor and N(r, V1) < armor then return false end
        elseif key == "container" or key == "quiver" then
            if slots and N(r, V1) < slots then return false end
        elseif key == "trade" or key == "reagent" then
            if prof and not UsedBy(id, prof) then return false end
        end
        for _, bit in ipairs(need) do
            if not Has(flags, bit) then return false end
        end
        for _, s in ipairs(stats) do
            local v = StatValue(r, s[1])
            if v <= 0 or (s[2] and v < s[2]) then return false end
        end
        if p then
            if st.myLevel and req > p.level then return false end
            if st.usable and not Usable(r, p) then return false end
        end
        if st.tradable and not r.spell and not ns.IsTradable(id) then return false end
        if st.crafted and not r.spell and not ns.madeBy[id] then return false end
        -- last: asking the price addon is the slowest check
        if usePrice then
            local v = Price(r)
            if not v or not InRange(v, priceMin, priceMax) then return false end
        end
        return true
    end
end

function B:Run(query)
    local st = State()
    local test = self:Matches(st, query)
    local res = {}
    for _, r in ipairs(self.records) do
        if test(r) then res[#res + 1] = r end
    end

    local sort = SORT[st.sort] or SORT.ilvl
    if sort.cats and not sort.cats[st.cat] then sort = SORT.ilvl end
    if sort.price and not B.PriceSources() then sort = SORT.ilvl end
    local get, zeroLast = sort.get, sort.zeroLast
    if sort.stat then
        local first = st.stats[1] and STAT[st.stats[1].stat or ""]
        get = first and function(r) return StatValue(r, first) end or SORT.ilvl.get
    end
    local asc = sort.asc or false
    if st.reverse then asc = not asc end
    local keys = {}
    for _, r in ipairs(res) do
        keys[r] = get and get(r) or 0
        self:Name(r)
    end
    local names = self.names
    table.sort(res, function(a, b)
        if get then
            local ka, kb = keys[a], keys[b]
            if ka ~= kb then
                if zeroLast and (ka == 0 or kb == 0) then return kb == 0 end
                if asc then return ka < kb end
                return ka > kb
            end
        end
        local na, nb = names[a], names[b]
        if na ~= nb then
            if get or asc then return na < nb end
            return na > nb
        end
        return a[ID] < b[ID]
    end)
    self.results, self.dirty, self.lastQuery, self.shown = res, false, query, PAGE
    if self.panel then
        self.panel.count:SetText(#res == 1 and "1 match" or (BreakUpLargeNumbers and BreakUpLargeNumbers(#res) or #res) .. " matches")
    end
end

-- Links for the left list and how many more there are.
function B:Links(query)
    self:Load()
    query = strtrim(query or ""):lower()
    if self.dirty or query ~= self.lastQuery then self:Run(query) end
    local out = {}
    for i = 1, math.min(#self.results, self.shown) do
        local r = self.results[i]
        out[i] = (r.spell and "spell:" or "item:") .. r[ID]
    end
    return out, #self.results - #out
end

function B:ShowMore()
    self.shown = self.shown + PAGE
end

-- Quality for list icons, without asking the server about every item.
function B:Quality(id)
    return select(2, ns.ItemMeta(id))
end

---------------------------------------------------------------------------
-- Widgets: dropdown popup, dropdown button, number boxes, checks
---------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function Flat(f, bg, edge)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
end

local popup
local POP_ROW, POP_MAX = 18, 20

local function Popup()
    if popup then return popup end
    local p = CreateFrame("Frame", "RonisItemPediaPopup", UIParent, "BackdropTemplate")
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    Flat(p, { 0.06, 0.06, 0.06, 0.98 }, { 0.45, 0.45, 0.45 })
    local sf = CreateFrame("ScrollFrame", "RonisItemPediaPopupScroll", p, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 3, -3)
    sf:SetPoint("BOTTOMRIGHT", -3, 3)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(1, 1)
    sf:SetScrollChild(child)
    p.sf, p.child, p.rows = sf, child, {}
    p.bar = sf.ScrollBar or _G["RonisItemPediaPopupScrollScrollBar"]
    p:Hide()
    tinsert(UISpecialFrames, "RonisItemPediaPopup")
    p:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    p:SetScript("OnHide", function(self) pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    p:SetScript("OnEvent", function(self)
        if self:IsMouseOver() or (self.owner and self.owner:IsMouseOver()) then return end
        self:Hide()
    end)
    popup = p
    return p
end

local function PopupRow(p, i)
    local b = p.rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, p.child)
    b:SetHeight(POP_ROW)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.15)
    b.check = b:CreateTexture(nil, "ARTWORK")
    b.check:SetSize(14, 14)
    b.check:SetPoint("LEFT", 2, 0)
    b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 18, 0)
    b.text:SetPoint("RIGHT", -4, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    p.rows[i] = b
    return b
end

-- options: { { value = v, text = "..." }, ... }
local function OpenPopup(owner, options, selected, onPick)
    local p = Popup()
    if p:IsShown() and p.owner == owner then p:Hide(); return end
    p.owner = owner
    local scroll = #options > POP_MAX
    local w = math.max(owner:GetWidth(), 150)
    local rowW = w - 6 - (scroll and 22 or 0)
    for i, o in ipairs(options) do
        local b = PopupRow(p, i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -(i - 1) * POP_ROW)
        b:SetWidth(rowW)
        b.text:SetText(o.text)
        b.check:SetShown(o.value == selected)
        b:SetScript("OnClick", function()
            p:Hide()
            onPick(o.value)
        end)
        b:Show()
    end
    for i = #options + 1, #p.rows do p.rows[i]:Hide() end
    p.child:SetSize(rowW, math.max(1, #options * POP_ROW))
    p.sf:ClearAllPoints()
    p.sf:SetPoint("TOPLEFT", 3, -3)
    p.sf:SetPoint("BOTTOMRIGHT", scroll and -25 or -3, 3)
    if p.bar then p.bar:SetShown(scroll) end
    p:SetSize(w, math.min(#options, POP_MAX) * POP_ROW + 6)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    p.sf:SetVerticalScroll(0)
    p:Show()
end

B.OpenPopup = OpenPopup -- the Boosts page dropdowns

local function Dropdown(parent, width, getOptions, getValue, onPick)
    local d = CreateFrame("Button", nil, parent, "BackdropTemplate")
    d:SetSize(width, 20)
    Flat(d, { 0.12, 0.12, 0.12 }, { 0.35, 0.35, 0.35 })
    d.text = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d.text:SetPoint("LEFT", 6, 0)
    d.text:SetPoint("RIGHT", -18, 0)
    d.text:SetJustifyH("LEFT")
    d.text:SetWordWrap(false)
    local arrow = d:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -4, -1)
    arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    local hl = d:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    d:SetScript("OnClick", function(self)
        OpenPopup(self, getOptions(), getValue(), function(v)
            onPick(v)
            B:Refresh()
            B:Changed(true)
        end)
    end)
    d.Update = function(self)
        local v = getValue()
        local text
        for _, o in ipairs(getOptions()) do
            if o.value == v then text = o.label or o.text end
        end
        self.text:SetText(text or "")
    end
    return d
end

local function Box(parent, width, get, set)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width, 18)
    e:SetAutoFocus(false)
    e:SetMaxLetters(7)
    e:SetJustifyH("CENTER")
    e:SetFontObject("GameFontHighlightSmall")
    e:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        local t = strtrim(self:GetText() or "")
        set(t ~= "" and t or nil)
        B:Changed()
    end)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnTabPressed", e.ClearFocus)
    e.Update = function(self) self:SetText(get() or "") end
    return e
end

local function Check(parent, text, tip, get, set)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    local label = c.Text or c.text
    if label then
        label:SetFontObject("GameFontHighlightSmall")
        label:SetText(text)
    end
    c:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or nil)
        B:Changed(true)
    end)
    if tip then
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(text, 1, 1, 1)
            GameTooltip:AddLine(tip, 1, 0.82, 0, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", GameTooltip_Hide)
    end
    c.Update = function(self) self:SetChecked(get() and true or false) end
    return c
end

---------------------------------------------------------------------------
-- Which filters each category shows
---------------------------------------------------------------------------
local function Cats(...)
    local t = {}
    for i = 1, select("#", ...) do t[select(i, ...)] = true end
    return t
end
local GEAR = Cats("all", "weapon", "armor")
local SHOWN = {
    quality = true,
    req = true,
    ilvl = Cats("all", "weapon", "armor", "projectile", "quiver", "container", "consumable", "trade"),
    skill = Cats("recipe", "enchant"),
    dps = Cats("weapon", "projectile"),
    speed = Cats("weapon"),
    dmgMin = Cats("weapon"),
    dmgMax = Cats("weapon"),
    armor = Cats("armor"),
    slots = Cats("container", "quiver"),
    prof = Cats("trade", "reagent"),
    effects = Cats("all", "weapon", "armor", "enchant"),
    proc = Cats("all", "weapon", "armor", "enchant"),
    use = GEAR, equip = GEAR, set = GEAR,
    restores = Cats("consumable"),
    heals = Cats("consumable"), mana = Cats("consumable"), buff = Cats("consumable"),
    utility = Cats("all", "armor", "consumable"),
    stats = Cats("all", "weapon", "armor", "consumable", "enchant"),
    character = true, usable = true, myLevel = true, tradable = true, crafted = true,
    auction = true, price = true, priced = true,
}
-- only offered while Auctionator or TSM is loaded
local PRICE_FIELDS = { auction = true, price = true, priced = true }
function B.FieldShown(field, cat)
    if PRICE_FIELDS[field] and not B.PriceSources() then return false end
    local s = SHOWN[field]
    if s == true then return true end
    return s and s[cat] or false
end

---------------------------------------------------------------------------
-- Option lists
---------------------------------------------------------------------------
local function CatOptions()
    local out = {}
    for _, c in ipairs(CATS) do out[#out + 1] = { value = c.key, text = c.label } end
    return out
end

-- Types with how many items each has
local function SubOptions()
    local st = State()
    local cat = CAT[st.cat]
    if cat.key == "enchant" then
        local out = { { value = nil, text = "Any type" } }
        for _, o in ipairs(ENCHANT_TYPES) do out[#out + 1] = o end
        return out
    end
    if not cat.class then return { { value = nil, text = "Any type" } } end
    B:Load()
    local counts = {}
    for _, r in ipairs(B.records) do
        if r[CLASS] == cat.class and not r.spell then counts[r[SUB]] = (counts[r[SUB]] or 0) + 1 end
    end
    local subs = {}
    for sub in pairs(counts) do subs[#subs + 1] = sub end
    table.sort(subs)
    local out = { { value = nil, text = "Any type" } }
    for _, sub in ipairs(subs) do
        local label = SubLabel(cat.class, sub)
        out[#out + 1] = { value = sub, label = label, text = label .. "  |cff8c8c8c" .. counts[sub] .. "|r" }
    end
    return out
end

local function SlotOptions()
    local st = State()
    local cat = CAT[st.cat]
    local out = { { value = nil, text = "Any slot" } }
    if cat.key == "enchant" then
        for _, s in ipairs(ENCHANT_SLOTS) do out[#out + 1] = { value = s[1], text = s[2] } end
        return out
    end
    B:Load()
    local counts = {}
    for _, r in ipairs(B.records) do
        if not r.spell and (not cat.class or r[CLASS] == cat.class) and (st.sub == nil or r[SUB] == st.sub) then
            local inv = r[INV]
            inv = SLOT_OF_INV[inv] or inv
            if SLOT_LABEL[inv] then counts[inv] = (counts[inv] or 0) + 1 end
        end
    end
    for _, inv in ipairs(SLOT_ORDER) do
        if counts[inv] then
            out[#out + 1] = { value = inv, label = SLOT_LABEL[inv], text = SLOT_LABEL[inv] .. "  |cff8c8c8c" .. counts[inv] .. "|r" }
        end
    end
    return out
end

local function SortOptions()
    local st = State()
    local out = {}
    for _, s in ipairs(SORTS) do
        if (not s.cats or s.cats[st.cat]) and (not s.stat or B.FieldShown("stats", st.cat))
            and (not s.price or B.PriceSources()) then
            out[#out + 1] = { value = s.key, text = s.label }
        end
    end
    return out
end

local QUALITIES = { "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local function QualityOptions()
    local out = { { value = nil, text = "Any quality" } }
    for q = 0, 5 do
        local hex = "ffffffff"
        local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        if c and c.hex then hex = c.hex:gsub("|c", "") end
        local name = _G["ITEM_QUALITY" .. q .. "_DESC"] or QUALITIES[q + 1]
        out[#out + 1] = { value = q, label = name .. (q < 5 and "+" or ""), text = "|c" .. hex .. name .. "|r" .. (q < 5 and " or better" or "") }
    end
    return out
end

local function ProfOptions()
    local out = { { value = nil, text = "Any profession" } }
    for i, name in ipairs(ns.RECIPE_PROFS or {}) do out[#out + 1] = { value = i, text = name } end
    return out
end

local function StatOptions()
    local out = {}
    for _, s in ipairs(STAT_LIST) do out[#out + 1] = { value = s[1], text = s[2] } end
    return out
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
function B:Anchor()
    local p, f = self.panel, ns.UI.frame
    if not (p and f) then return end
    p:ClearAllPoints()
    local left = f:GetLeft()
    if left and left < PW + 4 then
        p:SetPoint("TOPLEFT", f, "TOPRIGHT", -2, 0)
    else
        p:SetPoint("TOPRIGHT", f, "TOPLEFT", 2, 0)
    end
end

-- width: labels end before the boxes; long ones are cut, not wrapped
local function FieldLabel(parent, text, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetTextColor(0.75, 0.75, 0.75)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetWidth(width or 60)
    fs:SetText(text)
    return fs
end

function B:CreatePanel()
    if self.panel then return end
    local UI = ns.UI
    local f = UI.frame
    local p = CreateFrame("Frame", "RonisItemPediaBrowsePanel", f, "BackdropTemplate")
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
    title:SetText("Item Browser")
    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(60, 20)
    reset:SetPoint("TOPRIGHT", -10, -8)
    reset:SetText("Reset")
    reset:SetScript("OnClick", function()
        local st = State()
        local cat = st.cat
        wipe(st)
        st.cat, st.stats, st.sort = cat, {}, DEFAULT_SORT[cat] or "ilvl"
        B:Refresh()
        B:Changed(true)
    end)

    local inner = CreateFrame("Frame", nil, p, "BackdropTemplate")
    inner:SetPoint("TOPLEFT", 8, -34)
    inner:SetPoint("BOTTOMRIGHT", -8, 26)
    Flat(inner, { 0.03, 0.03, 0.03, 0.9 }, { 0, 0, 0 })

    p.count = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.count:SetPoint("BOTTOMLEFT", 12, 10)

    -- top: category, type, slot, sort
    local DW = PW - 16 - 70 - 8
    local top = {}
    local function TopRow(label, widget)
        local l = FieldLabel(inner, label)
        top[#top + 1] = { label = l, widget = widget }
        return widget
    end
    local st = State
    self.catDrop = TopRow("Category", Dropdown(inner, DW, CatOptions, function() return st().cat end, function(v)
        local s = st()
        if s.cat ~= v then
            s.cat, s.sub, s.slot = v, nil, nil
            s.sort = DEFAULT_SORT[v] or "ilvl"
        end
    end))
    self.subDrop = TopRow("Type", Dropdown(inner, DW, SubOptions, function() return st().sub end, function(v)
        local s = st()
        s.sub = v
        if s.cat ~= "enchant" then s.slot = nil end
    end))
    self.slotDrop = TopRow("Slot", Dropdown(inner, DW, SlotOptions, function() return st().slot end, function(v)
        st().slot = v
    end))
    self.sortDrop = TopRow("Sort by", Dropdown(inner, DW - 24, SortOptions, function() return st().sort end, function(v)
        st().sort = v
    end))
    local dir = CreateFrame("Button", nil, inner, "BackdropTemplate")
    dir:SetSize(20, 20)
    Flat(dir, { 0.12, 0.12, 0.12 }, { 0.35, 0.35, 0.35 })
    dir.icon = dir:CreateTexture(nil, "ARTWORK")
    dir.icon:SetSize(12, 12)
    dir.icon:SetPoint("CENTER")
    dir:SetPoint("LEFT", self.sortDrop, "RIGHT", 4, 0)
    dir:SetScript("OnClick", function()
        local s = st()
        s.reverse = not s.reverse or nil
        B:Refresh()
        B:Changed(true)
    end)
    dir:SetScript("OnEnter", function(btn)
        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
        GameTooltip:SetText("Reverse the order", 1, 1, 1)
        GameTooltip:Show()
    end)
    dir:SetScript("OnLeave", GameTooltip_Hide)
    self.dir = dir
    self.top = top

    -- scrolling filter list
    local sf = CreateFrame("ScrollFrame", "RonisItemPediaBrowseScroll", inner, "UIPanelScrollFrameTemplate")
    sf:SetPoint("BOTTOMRIGHT", -24, 4)
    local c = CreateFrame("Frame", nil, sf)
    c:SetSize(PW - 16 - 32, 1)
    sf:SetScrollChild(c)
    self.scroll, self.child, self.inner = sf, c, inner
    self.rule = inner:CreateTexture(nil, "ARTWORK")
    self.rule:SetColorTexture(1, 0.82, 0, 0.25)
    self.rule:SetHeight(1)

    self:CreateFields()
    self:Refresh()
end

function B:CreateFields()
    local c = self.child
    local fields = {}
    self.fields = fields
    local function Add(field, kind, label, widgets, h)
        fields[#fields + 1] = { field = field, kind = kind, label = label, widgets = widgets, h = h or ROW }
    end
    local function State_(k) return function() return State()[k] end end
    local function Setter(k) return function(v) State()[k] = v end end

    local function Range(field, text)
        local lo = Box(c, BOX_W, State_(field .. "Min"), Setter(field .. "Min"))
        local dash = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        dash:SetText("-")
        local hi = Box(c, BOX_W, State_(field .. "Max"), Setter(field .. "Max"))
        Add(field, "range", FieldLabel(c, text, BOX_X - 6), { lo, dash, hi })
    end
    local function Min(field, text)
        Add(field, "min", FieldLabel(c, text, BOX_X - 6), { Box(c, BOX_W, State_(field), Setter(field)) })
    end
    local function Header(field, text)
        local h = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h:SetText(text)
        Add(field, "header", h, {}, 20)
    end
    local function Flag(field, text, tip)
        Add(field, "check", nil, { Check(c, text, tip, State_(field), Setter(field)) }, 22)
    end
    local function Drop(field, text, options)
        Add(field, "drop", FieldLabel(c, text, BOX_X - 32), { Dropdown(c, 106, options, State_(field), Setter(field)) })
    end

    Drop("quality", "Quality", QualityOptions)
    Range("req", "Required level")
    Range("ilvl", "Item level")
    Range("skill", "Skill")
    Min("dps", "DPS at least")
    Range("speed", "Speed (sec.)")
    Min("dmgMin", "Min. dmg at least")
    Min("dmgMax", "Max. dmg at least")
    Min("armor", "Armor at least")
    Min("slots", "Slots at least")
    Drop("prof", "Used by", ProfOptions)

    Header("effects", "Effects")
    Flag("proc", "Chance on hit / proc", "Weapons and gear with a chance on hit or another proc effect, enchants that proc (Crusader, Fiery...).")
    Flag("use", "Use: effect")
    Flag("equip", "Equip: special effect", "An Equip: effect other than plain stats.")
    Flag("set", "Part of a set")
    Header("restores", "Effects")
    Flag("heals", "Restores health")
    Flag("mana", "Restores mana")
    Flag("buff", "Gives a stat buff")
    Flag("utility", "Utility effect","Water breathing, water walking, slow fall, invisibility, speed, Free Action, cures and damage absorbs: potions, elixirs and gadgets.")

    Header("auction", "Auction house")
    Range("price", "Price (gold)")
    Flag("priced", "Has an auction price", "Prices come from Auctionator's last auction house scan, or TradeSkillMaster's market value. The price boxes take gold (2.5) or 2g50s.")

    Header("character", "Character")
    Flag("usable", "Usable by me", "Your class, race, armor and weapon types, professions and reputation allow it. Level is the next filter.")
    Flag("myLevel", "My level or lower")
    Flag("tradable", "Tradable", "Not soulbound when picked up: can be bought, mailed or traded.")
    Flag("crafted", "Crafted by a profession")

    -- stat rows
    Header("stats", "Stats")
    self.statRows = {}
    for i = 1, MAX_STATS do
        local row = {}
        row.drop = Dropdown(c, 110, StatOptions, function()
            local s = State().stats[i]
            return s and s.stat
        end, function(v)
            local s = State().stats[i]
            if s then s.stat = v end
        end)
        row.ge = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.ge:SetText(">=")
        row.box = Box(c, 30, function()
            local s = State().stats[i]
            return s and s.min
        end, function(v)
            local s = State().stats[i]
            if s then s.min = v end
        end)
        row.del = CreateFrame("Button", nil, c, "UIPanelCloseButton")
        row.del:SetSize(20, 20)
        row.del:SetScript("OnClick", function()
            table.remove(State().stats, i)
            B:Refresh()
            B:Changed(true)
        end)
        self.statRows[i] = row
    end
    self.addStat = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
    self.addStat:SetSize(110, 20)
    self.addStat:SetText("Add a stat")
    self.addStat:SetScript("OnClick", function()
        local stats = State().stats
        if #stats < MAX_STATS then
            stats[#stats + 1] = { stat = "sta" }
            B:Refresh()
            B:Changed(true)
        end
    end)
    self.statHint = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    self.statHint:SetWidth(PW - 60)
    self.statHint:SetJustifyH("LEFT")
    self.statHint:SetText("Leave the number empty to only require the stat.")
end

-- Lays out the panel for the current category and shows the saved values.
function B:Refresh()
    if not self.panel then return end
    local st = State()
    local cat = st.cat

    -- top rows
    local y = 8
    local typeShown = CAT[cat].class ~= nil or cat == "enchant"
    local slotShown = cat == "weapon" or cat == "armor" or cat == "enchant"
    for i, row in ipairs(self.top) do
        local shown = (i == 2 and typeShown) or (i == 3 and slotShown) or i == 1 or i == 4
        row.label:SetShown(shown)
        row.widget:SetShown(shown)
        if shown then
            row.label:ClearAllPoints()
            row.label:SetPoint("TOPLEFT", self.inner, "TOPLEFT", LABEL_X, -y - 4)
            row.widget:ClearAllPoints()
            row.widget:SetPoint("TOPLEFT", self.inner, "TOPLEFT", 70, -y)
            row.widget:Update()
            y = y + 24
        end
    end
    local sort = SORT[st.sort]
    local asc = (sort and sort.asc) or false
    if st.reverse then asc = not asc end
    self.dir.icon:SetTexture(asc and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
    if sort and ((sort.cats and not sort.cats[cat]) or (sort.price and not B.PriceSources())) then
        self.sortDrop.text:SetText("Item level")
    end
    self.rule:ClearAllPoints()
    self.rule:SetPoint("TOPLEFT", self.inner, "TOPLEFT", 4, -y - 2)
    self.rule:SetPoint("TOPRIGHT", self.inner, "TOPRIGHT", -4, -y - 2)
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.inner, "TOPLEFT", 4, -y - 6)
    self.scroll:SetPoint("BOTTOMRIGHT", self.inner, "BOTTOMRIGHT", -24, 4)

    -- filters
    local cy = 4
    for _, f in ipairs(self.fields) do
        local shown = B.FieldShown(f.field, cat)
        if f.label then f.label:SetShown(shown) end
        for _, w in ipairs(f.widgets) do w:SetShown(shown) end
        if shown then
            if f.kind == "header" then
                cy = cy + 4
                f.label:ClearAllPoints()
                f.label:SetPoint("TOPLEFT", self.child, "TOPLEFT", 2, -cy)
            elseif f.kind == "check" then
                local w = f.widgets[1]
                w:ClearAllPoints()
                w:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -cy)
                w:Update()
            else
                f.label:ClearAllPoints()
                f.label:SetPoint("TOPLEFT", self.child, "TOPLEFT", 2, -cy - 4)
                local x = f.kind == "drop" and (BOX_X - 26) or BOX_X
                for _, w in ipairs(f.widgets) do
                    w:ClearAllPoints()
                    if w.Update then
                        w:SetPoint("TOPLEFT", self.child, "TOPLEFT", x, -cy)
                        w:Update()
                        x = x + w:GetWidth() + 4
                    else -- the dash between two boxes
                        w:SetPoint("TOPLEFT", self.child, "TOPLEFT", x, -cy - 3)
                        x = x + 8
                    end
                end
            end
            cy = cy + f.h
        end
    end

    -- stat rows
    local statsShown = B.FieldShown("stats", cat)
    for i, row in ipairs(self.statRows) do
        local s = st.stats[i]
        local shown = statsShown and s ~= nil
        row.drop:SetShown(shown)
        row.ge:SetShown(shown)
        row.box:SetShown(shown)
        row.del:SetShown(shown)
        if shown then
            if not STAT[s.stat or ""] then s.stat = "sta" end
            row.drop:ClearAllPoints()
            row.drop:SetPoint("TOPLEFT", self.child, "TOPLEFT", 2, -cy)
            row.drop:Update()
            row.ge:ClearAllPoints()
            row.ge:SetPoint("LEFT", row.drop, "RIGHT", 4, 0)
            row.box:ClearAllPoints()
            row.box:SetPoint("LEFT", row.ge, "RIGHT", 6, 0)
            row.box:Update()
            row.del:ClearAllPoints()
            row.del:SetPoint("LEFT", row.box, "RIGHT", 0, 0)
            cy = cy + ROW
        end
    end
    self.addStat:SetShown(statsShown and #st.stats < MAX_STATS)
    self.statHint:SetShown(statsShown and #st.stats > 0)
    if statsShown then
        if #st.stats < MAX_STATS then
            self.addStat:ClearAllPoints()
            self.addStat:SetPoint("TOPLEFT", self.child, "TOPLEFT", 4, -cy - 2)
            cy = cy + ROW + 2
        end
        if #st.stats > 0 then
            self.statHint:ClearAllPoints()
            self.statHint:SetPoint("TOPLEFT", self.child, "TOPLEFT", 4, -cy - 2)
            cy = cy + 30
        end
    end
    self.child:SetHeight(cy + 8)
end

function B:ShowPanel()
    if not ns.UI.frame then return end
    self:CreatePanel()
    self:Anchor()
    if not self.panel:IsShown() then
        self.panel:Show()
        self:Refresh()
    end
end

function B:HidePanel()
    if self.panel then self.panel:Hide() end
    if popup then popup:Hide() end
end

-- Things that change "Usable by me" and "My level or lower", and new
-- auction prices (Auctionator tells us after a scan; closing the auction
-- house covers TSM and older Auctionator versions).
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "UPDATE_FACTION", "PLAYER_LOGIN", "AUCTION_HOUSE_CLOSED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        local api = AuctionatorAPI()
        if api and api.RegisterForDBUpdate then
            pcall(api.RegisterForDBUpdate, ADDON, function() B:PricesChanged() end)
        end
        return
    end
    if event == "AUCTION_HOUSE_CLOSED" then
        B:PricesChanged()
        return
    end
    local st = ns.db and ns.db.browse
    if st and (st.usable or st.myLevel) then B.dirty = true end
end)

-- Shared with Boosts.lua
B.F, B.Has, B.N, B.SetOf = F, Has, N, Set
B.FIELD = {
    ID = ID, CLASS = CLASS, SUB = SUB, INV = INV, ILVL = ILVL, REQ = REQ, FLAGS = FLAGS,
    V1 = V1, V2 = V2, V3 = V3, STATS = STATS, REQUIRES = REQUIRES,
}
B.Usable, B.ReadPlayer, B.SkillReq = Usable, ReadPlayer, SkillReq
B.WEAPON_OK, B.ARMOR_OK, B.ENCHANT_SLOTS = WEAPON_OK, ARMOR_OK, ENCHANT_SLOTS
B.PROF_LINES = PROF_LINES
