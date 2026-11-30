-- Roni's ItemPedia - our own auction house price scan of the boost items.
--
-- An addon can only read the auction house while its window is open, so a
-- "Scan boost prices" button sits on the auction house frame. It searches
-- each boost item (Boosts.lua: food, stones and oils, elixirs, scrolls,
-- flasks, potions) one by one and saves a low price for it with the time:
-- the price at which the cheapest tenth of the listed quantity is bought,
-- so one odd cheap item doesn't set the price. Saved in
-- RonisItemPediaDB.ahScan = { prices = { [itemID] = copper },
-- at = { [itemID] = time() }, time = last scan }. Browse.lua's prices use
-- this before Auctionator and TSM.
--
-- Forever reports the modern C_AuctionHouse API; the classic
-- QueryAuctionItems path is kept as a fallback for clients that have it.
local _, ns = ...

local Scan = {}
ns.AhScan = Scan

local TIMEOUT = 4 -- seconds to wait for one item's results
local SEARCH_EVENTS = { "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_ITEM_LIST_UPDATE" }

local function DB()
    local db = ns.db
    db.ahScan = type(db.ahScan) == "table" and db.ahScan or {}
    local s = db.ahScan
    s.prices = type(s.prices) == "table" and s.prices or {}
    s.at = type(s.at) == "table" and s.at or {}
    return s
end

function Scan:HasData()
    return ns.db ~= nil and next(DB().prices) ~= nil
end

-- copper and the time it was read, or nil
function Scan:Price(id)
    if not ns.db then return nil end
    local s = DB()
    local p = s.prices[id]
    if type(p) == "number" and p > 0 then return p, s.at[id] end
end

-- "12 min", "3 h", "2 days": how old a scan time is
function Scan:Age(at)
    if type(at) ~= "number" then return nil end
    local sec = math.max(0, time() - at)
    if sec < 3600 then return math.max(1, math.floor(sec / 60)) .. " min" end
    if sec < 2 * 86400 then return math.floor(sec / 3600) .. " h" end
    return math.floor(sec / 86400) .. " days"
end

