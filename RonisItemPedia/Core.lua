-- Roni's ItemPedia - core: API shims, saved data, recipe index, click hooks.
local ADDON, ns = ...

ns.TITLE = "Roni's ItemPedia"

-- The release version from the TOC ("v0.9.0"); "dev" for a copy that
-- was not packaged (the packager fills in @project-version@).
function ns.Version()
    local get = C_AddOns and C_AddOns.GetAddOnMetadata
    local ok, v = pcall(get, "RonisItemPedia", "Version")
    if not ok or type(v) ~= "string" or v == "" then return nil end
    if v:find("@", 1, true) then return "dev" end
    return v:find("^%d") and ("v" .. v) or v
end
ns.TAG = "|cffff8c1aRoni's ItemPedia|r"

---------------------------------------------------------------------------
-- API shims (the Forever client is Classic-based; prefer globals, fall back
-- to the modern C_ namespaces when a global is missing)
---------------------------------------------------------------------------
ns.GetItemInfo  = GetItemInfo  or (C_Item and C_Item.GetItemInfo)
ns.GetItemIcon  = GetItemIcon  or (C_Item and C_Item.GetItemIconByID)
ns.GetItemCount = GetItemCount or (C_Item and C_Item.GetItemCount)

local CC = C_Container
ns.GetContainerNumSlots = (CC and CC.GetContainerNumSlots) or GetContainerNumSlots
ns.GetContainerItemLink = (CC and CC.GetContainerItemLink) or GetContainerItemLink

function ns.SpellInfo(spellID)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info then return info.name, info.iconID end
    end
    if GetSpellInfo then
        local name, _, icon = GetSpellInfo(spellID)
        return name, icon
    end
end

function ns.Print(...)
    print(ns.TAG .. ":", ...)
end

-- Item ID from a number, "item:123", a full hyperlink or a numeric string.
function ns.ItemID(ref)
    if type(ref) == "number" then return ref end
    if type(ref) ~= "string" then return nil end
    return tonumber(ref:match("item:(%d+)")) or tonumber(ref)
end

-- Turn anything item-ish into a string usable by GetItemInfo/SetHyperlink.
-- Full links are kept as-is so random suffixes ("of the Bear") survive.
function ns.Normalize(ref)
    if type(ref) == "number" then return "item:" .. ref end
    if type(ref) ~= "string" then return nil end
    if ref:find("|Hitem:") or ref:find("^item:") or ref:find("^spell:%d+$") or ref:find("^quest:%d+$")
        or ref:find("^npc:%d+$") or ref:find("^faction:%d+$") or ref:find("^boosts:%a*$") or ref == "quests:" then return ref end
    local n = tonumber(ref)
    if n then return "item:" .. n end
    local _, link = ns.GetItemInfo(ref) -- by name; only works for cached items
    return link
end

-- What the window shows: an item ID, "s<spellID>" for a profession spell
-- page ("spell:123", enchanting formulas), "boosts" for the Boosts plan or
-- "boosts-<view>" for one kind of boost ("boosts:weapon").
function ns.LinkKey(link)
    if link == "boosts:" then return "boosts" end
    local view = type(link) == "string" and link:match("^boosts:(%a+)$")
    if view then return "boosts-" .. view end
    if link == "quests:" then return "quests" end
    local spell = type(link) == "string" and link:match("^spell:(%d+)")
    if spell then return "s" .. spell end
    local quest = type(link) == "string" and link:match("^quest:(%d+)")
    if quest then return "q" .. quest end
    local npc = type(link) == "string" and link:match("^npc:(%d+)")
    if npc then return "n" .. npc end
    local faction = type(link) == "string" and link:match("^faction:(%d+)")
    if faction then return "f" .. faction end
    return ns.ItemID(link)
end

