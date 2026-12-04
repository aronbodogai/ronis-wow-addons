-- Specs for Roni's ItemPedia's item browser. Each test logs in a fresh
-- character against the mock (wowmock.lua) with the addon's real data files.
return function(T)
    local function Record(S, id, spell)
        local B = S.ns.Browse
        B:Load()
        for _, r in ipairs(B.records) do
            if r[1] == id and (r.spell or false) == (spell or false) then return r end
        end
    end

    local function Search(S, text)
        S.Type(S.ns.UI.search, text)
        S.Advance(1)
    end

    T.test("generated data: weapon damage, armor and stats match the game", function()
        local S = T.Login()
        local reaper = Record(S, 12784) -- Arcanite Reaper: 153-256, 3.80, 53.9 DPS, +13 Sta, +62 AP
        T.eq(reaper[2], 2, "weapon class")
        T.eq(reaper[8], 539, "DPS x10")
        T.eq(reaper[9], 3800, "speed")
        T.eq(reaper[10], 153, "min damage")
        T.eq(reaper[11], 256, "max damage")
        T.eq(table.concat(reaper[12], ","), "7,13,38,62", "stats")
        local helm = Record(S, 12640) -- Lionheart Helm: 565 armor, +18 Str
        T.eq(helm[8], 565, "armor")
        T.eq(helm[12][1], 4, "first stat is strength")
        T.eq(helm[12][2], 18, "strength")
        local tf = Record(S, 19019)
        T.ok(S.ns.Browse and tf[7] % 8 >= 4, "Thunderfury has a chance on hit")
        local formula = Record(S, 7418, true) -- Enchant Bracer - Inferior Stamina
        T.ok(formula, "enchanting formula record")
        T.eq(formula[8], 16, "bracer slot")
        T.eq(table.concat(formula[12], ","), "7,2", "+2 stamina")
    end)

    T.test("browse tab lists every item, a page at a time", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.ok(B.panel._shown, "filter panel is shown")
        T.eq(#T.List(S), 200, "first page")
        local more = S.ns.UI.moreButton
        T.ok(more._shown, "show more button")
        more:Click()
        T.eq(#T.List(S), 400, "second page")
        T.ok(T.Count(S):find("matches"), "match count shown")
        T.ok(S.itemRequests < 20, "list icons do not ask the server about every item (" .. S.itemRequests .. ")")
        -- other tabs hide the panel again
        S.ns.UI.tabs[1]._scripts.OnClick(S.ns.UI.tabs[1])
        T.ok(not B.panel._shown, "panel hidden on the Bags tab")
    end)

    T.test("/pedia browse opens the browser, also when the window is open", function()
        local S = T.Login()
        S.Slash("/pedia", "")
        T.eq(S.env.RonisItemPediaDB.tab, "Bags", "starts on Bags")
        S.Slash("/pedia", "browse")
        T.ok(S.ns.UI.frame._shown, "window open")
        T.eq(S.env.RonisItemPediaDB.tab, "Browse", "Browse tab")
        T.ok(S.ns.Browse.panel and S.ns.Browse.panel._shown, "filter panel")
        T.eq(#T.List(S), 200, "results listed")
    end)

    T.test("weapons: two-handed axes with at least 50 DPS", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Weapons")
        T.Pick(S, B.subDrop, "Two-Handed Axes")
        T.Set(S, "dps", "50")
        T.ok(T.Has(S, "item:12784"), "Arcanite Reaper listed")
        for _, link in ipairs(T.List(S)) do
            local r = Record(S, tonumber(link:match("%d+")))
            T.eq(r[3], 1, "two-handed axe")
            T.ok(r[8] >= 500, "DPS at least 50")
        end
        T.Set(S, "speed", "3.5", "max")
        T.ok(not T.Has(S, "item:12784"), "Arcanite Reaper (3.80) is slower than 3.5")
    end)

    T.test("weapons with a chance on hit", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Weapons")
        T.Check(S, "proc")
        Search(S, "thunderfury")
        T.ok(T.Has(S, "item:19019"), "Thunderfury listed")
        Search(S, "arcanite reaper")
        T.eq(#T.List(S), 0, "Arcanite Reaper has no proc")
    end)

    T.test("each category shows its own filters", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Weapons")
        T.ok(T.Shown(S, "dps") and T.Shown(S, "speed") and T.Shown(S, "proc"), "weapon filters")
        T.ok(not T.Shown(S, "armor") and not T.Shown(S, "heals"), "no armor or potion filters")
        T.ok(B.slotDrop._shown, "slot dropdown")
        T.Pick(S, B.catDrop, "Armor")
        T.ok(T.Shown(S, "armor") and not T.Shown(S, "dps"), "armor filters")
        T.Pick(S, B.catDrop, "Consumables")
        T.ok(T.Shown(S, "heals") and T.Shown(S, "mana") and T.Shown(S, "buff"), "consumable filters")
        T.ok(not B.slotDrop._shown, "no slot for consumables")
        T.Pick(S, B.catDrop, "Recipes")
        T.ok(T.Shown(S, "skill"), "skill range for recipes")
        T.Pick(S, B.catDrop, "Bags")
        T.ok(T.Shown(S, "slots"), "bag slots")
        T.ok(T.Shown(S, "usable") and T.Shown(S, "myLevel"), "character filters everywhere")
    end)

    T.test("armor: plate helms with at least 18 strength", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Armor")
        T.Pick(S, B.subDrop, "Plate")
        T.Pick(S, B.slotDrop, "Head")
        B.addStat:Click()
        S.Advance(1)
        T.Pick(S, B.statRows[1].drop, "Strength")
        S.Type(B.statRows[1].box, "18")
        S.Advance(1)
        T.ok(T.Has(S, "item:12640"), "Lionheart Helm listed")
        for _, link in ipairs(T.List(S)) do
            local r = Record(S, tonumber(link:match("%d+")))
            T.eq(r[4], 1, "head slot")
        end
        B.statRows[1].del:Click()
        S.Advance(1)
        T.eq(#S.env.RonisItemPediaDB.browse.stats, 0, "stat filter removed")
    end)

    T.test("consumables that restore mana", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Consumables")
        T.Check(S, "mana")
        Search(S, "major mana potion")
        T.ok(T.Has(S, "item:13444"), "Major Mana Potion listed")
        Search(S, "major healing potion")
        T.eq(#T.List(S), 0, "healing potions restore no mana")
    end)

    T.test("enchants by slot and stat, formulas open their own page", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Enchants")
        T.Pick(S, B.slotDrop, "Wrist")
        B.addStat:Click()
        S.Advance(1)
        T.ok(T.Has(S, "spell:7418"), "Enchant Bracer - Inferior Stamina listed")
        T.Pick(S, B.slotDrop, "Head")
        T.Pick(S, B.statRows[1].drop, "Mana")
        T.ok(T.Has(S, "item:11622"), "Lesser Arcanum of Rumination (+150 mana) listed")

        S.ns.Open("spell:7418")
        T.eq(S.ns.UI.hdrName._text, "Spell 7418", "spell page header")
        local titles = {}
        for _, s in ipairs(S.ns.UI.sections) do
            if s._shown then titles[#titles + 1] = s.title._text end
        end
        T.ok(table.concat(titles, ","):find("Recipe"), "recipe section (" .. table.concat(titles, ",") .. ")")
        for _, line in ipairs(S.printLog) do
            T.ok(not line:find("could not draw"), "no drawing errors: " .. line)
        end
        T.eq(S.env.RonisItemPediaDB.history[1] and S.env.RonisItemPediaDB.history[1]:find("spell") or nil, nil,
            "spells stay out of Recent")
        S.ns.UI:Back()
    end)

    T.test("usable by me: a mage sees no plate, a warrior does", function()
        local S = T.Login({ class = "MAGE" })
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Armor")
        T.Pick(S, B.subDrop, "Plate")
        T.Check(S, "usable")
        T.eq(#T.List(S), 0, "no plate for mages")
        T.ok(S.ns.UI.listEmpty._shown, "empty text")
        local W = T.Login({ class = "WARRIOR" }, T.Logout(S))
        T.Browse(W)
        T.ok(#T.List(W) > 0, "warriors wear plate")
    end)

    T.test("my level or lower, required level range", function()
        local S = T.Login({ level = 12 })
        T.Browse(S)
        T.Check(S, "myLevel")
        T.Set(S, "req", "5")
        local list = T.List(S)
        T.ok(#list > 0, "some items")
        for _, link in ipairs(list) do
            local r = Record(S, tonumber(link:match("%d+")))
            local req = r[6] or 0
            T.ok(req >= 5 and req <= 12, "required level 5-12, got " .. req)
        end
    end)

    T.test("trade goods used by a profession, bags by size", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Trade Goods")
        T.Pick(S, T.Field(S, "prof").widgets[1], "Tailoring")
        Search(S, "linen cloth")
        T.ok(T.Has(S, "item:2589"), "Linen Cloth is used by tailoring")
        Search(S, "")
        T.Pick(S, B.catDrop, "Bags")
        T.Set(S, "slots", "16")
        T.ok(#T.List(S) > 0, "16 slot bags")
        for _, link in ipairs(T.List(S)) do
            T.ok(Record(S, tonumber(link:match("%d+")))[8] >= 16, "at least 16 slots")
        end
    end)

    T.test("profession requirements count for usable by me", function()
        local S = T.Login({ profs = { { line = 2942, name = "First Aid", rank = 100 } } })
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Consumables")
        T.Pick(S, B.subDrop, "Bandages")
        T.Check(S, "usable")
        Search(S, "heavy runecloth bandage") -- needs First Aid 175
        T.eq(#T.List(S), 0, "rank 100 is not enough")
        Search(S, "linen bandage")
        T.ok(#T.List(S) > 0, "low bandages are fine")
    end)

    T.test("filters are saved, reset keeps the category", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Weapons")
        T.Set(S, "dps", "40")
        T.Check(S, "proc")
        local S2 = T.Login({}, T.Logout(S))
        local B2 = T.Browse(S2)
        local st = S2.env.RonisItemPediaDB.browse
        T.eq(st.cat, "weapon", "category kept")
        T.eq(st.dps, "40", "DPS kept")
        T.eq(T.Field(S2, "dps").widgets[1]._text, "40", "box shows it")
        T.ok(T.Field(S2, "proc").widgets[1]._checked, "check shows it")
        local reset
        for _, f in ipairs(S2.frames) do
            if f._type == "Button" and f._text == "Reset" and f._parent == B2.panel then reset = f end
        end
        reset:Click()
        S2.Advance(1)
        st = S2.env.RonisItemPediaDB.browse
        T.eq(st.cat, "weapon", "category after reset")
        T.eq(st.dps, nil, "DPS cleared")
        T.eq(st.proc, nil, "proc cleared")
    end)

    T.test("sorting: name and reverse", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Weapons")
        T.Pick(S, B.sortDrop, "Name")
        local first = B.results[1]
        local second = B.results[2]
        T.ok(B:Name(first) <= B:Name(second), "A to Z")
        B.dir:Click()
        S.Advance(1)
        T.ok(B:Name(B.results[1]) >= B:Name(B.results[2]), "Z to A")
        T.Pick(S, B.sortDrop, "DPS")
        B.dir:Click()
        S.Advance(1)
        T.ok((B.results[1][8] or 0) >= (B.results[2][8] or 0), "highest DPS first")
    end)

    ---------------------------------------------------------------------------
    -- Auction prices from other addons
    ---------------------------------------------------------------------------
    local LINEN, SILK, RUNECLOTH, REAPER = 2589, 4306, 14047, 12784

    -- Auctionator's API (Auctionator.API.v1) answering from `prices`
    local function FakeAuctionator(prices)
        local callbacks = {}
        local api = {
            GetAuctionPriceByItemID = function(caller, id)
                assert(caller == "RonisItemPedia", "Auctionator needs the caller's addon name")
                assert(type(id) == "number", "item ID is a number")
                return prices[id]
            end,
            RegisterForDBUpdate = function(caller, fn) callbacks[#callbacks + 1] = fn end,
        }
        return { API = { v1 = api } }, function()
            for _, fn in ipairs(callbacks) do fn() end
        end
    end

    local function SortOptions(S, B)
        B.sortDrop._scripts.OnClick(B.sortDrop)
        local out = {}
        for _, row in ipairs(S.env.RonisItemPediaPopup.rows) do
            if row._shown then out[#out + 1] = row.text._text end
        end
        S.env.RonisItemPediaPopup:Hide()
        return table.concat(out, ",")
    end

    T.test("auction price: not offered without Auctionator or TSM", function()
        local S = T.Login(nil, { RonisItemPediaDB = { browse = { priceMin = "1", sort = "price" } } })
        local B = T.Browse(S)
        T.ok(not T.Shown(S, "price"), "no price boxes")
        T.ok(not T.Shown(S, "priced"), "no 'has a price' check")
        T.ok(not SortOptions(S, B):find("AH price"), "no price sort")
        T.eq(#T.List(S), 200, "saved price filter is ignored")
        T.eq(B.sortDrop.text._text, "Item level", "sort falls back to item level")
    end)

    T.test("auction price: range, 'has a price' and sort with Auctionator", function()
        local A = FakeAuctionator({ [LINEN] = 1500, [SILK] = 12000, [RUNECLOTH] = 25000, [REAPER] = 5000000 })
        local S = T.Login({ globals = { Auctionator = A } })
        local B = T.Browse(S)
        T.ok(T.Shown(S, "price") and T.Shown(S, "priced"), "price fields shown")
        T.ok(SortOptions(S, B):find("AH price"), "price sort offered")

        T.eq(B.Copper("2.5"), 25000, "gold with decimals")
        T.eq(B.Copper("1g50s"), 15000, "gold and silver")
        T.eq(B.Copper("75s"), 7500, "silver")
        T.eq(B.Copper("1g 5c"), 10005, "spaces")
        T.eq(B.Copper("abc"), nil, "not a price")
        T.eq(B.Copper("5x"), nil, "unknown unit")

        T.Set(S, "price", "1")
        T.eq(T.Count(S), "3 matches", "1 gold or more")
        T.ok(not T.Has(S, "item:" .. LINEN), "Linen Cloth (15s) is cheaper")
        T.Set(S, "price", "2g50s", "max")
        T.eq(T.Count(S), "2 matches", "1 to 2.5 gold, both ends included")
        T.ok(T.Has(S, "item:" .. SILK) and T.Has(S, "item:" .. RUNECLOTH), "Silk and Runecloth")

        T.Set(S, "price", "")
        T.Set(S, "price", "", "max")
        T.Check(S, "priced")
        T.eq(T.Count(S), "4 matches", "every item with a price")
        T.Pick(S, B.sortDrop, "AH price")
        T.eq(table.concat(T.List(S), ","), "item:12784,item:14047,item:4306,item:2589", "dearest first")
        B.dir:Click()
        S.Advance(1)
        T.eq(table.concat(T.List(S), ","), "item:2589,item:4306,item:14047,item:12784", "cheapest first")
        T.Check(S, "priced") -- off: items without a price follow, in either direction
        local list = T.List(S)
        T.eq(table.concat({ list[1], list[2], list[3], list[4] }, ","), "item:2589,item:4306,item:14047,item:12784",
            "priced items before unpriced ones")
    end)

    T.test("auction price: TSM fills gaps, new scans refresh the list", function()
        local aPrices = { [LINEN] = 1500 }
        local tsmPrices = { [LINEN] = 9999, [SILK] = 12000 }
        local A, scanned = FakeAuctionator(aPrices)
        local TSM = {
            GetCustomPriceValue = function(source, itemString)
                assert(source == "dbmarket", "market value")
                return tsmPrices[tonumber(itemString:match("^i:(%d+)$"))]
            end,
        }
        local S = T.Login({ globals = { Auctionator = A, TSM_API = TSM } })
        local B = T.Browse(S)
        T.Check(S, "priced")
        T.eq(T.Count(S), "2 matches", "Auctionator's item and TSM's")
        T.eq(B.Price(Record(S, LINEN)), 1500, "Auctionator comes first")
        T.eq(B.Price(Record(S, SILK)), 12000, "TSM when Auctionator has no price")

        aPrices[RUNECLOTH] = 25000
        scanned() -- Auctionator finished a scan
        S.Advance(1)
        T.eq(T.Count(S), "3 matches", "Auctionator scan shows up")

        tsmPrices[REAPER] = 5000000
        S.Fire("AUCTION_HOUSE_CLOSED")
        S.Advance(1)
        T.eq(T.Count(S), "4 matches", "closing the auction house rereads prices")
    end)
    ---------------------------------------------------------------------------
    -- Boosts: consumables and enchants for a class and level
    ---------------------------------------------------------------------------
    local function Pick(picks, label)
        for _, pk in ipairs(picks) do
            if pk.fam.label == label then return pk end
        end
    end
    local function Ids(list)
        local out = {}
        for i, r in ipairs(list) do out[i] = r[1] end
        return table.concat(out, ",")
    end
    local function Sections(S)
        local out = {}
        for _, s in ipairs(S.ns.UI.sections) do
            if s._shown then out[#out + 1] = s end
        end
        return out
    end
    local function FindSection(S, prefix)
        for _, s in ipairs(Sections(S)) do
            if (s.title._text or ""):sub(1, #prefix) == prefix then return s end
        end
    end
    local function SectionText(s)
        local t = {}
        for _, fs in ipairs(s.texts) do
            if fs._shown then t[#t + 1] = fs._text or "" end
        end
        return table.concat(t, "\n")
    end

    T.test("data: poisons, armor elixirs, Well Fed food and stone weapon types", function()
        local S = T.Login()
        local poison = Record(S, 6947) -- Instant Poison
        T.ok(poison[7] % 64 >= 32, "poison is a temporary weapon enchant")
        local defense = Record(S, 13445) -- Elixir of Superior Defense
        T.eq(table.concat(defense[12], ","), "50,450", "450 armor")
        local dumplings = Record(S, 20452) -- Smoked Desert Dumplings
        T.eq(table.concat(dumplings[12], ","), "4,20", "Well Fed: 20 strength")
        T.ok(Record(S, 2862)[9] ~= Record(S, 3239)[9], "sharpening stones and weightstones take other weapons")
    end)

    T.test("boosts: a level 34 warrior gets the best kit and stones, cheaper ones and the next", function()
        local S = T.Login({ class = "WARRIOR", level = 34 })
        local Bo = S.ns.Boosts
        local picks = Bo:Picks(Bo:Context(""))
        local kit = Pick(picks, "Armor Kit")
        T.ok(kit, "armor kits")
        T.eq(kit.best[1], 8173, "Thick Armor Kit (level 30)")
        T.eq(Ids(kit.alts), "4265,2313,2304", "Heavy, Medium and Light are the cheaper ones")
        T.eq(kit.nextUp[1], 15564, "Rugged Armor Kit comes at 40")
        local stone = Pick(picks, "Sharpening Stone")
        T.eq(stone.best[1], 7964, "Solid Sharpening Stone")
        T.eq(stone.nextUp[1], 12404, "Dense Sharpening Stone next")
        T.eq(Pick(picks, "Weightstone").best[1], 7965, "Solid Weightstone for maces")
        T.ok(not Pick(picks, "Wizard Oil"), "no wizard oil for a warrior")
        T.ok(not Pick(picks, "Mana potions"), "no mana potions for a warrior")
        T.ok(Pick(picks, "Healing potions"), "healing potions")
        T.ok(not Pick(picks, "Bandages"), "no bandages without First Aid")
        T.ok(not Pick(picks, "Instant Poison"), "poisons are for rogues")
    end)

    T.test("boosts: another class and level from the search box", function()
        local S = T.Login({ class = "WARRIOR", level = 34 })
        local Bo = S.ns.Boosts
        local ctx = Bo:Context("mage 40 oil")
        T.eq(ctx.class, "MAGE", "class word")
        T.eq(ctx.level, 40, "level number")
        T.eq(ctx.text, "oil", "the rest narrows the list")
        local picks = Bo:Picks(ctx)
        T.eq(Pick(picks, "Wizard Oil").best[1], 20750, "Wizard Oil at 40")
        T.eq(Pick(picks, "Mana Oil").best[1], 20747, "Lesser Mana Oil at 40")
        T.ok(not Pick(picks, "Sharpening Stone"), "no stones for a mage")
        T.ok(not Pick(picks, "Armor Kit"), "only oils")
        local rogue = Bo:Picks(Bo:Context("rogue 50"))
        local instant = Pick(rogue, "Instant Poison")
        T.eq(instant.best[1], 8926, "Instant Poison IV at 50")
        T.eq(instant.nextUp[1], 8927, "Instant Poison V next")
        T.ok(Pick(rogue, "Bandages"), "another class: professions are not checked")
    end)

    -- the Boosts tab's list rows by label
    local function ListRows(S)
        local out = {}
        for _, r in ipairs(S.ns.Boosts.listRows or {}) do
            if r._shown then out[r.text._text] = r end
        end
        return out
    end
    local function ClickRow(S, label)
        local r = ListRows(S)[label]
        if not r then error("no list row " .. label, 2) end
        r._scripts.OnClick(r)
        S.Advance(1)
    end

    T.test("boosts tab: the plan, a page per kind and alternatives with prices", function()
        local A = FakeAuctionator({ [8173] = 4500, [4265] = 1800, [2313] = 600, [2304] = 150, [15564] = 20000 })
        local S = T.Login({ class = "WARRIOR", level = 34, globals = { Auctionator = A } })
        S.Slash("/pedia", "boosts")
        S.Advance(1)
        local UI = S.ns.UI
        T.eq(S.env.RonisItemPediaDB.tab, "Boosts", "Boosts tab")
        T.eq(UI.stack[UI.pos], "boosts:", "opens on the plan")
        T.eq(UI.hdrName._text, "Boosts for a level 34 Warrior", "page title")
        T.ok(FindSection(S, "Your set"), "your set on the plan")
        T.ok(FindSection(S, "Camp"), "camp beside it")
        T.ok(FindSection(S, "How it works"), "a short note")
        T.eq(#T.List(S), 0, "no item grid on the Boosts tab")
        local rows = ListRows(S)
        for _, want in ipairs({ "Your plan", "Weapon", "Armor enchants", "Elixirs and flasks", "Potions" }) do
            T.ok(rows[want], "list row " .. want)
        end
        T.ok(rows["Your plan"].bg._shown, "the plan is selected")
        T.ok(tonumber(rows["Armor enchants"].count._text) > 3, "how many kinds of armor enchant")

        ClickRow(S, "Armor enchants")
        T.eq(UI.stack[UI.pos], "boosts:armor", "armor page")
        T.eq(UI.hdrName._text, "Armor enchants for a level 34 Warrior", "armor page title")
        T.ok(ListRows(S)["Armor enchants"].bg._shown, "its row is selected")
        local armor = FindSection(S, "Chest: enchant or armor kit (")
        T.ok(armor, "chest section: enchant or armor kit")
        local text = SectionText(armor)
        T.ok(text:find("Armor Kit", 1, true), "armor kit row")
        T.ok(text:find("45s", 1, true), "Thick Armor Kit price")
        T.ok(text:find("18s", 1, true), "Heavy Armor Kit price beside it")
        T.ok(text:find("Lv 40", 1, true), "next one at level 40")
        T.ok(not FindSection(S, "Potions ("), "only armor enchants")

        ClickRow(S, "Weapon")
        T.ok(FindSection(S, "Stone, oil or poison ("), "stones section")
        T.ok(FindSection(S, "Weapon enchant ("), "weapon enchants are their own section")
        S.Type(UI.search, "mage 40")
        S.Advance(1)
        T.eq(UI.hdrName._text, "Weapon for a level 40 Mage", "search box picks class and level")
        T.ok(SectionText(FindSection(S, "Stone, oil or poison (")):find("Wizard Oil", 1, true), "Wizard Oil for a mage")

        S.ns.Open("item:4265")
        T.ok(not S.ns.Boosts.bar._shown, "no dropdowns on an item page")
        local alt = FindSection(S, "Alternatives: Armor Kit (")
        T.ok(alt, "alternatives on the Heavy Armor Kit page")
        local arows = SectionText(alt)
        T.ok(arows:find("Thick Armor Kit", 1, true) and arows:find("best for you", 1, true), "best one marked")
        T.ok(arows:find("1.5g", 1, true) or arows:find("2.0g", 1, true), "Rugged Armor Kit price")
        T.ok(arows:find("Lv 40", 1, true), "required level shown")
        UI:Back()
        T.eq(UI.stack[UI.pos], "boosts:weapon", "back to the weapon page")
        UI:Back()
        T.eq(UI.stack[UI.pos], "boosts:armor", "and the armor page")
    end)

    T.test("boosts: enchants with their reagent cost", function()
        local S0 = T.Login()
        local idx = S0.ns.bySpell[7418]
        local reagents = S0.ns.Recipe(idx).reagents
        local prices, want = {}, 0
        for i, rg in ipairs(reagents) do
            prices[rg[1]] = 100 * i
            want = want + 100 * i * rg[2]
        end
        local S = T.Login({ globals = { Auctionator = FakeAuctionator(prices) } })
        local Bo = S.ns.Boosts
        local fam, rec = Bo:FamilyOf("spell:7418")
        T.eq(fam.label, "Wrist - Stamina", "formula family")
        T.ok(#fam.members >= 3, "several stamina bracer enchants")
        local cost, complete = Bo:Cost(rec)
        T.eq(cost, want, "reagent cost")
        T.ok(complete, "every reagent has a price")
        S.ns.Open("spell:7418")
        local alt = FindSection(S, "Alternatives: Wrist - Stamina")
        T.ok(alt, "alternatives on the formula page")
        T.ok(SectionText(alt):find("mats", 1, true), "reagent cost shown")
    end)

    T.test("boosts: spending and spec dropdowns, the list follows the search", function()
        local S = T.Login({ class = "WARRIOR", level = 34 })
        S.Slash("/pedia", "boosts")
        S.Advance(1)
        local Bo, UI = S.ns.Boosts, S.ns.UI
        T.ok(Bo.bar and Bo.bar._shown, "dropdowns in the page header")
        T.eq(Bo.tierDrop.text._text, "Best value", "spending level")
        T.eq(Bo.specDrop.text._text, "Arms / Fury", "spec")
        T.Pick(S, Bo.tierDrop, "Max")
        T.eq(S.ns.db.boosts.tier, "max", "spending level saved")
        T.eq(Bo.tierDrop.text._text, "Max", "dropdown shows it")
        T.Pick(S, Bo.specDrop, "Protection")
        T.eq(S.ns.db.boosts.spec.WARRIOR, 2, "spec saved per class")
        T.eq(UI.stack[UI.pos], "boosts:", "still on the plan")
        -- the search box narrows the kinds
        S.Type(UI.search, "oil")
        S.Advance(1)
        local rows = ListRows(S)
        T.ok(rows["Your plan"] and rows["Weapon"], "plan and weapon")
        T.ok(not rows["Potions"], "no potions match oil")
        -- other tabs: the item grid again, no dropdowns
        UI.tabs[1]._scripts.OnClick(UI.tabs[1])
        S.Advance(1)
        T.eq(next(ListRows(S)), nil, "boosts list hidden on other tabs")
        S.ns.Open("item:4265")
        T.ok(not Bo.bar._shown, "dropdowns hidden off the boosts pages")
    end)

    T.test("boosts: neck, off-hand and finger enchants have their own slot", function()
        local S = T.Login({ class = "WARRIOR", level = 60 })
        local Bo = S.ns.Boosts
        local labels = {}
        for _, fam in ipairs(Bo:Families()) do labels[fam.label] = fam end
        local neck
        for label, fam in pairs(labels) do
            if label:find("^Neck %- ") then neck = fam end
        end
        T.ok(neck, "a neck enchant family")
        T.eq(neck.slots, 8192, "neck only, not every armor slot")
    end)

    T.test("boosts: grouped by what you pick one of", function()
        local S = T.Login({ class = "WARRIOR", level = 34 })
        local Bo = S.ns.Boosts
        local picks = Bo:Picks(Bo:Context(""))
        local function Labels(view)
            local t = {}
            for _, g in ipairs(Bo:ViewGroups(picks, view)) do t[#t + 1] = g.ex.label end
            return table.concat(t, "|")
        end
        T.ok(Labels("weapon"):find("Weapon enchant|Stone, oil or poison", 1, true), "weapon: " .. Labels("weapon"))
        T.ok(Labels("armor"):find("Chest: enchant or armor kit", 1, true), "armor: " .. Labels("armor"))
        T.ok(Labels("elixir"):find("Elixirs", 1, true), "elixirs")
        T.ok(Labels("potion"):find("Potions", 1, true), "potions")
        local fam = Bo:FamilyOf("item:8173")
        T.eq(table.concat(Bo.ExGroups(fam), ","), "s8,s32,s128,s256", "kit groups")
        -- the armor kit shows under chest, hands, legs and feet
        S.ns.db.tab = "Boosts"
        S.ns.Open("boosts:armor")
        S.Advance(1)
        local kits = 0
        for _, s in ipairs(Sections(S)) do
            if SectionText(s):find("Thick Armor Kit", 1, true) then kits = kits + 1 end
        end
        T.eq(kits, 4, "armor kit under chest, hands, legs and feet")
        -- "Enchant Chest - Stats" is all stats, not agility
        local stats
        for _, f in ipairs(Bo:Families()) do
            if f.label == "Chest - All Stats" then stats = f end
        end
        T.ok(stats and #stats.members >= 2, "chest all stats enchants")
        T.ok(Bo.Effect(stats.members[1], stats):find("All Stats", 1, true), "effect says all stats")
    end)

    T.test("back and forward: buttons above the title bar, mouse buttons 4/5 anywhere", function()
        local S = T.Login({ class = "WARRIOR", level = 34 })
        local UI = S.ns.UI
        S.ns.Open("item:2589")
        S.ns.Open("item:2592")
        local f = S.env.RonisItemPediaFrame
        T.ok(UI.back:GetFrameLevel() > 1 and UI.fwd:GetFrameLevel() > 1, "nav buttons above the title bar")
        UI.back._scripts.OnClick(UI.back)
        T.eq(UI.stack[UI.pos], "item:2589", "back button")
        UI.fwd._scripts.OnClick(UI.fwd)
        T.eq(UI.stack[UI.pos], "item:2592", "forward button")
        -- side buttons pressed over a row or icon (not the bare window)
        S.Fire("GLOBAL_MOUSE_DOWN", "Button4")
        T.eq(UI.stack[UI.pos], "item:2592", "mouse not over the window: nothing")
        f._mouseOver = true
        S.Fire("GLOBAL_MOUSE_DOWN", "Button4")
        T.eq(UI.stack[UI.pos], "item:2589", "mouse button 4 goes back")
        S.Fire("GLOBAL_MOUSE_DOWN", "Button5")
        T.eq(UI.stack[UI.pos], "item:2592", "mouse button 5 goes forward")
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        T.eq(UI.stack[UI.pos], "item:2592", "left click does not navigate")
        f:Hide()
        S.Fire("GLOBAL_MOUSE_DOWN", "Button4")
        T.eq(UI.stack[UI.pos], "item:2592", "closed window ignores the mouse")
    end)

    T.test("window fades while moving unless hovered, like the world map", function()
        local S = T.Login({ class = "WARRIOR", level = 34 })
        S.ns.Open("item:2589")
        local f = S.env.RonisItemPediaFrame
        local tick = function() for _ = 1, 10 do f._scripts.OnUpdate(f, 0.1) end end
        tick()
        T.eq(f:GetAlpha(), 1, "standing still: solid")
        S.moving = true
        tick()
        T.ok(f:GetAlpha() < 0.5, "moving: faded, alpha " .. tostring(f:GetAlpha()))
        f._mouseOver = true
        tick()
        T.eq(f:GetAlpha(), 1, "moving but hovered: solid")
        f._mouseOver = false
        tick()
        T.ok(f:GetAlpha() < 0.5, "faded again")
        -- hovering the filter panel beside the window counts too
        S.Slash("/pedia", "browse")
        local panel = S.ns.Browse.panel
        T.ok(panel and panel:IsShown(), "filter panel shown")
        panel._mouseOver = true
        tick()
        T.eq(f:GetAlpha(), 1, "hovering the filter panel: solid")
        panel._mouseOver = false
        S.moving = false
        tick()
        T.eq(f:GetAlpha(), 1, "stopped: solid again")
    end)

    T.test("boosts: the Bags page with your bags, bigger ones, class and profession bags", function()
        local A = FakeAuctionator({ [4500] = 30000, [22250] = 8000 })
        local S = T.Login({ class = "HUNTER", level = 34, globals = { Auctionator = A },
            profs = { { line = 182, name = "Herbalism", rank = 150 } } })
        -- two 10-slot sacks, an empty slot, a Light Quiver and a bow
        S.equipped = { [31] = 804, [32] = 804, [34] = 2101, [18] = 2504 }
        S.bagSlots = { [1] = 10, [2] = 10, [4] = 6 }
        S.Slash("/pedia", "boosts")
        S.Advance(1)
        local rows = ListRows(S)
        T.ok(rows["Bags"], "a Bags row in the list")
        T.ok(tonumber(rows["Bags"].count._text) > 0, "with upgrades")
        rows["Bags"]._scripts.OnClick(rows["Bags"])
        S.Advance(1)
        local UI = S.ns.UI
        T.eq(UI.stack[UI.pos], "boosts:bags", "bags page")
        T.eq(UI.hdrName._text, "Bags for a level 34 Hunter", "page title")
        local own = FindSection(S, "Your bags")
        T.ok(own and SectionText(own):find("empty", 1, true), "the empty bag slot")
        local bigger = FindSection(S, "Bigger bags")
        T.ok(bigger, "bigger bags")
        local text = SectionText(bigger)
        T.ok(text:find("Traveler's Backpack", 1, true) and text:find("3.0g", 1, true), "Traveler's Backpack with its price")
        T.ok(text:find("+", 1, true), "how many slots more")
        local quiver = FindSection(S, "Quiver")
        T.ok(quiver and SectionText(quiver):find("Light Quiver", 1, true), "your quiver")
        T.ok(not FindSection(S, "Ammo pouch"), "a bow fires arrows, no ammo pouch")
        local herb = FindSection(S, "Herb bag")
        T.ok(herb and SectionText(herb):find("Herb Pouch", 1, true), "a herb bag for a herbalist")
        T.ok(FindSection(S, "Reagent bag"), "a reagent bag for anyone with a profession")
        T.ok(not FindSection(S, "Soul bag"), "no soul bag for a hunter")
        T.ok(not FindSection(S, "Enchanting bag"), "no enchanting bag without enchanting")
        -- the auction house scan prices the bags too
        local scan = {}
        for _, id in ipairs(S.ns.Boosts:ScanItems()) do scan[id] = true end
        T.ok(scan[4500] and scan[22250], "bags in the price scan")
        T.ok(not scan[2101], "not the quiver you already have")
        -- planning for another class: its class bag, not your professions
        S.Type(UI.search, "warlock 60")
        S.Advance(1)
        T.ok(FindSection(S, "Soul bag"), "soul bag for a warlock")
        T.ok(not FindSection(S, "Herb bag") and not FindSection(S, "Your bags"), "not your own bags or professions")
    end)

    T.test("boosts: utility potions, elixirs and gadgets for every class", function()
        local S = T.Login({ class = "MAGE", level = 40 })
        local Bo = S.ns.Boosts
        local picks = Bo:Picks(Bo:Context(""))
        local breath = Pick(picks, "Water Breathing elixirs")
        T.ok(breath, "water breathing")
        T.eq(breath.best[1], 18294, "Greater Water Breathing at 40")
        T.eq(Ids(breath.alts), "5996", "the plain one is the cheaper one")
        T.eq(Pick(picks, "Water Walking elixirs").best[1], 8827, "Water Walking")
        local speed = Pick(picks, "Speed potions")
        T.eq(S.ns.Browse:Name(speed.best), "Swiftness Potion", "Swiftness Potion")
        T.eq(#speed.alts, 0, "copies of the same potion are no weaker alternatives")
        T.eq(Pick(picks, "Free Action potions").best[1], 5634, "Free Action Potion")
        T.eq(Pick(picks, "Invisibility potions").best[1], 9172, "Invisibility Potion")
        T.eq(Pick(picks, "Fire Protection potions").best[1], 6049, "Fire Protection Potion")
        T.eq(Pick(picks, "Cure Magic, Curse, Disease and Poison potions").best[1], 9030, "Restorative Potion")
        T.ok(Pick(picks, "Slow Fall items"), "slow fall")
        T.eq(Bo.UtilText(2048 + 4096), "Cure Disease and Poison", "cure text")
        -- groups: potions share the cooldown, the rest stack
        T.eq(table.concat(Bo.ExGroups(Bo:FamilyOf("item:2459")), ","), "upotion", "utility potion")
        T.eq(table.concat(Bo.ExGroups(Bo:FamilyOf("item:5996")), ","), "util", "utility elixir")
        -- a warrior gets them too; the search box finds them by effect
        local warrior = Bo:Picks(Bo:Context("warrior 30 water"))
        T.ok(Pick(warrior, "Water Breathing elixirs"), "warriors breathe water too")
        T.ok(not Pick(warrior, "Speed potions"), "only water")
        -- the potions page has the utility potions, the utility page the rest
        S.ns.db.tab = "Boosts"
        S.ns.Open("boosts:potion")
        S.Advance(1)
        T.ok(FindSection(S, "Utility potions ("), "utility potions section")
        S.ns.Open("boosts:utility")
        S.Advance(1)
        T.ok(FindSection(S, "Utility ("), "utility section")
    end)

    T.test("browse: utility consumables filter", function()
        local S = T.Login()
        local B = T.Browse(S)
        T.Pick(S, B.catDrop, "Consumables")
        T.ok(T.Shown(S, "utility"), "utility filter for consumables")
        T.Check(S, "utility")
        Search(S, "water breathing")
        T.ok(T.Has(S, "item:5996"), "Draught of Water Breathing")
        Search(S, "major healing potion")
        T.eq(#T.List(S), 0, "healing is no utility")
    end)

    ---------------------------------------------------------------------------
    -- Map button
    ---------------------------------------------------------------------------
    -- A world map with a 1000 x 600 canvas showing mapID
    local function FakeWorldMap(S)
        local wm = S.env.CreateFrame("Frame", "WorldMapFrame", S.env.UIParent)
        local canvas = S.env.CreateFrame("Frame", nil, wm)
        canvas:SetSize(1000, 600)
        wm.ScrollContainer = { Child = canvas }
        function wm:GetMapID() return self.mapID end
        function wm:OnMapChanged() end
        function wm:SetMapID(id)
            self.mapID = id
            self:OnMapChanged()
        end
        S.env.WorldMapFrame = wm
        return wm, canvas
    end

    T.test("map button: a marker on the world map at the nearest spawn", function()
        local S = T.Login()
        local wm, canvas = FakeWorldMap(S)
        wm:Show()
        wm:SetMapID(1429)
        local row = { kind = "npc", id = 1, name = "Tester Vendor", mapID = 1453, x = 50, y = 25, zone = "Stormwind City" }
        S.ns.ShowOnMap(row)
        S.Advance(1)
        T.eq(wm:GetMapID(), 1453, "open map switched to the zone")
        local m = S.env.RonisItemPediaMapMarker
        T.ok(m and m._shown, "marker shown")
        T.eq(m:GetParent(), canvas, "on the map canvas")
        T.eq(m._alpha, 1, "visible on this map")
        local p = m._points[1]
        T.eq(p[1], "BOTTOM", "pin tip at the spot")
        T.eq(p[4], 500, "50% across a 1000 wide map")
        T.eq(p[5], -150, "25% down a 600 high map")
        wm:SetMapID(1429)
        S.Advance(1)
        T.eq(m._alpha, 0, "hidden on other maps")
        wm:SetMapID(1453)
        S.Advance(1)
        T.eq(m._alpha, 1, "back on its own map")
        m._scripts.OnClick(m)
        T.ok(not m._shown, "a click removes it")

        S.inCombat = true
        wm:Hide()
        S.ns.ShowOnMap(row)
        S.Advance(1)
        T.ok(m._shown, "marked in combat too, for when the map opens")
        T.ok(not wm._shown, "the map is not opened in combat")
    end)

    ---------------------------------------------------------------------------
    -- Quests tab
    ---------------------------------------------------------------------------
    T.test("quests tab: tradable items first, quest items apart", function()
        local S = T.Login()
        -- two quests: Linen Cloth (tradable) and Gnoll Paw (quest item)
        local quests = {
            [101] = { name = "Cloth for the Tailor", objectives = { nil, nil, { { 2589, 10 } } } },
            [102] = { name = "Paws Off", objectives = { nil, nil, { { 725, 8 } } } },
        }
        S.env.QuestDB = { Get = function(id, key) return quests[id] and quests[id][key] end }
        S.env.C_QuestLog.GetNumQuestLogEntries = function() return 2 end
        S.env.C_QuestLog.GetInfo = function(i) return { questID = 100 + i, isHeader = false } end
        S.Slash("/pedia", "")
        local UI = S.ns.UI
        for _, t in ipairs(UI.tabs) do
            if t.tabName == "Quests" then t._scripts.OnClick(t) end
        end
        S.Advance(1)
        local function Plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        T.eq(table.concat(T.List(S), ","), "item:2589,item:725", "tradable first, then quest items")
        T.eq(Plain(UI.listHeads[1]), "Tradable  buy or have them mailed", "first header")
        T.eq(Plain(UI.listHeads[2]), "Not tradable  get them yourself", "second header")
        T.eq(UI.listExtra["item:725"], "Needed for: Paws Off", "tooltip names the quest")
        local shown = 0
        for _, h in ipairs(UI.listHeadTexts) do
            if h._shown then shown = shown + 1 end
        end
        T.eq(shown, 2, "two header texts")
        -- the search keeps the groups; other matches come after
        S.Type(UI.search, "paw")
        S.Advance(1)
        local list = T.List(S)
        T.eq(list[1], "item:725", "Gnoll Paw first")
        T.eq(Plain(UI.listHeads[1]), "Not tradable  get them yourself", "its group header")
        T.ok(#list > 1 and Plain(UI.listHeads[2]) == "Other items  from the search", "other paws under their own header")
        -- the other tabs have no headers
        for _, t in ipairs(UI.tabs) do
            if t.tabName == "Recent" then t._scripts.OnClick(t) end
        end
        S.Advance(1)
        T.ok(UI.listHeads == nil, "no headers on Recent")
    end)

    ---------------------------------------------------------------------------
    -- Required for quests: where you stand with each quest
    ---------------------------------------------------------------------------
    T.test("required for quests: completed, ready, in the quest log or not done", function()
        local S = T.Login()
        -- four quests that all want Linen Cloth
        local quests = {}
        for q, name in pairs({ [201] = "Old News", [202] = "Ready Now", [203] = "Under Way", [204] = "Not Yet" }) do
            quests[q] = { name = name, questLevel = 10, objectives = { nil, nil, { { 2589, 5 } } } }
        end
        S.env.ItemDB = { Get = function() return nil end }
        S.env.QuestDB = {
            Get = function(id, key) return quests[id] and quests[id][key] end,
            GetAllIds = function() return { 201, 202, 203, 204 } end,
        }
        local done, inLog = { [201] = true }, { [202] = true, [203] = true }
        local CQ = S.env.C_QuestLog
        CQ.IsQuestFlaggedCompleted = function(q) return done[q] or false end
        CQ.IsOnQuest = function(q) return inLog[q] or false end
        CQ.ReadyForTurnIn = function(q) return q == 202 end
        S.ns.StartQuestScan()
        S.Advance(1)
        T.ok(S.ns.QuestIndexReady(), "quest index built")
        S.Slash("/pedia", "")
        S.ns.Open("item:2589")
        S.Advance(1)
        local sec = FindSection(S, "Required for quests")
        T.ok(sec, "Required for quests section")
        local function Line(text, name)
            for line in (text .. "\n"):gmatch("(.-)\n") do
                if line:find(name, 1, true) then return line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
            end
        end
        local text = SectionText(sec)
        T.ok(Line(text, "Old News"):find("(completed)", 1, true), "turned in: completed")
        T.ok(Line(text, "Ready Now"):find("(ready to turn in)", 1, true), "objectives done: ready to turn in")
        T.ok(Line(text, "Under Way"):find("(in quest log)", 1, true), "accepted: in quest log")
        T.ok(Line(text, "Not Yet"):find("(not done)", 1, true), "never taken: not done")

        -- turning a quest in redraws the open page
        done[203], inLog[203] = true, nil
        S.Fire("QUEST_LOG_UPDATE")
        S.Advance(1)
        text = SectionText(FindSection(S, "Required for quests"))
        T.ok(Line(text, "Under Way"):find("(completed)", 1, true), "redrawn after the turn-in")
    end)

    ---------------------------------------------------------------------------
    -- Quest pages, chains and the quest search
    ---------------------------------------------------------------------------
    T.test("quest pages: chain steps, objectives, what it opens, quest search", function()
        local S = T.Login()
        local Z = 400
        local quests = {
            [301] = { name = "First Step", questLevel = 10, zoneOrSort = Z, nextQuestInChain = 302,
                objectivesText = { "Talk to the second guy." } },
            [302] = { name = "Second Step", questLevel = 11, zoneOrSort = Z, nextQuestInChain = 303,
                objectives = { nil, nil, { { 2589 } } }, objectivesText = { "Bring 5 Linen Cloth." } },
            [303] = { name = "Third Step", questLevel = 12, zoneOrSort = Z },
            [304] = { name = "Both Done", questLevel = 14, zoneOrSort = Z, preQuestGroup = { 303, 310 } },
            [305] = { name = "Side Road", questLevel = 13, zoneOrSort = Z, preQuestSingle = { 303 } },
            [310] = { name = "Lone Quest", questLevel = 9, zoneOrSort = Z },
        }
        local ids = {}
        for q in pairs(quests) do ids[#ids + 1] = q end
        table.sort(ids)
        S.env.ItemDB = { Get = function() return nil end }
        S.env.QuestDB = {
            Get = function(id, key) return quests[id] and quests[id][key] end,
            GetAllIds = function() return ids end,
        }
        S.env.C_QuestLog.IsQuestFlaggedCompleted = function(q) return q == 301 end
        S.ns.StartQuestScan()
        S.Advance(1)
        S.Slash("/pedia", "")
        local UI = S.ns.UI
        local function Plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        local function Lines(prefix)
            local sec = FindSection(S, prefix)
            local out = {}
            if not sec then return out end
            for line in (SectionText(sec) .. "\n"):gmatch("(.-)\n") do out[#out + 1] = Plain(line) end
            return out
        end

        -- the item page says which step of a chain a quest is
        S.ns.Open("item:2589")
        S.Advance(1)
        local req = Lines("Required for quests")
        T.ok(req[1] and req[1]:find("Second Step", 1, true) and req[1]:find("chain 2/3", 1, true), "chain 2/3 on the row")

        -- a click on the row opens the quest
        local sec = FindSection(S, "Required for quests")
        T.ok(sec.areas[1] and sec.areas[1]._shown, "quest row is clickable")
        sec.areas[1]._scripts.OnClick(sec.areas[1])
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "quest:302", "quest page open")
        T.eq(UI.hdrName._text, "Second Step", "quest name in the header")
        T.ok(Plain(UI.hdrSub._text):find("step 2 of 3", 1, true), "chain position in the header")
        local chain = Lines("Quest chain")
        T.eq(#chain, 3, "three steps")
        T.ok(chain[1]:find("First Step", 1, true) and chain[1]:find("(completed)", 1, true), "step 1, done")
        T.ok(chain[2]:find("^> 2%.") and chain[2]:find("Second Step", 1, true), "this quest marked")
        T.ok(chain[3]:find("Third Step", 1, true), "step 3")
        local goal = FindSection(S, "Objectives")
        T.ok(goal and SectionText(goal):find("Bring 5 Linen Cloth.", 1, true), "objective text")
        local slotted = false
        for _, b in ipairs(goal.slots) do
            if b._shown and b.link == "item:2589" then slotted = true end
        end
        T.ok(slotted, "Linen Cloth to bring")
        local zone = Lines("Quests in this zone")
        T.ok(zone[1] and zone[1]:find("Lone Quest", 1, true), "zone quests by level")

        -- the last step opens two quests, so the chain ends there
        S.ns.Open("quest:303")
        S.Advance(1)
        local opens = table.concat(Lines("Opens"), "\n")
        T.ok(opens:find("Both Done", 1, true) and opens:find("Side Road", 1, true), "opens both")
        S.ns.Open("quest:304")
        S.Advance(1)
        local needs = table.concat(Lines("Needs all of these first"), "\n")
        T.ok(needs:find("Third Step", 1, true) and needs:find("Lone Quest", 1, true), "needs both first")
        T.ok(Plain(UI.hdrSub._text):find("not part of a chain", 1, true), "stands alone")

        -- the quest search
        S.Slash("/pedia", "quest step")
        S.Advance(1)
        T.eq(S.ns.db.tab, "Quests", "Quests tab")
        T.eq(UI.hdrName._text, "Quest search", "search page")
        local found = Lines("Quests matching")
        T.eq(#found, 3, "three quests match 'step'")
        S.Slash("/pedia", "quest 310")
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "quest:310", "/pedia quest <id> opens it")
    end)
    T.test("vendor items: the buy price beside Sold by", function()
        local S = T.Login()
        local price, count = S.ns.BuyPrice(159)
        T.eq(price, 25, "Refreshing Spring Water costs 25c")
        T.eq(count, 5, "sold in fives")
        S.env.ItemDB = { Get = function(id, key) if id == 2678 and key == "vendors" then return { 1 } end end }
        S.env.NpcDB = { Get = function(id, key) if id == 1 and key == "name" then return "Spice Seller" end end }
        S.Slash("/pedia", "")
        S.ns.Open("item:2678")
        S.Advance(1)
        local sec = FindSection(S, "Sold by")
        T.ok(sec, "Sold by section")
        T.ok(sec.title._text:find("10c", 1, true), "Mild Spices price in the title: " .. tostring(sec.title._text))
    end)
    T.test("quests tab: your alts' tradable quest items, with a character filter", function()
        local S = T.Login()
        -- this character has one quest that wants Linen Cloth
        local quests = { [101] = { name = "Cloth for the Tailor", objectives = { nil, nil, { { 2589, 10 } } } } }
        S.env.ItemDB = { Get = function() return nil end }
        S.env.QuestDB = { Get = function(id, key) return quests[id] and quests[id][key] end }
        S.env.C_QuestLog.GetNumQuestLogEntries = function() return 1 end
        S.env.C_QuestLog.GetInfo = function() return { questID = 101, isHeader = false } end
        S.Fire("QUEST_LOG_UPDATE")
        S.Advance(2)
        local me = S.ns.Alts.Key()
        T.ok(S.ns.db.chars[me] and S.ns.db.chars[me].items[1].id == 2589, "this character's quest items saved")
        T.eq(S.ns.db.chars[me].name, "Tester Mock", "first name and surname")
        -- an alt saved earlier: Wool Cloth (tradable) and Gnoll Paw (not)
        S.ns.db.chars["Altie-Realm"] = { name = "Altie", class = "MAGE", level = 20,
            items = { { id = 2592, quests = { "Wool Run" } }, { id = 725, quests = { "Paws Off" } } } }
        S.Slash("/pedia", "")
        local UI = S.ns.UI
        for _, t in ipairs(UI.tabs) do
            if t.tabName == "Quests" then t._scripts.OnClick(t) end
        end
        S.Advance(1)
        local function Plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        T.eq(table.concat(T.List(S), ","), "item:2589,item:2592", "mine, then the alt's tradable one")
        T.eq(Plain(UI.listHeads[2]), "Altie  tradable, for their quests", "alt header")
        T.eq(UI.listExtra["item:2592"], "Needed by Altie for: Wool Run", "tooltip names the alt")
        local panel = S.ns.Alts.panel
        T.ok(panel and panel._shown, "character panel beside the Quests tab")
        local altCheck
        for _, c in ipairs(S.ns.Alts.checks) do
            if c.key == "Altie-Realm" then altCheck = c end
        end
        T.ok(altCheck, "a checkbox for the alt")
        altCheck:SetChecked(false)
        altCheck._scripts.OnClick(altCheck)
        S.Advance(1)
        T.eq(table.concat(T.List(S), ","), "item:2589", "alt filtered out")
        for _, t in ipairs(UI.tabs) do
            if t.tabName == "Recent" then t._scripts.OnClick(t) end
        end
        S.Advance(1)
        T.ok(not panel._shown, "panel only on the Quests tab")
    end)
    T.test("alt-click a quest: quest log rows, Questie tracker lines, chat links", function()
        local S = T.Login()
        S.env.IsAltKeyDown = function() return true end
        local function Frame(fields, parent)
            fields.GetParent = function() return parent end
            return fields
        end
        -- the text of a Questie tracker line: the line holds the quest
        local line = Frame({ Quest = { Id = 301 } })
        S.mouseFoci = { Frame({}, line) }
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        T.eq(S.ns.UI.stack[S.ns.UI.pos], "quest:301", "tracker line opens its quest")
        -- a quest log row knows its log index
        S.env.C_QuestLog.GetInfo = function(i) return i == 3 and { questID = 302 } or nil end
        S.mouseFoci = { Frame({ questLogIndex = 3 }) }
        S.Advance(1)
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        T.eq(S.ns.UI.stack[S.ns.UI.pos], "quest:302", "quest log row opens its quest")
        -- right-click does nothing
        S.mouseFoci = { Frame({ questID = 303 }) }
        S.Advance(1)
        S.Fire("GLOBAL_MOUSE_DOWN", "RightButton")
        T.eq(S.ns.UI.stack[S.ns.UI.pos], "quest:302", "only left-click")
        -- quest links in chat
        S.Advance(1)
        S.env.SetItemRef("quest:305:13", "[Side Road]", "LeftButton")
        T.eq(S.ns.UI.stack[S.ns.UI.pos], "quest:305", "chat quest link opens it")
    end)
    T.test("boost set: spending levels, prices per hour, spec and the panel", function()
        local S0 = T.Login({ level = 40 })
        local Bo0 = S0.ns.Boosts
        local ctx0 = Bo0:Context("warrior 40")
        local max0 = Bo0:BuildSet(ctx0, "max")
        T.ok(#max0.picks >= 4, "without prices Max still suggests the strongest")
        T.eq(#Bo0:BuildSet(ctx0, "budget").picks, 0, "without prices Budget has nothing")
        -- price every candidate: 1s each, the strongest stone 5g
        -- price every candidate 1s, the strongest weapon buffs 5g
        local prices, top = {}, 0
        for _, c in ipairs(Bo0:Candidates(ctx0)) do
            prices[c.r[1]] = 100
            if c.slot == "weapon" then top = math.max(top, c.points) end
        end
        T.ok(top > 0, "weapon buffs for a warrior")
        for _, c in ipairs(Bo0:Candidates(ctx0)) do
            if c.slot == "weapon" and c.points == top then prices[c.r[1]] = 50000 end
        end
        local S = T.Login({ level = 40, globals = { Auctionator = FakeAuctionator(prices) } })
        local Bo = S.ns.Boosts
        local ctx = Bo:Context("warrior 40")
        local max = Bo:BuildSet(ctx, "max")
        local value = Bo:BuildSet(ctx, "value")
        local function SlotItem(set, slot)
            for _, c in ipairs(set.picks) do
                if c.slot == slot then return c end
            end
        end
        T.eq(SlotItem(max, "weapon").price, 50000, "Max takes a 5g stone")
        T.ok(SlotItem(value, "weapon") == nil or SlotItem(value, "weapon").price == 100, "Best value takes a cheaper one")
        local food = SlotItem(max, "food")
        T.eq(food.dur, 900, "Well Fed lasts 15 minutes")
        T.eq(math.floor(food.perHour + 0.5), 400, "1s food every 15 minutes: 4s an hour")
        local seen = {}
        for _, c in ipairs(max.picks) do
            T.ok(not seen[c.slot], "one per slot and stat: " .. c.slot)
            seen[c.slot] = true
        end
        -- a caster spec counts other stats
        local mage = Bo:BuildSet(Bo:Context("mage 40"), "max")
        T.ok(SlotItem(mage, "weapon") == nil or SlotItem(mage, "weapon").fam.stat ~= 200, "no sharpening stone for a mage")
        -- the plan page and the spending dropdown
        S.ns.db.boosts.tier = "max"
        S.Slash("/pedia", "boosts")
        S.Advance(1)
        local UI = S.ns.UI
        S.Type(UI.search, "warrior 40") -- the class the prices are for
        S.Advance(1)
        local sec = FindSection(S, "Your set")
        T.ok(sec, "set on the plan page")
        T.ok(SectionText(sec):find("/h", 1, true), "cost per hour shown")
        T.ok(UI.hdrSub._text:find("an hour", 1, true), "total in the header")
        local before = SectionText(sec)
        T.Pick(S, Bo.tierDrop, "Budget")
        T.ok(SectionText(FindSection(S, "Your set")) ~= before, "spending level changes the set")
        -- the set is marked on its kind page
        T.Pick(S, Bo.tierDrop, "Max")
        S.ns.Open("boosts:weapon")
        S.Advance(1)
        T.ok(SectionText(FindSection(S, "Stone, oil or poison (")):find("in your set", 1, true), "set items marked")
    end)

    T.test("auction house scan: boost prices from the auction house, used first", function()
        local S = T.Login({ level = 40 })
        local Bo = S.ns.Boosts
        local items = Bo:ScanItems()
        T.ok(#items > 20, "boost items to scan")
        local id = items[1]
        S.ah = { [id] = { { 300, 1 }, { 500, 20 }, { 900, 5 } } }
        S.env.AuctionHouseFrame = S.env.CreateFrame("Frame")
        S.Fire("AUCTION_HOUSE_SHOW")
        local button = S.env.RonisItemPediaScanButton
        T.ok(button and button._shown, "scan button on the auction house")
        button._scripts.OnClick(button)
        S.Advance(#items * 0.2 + 5)
        T.eq(S.ahQueries, #items, "one search per item")
        T.eq(S.ns.AhScan:Price(id), 500, "cheapest tenth of the quantity, not the one odd cheap item")
        T.eq(S.ns.Browse.Price({ id }), 500, "item prices use the scan")
        T.ok(S.ns.db.ahScan.time, "scan time saved")
        T.eq(S.ns.AhScan:Age(S.ns.db.ahScan.time), "1 min", "age shown")
    end)
    T.test("camp features: the best ones for your spec, clashing scrolls marked", function()
        local S = T.Login({ level = 60 })
        local Bo = S.ns.Boosts
        local function Names(camp, n)
            local t = {}
            for i = 1, math.min(n, #camp) do t[#t + 1] = camp[i].f.name end
            return table.concat(t, ",")
        end
        local warrior = Bo:Camp(Bo:Context("warrior 60"))
        T.ok(Names(warrior, 3):find("Sharpening Wheel", 1, true) and Names(warrior, 3):find("Lodestone", 1, true),
            "strength and attack power for a warrior: " .. Names(warrior, 3))
        T.ok(warrior[1].stats[38] or warrior[1].stats[4], "top one is melee")
        local mage = Bo:Camp(Bo:Context("mage 60"))
        T.ok(Names(mage, 3):find("Mana Well", 1, true), "mana regeneration for a mage: " .. Names(mage, 3))
        for _, c in ipairs(mage) do T.ok(c.f.name ~= "Lodestone", "no attack power for a mage") end
        local low = Bo:Camp(Bo:Context("warrior 30"))
        for _, c in ipairs(low) do
            if c.f.name == "Lodestone" then T.eq(c.stats[38], 45, "half the attack power at level 30") end
        end
        S.ns.db.boosts.tier = "max"
        S.Slash("/pedia", "boosts")
        S.Advance(1)
        T.ok(FindSection(S, "Camp"), "camp section on the Boosts page")
    end)
end
