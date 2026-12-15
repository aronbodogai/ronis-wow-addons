-- Roni's ItemPedia - where an item comes from, read live from QuestieDB
-- (the database addon Questie uses, which has WoW Forever data). Optional:
-- without QuestieDB loaded these lookups simply return nothing.
local ADDON, ns = ...

local RANK = { [1] = "Elite", [2] = "Rare Elite", [3] = "Boss", [4] = "Rare" }
local MAX_ROWS = 12

local function DB(name)
    local db = _G[name]
    if type(db) == "table" and type(db.Get) == "function" then return db end
end

function ns.HasQuestieDB()
    return DB("ItemDB") ~= nil
end

local function Get(dbName, id, key)
    local db = DB(dbName)
    if not db then return nil end
    local ok, v = pcall(db.Get, id, key)
    if ok then return v end
end

local function List(v)
    return type(v) == "table" and v or {}
end

-- Quests that reward an item: QuestieDB's list plus the WoW Forever quests
-- it does not link yet (Data/QuestRewards.lua)
local function RewardQuestIDs(itemID)
    local own = List(Get("ItemDB", itemID, "questRewards"))
    local extra = ns.QUEST_REWARDS and ns.QUEST_REWARDS[itemID]
    if not extra then return own end
    local out, seen = {}, {}
    for _, list in ipairs({ own, extra }) do
        for _, q in ipairs(list) do
            if not seen[q] then
                seen[q] = true
                out[#out + 1] = q
            end
        end
    end
    return out
end

-- Questie modules (only present when Questie itself is loaded)
local modules = {}
local function Module(name)
    if modules[name] == nil then
        modules[name] = false
        if QuestieLoader and QuestieLoader.ImportModule then
            local ok, mod = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
            if ok and type(mod) == "table" then modules[name] = mod end
        end
    end
    return modules[name] or nil
end

local function ZoneName(zoneID)
    if type(zoneID) ~= "number" or zoneID <= 0 then return nil end
    if C_Map and C_Map.GetAreaInfo then
        local ok, name = pcall(C_Map.GetAreaInfo, zoneID)
        if ok and name and name ~= "" then return name end
    end
end

-- Drop chance in percent. Questie only ships rates for quest-related items.
local function DropChance(itemID, npcID)
    local qdb = Module("QuestieDB")
    if not (qdb and qdb.GetItemDroprate) then return nil end
    local ok, rate = pcall(qdb.GetItemDroprate, itemID, npcID)
    if ok and type(rate) == "table" and type(rate[1]) == "number" and rate[1] > 0 then
        return rate[1]
    end
end

---------------------------------------------------------------------------
-- Locations and distance
-- Questie stores spawns as { [areaID] = { {x, y}, ... } } with 0-100 coords.
---------------------------------------------------------------------------
local function UiMapID(areaID)
    local zdb = Module("ZoneDB")
    if not (zdb and zdb.GetUiMapIdByAreaId) then return nil end
    local ok, id = pcall(zdb.GetUiMapIdByAreaId, zdb, areaID)
    if ok and type(id) == "number" then return id end
end

local HBD = LibStub and LibStub("HereBeDragons-2.0", true)

-- World position (x, y, instance) of a map coordinate, or nil.
local function WorldPos(uiMapID, x, y)
    if HBD then
        local ok, wx, wy, inst = pcall(HBD.GetWorldCoordinatesFromZone, HBD, x / 100, y / 100, uiMapID)
        if ok and wx then return wx, wy, inst end
    end
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, uiMapID, CreateVector2D(x / 100, y / 100))
        if ok and inst and pos then
            local wx, wy = pos:GetXY()
            return wx, wy, inst
        end
    end
end

local function PlayerWorldPos()
    if HBD and HBD.GetPlayerWorldPosition then
        local ok, x, y, inst = pcall(HBD.GetPlayerWorldPosition, HBD)
        if ok and x then return x, y, inst end
    end
    if C_Map and C_Map.GetBestMapForUnit then
        local map = C_Map.GetBestMapForUnit("player")
        local pos = map and C_Map.GetPlayerMapPosition(map, "player")
        if pos then
            local px, py = pos:GetXY()
            return WorldPos(map, px * 100, py * 100)
        end
    end
end

-- Fills row.dist (yards, nil when on another continent), row.mapID, row.x,
-- row.y and row.spawnZone from the spawn nearest to the player.
local function Locate(row, spawns, player)
    local best
    for areaID, list in pairs(List(spawns)) do
        local mapID = UiMapID(areaID)
        for _, c in ipairs(List(list)) do
            local x, y = c[1], c[2]
            if type(x) == "number" and type(y) == "number" and x >= 0 and y >= 0 then
                local dist
                if mapID and player then
                    local wx, wy, inst = WorldPos(mapID, x, y)
                    if wx and inst == player[3] then
                        dist = math.sqrt((wx - player[1]) ^ 2 + (wy - player[2]) ^ 2)
                    end
                end
                if not best or (dist and (not best.dist or dist < best.dist)) then
                    best = { dist = dist, mapID = mapID, x = x, y = y, zone = areaID }
                end
            end
        end
    end
    if best then
        row.dist, row.mapID, row.x, row.y, row.spawnZone = best.dist, best.mapID, best.x, best.y, best.zone
        row.zone = ZoneName(best.zone) or row.zone -- show the zone of the spawn we point at
    end
end

local function NpcRow(npcID, itemID, player)
    local name = Get("NpcDB", npcID, "name")
    if not name then return nil end
    local lo, hi = Get("NpcDB", npcID, "minLevel"), Get("NpcDB", npcID, "maxLevel")
    local lvl
    if type(lo) == "number" and lo > 0 then
        lvl = (type(hi) == "number" and hi > lo) and (lo .. "-" .. hi) or tostring(lo)
    end
    local row = {
        kind = "npc",
        id = npcID,
        name = name,
        level = lvl,
        rank = RANK[Get("NpcDB", npcID, "rank")],
        zone = ZoneName(Get("NpcDB", npcID, "zoneID")),
        chance = itemID and DropChance(itemID, npcID),
    }
    Locate(row, Get("NpcDB", npcID, "spawns"), player)
    return row
end

-- Drop chance first (when known), then nearest, then name.
local function SortRows(rows)
    table.sort(rows, function(a, b)
        if (a.chance or -1) ~= (b.chance or -1) then return (a.chance or -1) > (b.chance or -1) end
        local da, db = a.dist or math.huge, b.dist or math.huge
        if da ~= db then return da < db end
        return a.name < b.name
    end)
end