-- What a vendor asks for an item, in copper, and how many one purchase
-- gives (from the client's item data, before reputation discounts).
local buyPrices, buyCounts
function ns.BuyPrice(id)
    if not buyPrices then
        buyPrices = {}
        local flat, counts = {}, {}
        if ns.LoadBuyPrices then flat, counts = ns.LoadBuyPrices() end
        for i = 1, #flat, 2 do buyPrices[flat[i]] = flat[i + 1] end
        buyCounts = counts or {}
    end
    local price = buyPrices[id]
    if price then return price, buyCounts[id] or 1 end
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local DEFAULTS = {
    history = {},   -- recently viewed links, newest first
    tab = "Bags",
    pos = nil,
    browse = {},    -- item browser filters (Browse.lua)
    boosts = {},    -- Boosts tab slot filter (Boosts.lua)
    questCounts = {}, -- [questID] = { [itemName] = how many to bring }, seen in the quest log
}

local function InitDB()
    RonisItemPediaDB = RonisItemPediaDB or {}
    for k, v in pairs(DEFAULTS) do
        if RonisItemPediaDB[k] == nil then
            RonisItemPediaDB[k] = type(v) == "table" and {} or v
        end
    end
    RonisItemPediaDB.recipes = nil -- 0.1.0 learned recipes; replaced by Data/Recipes.lua
    ns.db = RonisItemPediaDB
end

function ns.AddHistory(link)
    local id = ns.ItemID(link)
    local h = ns.db.history
    for i = #h, 1, -1 do
        if ns.ItemID(h[i]) == id then table.remove(h, i) end
    end
    table.insert(h, 1, link)
    while #h > 60 do h[#h] = nil end
end

---------------------------------------------------------------------------
-- Recipe index over Data/Recipes.lua
-- ns.RECIPES[i] = { spellID, profIndex, productID (0 = enchant), min, max, { reagentID, count, ... },
--                  learnSkill (0 = unknown), yellowSkill, greySkill, autoLearned, { recipeItemID, ... } }
---------------------------------------------------------------------------
ns.madeBy, ns.usedIn, ns.bySpell = {}, {}, {}
ns.reagentFor = {}

local function BuildIndex()
    local madeBy, usedIn, bySpell = {}, {}, {}
    for i, r in ipairs(ns.RECIPES or {}) do
        bySpell[r[1]] = i
        if r[3] > 0 then
            madeBy[r[3]] = madeBy[r[3]] or {}
            table.insert(madeBy[r[3]], i)
        end
        local reg = r[6]
        for k = 1, #reg, 2 do
            local id = reg[k]
            local t = usedIn[id]
            if not t then t = {}; usedIn[id] = t end
            if t[#t] ~= i then t[#t + 1] = i end
        end
    end
    ns.madeBy, ns.usedIn, ns.bySpell = madeBy, usedIn, bySpell

    -- Class spells that use an item as a reagent (Data/ClassSpells.lua)
    local reagentFor = {}
    for _, s in ipairs(ns.CLASS_SPELLS or {}) do
        local reg = s[3]
        for k = 1, #reg, 2 do
            local t = reagentFor[reg[k]]
            if not t then t = {}; reagentFor[reg[k]] = t end
            t[#t + 1] = { spell = s[1], classes = s[2], count = reg[k + 1] }
        end
    end
    ns.reagentFor = reagentFor
end

---------------------------------------------------------------------------
-- Every item's name, quality and binding (Data/ItemNames.lua), so search can
-- find items the game client has not cached yet.
---------------------------------------------------------------------------
local itemPos   -- [itemID] = index of its name in ns.ITEM_DATA
local lowered   -- [index] = lowercased name, built on the first search
local lastQuery, lastLimit, lastOut, lastTotal -- the list refreshes often while item info arrives

local function ItemPos(id)
    if not itemPos then
        itemPos = {}
        local d = ns.ITEM_DATA or {}
        for i = 1, #d, 4 do itemPos[d[i]] = i + 1 end
    end
    return itemPos[id]
end

-- name, quality, bonding (0 none, 1 on pickup, 2 on equip, 3 on use, 4 quest)
function ns.ItemMeta(id)
    local p = id and ItemPos(id)
    if not p then return nil end
    local d = ns.ITEM_DATA
    return d[p], d[p + 1], d[p + 2]
end

-- Can this item be traded, mailed or sold on the auction house?
function ns.IsTradable(id)
    local _, _, bond = ns.ItemMeta(id)
    if bond == nil then bond = select(14, ns.GetItemInfo(id)) end
    -- unknown items (not in this client's data) cannot be bought either
    return bond ~= nil and bond ~= 1 and bond ~= 4
end

-- Item IDs whose name contains `query`: names starting with it first, then
-- by quality and name. At most `limit` results.
function ns.SearchItems(query, limit)
    local d = ns.ITEM_DATA
    query = query and query:lower()
    if not d or not query or #query < 2 then return {} end
    if lastQuery == query and lastLimit == limit then return lastOut, lastTotal end
    if not lowered then
        lowered = {}
        for i = 2, #d, 4 do lowered[i] = d[i]:lower() end
    end
    local hits = {}
    for i = 2, #d, 4 do
        local at = lowered[i]:find(query, 1, true)
        if at then hits[#hits + 1] = { id = d[i - 1], name = d[i], q = d[i + 1], start = at == 1 } end
    end
    table.sort(hits, function(a, b)
        if a.start ~= b.start then return a.start end
        if a.q ~= b.q then return a.q > b.q end
        return a.name < b.name
    end)
    local out = {}
    for k = 1, math.min(#hits, limit or 200) do out[k] = hits[k].id end
    lastQuery, lastLimit, lastOut, lastTotal = query, limit, out, #hits
    return out, #hits
end

-- Friendly view of one recipe row.
function ns.Recipe(index)
    local r = ns.RECIPES[index]
    if not r then return nil end
    local reagents = {}
    for k = 1, #r[6], 2 do reagents[#reagents + 1] = { r[6][k], r[6][k + 1] } end
    return {
        spell = r[1],
        prof = ns.RECIPE_PROFS[r[2]] or "?",
        profIndex = r[2],
        product = r[3] > 0 and r[3] or nil,
        min = r[4], max = r[5],
        reagents = reagents,
        learn = (r[7] or 0) > 0 and r[7] or nil,
        yellow = (r[8] or 0) > 0 and r[8] or nil,
        grey = (r[9] or 0) > 0 and r[9] or nil,
        auto = r[10] == 1,
        recipeItems = r[11] or {},
    }
end

---------------------------------------------------------------------------
-- Alt + Left-Click detection
---------------------------------------------------------------------------
local lastID, lastTime = nil, 0
function ns.TryOpen(link)
    local id = ns.ItemID(link)
    if not id then return end
    local now = GetTime()
    if id == lastID and now - lastTime < 0.4 then return end -- several hooks can fire for one click
    lastID, lastTime = id, now
    ns.Open(link)
end

function ns.TryOpenQuest(questID)
    if type(questID) ~= "number" or questID <= 0 then return end
    local now = GetTime()
    if lastID == "q" .. questID and now - lastTime < 0.4 then return end
    lastID, lastTime = "q" .. questID, now
    ns.Open("quest:" .. questID)
end

-- The quest of a frame under the mouse: quest log rows (questID or
-- questLogIndex) and Questie's tracker lines (.Quest.Id), checking a few
-- parents since the click often lands on a child (text, icon).
local function QuestOfFrame(f)
    for _ = 1, 4 do
        if type(f) ~= "table" then return nil end
        if type(f.questID) == "number" and f.questID > 0 then return f.questID end
        if type(f.Quest) == "table" and type(f.Quest.Id) == "number" then return f.Quest.Id end
        if type(f.questLogIndex) == "number" and C_QuestLog and C_QuestLog.GetInfo then
            local info = C_QuestLog.GetInfo(f.questLogIndex)
            if info and type(info.questID) == "number" and info.questID > 0 then return info.questID end
        end
        f = f.GetParent and f:GetParent()
    end
end

function ns.TryOpenNpc(npcID)
    if type(npcID) ~= "number" or npcID <= 0 then return end
    local now = GetTime()
    if lastID == "n" .. npcID and now - lastTime < 0.4 then return end
    lastID, lastTime = "n" .. npcID, now
    ns.Open("npc:" .. npcID)
end

-- The unit of a frame under the mouse: unit frames (target, party, nameplates)
-- carry it as .unit or a "unit" attribute; the 3D world means "mouseover".
local function UnitOfFrame(f)
    for _ = 1, 3 do
        if type(f) ~= "table" then return nil end
        if f == WorldFrame then return "mouseover" end
        if type(f.unit) == "string" then return f.unit end
        if f.GetAttribute then
            local ok, u = pcall(f.GetAttribute, f, "unit")
            if ok and type(u) == "string" then return u end
        end
        f = f.GetParent and f:GetParent()
    end
end

function ns.NpcUnderMouse()
    local foci = GetMouseFoci and GetMouseFoci()
    for _, f in ipairs(type(foci) == "table" and foci or {}) do
        local unit = UnitOfFrame(f)
        if unit then
            local npc, hidden = ns.NpcIDOfUnit(unit)
            if npc or hidden then return npc, hidden end
        end
    end
end

local hiddenSaid -- when we last said a creature is hidden

-- A row of the Reputation window: newer clients keep the faction in the
-- row's data, older ones only the faction's index in the list.
local function FactionOfFrame(f)
    for _ = 1, 4 do
        if type(f) ~= "table" then return nil end
        local d = rawget(f, "elementData") or (f.GetElementData and select(2, pcall(f.GetElementData, f)))
        if type(d) == "table" and type(d.factionID) == "number" and d.factionID > 0 then return d.factionID end
        if type(rawget(f, "factionID")) == "number" and f.factionID > 0 then return f.factionID end
        local idx = rawget(f, "factionIndex")
        local okN, name = pcall(function() return f.GetName and f:GetName() end)
        if not idx and okN and type(name) == "string" and name:find("^ReputationBar%d+$") then
            idx = rawget(f, "index") or (f.GetID and f:GetID())
        end
        if type(idx) == "number" and C_Reputation and C_Reputation.GetFactionDataByIndex then
            local ok, data = pcall(C_Reputation.GetFactionDataByIndex, idx)
            if ok and type(data) == "table" and type(data.factionID) == "number" and data.factionID > 0 then
                return data.factionID
            end
        elseif type(idx) == "number" and GetFactionInfo then
            local id = select(14, GetFactionInfo(idx))
            if type(id) == "number" and id > 0 then return id end
        end
        f = f.GetParent and f:GetParent()
    end
end

function ns.FactionUnderMouse()
    local foci = GetMouseFoci and GetMouseFoci()
    for _, f in ipairs(type(foci) == "table" and foci or {}) do
        local id = FactionOfFrame(f)
        if id then return id end
    end
end

function ns.QuestUnderMouse()
    local foci = GetMouseFoci and GetMouseFoci()
    for _, f in ipairs(type(foci) == "table" and foci or {}) do
        local q = QuestOfFrame(f)
        if q then return q end
    end
end

local function InstallHooks()
    -- Bags, bank, character sheet, loot, merchant... (Blizzard modified-click path)
    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function(link)
            if not IsAltKeyDown() or type(link) ~= "string" or not link:find("item:") then return end
            local button = GetMouseButtonClicked and GetMouseButtonClicked()
            if button and button ~= "LeftButton" then return end
            ns.TryOpen(link)
        end)
    end

    -- Item and quest links in chat. Questie rewrites quest links as
    -- "questie:<id>:<sender>", so both kinds are read. The click is caught
    -- in two places (SetItemRef and the chat frames' own click script)
    -- because newer clients may not route every chat click through the
    -- global SetItemRef; the second catch of the same click is ignored.
    local lastLink, lastAt
    local function OnChatLink(link, text, button)
        if not IsAltKeyDown() or button ~= "LeftButton" or type(link) ~= "string" then return end
        local quest = tonumber(link:match("^quest:(%d+)") or link:match("^questie:(%d+)"))
        local item = link:find("^item:")
        if not quest and not item then return end
        if lastLink == link and lastAt and GetTime() - lastAt < 0.3 then return end
        lastLink, lastAt = link, GetTime()
        if ItemRefTooltip then ItemRefTooltip:Hide() end
        if quest then
            ns.TryOpenQuest(quest)
        else
            ns.TryOpen((type(text) == "string" and text:find("|Hitem:")) and text or link)
        end
    end
    if SetItemRef then hooksecurefunc("SetItemRef", OnChatLink) end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf and cf.HookScript then
            cf:HookScript("OnHyperlinkClick", function(_, link, text, button)
                OnChatLink(link, text, button)
            end)
        end
    end
end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        InitDB()
        BuildIndex()
        RonisHub:Register("itempedia", { db = ns.db, build = ns.BuildHubPage })
    elseif event == "PLAYER_LOGIN" then
        InstallHooks()
        C_Timer.After(5, function() pcall(ns.StartQuestScan) end) -- let login settle first
        if ns.Alts then ns.Alts:RecordSoon() end
    elseif event == "GLOBAL_MOUSE_DOWN" then
        -- Anything that shows an item tooltip (also covers bag addons like Bagnon,
        -- quest rewards, auction house rows...). Action buttons are skipped because
        -- Alt-click there is self-cast.
        if arg1 ~= "LeftButton" or not IsAltKeyDown() then return end
        if GameTooltip:IsVisible() then
            local owner = GameTooltip:GetOwner()
            if owner and owner.action ~= nil then return end
            local _, link = GameTooltip:GetItem()
            if link then
                ns.TryOpen(link)
                return
            end
        end
        -- a faction in the Reputation window: the items its standing unlocks
        local faction = ns.FactionUnderMouse()
        if faction then
            ns.Open("faction:" .. faction)
            return
        end
        -- no item: a quest log row or a line of Questie's tracker
        local quest = ns.QuestUnderMouse()
        if quest then
            ns.TryOpenQuest(quest)
            return
        end
        -- a creature in the world or on a unit frame (target, party,
        -- nameplates): its page with what it drops and sells
        local npc, hidden = ns.NpcUnderMouse()
        if npc then
            ns.TryOpenNpc(npc)
        elseif hidden and (not hiddenSaid or GetTime() - hiddenSaid > 5) then
            hiddenSaid = GetTime()
            ns.Print("the game hides which creature that is right now (often in combat). Try again out of combat.")
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if ns.UI and ns.UI.OnItemInfo then ns.UI:OnItemInfo(arg1) end
    elseif event == "BAG_UPDATE_DELAYED" then
        if ns.UI and ns.UI.OnDataChanged then ns.UI:OnDataChanged(false) end
    elseif event == "QUEST_LOG_UPDATE" then
        if ns.UI and ns.UI.OnQuestLog then ns.UI:OnQuestLog() end
        if ns.Alts then ns.Alts:RecordSoon() end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        -- distances to vendors/mobs changed a lot
        if ns.UI and ns.UI.OnDataChanged then ns.UI:OnDataChanged(true) end
    end
end)

for _, e in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "GLOBAL_MOUSE_DOWN", "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_DELAYED",
    "ZONE_CHANGED_NEW_AREA", "QUEST_LOG_UPDATE",
}) do
    pcall(f.RegisterEvent, f, e) -- tolerate events this client does not know
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_RONISITEMPEDIA1 = "/pedia"
SLASH_RONISITEMPEDIA2 = "/ronipedia"
SlashCmdList.RONISITEMPEDIA = function(msg)
    msg = strtrim(msg or "")
    if msg == "" then
        ns.Toggle()
    elseif msg == "browse" then
        ns.db.tab = "Browse"
        ns.UI:Create()
        ns.UI.frame:Show()
        ns.UI:Render()
    elseif msg == "boosts" then
        ns.db.tab = "Boosts"
        ns.Open("boosts:")
    elseif msg == "quests" or msg:match("^quests? ") then
        -- /pedia quest 1234 opens a quest, /pedia quest <name> searches
        local arg = strtrim(msg:match("^quests?%s+(.*)$") or "")
        if tonumber(arg) then
            ns.Open("quest:" .. tonumber(arg))
        else
            ns.db.tab = "Quests"
            ns.UI:Create()
            ns.UI.search:SetText(arg)
            ns.Open("quests:")
        end
    elseif msg == "reset" then
        ns.db.pos = nil
        if ns.UI.frame then
            ns.UI.frame:ClearAllPoints()
            ns.UI.frame:SetPoint("CENTER")
        end
        ns.Print("window position reset.")
    else
        local link = ns.Normalize(msg)
        if link then ns.Open(link) else ns.Print("no cached item matches '" .. msg .. "'.") end
    end
end

---------------------------------------------------------------------------
-- Tab in the shared Roni's addons window (RonisHub.lua, minimap button)
---------------------------------------------------------------------------
local function BuildHubPage(page)
    local H = RonisHub
    local w = page:GetWidth()
    local y = 4
    local intro = H:Label(page, "Alt + Left-Click any item to open it, or a creature for its loot. /pedia <name> looks an item up, "
        .. "/pedia browse opens the item browser, /pedia boosts what to use at your level, "
        .. "/pedia quest <name> finds quests.", "GameFontHighlight", w)
    intro:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -y)
    y = y + math.max(36, (intro.GetStringHeight and intro:GetStringHeight() or 0) + 10)
    local open = H:Button(page, "Open ItemPedia", 130, function() ns.Toggle() end)
    open:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -y)
    local browse = H:Button(page, "Browse items", 110, function() SlashCmdList.RONISITEMPEDIA("browse") end)
    browse:SetPoint("LEFT", open, "RIGHT", 6, 0)
    local reset = H:Button(page, "Reset window position", 160, function()
        SlashCmdList.RONISITEMPEDIA("reset")
    end)
    reset:SetPoint("LEFT", browse, "RIGHT", 6, 0)
    y = y + 34
    local more = H:Label(page, "Every icon in the window is clickable. Your mouse's side buttons go back and forward.",
        "GameFontDisableSmall", w)
    more:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -y)
    return y + 30
end
ns.BuildHubPage = BuildHubPage
