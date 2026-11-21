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
    local function add(item, q)
        if type(item) ~= "number" then return end
        local t = index[item]
        if not t then t = {}; index[item] = t end
        if t[#t] ~= q then t[#t + 1] = q end
    end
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
        end
        i = stop + 1
        if i > #ids then
            ticker:Cancel()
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
    local n = (GetNumQuestLogEntries and GetNumQuestLogEntries())
        or (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries()) or 0
    for i = 1, n do
        local q, header
        if GetQuestLogTitle then
            local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
            q, header = questID, isHeader
        elseif C_QuestLog and C_QuestLog.GetInfo then
            local info = C_QuestLog.GetInfo(i)
            q, header = info and info.questID, info and info.isHeader
        end
        if not header and type(q) == "number" and q > 0 then ids[#ids + 1] = q end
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

local IsQuestDone = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted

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
    if IsQuestDone then
        local ok, done = pcall(IsQuestDone, q)
        row.done = ok and done or nil
    end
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

local function SortQuests(rows)
    table.sort(rows, function(a, b)
        if (a.done and 1 or 0) ~= (b.done and 1 or 0) then return not a.done end
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if la ~= lb then return la < lb end
        return a.name < b.name
    end)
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
        if row then out.drops[#out.drops + 1] = row end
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
    for _, q in ipairs(List(Get("ItemDB", itemID, "questRewards"))) do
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
            for _, q in ipairs(List(Get("ItemDB", item, "questRewards"))) do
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