local function Trim(rows)
    local total = #rows
    for i = total, MAX_ROWS + 1, -1 do rows[i] = nil end
    return total
end

---------------------------------------------------------------------------
-- Quests that need an item (item objectives + required source items).
-- QuestieDB has no item -> quest link for this, so every quest is scanned once,
-- spread over frames after login to avoid a hitch.
---------------------------------------------------------------------------
local questsByItem       -- [itemID] = { questID, ... } once ready
local chainPrev          -- [questID] = { quests whose next step (or breadcrumb target) it is }
local chainUnlocks       -- [questID] = { quests that need it done first }
local questsByZone       -- [zoneOrSort] = { questID, ... }
local questsByKill       -- [npcID] = { quests that ask you to kill it }
local QUESTS_PER_FRAME = 250

function ns.QuestIndexReady()
    return questsByItem ~= nil
end

function ns.StartQuestScan()
    local qdb = DB("QuestDB")
    if questsByItem or ns.questScanning or not qdb or type(qdb.GetAllIds) ~= "function" then return end
    local ok, ids = pcall(qdb.GetAllIds)
    if not ok or type(ids) ~= "table" then return end
    ns.questScanning = true
    local index, i = {}, 1
    local prev, unlocks, zones, kills = {}, {}, {}, {}
    local function Add(t, key, q)
        if type(key) ~= "number" or key <= 0 then return end
        local l = t[key]
        if not l then l = {}; t[key] = l end
        if l[#l] ~= q then l[#l + 1] = q end
    end
    local function add(item, q) Add(index, item, q) end
    local ticker
    ticker = C_Timer.NewTicker(0, function()
        local stop = math.min(i + QUESTS_PER_FRAME - 1, #ids)
        for k = i, stop do
            local q = ids[k]
            local obj = Get("QuestDB", q, "objectives")
            for _, o in ipairs(List(obj and obj[3])) do
                if type(o) == "table" then add(o[1], q) end
            end
            for _, item in ipairs(List(Get("QuestDB", q, "requiredSourceItems"))) do add(item, q) end
            add(Get("QuestDB", q, "sourceItemId"), q) -- the quest hands it to you
            for _, o in ipairs(List(obj and obj[1])) do
                if type(o) == "table" then Add(kills, o[1], q) end
            end
            -- chains: the quest that leads here, the quests this one unlocks
            Add(prev, Get("QuestDB", q, "nextQuestInChain"), q)
            Add(prev, Get("QuestDB", q, "breadcrumbForQuestId"), q)
            for _, key in ipairs({ "preQuestSingle", "preQuestGroup" }) do
                for _, pre in ipairs(List(Get("QuestDB", q, key))) do Add(unlocks, pre, q) end
            end
            Add(zones, Get("QuestDB", q, "zoneOrSort"), q)
        end
        i = stop + 1
        if i > #ids then
            ticker:Cancel()
            chainPrev, chainUnlocks, questsByZone, questsByKill = prev, unlocks, zones, kills
            questsByItem, ns.questScanning = index, false
            if ns.UI and ns.UI.OnDataChanged then ns.UI:OnDataChanged(true) end
            ns.StartTrainerScan()
        end
    end)
end

function ns.QuestieItemName(id)
    local n = Get("ItemDB", id, "name")
    return type(n) == "string" and n or nil
end

-- Quest IDs in the player's quest log.
local function QuestLogIDs()
    local ids = {}
    -- Forever has only the C_QuestLog API (no GetQuestLogTitle)
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return ids end
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
        local info = C_QuestLog.GetInfo(i)
        local q = info and info.questID
        if info and not info.isHeader and type(q) == "number" and q > 0 then ids[#ids + 1] = q end
    end
    return ids
end

-- Items that quests in your quest log ask for: { [itemID] = { questName, ... } }
-- in quest log order, as a list of { id = itemID, quests = { name, ... } }.
function ns.QuestLogItems()
    local out, byItem = {}, {}
    for _, q in ipairs(QuestLogIDs()) do
        local name = Get("QuestDB", q, "name") or ("Quest " .. q)
        local items = {}
        local obj = Get("QuestDB", q, "objectives")
        for _, o in ipairs(List(obj and obj[3])) do
            if type(o) == "table" and type(o[1]) == "number" then items[#items + 1] = o[1] end
        end
        for _, item in ipairs(List(Get("QuestDB", q, "requiredSourceItems"))) do
            if type(item) == "number" then items[#items + 1] = item end
        end
        for _, item in ipairs(items) do
            local e = byItem[item]
            if not e then
                e = { id = item, quests = {} }
                byItem[item] = e
                out[#out + 1] = e
            end
            if e.quests[#e.quests] ~= name then e.quests[#e.quests + 1] = name end
        end
    end
    return out
end

local band = bit and bit.band
local playerRaceBit
local function AvailableToPlayer(q)
    local mask = Get("QuestDB", q, "requiredRaces")
    if type(mask) ~= "number" or mask == 0 or not band then return true end
    if not playerRaceBit then
        local _, _, raceID = UnitRace("player")
        playerRaceBit = raceID and 2 ^ (raceID - 1) or 0
    end
    return playerRaceBit == 0 or band(mask, playerRaceBit) ~= 0
end

local function Ask(fn, q)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, q)
    if ok then return v end
end

-- Where the player stands with a quest: "done" (turned in), "ready" (in the
-- quest log, objectives complete), "active" (in the quest log), "todo", or
-- nil when this client can't tell.
function ns.QuestStatus(q)
    local CQ = C_QuestLog or {}
    local isDone = CQ.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if Ask(isDone, q) then return "done" end
    -- Questie keeps its own list of turned-in quests
    local qc = Questie and type(Questie.db) == "table" and type(Questie.db.char) == "table" and Questie.db.char.complete
    if type(qc) == "table" and qc[q] then return "done" end
    local onQuest = Ask(CQ.IsOnQuest, q)
    if onQuest == nil and CQ.GetLogIndexForQuestID then
        local index = Ask(CQ.GetLogIndexForQuestID, q)
        onQuest = type(index) == "number" and index > 0
    end
    if onQuest then
        if Ask(CQ.ReadyForTurnIn, q) or Ask(CQ.IsComplete, q) then return "ready" end
        return "active"
    end
    if isDone or onQuest ~= nil or type(qc) == "table" then return "todo" end
end

---------------------------------------------------------------------------
-- Quest chains. Questie links a quest to the next step (nextQuestInChain,
-- breadcrumbForQuestId) and to the quests it needs first (preQuestSingle:
-- any one of them, preQuestGroup: all of them). The scan above indexes the
-- links backwards.
---------------------------------------------------------------------------
local function Usable(q)
    return type(q) == "number" and q > 0 and Get("QuestDB", q, "name") ~= nil and AvailableToPlayer(q)
end

local function PrevStep(q)
    local cands = {}
    for _, p in ipairs(List(chainPrev and chainPrev[q])) do cands[#cands + 1] = p end
    for _, p in ipairs(List(Get("QuestDB", q, "preQuestSingle"))) do cands[#cands + 1] = p end
    local group = List(Get("QuestDB", q, "preQuestGroup"))
    if #group == 1 then cands[#cands + 1] = group[1] end
    for _, p in ipairs(cands) do
        if Usable(p) then return p end
    end
end

local function NextStep(q)
    for _, key in ipairs({ "nextQuestInChain", "breadcrumbForQuestId" }) do
        local n = Get("QuestDB", q, key)
        if Usable(n) then return n end
    end
    -- the only quest (for this character) that needs this one done first
    local only
    for _, n in ipairs(List(chainUnlocks and chainUnlocks[q])) do
        if Usable(n) then
            if only then return nil end
            only = n
        end
    end
    return only
end

local chainCache = {}
-- The chain a quest belongs to, first step first, and its position in it;
-- nil when the quest stands alone.
function ns.QuestChain(q)
    if chainCache[q] then return chainCache[q].ids, chainCache[q].pos end
    local back, seen = {}, { [q] = true }
    local p = PrevStep(q)
    while p and not seen[p] and #back < 30 do
        seen[p] = true
        back[#back + 1] = p
        p = PrevStep(p)
    end
    local ids = {}
    for k = #back, 1, -1 do ids[#ids + 1] = back[k] end
    ids[#ids + 1] = q
    local pos = #ids
    local n = NextStep(q)
    while n and not seen[n] and #ids < 40 do
        seen[n] = true
        ids[#ids + 1] = n
        n = NextStep(n)
    end
    if #ids < 2 then ids, pos = nil, nil end
    if chainPrev then
        chainCache[q] = { ids = ids, pos = pos }
    end
    return ids, pos
end

local function QuestRow(q, player)
    local name = Get("QuestDB", q, "name")
    if not name then return nil end
    local row = {
        quest = q,
        name = name,
        level = Get("QuestDB", q, "questLevel"),
        reqLevel = Get("QuestDB", q, "requiredLevel"),
    }
    local zoneOrSort = Get("QuestDB", q, "zoneOrSort")
    if type(zoneOrSort) == "number" and zoneOrSort > 0 then row.questZone = ZoneName(zoneOrSort) end
    row.status = ns.QuestStatus(q)
    row.done = row.status == "done" or nil
    local chain, pos = ns.QuestChain(q)
    if chain then row.chainPos, row.chainLen = pos, #chain end
    -- quest giver: first NPC, else first object (item-started quests have no map spot)
    local starters = List(Get("QuestDB", q, "startedBy"))
    local npc, obj = List(starters[1])[1], List(starters[2])[1]
    if npc and Get("NpcDB", npc, "name") then
        row.kind, row.id, row.pinName = "npc", npc, Get("NpcDB", npc, "name")
        Locate(row, Get("NpcDB", npc, "spawns"), player)
    elseif obj and Get("ObjectDB", obj, "name") then
        row.kind, row.id, row.pinName = "object", obj, Get("ObjectDB", obj, "name")
        Locate(row, Get("ObjectDB", obj, "spawns"), player)
    end
    row.zone = row.questZone or row.zone
    return row
end

-- Quests that give this item as a reward and that this character's race can
-- take, as quest rows (quest, name, level, reqLevel, status), lowest
-- required level first. Empty without QuestieDB.
function ns.RewardQuests(itemID)
    local out = {}
    if not ns.HasQuestieDB() then return out end
    for _, q in ipairs(RewardQuestIDs(itemID)) do
        if AvailableToPlayer(q) then
            local row = QuestRow(q, nil)
            if row then out[#out + 1] = row end
        end
    end
    table.sort(out, function(a, b)
        local la, lb = tonumber(a.reqLevel) or 0, tonumber(b.reqLevel) or 0
        if la ~= lb then return la < lb end
        return a.quest < b.quest
    end)
    return out
end

-- Faction names for the client that has not met the faction yet
local FACTION_NAME = { [270] = "Zandalar Tribe", [529] = "Argent Dawn", [609] = "Cenarion Circle",
    [910] = "Brood of Nozdormu", [749] = "Hydraxian Waterlords", [59] = "Thorium Brotherhood" }
local STANDING = { { 42000, "Exalted" }, { 21000, "Revered" }, { 9000, "Honored" }, { 3000, "Friendly" } }

function ns.FactionName(faction)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, data = pcall(C_Reputation.GetFactionDataByID, faction)
        if ok and type(data) == "table" and type(data.name) == "string" then return data.name end
    end
    return FACTION_NAME[faction] or ("Faction " .. faction)
end

-- Vendors of a faction. Most of what the WoW Forever trade factions sell
-- costs Merchant's Favor and needs no standing, so the game data does not
-- tie those vendors to the faction: they are listed here by hand (from
-- QuestieDB; each Horde vendor sells the same goods as its Alliance twin).
-- Vendors of items that need a standing with the faction are added from
-- the item data.
local FACTION_VENDORS = {
    -- Azeroth Commerce Authority, Three Corners (Redridge Mountains)
    [2586] = { 256389, 256729, 256730, 256731, 256732, 256733, 256734, 256735, 256736 },
    -- Durotar Supply and Logistics (the Barrens)
    [2587] = { 256384, 248196, 248197, 248198, 248199, 248200, 248201, 248202, 256400 },
}

function ns.FactionVendors(faction)
    local seen, rows = {}, {}
    local px, py, pinst = PlayerWorldPos()
    local player = px and { px, py, pinst } or nil
    local function Add(npc)
        if type(npc) ~= "number" or seen[npc] then return end
        seen[npc] = true
        local row = NpcRow(npc, nil, player)
        if row then rows[#rows + 1] = row end
    end
    for _, npc in ipairs(FACTION_VENDORS[faction] or {}) do Add(npc) end
    if ns.HasQuestieDB() and ns.FactionItems then
        for _, list in pairs(ns.FactionItems(faction)) do
            for _, item in ipairs(list) do
                for _, npc in ipairs(List(Get("ItemDB", item, "vendors"))) do Add(npc) end
            end
        end
    end
    SortRows(rows)
    return rows
end

-- Where a quest reward comes from, to group rewards by it:
-- { key, title ("Zandalar Tribe, Revered"), where ("Mathredis Firestar,
--   Burning Steppes"), needs ("Libram of Voracity"), quest = questRow }.
-- Rewards with the same faction (or else the same quest giver) share a key.
-- nil when no quest gives the item.
function ns.RewardSource(itemID)
    local q = ns.RewardQuests(itemID)[1]
    if not q then return nil end
    local src = { quest = q }
    local rep = List(Get("QuestDB", q.quest, "requiredMinRep"))
    local faction, value = rep[1], rep[2]
    if type(faction) == "number" then
        local standing
        for _, s in ipairs(STANDING) do
            if type(value) == "number" and value >= s[1] then standing = s[2]; break end
        end
        src.key = "rep:" .. faction
        src.title = ns.FactionName(faction) .. (standing and (", " .. standing) or "")
    end
    local giver = q.kind == "npc" and q.pinName or nil
    local where = {}
    if giver then where[#where + 1] = giver end
    if q.zone then where[#where + 1] = q.zone end
    src.where = #where > 0 and table.concat(where, ", ") or nil
    src.key = src.key or (q.kind and q.id and (q.kind .. ":" .. q.id)) or ("quest:" .. q.quest)
    src.title = src.title or src.where or q.name
    if src.title == src.where then src.where = nil end
    -- what to bring: the first item the quest asks for (a libram, an idol)
    local obj = Get("QuestDB", q.quest, "objectives")
    for _, o in ipairs(List(obj and obj[3])) do
        local id = type(o) == "table" and o[1]
        local name = type(id) == "number" and (ns.QuestieItemName(id) or ns.ItemMeta(id))
        if name then src.needs = name; break end
    end
    return src
end

local function SortQuests(rows)
    table.sort(rows, function(a, b)
        if (a.done and 1 or 0) ~= (b.done and 1 or 0) then return not a.done end
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if la ~= lb then return la < lb end
        return a.name < b.name
    end)
end

local function ObjectRow(objID, player)
    local name = Get("ObjectDB", objID, "name")
    if not name then return nil end
    local row = { kind = "object", id = objID, name = name }
    Locate(row, Get("ObjectDB", objID, "spawns"), player)
    return row
end

-- The giver or turn-in point of a quest: { npc IDs }, { object IDs }
local function EndRow(ends, player)
    ends = List(ends)
    local npc, obj = List(ends[1])[1], List(ends[2])[1]
    return (npc and NpcRow(npc, nil, player)) or (obj and ObjectRow(obj, player)) or nil
end

local MAX_ZONE_QUESTS = 60

-- How many of each item a quest wants: { [itemID] = { need, have } }.
-- QuestieDB has the items but not the numbers. The quest log has them while
-- the quest is taken (and they are kept for later); otherwise the objective
-- text often says "Bring 10 Minion's Scourgestones".
function ns.QuestItemCounts(q, items, text)
    local out = {}
    if #items == 0 then return out end
    local function NameOf(id) return ns.ItemMeta(id) or Get("ItemDB", id, "name") end
    local saved = ns.db and ns.db.questCounts
    local CQ = C_QuestLog
    local inLog = CQ and CQ.IsOnQuest and select(2, pcall(CQ.IsOnQuest, q)) == true
    if inLog and CQ.GetQuestObjectives then
        local ok, objs = pcall(CQ.GetQuestObjectives, q)
        for _, o in ipairs(ok and type(objs) == "table" and objs or {}) do
            if type(o) == "table" and o.type == "item" and type(o.text) == "string"
                and type(o.numRequired) == "number" and o.numRequired > 0 then
                for _, id in ipairs(items) do
                    local name = NameOf(id)
                    if name and o.text:find(name, 1, true) then
                        out[id] = { o.numRequired, o.numFulfilled }
                        if saved then
                            saved[q] = saved[q] or {}
                            saved[q][name] = o.numRequired
                        end
                    end
                end
            end
        end
    end
    local all = table.concat(text or {}, "\n")
    for _, id in ipairs(items) do
        local name = NameOf(id)
        if not out[id] and name then
            local need = saved and saved[q] and saved[q][name]
            if not need then
                local plain = name:gsub("(%W)", "%%%1")
                need = tonumber(all:match("(%d+) " .. plain))
            end
            if need and need > 0 then out[id] = { need } end
        end
    end
    return out
end

-- Everything the quest page shows. Nil when Questie doesn't know the quest.
function ns.QuestPage(q)
    if not Get("QuestDB", q, "name") then return nil end
    local px, py, pinst = PlayerWorldPos()
    local player = px and { px, py, pinst } or nil
    local row = QuestRow(q, player)
    local p = { quest = q, row = row, text = {}, items = {}, mobs = {}, objects = {} }
    for _, line in ipairs(List(Get("QuestDB", q, "objectivesText"))) do
        if type(line) == "string" and line ~= "" then p.text[#p.text + 1] = line end
    end
    local flags = Get("QuestDB", q, "specialFlags")
    p.repeatable = type(flags) == "number" and flags % 2 == 1
    p.minLevel = Get("QuestDB", q, "requiredLevel")
    ns.QuestRewards(q, p)

    -- given by / turn in to
    local starts = List(Get("QuestDB", q, "startedBy"))
    p.giver = EndRow(starts, player)
    p.startItem = List(starts[3])[1]
    p.finisher = EndRow(Get("QuestDB", q, "finishedBy"), player)

    -- objectives: items to bring, creatures to kill, objects to use
    local seen = {}
    local function AddItem(id)
        if type(id) == "number" and not seen[id] then
            seen[id] = true
            p.items[#p.items + 1] = id
        end
    end
    local obj = List(Get("QuestDB", q, "objectives"))
    for _, o in ipairs(List(obj[3])) do AddItem(List(o)[1]) end
    for _, id in ipairs(List(Get("QuestDB", q, "requiredSourceItems"))) do AddItem(id) end
    p.counts = ns.QuestItemCounts(q, p.items, p.text)
    local source = Get("QuestDB", q, "sourceItemId")
    if type(source) == "number" and source > 0 then p.sourceItem = source end
    for _, o in ipairs(List(obj[1])) do
        local r = NpcRow(List(o)[1], nil, player)
        if r then p.mobs[#p.mobs + 1] = r end
    end
    for _, o in ipairs(List(obj[2])) do
        local r = ObjectRow(List(o)[1], player)
        if r then p.objects[#p.objects + 1] = r end
    end

    -- the chain, then other quests it needs or opens
    local chain, pos = ns.QuestChain(q)
    local inChain = {}
    if chain then
        p.chain, p.chainPos = {}, pos
        for k, id in ipairs(chain) do
            inChain[id] = true
            local r = id == q and row or QuestRow(id, player)
            if r then
                r.step, r.current = k, id == q or nil
                p.chain[#p.chain + 1] = r
            end
        end
    end
    local function Rows(ids)
        local out = {}
        for _, id in ipairs(ids) do
            if not inChain[id] and id ~= q and Usable(id) then
                local r = QuestRow(id, player)
                if r then out[#out + 1] = r end
            end
        end
        return out
    end
    local needs = {}
    for _, key in ipairs({ "preQuestGroup", "preQuestSingle" }) do
        for _, id in ipairs(List(Get("QuestDB", q, key))) do needs[#needs + 1] = id end
    end
    p.requires = Rows(needs)
    p.requiresAll = #List(Get("QuestDB", q, "preQuestGroup")) > 1
    p.opens = Rows(List(chainUnlocks and chainUnlocks[q]))
    SortQuests(p.opens)

    -- the other quests of the zone, by level (quests with a sort instead of a
    -- zone, like class quests, list that sort)
    local zone = Get("QuestDB", q, "zoneOrSort")
    if type(zone) == "number" and zone > 0 and questsByZone then
        p.zoneName = ZoneName(zone)
        local list = {}
        for _, id in ipairs(questsByZone[zone] or {}) do
            if Usable(id) then
                local r = QuestRow(id, nil)
                if r then
                    r.current = id == q or nil
                    list[#list + 1] = r
                end
            end
        end
        table.sort(list, function(a, b)
            local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
            if la ~= lb then return la < lb end
            return a.name < b.name
        end)
        p.zoneTotal = #list
        for k = #list, MAX_ZONE_QUESTS + 1, -1 do list[k] = nil end
        p.zoneQuests = list
    end
    return p
end

-- Quest IDs whose name contains the text (any case), lowest level first.
function ns.FindQuests(text, limit)
    local qdb = DB("QuestDB")
    if not (qdb and type(qdb.GetAllIds) == "function" and type(text) == "string" and text ~= "") then return {} end
    local id = tonumber(text)
    if id then return Usable(id) and { id } or {} end
    local ok, ids = pcall(qdb.GetAllIds)
    if not ok or type(ids) ~= "table" then return {} end
    local needle, out = text:lower(), {}
    for _, q in ipairs(ids) do
        local name = Get("QuestDB", q, "name")
        if type(name) == "string" and name:lower():find(needle, 1, true) and AvailableToPlayer(q) then
            out[#out + 1] = q
        end
    end
    table.sort(out, function(a, b)
        local la, lb = tonumber(Get("QuestDB", a, "questLevel")) or 0, tonumber(Get("QuestDB", b, "questLevel")) or 0
        if la ~= lb then return la < lb end
        return a < b
    end)
    if limit then
        for k = #out, limit + 1, -1 do out[k] = nil end
    end
    return out
end

-- Does Questie know a vendor that sells the item?
-- A vendor QuestieDB knows by name: Rumsey Rum Black Label lists one that
-- is not in the game, and its price is not one you can pay.
function ns.HasVendor(itemID)
    for _, npc in ipairs(List(Get("ItemDB", itemID, "vendors"))) do
        if Get("NpcDB", npc, "name") then return true end
    end
    return false
end

function ns.QuestName(q)
    return Get("QuestDB", q, "name")
end

-- A quest row for lists (no distances; the map button still works).
function ns.QuestPageRow(q)
    return QuestRow(q, nil)
end

function ns.QuestLogQuestIDs()
    return QuestLogIDs()
end

-- Returns { drops = {rows}, dropsTotal, objects = {rows}, objectsTotal,
--           containers = {itemIDs}, vendors = {rows}, vendorsTotal, quests = {rows},
--           teaches = spellID }
-- Rows: { kind, id, name, level, rank, zone, chance, dist, mapID, x, y }
function ns.GetSources(itemID)
    local out = { drops = {}, objects = {}, containers = {}, vendors = {}, quests = {} }
    if not ns.HasQuestieDB() then return out end

    local px, py, pinst = PlayerWorldPos()
    local player = px and { px, py, pinst } or nil
    out.hasPlayerPos = player ~= nil

    for _, npc in ipairs(List(Get("ItemDB", itemID, "npcDrops"))) do
        local row = NpcRow(npc, itemID, player)
        if row then row.drops = true; out.drops[#out.drops + 1] = row end
    end
    SortRows(out.drops)
    out.dropsTotal = Trim(out.drops)

    -- the same herb/ore node exists as many object IDs; keep the nearest per name+zone
    local byKey, objects = {}, {}
    for _, obj in ipairs(List(Get("ItemDB", itemID, "objectDrops"))) do
        local name = Get("ObjectDB", obj, "name")
        if name then
            local row = { kind = "object", id = obj, name = name, zone = ZoneName(Get("ObjectDB", obj, "zoneID")) }
            Locate(row, Get("ObjectDB", obj, "spawns"), player)
            local key = name .. "|" .. (row.zone or "")
            local prev = byKey[key]
            if not prev then
                byKey[key] = row
                objects[#objects + 1] = row
            elseif (row.dist or math.huge) < (prev.dist or math.huge) then
                for k, v in pairs(row) do prev[k] = v end
            end
        end
    end
    SortRows(objects)
    out.objects = objects
    out.objectsTotal = Trim(objects)

    for _, id in ipairs(List(Get("ItemDB", itemID, "itemDrops"))) do
        out.containers[#out.containers + 1] = id
    end

    for _, npc in ipairs(List(Get("ItemDB", itemID, "vendors"))) do
        local row = NpcRow(npc, nil, player)
        if row then out.vendors[#out.vendors + 1] = row end
    end
    SortRows(out.vendors)
    out.vendorsTotal = Trim(out.vendors)

    -- quest rewards: located at the quest giver, like quests that need the item
    for _, q in ipairs(RewardQuestIDs(itemID)) do
        if AvailableToPlayer(q) then
            local row = QuestRow(q, player)
            if row then out.quests[#out.quests + 1] = row end
        end
    end
    SortQuests(out.quests)
    out.questsTotal = Trim(out.quests)

    out.requiredFor = {}
    if questsByItem then
        for _, q in ipairs(questsByItem[itemID] or {}) do
            if AvailableToPlayer(q) then
                local row = QuestRow(q, player)
                if row then out.requiredFor[#out.requiredFor + 1] = row end
            end
        end
        SortQuests(out.requiredFor)
        out.requiredForTotal = Trim(out.requiredFor)
    else
        out.questsScanning = ns.questScanning
    end

    local teaches = Get("ItemDB", itemID, "teachesSpell")
    if type(teaches) == "number" and teaches > 0 then out.teaches = teaches end
    return out
end

---------------------------------------------------------------------------
-- Profession trainers, found by their title ("Cooking Trainer", "Expert
-- Leatherworker"...). Also scanned in the background, after the quests.
---------------------------------------------------------------------------
local trainersByProf -- [profIndex] = { npcID, ... } once ready
local NPCS_PER_FRAME = 400
local TRAINER_FLAG = 16

-- profIndex (see ns.RECIPE_PROFS) -> words in the trainer's title
local PROF_WORDS = {
    { "Alchemist", "Alchemy" }, { "Blacksmith" }, { "Cook" }, { "Enchant" },
    { "Engineer" }, { "First Aid" }, { "Leatherwork" }, { "Mining", "Miner" }, { "Tailor" },
}
local RANK_WORDS = { "Trainer", "Apprentice", "Journeyman", "Expert", "Artisan", "Master", "Grand Master" }

local function TrainerProf(sub)
    if type(sub) ~= "string" or sub == "" then return nil end
    local ranked = false
    for _, w in ipairs(RANK_WORDS) do
        if sub:find(w, 1, true) then ranked = true; break end
    end
    if not ranked then return nil end -- "Blacksmithing Supplies" etc. are vendors
    for prof, words in ipairs(PROF_WORDS) do
        for _, w in ipairs(words) do
            if sub:find(w, 1, true) then return prof end
        end
    end
end

function ns.TrainerIndexReady()
    return trainersByProf ~= nil
end

function ns.StartTrainerScan()
    local ndb = DB("NpcDB")
    if trainersByProf or ns.trainerScanning or not ndb or type(ndb.GetAllIds) ~= "function" then return end
    local ok, ids = pcall(ndb.GetAllIds)
    if not ok or type(ids) ~= "table" then return end
    ns.trainerScanning = true
    local index, i = {}, 1
    local ticker
    ticker = C_Timer.NewTicker(0, function()
        local stop = math.min(i + NPCS_PER_FRAME - 1, #ids)
        for k = i, stop do
            local npc = ids[k]
            local prof = TrainerProf(Get("NpcDB", npc, "subName"))
            if prof then
                local flags = Get("NpcDB", npc, "npcFlags")
                if type(flags) ~= "number" or not band or band(flags, TRAINER_FLAG) ~= 0 then
                    index[prof] = index[prof] or {}
                    table.insert(index[prof], npc)
                end
            end
        end
        i = stop + 1
        if i > #ids then
            ticker:Cancel()
            trainersByProf, ns.trainerScanning = index, false
            if ns.UI and ns.UI.OnDataChanged then ns.UI:OnDataChanged(true) end
        end
    end)
end

local function Faction(npc)
    local f = Get("NpcDB", npc, "friendlyToFaction")
    if f == "A" or f == "H" then return f end
end

-- Where a recipe is learned:
-- { auto = true } for recipes that come with the profession, else
-- { items = { { id, vendor = row, vendorsTotal, dropsTotal } }, trainers = {rows}, trainersTotal }
function ns.LearnSources(recipe)
    local out = { items = {}, trainers = {} }
    if #recipe.recipeItems == 0 and recipe.auto then
        out.auto = true
        return out
    end
    local px, py, pinst = PlayerWorldPos()
    local player = px and { px, py, pinst } or nil

    for _, item in ipairs(recipe.recipeItems) do
        local e = { id = item, dropsTotal = 0, vendorsTotal = 0 }
        if ns.HasQuestieDB() then
            local vendors = {}
            for _, npc in ipairs(List(Get("ItemDB", item, "vendors"))) do
                local row = NpcRow(npc, nil, player)
                if row then vendors[#vendors + 1] = row end
            end
            SortRows(vendors)
            e.vendor, e.vendorsTotal = vendors[1], #vendors
            e.dropsTotal = #List(Get("ItemDB", item, "npcDrops")) + #List(Get("ItemDB", item, "objectDrops"))
            local quests = {}
            for _, q in ipairs(RewardQuestIDs(item)) do
                if AvailableToPlayer(q) then
                    local row = QuestRow(q, player)
                    if row then quests[#quests + 1] = row end
                end
            end
            SortQuests(quests)
            e.quest, e.questsTotal = quests[1], #quests
        end
        out.items[#out.items + 1] = e
    end

    if #recipe.recipeItems == 0 then
        out.trainer = true
        if trainersByProf then
            local mine = UnitFactionGroup and UnitFactionGroup("player")
            mine = mine == "Alliance" and "A" or mine == "Horde" and "H" or nil
            for _, npc in ipairs(trainersByProf[recipe.profIndex] or {}) do
                local f = Faction(npc)
                if not (mine and f and f ~= mine) then
                    local row = NpcRow(npc, nil, player)
                    if row then
                        row.title = Get("NpcDB", npc, "subName")
                        out.trainers[#out.trainers + 1] = row
                    end
                end
            end
            SortRows(out.trainers)
            out.trainersTotal = #out.trainers
            for k = #out.trainers, 4, -1 do out.trainers[k] = nil end
        else
            out.trainersScanning = ns.trainerScanning or ns.questScanning
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Show on map: Questie pins every spawn, the world map opens on the nearest
-- and our own marker shows where it is.
---------------------------------------------------------------------------
local shown -- { id, kind } of the last NPC/object we pinned

-- The marker sits on the world map canvas, so it is only visible while the
-- map it belongs to is shown. A click removes it.
local marker

local function SyncMarker()
    if not (marker and marker.mapID) then return end
    local canvas = marker:GetParent()
    local current = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    if current ~= marker.mapID or not (w and h and w > 0 and h > 0) then
        marker:SetAlpha(0)
        marker:EnableMouse(false)
        return
    end
    marker:ClearAllPoints()
    marker:SetPoint("BOTTOM", canvas, "TOPLEFT", marker.x / 100 * w, -marker.y / 100 * h)
    marker:SetAlpha(1)
    marker:EnableMouse(true)
end
ns.SyncMapMarker = SyncMarker

local function Marker()
    if marker then return marker end
    local wm = WorldMapFrame
    local canvas = wm and wm.ScrollContainer and wm.ScrollContainer.Child
    if not canvas then return nil end
    marker = CreateFrame("Button", "RonisItemPediaMapMarker", canvas)
    marker:SetSize(40, 40)
    marker:SetFrameStrata("TOOLTIP")
    marker:SetFrameLevel(1000)
    local icon = marker:CreateTexture(nil, "OVERLAY")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\Minimap\\Minimap-Waypoint-MapPin-Tracked")
    marker.icon = icon
    marker:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    marker:SetScript("OnClick", function(self)
        self.mapID = nil
        self:Hide()
        GameTooltip:Hide()
    end)
    marker:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.TITLE or "Roni's ItemPedia", 1, 0.82, 0)
        if self.label then GameTooltip:AddLine(self.label, 1, 1, 1, true) end
        GameTooltip:AddLine("Click to remove the marker.", 0.4, 0.8, 1)
        GameTooltip:Show()
    end)
    marker:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- follow the map: other zones hide it, and the canvas may get its size late
    local function Later()
        SyncMarker()
        C_Timer.After(0.05, SyncMarker)
    end
    if wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", Later) end
    if wm.HookScript then wm:HookScript("OnShow", Later) end
    marker:Hide()
    return marker
end

local function PlaceMarker(row)
    local m = row.mapID and row.x and row.y and Marker()
    if not m then return end
    local label = row.pinName or row.name or "?"
    if row.quest then label = row.name .. ": " .. label end
    m.mapID, m.x, m.y = row.mapID, row.x, row.y
    m.label = string.format("%s\n%s (%.1f, %.1f)", label, row.zone or "?", row.x, row.y)
    m:Show()
    SyncMarker()
    -- the map may still be setting itself up
    C_Timer.After(0.05, SyncMarker)
    C_Timer.After(0.25, SyncMarker)
end

function ns.ShowOnMap(row)
    local qmap = Module("QuestieMap")
    if qmap then
        if shown and qmap.UnloadManualFrames then
            pcall(qmap.UnloadManualFrames, qmap, shown.kind == "object" and -shown.id or shown.id)
        end
        local fn = row.kind == "object" and qmap.ShowObject or qmap.ShowNPC
        if fn and pcall(fn, qmap, row.id) then shown = { id = row.id, kind = row.kind } end
    end

    if row.mapID then
        local wm = WorldMapFrame
        if InCombatLockdown() then
            ns.Print("can't open the map in combat; open it yourself, the place is marked.")
        elseif wm and wm:IsShown() and wm.SetMapID then
            pcall(wm.SetMapID, wm, row.mapID) -- map already open: only switch the zone
        elseif C_Map and C_Map.OpenWorldMap then
            pcall(C_Map.OpenWorldMap, row.mapID) -- Blizzard's own path; avoids tainting the world map
        elseif wm then
            if not wm:IsShown() then ToggleWorldMap() end
            wm:SetMapID(row.mapID)
        end
        PlaceMarker(row)
    end

    if row.x then
        local label = row.pinName or row.name
        if row.quest then label = row.name .. ": " .. label end
        ns.Print(string.format("%s - %s (%.1f, %.1f)", label, row.zone or "?", row.x, row.y))
    end
end

function ns.CanShowOnMap(row)
    return row.kind ~= nil and (row.mapID ~= nil or Module("QuestieMap") ~= nil)
end

---------------------------------------------------------------------------
-- Creature pages: what a creature drops and sells. QuestieDB links items to
-- the creatures that drop or sell them, not the other way round, so every
-- item is scanned once (on the first creature page) and indexed backwards.
---------------------------------------------------------------------------
local dropsByNpc, soldByNpc -- [npcID] = { itemID, ... } once ready
local rewardsByQuest        -- [questID] = { itemID, ... } once ready
local dropCount             -- [itemID] = how many creatures drop it
local COMMON_AT = 25        -- dropped by more creatures than this: common loot
local ITEMS_PER_FRAME = 500
local MAX_NPC_ITEMS = 120

function ns.LootIndexReady()
    return dropsByNpc ~= nil
end

function ns.StartLootScan()
    local idb = DB("ItemDB")
    if dropsByNpc or ns.lootScanning or not idb or type(idb.GetAllIds) ~= "function" then return end
    local ok, ids = pcall(idb.GetAllIds)
    if not ok or type(ids) ~= "table" then return end
    ns.lootScanning = true
    local drops, sold, counts, rewards, i = {}, {}, {}, {}, 1
    local function Add(t, npc, item)
        if type(npc) ~= "number" then return end
        local l = t[npc]
        if not l then l = {}; t[npc] = l end
        l[#l + 1] = item
    end
    local ticker
    ticker = C_Timer.NewTicker(0, function()
        local stop = math.min(i + ITEMS_PER_FRAME - 1, #ids)
        for k = i, stop do
            local item = ids[k]
            local by = List(Get("ItemDB", item, "npcDrops"))
            for _, npc in ipairs(by) do Add(drops, npc, item) end
            if #by > 0 then counts[item] = #by end
            for _, npc in ipairs(List(Get("ItemDB", item, "vendors"))) do Add(sold, npc, item) end
            for _, q in ipairs(RewardQuestIDs(item)) do Add(rewards, q, item) end
        end
        i = stop + 1
        if i > #ids then
            ticker:Cancel()
            dropsByNpc, soldByNpc, dropCount, rewardsByQuest = drops, sold, counts, rewards
            ns.lootScanning = false
            if ns.UI and ns.UI.OnDataChanged then ns.UI:OnDataChanged(true) end
        end
    end)
end

-- What a faction's vendors sell: { { vendorRow, { itemID, ... } }, ... },
-- or nil while the item scan (StartLootScan) is still running.
function ns.FactionGoods(faction)
    if not soldByNpc then
        ns.StartLootScan()
        return nil
    end
    local out = {}
    for _, row in ipairs(ns.FactionVendors(faction)) do
        local list = soldByNpc[row.id]
        row.title = row.title or Get("NpcDB", row.id, "subName")
        if list and #list > 0 then
            local items = {}
            for k, id in ipairs(list) do items[k] = id end
            table.sort(items, function(x, y)
                local nx, qx = ns.ItemMeta(x)
                local ny, qy = ns.ItemMeta(y)
                if (qx or 0) ~= (qy or 0) then return (qx or 0) > (qy or 0) end
                return (nx or "~") < (ny or "~")
            end)
            out[#out + 1] = { row, items }
        end
    end
    return out
end

-- Best first: known drop chance, then quality, then name.
local function SortLoot(list, npc)
    local key = {}
    for _, id in ipairs(list) do
        local name, quality = ns.ItemMeta(id)
        key[id] = { DropChance(id, npc) or -1, quality or -1, name or Get("ItemDB", id, "name") or "~" }
    end
    table.sort(list, function(a, b)
        local A, B = key[a], key[b]
        if A[1] ~= B[1] then return A[1] > B[1] end
        if A[2] ~= B[2] then return A[2] > B[2] end
        return A[3] < B[3]
    end)
    return key
end

local function LootEntries(ids, npc, withChance)
    local out = {}
    for _, id in ipairs(ids or {}) do out[#out + 1] = id end
    local key = SortLoot(out, npc)
    local total = #out
    for k = total, MAX_NPC_ITEMS + 1, -1 do out[k] = nil end
    for k, id in ipairs(out) do
        local chance = withChance and key[id][1] or -1
        out[k] = { id = id, chance = chance >= 0 and chance or nil, droppedBy = withChance and dropCount and dropCount[id] }
    end
    return out, total
end

-- Everything the creature page shows. Nil when Questie doesn't know it.
-- Quests (for this character's race) that need an item.
local function ItemQuests(item)
    local out = {}
    for _, q in ipairs(questsByItem and questsByItem[item] or {}) do
        if Usable(q) then out[#out + 1] = q end
    end
    return out
end

-- { row, title, sells, sellsTotal, scanning,
--   drops = { quest = {entries}, own = {entries}, common = {entries} } with
--   dropsTotal = { quest =, own =, common = }; entry = { id, chance, droppedBy, quests },
--   objective = {quest rows with .kill and .loot = {item names}}, objectiveScanning,
--   starts = {quest rows}, ends = {quest rows} }
-- Drops are split three ways: items quests ask for, items few creatures drop
-- (this creature's own loot) and items many creatures drop (common loot:
-- cloth, grey junk, world drops).
function ns.NpcPage(npc)
    if not Get("NpcDB", npc, "name") then return nil end
    local px, py, pinst = PlayerWorldPos()
    local player = px and { px, py, pinst } or nil
    local p = { row = NpcRow(npc, nil, player), title = Get("NpcDB", npc, "subName") }
    p.row.friendly = Get("NpcDB", npc, "friendlyToFaction") ~= nil
    p.drops, p.dropsTotal = { quest = {}, own = {}, common = {} }, { quest = 0, own = 0, common = 0 }
    local questItems = {} -- [itemID] = { questID, ... }
    if dropsByNpc then
        local split = { quest = {}, own = {}, common = {} }
        for _, id in ipairs(dropsByNpc[npc] or {}) do
            local qs = ItemQuests(id)
            if #qs > 0 then
                questItems[id] = qs
                split.quest[#split.quest + 1] = id
            elseif (dropCount[id] or 0) > COMMON_AT then
                split.common[#split.common + 1] = id
            else
                split.own[#split.own + 1] = id
            end
        end
        for kind, ids in pairs(split) do
            p.drops[kind], p.dropsTotal[kind] = LootEntries(ids, npc, true)
            for _, e in ipairs(p.drops[kind]) do
                if questItems[e.id] then
                    e.quests = {}
                    for _, q in ipairs(questItems[e.id]) do e.quests[#e.quests + 1] = Get("QuestDB", q, "name") end
                end
            end
        end
        p.sells, p.sellsTotal = LootEntries(soldByNpc[npc], npc, false)
    else
        ns.StartLootScan()
        p.sells, p.scanning = {}, ns.lootScanning
    end

    -- quests that need it dead, or need something it drops
    if questsByKill then
        local byQuest, rows = {}, {}
        local function Row(q)
            if byQuest[q] or not Usable(q) then return byQuest[q] end
            local r = QuestRow(q, nil)
            if r then
                r.loot = {}
                byQuest[q] = r
                rows[#rows + 1] = r
            end
            return r
        end
        for _, q in ipairs(questsByKill[npc] or {}) do
            local r = Row(q)
            if r then r.kill = true end
        end
        for id, qs in pairs(questItems) do
            local name = ns.ItemMeta(id) or Get("ItemDB", id, "name") or ("Item " .. id)
            for _, q in ipairs(qs) do
                local r = Row(q)
                if r then r.loot[#r.loot + 1] = name end
            end
        end
        for _, r in ipairs(rows) do table.sort(r.loot) end
        SortQuests(rows)
        p.objective = rows
    else
        p.objective, p.objectiveScanning = {}, ns.questScanning or nil
    end
    local function Quests(key)
        local out = {}
        for _, q in ipairs(List(Get("NpcDB", npc, key))) do
            if Usable(q) then
                local r = QuestRow(q, nil)
                if r then out[#out + 1] = r end
            end
        end
        SortQuests(out)
        return out
    end
    p.starts, p.ends = Quests("questStarts"), Quests("questEnds")
    return p
end

-- The client hides some unit facts as "secret" values (who a unit is, at
-- times like combat); addons may not look inside them. Nil for those.
local function Readable(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- The creature ID of a unit ("Creature-0-1-2-3-<npcID>-<spawn>"), or nil
-- for players, pets and anything else. Second result: true when the game
-- hides who the unit is right now.
function ns.NpcIDOfUnit(unit)
    local exists = UnitExists and UnitExists(unit)
    if issecretvalue and issecretvalue(exists) then return nil, true end
    if not exists then return nil end
    local isPlayer = UnitIsPlayer and UnitIsPlayer(unit)
    if issecretvalue and issecretvalue(isPlayer) then return nil, true end
    if isPlayer then return nil end
    local id = UnitCreatureID and UnitCreatureID(unit)
    if Readable(id) and tonumber(id) and tonumber(id) > 0 then return tonumber(id) end
    local guid = UnitGUID and UnitGUID(unit)
    if issecretvalue and issecretvalue(guid) then return nil, true end
    if type(guid) ~= "string" then return nil end
    local kind, gid = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(gid) end
end

-- A quest's rewards, filled into p: p.rewards = { itemID, ... } best first
-- (nil while the item scan runs: p.rewardsScanning), p.rep = { {name, value} }.
-- Questie does not say which items are a choice, so all are listed.
function ns.QuestRewards(q, p)
    if rewardsByQuest then
        local list = {}
        for _, id in ipairs(rewardsByQuest[q] or {}) do list[#list + 1] = id end
        SortLoot(list, nil)
        p.rewards = list
    else
        ns.StartLootScan()
        p.rewardsScanning = ns.lootScanning or nil
    end
    p.rep = {}
    for _, r in ipairs(List(Get("QuestDB", q, "reputationReward"))) do
        local faction, value = List(r)[1], List(r)[2]
        if type(faction) == "number" and type(value) == "number" and value ~= 0 then
            local name
            if C_Reputation and C_Reputation.GetFactionDataByID then
                local ok, data = pcall(C_Reputation.GetFactionDataByID, faction)
                if ok and type(data) == "table" then name = data.name end
            end
            p.rep[#p.rep + 1] = { name = name or ("Faction " .. faction), value = value }
        end
    end
end