-- The price that buys the cheapest tenth: rows are { unitPrice, quantity },
-- cheapest first.
local function LowTenth(rows)
    local total = 0
    for _, r in ipairs(rows) do total = total + r[2] end
    if total == 0 then return nil end
    local want, got = math.max(1, math.ceil(total * 0.1)), 0
    for _, r in ipairs(rows) do
        got = got + r[2]
        if got >= want then return r[1] end
    end
    return rows[#rows][1]
end
Scan.LowTenth = LowTenth

---------------------------------------------------------------------------
-- Reading one item's search results
---------------------------------------------------------------------------
local CAH = C_AuctionHouse

local function ModernRows(id, itemKey)
    local rows = {}
    if CAH.GetNumCommoditySearchResults then
        local n = CAH.GetNumCommoditySearchResults(id) or 0
        for i = 1, n do
            local r = CAH.GetCommoditySearchResultInfo(id, i)
            if r and r.unitPrice and r.unitPrice > 0 then rows[#rows + 1] = { r.unitPrice, r.quantity or 1 } end
        end
    end
    if #rows == 0 and itemKey and CAH.GetNumItemSearchResults then
        local n = CAH.GetNumItemSearchResults(itemKey) or 0
        for i = 1, n do
            local r = CAH.GetItemSearchResultInfo(itemKey, i)
            local q = r and (r.quantity or 1) or 0
            if r and r.buyoutAmount and r.buyoutAmount > 0 and q > 0 then
                rows[#rows + 1] = { math.floor(r.buyoutAmount / q), q }
            end
        end
    end
    table.sort(rows, function(a, b) return a[1] < b[1] end)
    return rows
end

local function LegacyRows(id)
    local rows = {}
    local n = GetNumAuctionItems("list") or 0
    for i = 1, n do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
        if itemID == id and buyout and buyout > 0 and count and count > 0 then
            rows[#rows + 1] = { math.floor(buyout / count), count }
        end
    end
    table.sort(rows, function(a, b) return a[1] < b[1] end)
    return rows
end

local function Modern() return CAH and CAH.SendSearchQuery and CAH.MakeItemKey end
local function Legacy() return QueryAuctionItems and GetAuctionItemInfo end

---------------------------------------------------------------------------
-- The scan: one item at a time
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local queue, pos, current, startedAt, found
local button

local function Status(text)
    if button then button:SetText(text) end
end

local function Finish(stopped)
    for _, e in ipairs(SEARCH_EVENTS) do pcall(frame.UnregisterEvent, frame, e) end
    local done = queue and (pos - 1) or 0
    queue, current = nil, nil
    if not stopped then DB().time = time() end
    Status("Scan boost prices")
    if ns.Browse and ns.Browse.PricesChanged then ns.Browse:PricesChanged() end
    if ns.UI and ns.UI.OnDataChanged then ns.UI:OnDataChanged(true) end
    ns.Print((stopped and "price scan stopped: " or "price scan done: ") .. (found or 0) .. " of "
        .. done .. " boost items on the auction house.")
end

local Next

local function Save(id, rows)
    local p = LowTenth(rows)
    local s = DB()
    if p then
        s.prices[id], s.at[id] = p, time()
        found = found + 1
    else
        -- none listed: forget an old price rather than show a stale one
        s.prices[id], s.at[id] = nil, nil
    end
end

local function Send()
    local id = queue[pos]
    current, startedAt = id, GetTime()
    if Modern() then
        if CAH.IsThrottledMessageSystemReady and not CAH.IsThrottledMessageSystemReady() then
            current = nil -- wait for AUCTION_HOUSE_THROTTLED_SYSTEM_READY
            return
        end
        local key = CAH.MakeItemKey(id)
        local ok = pcall(CAH.SendSearchQuery, key, {}, false)
        if not ok then current = nil end
    elseif Legacy() then
        if CanSendAuctionQuery and not CanSendAuctionQuery() then
            current = nil
            return
        end
        local name = ns.ItemMeta(id) or (ns.GetItemInfo and ns.GetItemInfo(id))
        if not name then
            pos = pos + 1
            return Next()
        end
        QueryAuctionItems(name, nil, nil, 0, nil, nil, false, true)
    end
end

function Next()
    if not queue then return end
    if pos > #queue then return Finish(false) end
    Status(("Scanning %d/%d (click to stop)"):format(pos, #queue))
    Send()
end

frame:SetScript("OnUpdate", function()
    if not queue then return end
    if not current then
        -- throttled: try again
        if GetTime() - (startedAt or 0) > 0.3 then Send() end
    elseif GetTime() - startedAt > TIMEOUT then
        pos = pos + 1 -- no answer: skip it, keep the old price
        Next()
    end
end)

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "AUCTION_HOUSE_SHOW" then
        Scan:ShowButton()
        return
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if queue then Finish(true) end
        return
    end
    if not (queue and current) then
        if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" and queue then Send() end
        return
    end
    local id = current
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and arg1 == id then
        Save(id, ModernRows(id, nil))
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" and type(arg1) == "table" and arg1.itemID == id then
        Save(id, ModernRows(id, arg1))
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        Save(id, LegacyRows(id))
    else
        return
    end
    pos = pos + 1
    Next()
end)
frame:RegisterEvent("AUCTION_HOUSE_SHOW")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")

function Scan:Scanning() return queue ~= nil end

-- items: item IDs; defaults to the boost items for your class and level
function Scan:Start(items)
    if queue then return Finish(true) end
    if not (Modern() or Legacy()) then
        ns.Print("this client has no auction house search an addon can use.")
        return
    end
    items = items or (ns.Boosts and ns.Boosts:ScanItems()) or {}
    if #items == 0 then
        ns.Print("no boost items to scan.")
        return
    end
    queue, pos, found = items, 1, 0
    for _, e in ipairs(SEARCH_EVENTS) do pcall(frame.RegisterEvent, frame, e) end
    Next()
end

-- The button on the auction house frame
function Scan:ShowButton()
    local ah = AuctionHouseFrame or AuctionFrame
    if not ah then return end
    if not button then
        button = CreateFrame("Button", "RonisItemPediaScanButton", ah, "UIPanelButtonTemplate")
        button:SetSize(220, 22)
        button:SetScript("OnClick", function() Scan:Start() end)
        button:SetScript("OnEnter", function(b)
            GameTooltip:SetOwner(b, "ANCHOR_TOP")
            GameTooltip:SetText("Roni's ItemPedia", 1, 0.82, 0)
            GameTooltip:AddLine("Looks up the price of every boost item for your class and level "
                .. "(food, stones and oils, elixirs, scrolls, flasks, potions) and the bigger bags "
                .. "for your class and professions, for the Boosts tab.", 1, 1, 1, true)
            local at = DB().time
            if at then GameTooltip:AddLine("Last scan: " .. Scan:Age(at) .. " ago.", 0.7, 0.7, 0.7) end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
    end
    button:ClearAllPoints()
    button:SetPoint("BOTTOMRIGHT", ah, "TOPRIGHT", -4, 2)
    button:Show()
    Status(queue and "Scanning..." or "Scan boost prices")
end
