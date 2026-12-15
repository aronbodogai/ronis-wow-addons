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

    T.test("boosts: explosives, damage and rage potions, runes", function()
        local S = T.Login({ class = "WARRIOR", level = 60,
            profs = { { line = 202, name = "Engineering", rank = 200 } } })
        local Bo = S.ns.Boosts
        local picks = Bo:Picks(Bo:Context(""))
        local dyn = Pick(picks, "Dynamite")
        T.ok(dyn, "dynamite is listed")
        T.eq(Bo.ExGroups(dyn.fam)[1], "explosive", "explosives share one group")
        T.eq(dyn.best[1], 260814, "SAF-T Clever Dynamite: Dense Dynamite needs Engineering 250")
        T.eq(Bo.UseText(Bo.UseOf(18641)), "340-460 Fire", "Dense Dynamite's damage from the client data")
        T.eq(Bo.UseText(Bo.UseOf(15993)), "300-500 Fire, a stun", "Thorium Grenade stuns")
        T.eq(Bo.UseText(Bo.UseOf(10646)), "450-750 Fire, hurts you too; own 5 min cooldown", "Sapper Charge")
        T.ok(Pick(picks, "Sheep and mines"), "Land Mine: Engineering 195")
        T.ok(not Pick(picks, "Sapper charges"), "Sapper Charge needs Engineering 205")
        T.eq(Pick(picks, "Bombs and grenades").best[1], 260817, "EZ-Thro Dark Bomb needs no Engineering")
        T.eq(Pick(picks, "Damage potions").best[1], 250953, "Dragonfire Potion")
        T.eq(Bo.UseText(Bo.UseOf(250953)), "280 Fire, +140 Fire over time", "its damage")
        T.eq(Bo.UseText(Bo.UseOf(5633)), "30-60 rage", "rage from the client data")
        T.eq(Pick(picks, "Rage potions").best[1], 5633, "Great Rage Potion")
        T.ok(not Pick(picks, "Mana runes"), "no Dark Rune for a warrior")
        local grouped = {}
        for _, g in ipairs(Bo:Grouped(picks)) do grouped[g.ex.key] = g.ex.long end
        T.eq(grouped.explosive, "shared 1 min cooldown", "the shared cooldown from the client data")
        local views = {}
        for _, row in ipairs(Bo:ListRows("")) do if row.key then views[row.key] = row.count end end
        T.ok(views.explosive and views.explosive >= 5, "an Explosives page")
        local mage = Bo:Picks(Bo:Context("mage 60"))
        T.eq(Pick(mage, "Mana runes").best[1], 20520, "Dark Rune for mana users")
        T.ok(not Pick(mage, "Rage potions"), "no rage potions for a mage")
        T.eq(Pick(Bo:Picks(Bo:Context("rogue 20")), "Energy drinks").best[1], 7676, "Thistle Tea for rogues")
        local low = Bo:Picks(Bo:Context("warrior 20"))
        T.eq(Pick(low, "Dynamite").best[1], 260814, "planning: only the dynamite that needs no Engineering at 20")
        -- the plan's class row: potions only, never poisons
        local rogue = Bo:BuildPotions(Bo:Context("rogue 60"), "max")
        for _, k in ipairs(rogue) do
            if k.label == "Energy" then T.eq(k.r[1], 7676, "Thistle Tea, not a poison") end
        end
    end)

    T.test("boosts: poisons are bound to the rogue and cost their reagents", function()
        -- Instant Poison 6947: 1 Dust of Decay (2928) and 1 Empty Vial (3371)
        local A = FakeAuctionator({ [2928] = 40, [3371] = 5 })
        local S = T.Login({ class = "ROGUE", level = 20, globals = { Auctionator = A } })
        local Bo = S.ns.Boosts
        T.ok(not S.ns.IsTradable(6947), "Instant Poison is bind on pickup")
        local instant = Pick(Bo:Picks(Bo:Context("")), "Instant Poison")
        T.eq(instant and instant.best[1], 6947, "still listed for the rogue")
        T.eq((Bo:Cost(instant.best)), 45, "priced by its reagents")
        local price, source = Bo:BuyCost(instant.best)
        T.eq(price, 45, "the plan uses the reagent price")
        T.eq(source, "made", "and says so")
        local scan = {}
        for _, id in ipairs(Bo:ScanItems()) do scan[id] = true end
        T.ok(scan[2928] and scan[3371], "the scan prices the reagents")
    end)

    T.test("boosts: a low First Aid rank shows the bandage it opens next", function()
        local S = T.Login({ class = "WARRIOR", level = 60,
            profs = { { line = 129, name = "First Aid", rank = 10 } } })
        local Bo = S.ns.Boosts
        local band = Pick(Bo:Picks(Bo:Context("")), "Bandages")
        T.ok(band, "bandages with First Aid")
        T.eq(band.best[1], 1251, "Linen Bandage at First Aid 10")
        T.eq(band.nextUp and band.nextUp[1], 2581, "Heavy Linen Bandage next")
        T.ok(band.nextBySkill, "held back by First Aid, not level")
        T.eq(Bo:SkillText(band.nextUp), "First Aid 20", "the rank it needs")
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
        T.ok(FindSection(S, "Enchants and upgrades") and FindSection(S, "Potions"), "enchants and potions below")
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
        T.eq(Bo.specDrop.text._text, "Fury DPS", "spec")
        T.Pick(S, Bo.tierDrop, "Max")
        T.eq(S.ns.db.boosts.tier, "max", "spending level saved")
        T.eq(Bo.tierDrop.text._text, "Max", "dropdown shows it")
        T.Pick(S, Bo.specDrop, "Threat Tank")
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

    T.test("window title: the version beside the name", function()
        local S = T.Login()
        S.Slash("/pedia", "")
        T.eq(S.ns.UI.version._text, "dev", "an unpackaged copy says dev")
        S.addonVersion = "v0.9.0"
        T.eq(S.ns.Version(), "v0.9.0", "the packaged version")
        S.addonVersion = "0.9.1"
        T.eq(S.ns.Version(), "v0.9.1", "a bare number gets its v")
    end)

    T.test("boosts: bigger bags from quests on the Bags page", function()
        local function Plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        local S = T.Login({ class = "WARRIOR", level = 40 })
        S.equipped = { [31] = 804, [32] = 804, [33] = 804, [34] = 804 }
        S.bagSlots = { [1] = 10, [2] = 10, [3] = 10, [4] = 10 }
        -- Explorer's Knapsack (14) from Cortello's Riddle, Demon Hide Sack (16)
        -- from a level 50 quest
        local items = { [11324] = { questRewards = { 626 } }, [10959] = { questRewards = { 3628 } } }
        S.env.ItemDB = {
            Get = function(id, key) return items[id] and items[id][key] end,
            GetAllIds = function() return { 11324, 10959 } end,
        }
        local quests = {
            [626] = { name = "Cortello's Riddle", questLevel = 51, requiredLevel = 39 },
            [3628] = { name = "You Are Rakh'likh, Demon", questLevel = 60, requiredLevel = 50 },
        }
        S.env.QuestDB = { Get = function(id, key) return quests[id] and quests[id][key] end }
        T.ok(not S.ns.IsTradable(11324), "the knapsack is bind on pickup")
        S.Slash("/pedia", "boosts")
        S.Advance(1)
        local rows = ListRows(S)
        rows["Bags"]._scripts.OnClick(rows["Bags"])
        S.Advance(1)
        local quest = FindSection(S, "Bigger bags from quests")
        T.ok(quest, "a quest bags section")
        local text = Plain(SectionText(quest))
        T.ok(text:find("Explorer's Knapsack", 1, true) and text:find("Cortello's Riddle", 1, true),
            "the knapsack and its quest: " .. text)
        T.ok(text:find("+4", 1, true), "four slots more than a 10-slot bag")
        T.ok(not text:find("Demon Hide Sack", 1, true), "level 50 quest not yet")
        local bigger = Plain(SectionText(FindSection(S, "Bigger bags")))
        T.ok(not bigger:find("Explorer's Knapsack", 1, true), "not among the bags on sale")
        local link
        for _, a in ipairs(quest.areas) do if a._shown then link = a.link end end
        T.eq(link, "quest:626", "the quest line opens the quest")
        -- turned in: the bag is yours, it leaves the list
        S.env.C_QuestLog.IsQuestFlaggedCompleted = function(q) return q == 626 end
        S.Fire("QUEST_TURNED_IN", 626)
        S.Advance(1)
        T.ok(not FindSection(S, "Bigger bags from quests"), "gone once the quest is done")
    end)

    T.test("boosts: regeneration elixirs, two-stat elixirs, quest enchants for head and legs", function()
        local S = T.Login({ class = "SHAMAN", level = 60 })
        local Bo = S.ns.Boosts
        local ctx = Bo:Context("")
        local picks = Bo:Picks(ctx)
        -- Troll's Blood: health per 5 sec., for everyone
        local regen = Pick(picks, "Health per 5 sec. elixirs")
        T.ok(regen, "a health regeneration family")
        T.eq(regen.best[1], 20004, "Major Troll's Blood Elixir at 60")
        local mana = Pick(picks, "Mana per 5 sec. elixirs")
        T.ok(mana, "mana regeneration elixirs for a shaman")
        T.ok(Pick(Bo:Picks(Bo:Context("warrior 60")), "Health per 5 sec. elixirs"), "warriors regenerate too")
        T.ok(not Pick(Bo:Picks(Bo:Context("warrior 60")), "Mana per 5 sec. elixirs"), "but have no mana")
        -- Elixir of Brute Force: Strength and Stamina
        local sta = Pick(picks, "Stamina elixirs")
        local inSta = sta and sta.best[1] == 13453
        for _, r in ipairs(sta and sta.alts or {}) do if r[1] == 13453 then inSta = true end end
        T.ok(inSta, "Brute Force among the Stamina elixirs")
        local fam = Bo:FamilyOf("item:13453")
        T.eq(fam.label, "Strength elixirs", "its own family stays Strength")
        local twice = 0
        for _, c in ipairs(Bo:Candidates(ctx)) do
            if c.r[1] == 13453 then twice = twice + 1 end
        end
        T.ok(twice <= 1, "the set counts it once")
        -- head and leg enchants from quests: Arcanums and the Zandalar idol
        local found = {}
        for _, pk in ipairs(picks) do
            found[pk.best[1]] = pk
            for _, r in ipairs(pk.alts) do found[r[1]] = pk end
        end
        T.ok(found[19786], "Vodouisant's Vigilant Embrace, the shaman idol")
        T.ok(not found[19782], "not the warrior idol")
        T.ok(found[11648], "Lesser Arcanum of Voracity (Intellect)")
        T.ok(Bo.BoundEnchant(Bo:FamilyOf("item:11648").members[1]), "bound")
        -- the plan suggests them for head and legs at every spending level
        for _, tier in ipairs({ "budget", "value", "max" }) do
            local up = Bo:BuildUpgrades(ctx, tier)
            local head, legs
            for _, c in ipairs(up.picks) do
                if c.slot == "s1" then head = c end
                if c.slot == "s128" then legs = c end
            end
            T.ok(head and head.bound and legs and legs.bound, tier .. ": a quest enchant for head and legs")
            local unpriced = 0
            for _, c in ipairs(up.picks) do if not c.price and not c.bound then unpriced = unpriced + 1 end end
            T.eq(up.missing, unpriced, tier .. ": quest enchants are not counted as unpriced")
        end
        -- not before their quest's level (the Arcanums need no level themselves)
        local low = Bo:BuildUpgrades(Bo:Context("shaman 30"), "max")
        for _, c in ipairs(low.picks) do
            T.ok(not c.bound or c.r[1] ~= 11648, "no Lesser Arcanum at 30")
        end
    end)

    T.test("boosts: Juju and Blasted Lands buffs, Dragonbreath Chili, Arcanum of Rapidity", function()
        local S = T.Login({ class = "WARRIOR", level = 60 })
        local Bo = S.ns.Boosts
        local ctx = Bo:Context("")
        local picks = Bo:Picks(ctx)
        local function Has(label, id)
            local pk = Pick(picks, label)
            if not pk then return false end
            if pk.best[1] == id then return true end
            for _, r in ipairs(pk.alts) do if r[1] == id then return true end end
            return false
        end
        T.ok(Has("Strength elixirs", 12451), "Juju Power")
        local roids = Bo:FamilyOf("item:8410")
        T.ok(roids and roids.label == "Strength elixirs", "R.O.I.D.S. with the Strength elixirs")
        T.ok(Has("Attack Power elixirs", 12460), "Juju Might")
        T.ok(Pick(picks, "Fire breath food") and Pick(picks, "Fire breath food").best[1] == 12217, "Dragonbreath Chili")
        T.ok(not Pick(Bo:Picks(Bo:Context("mage 60")), "Fire breath food"), "melee only")
        local fam = Bo:FamilyOf("item:18329")
        T.ok(fam and fam.stat == 36, "Arcanum of Rapidity is haste")
        -- farmed buffs make the set at Max, not at Budget
        local function InSet(tier, id)
            for _, c in ipairs(Bo:BuildSet(ctx, tier).picks) do if c.r[1] == id then return c end end
        end
        local earned
        for _, c in ipairs(Bo:BuildSet(ctx, "max").picks) do if c.earned then earned = c end end
        T.ok(earned, "a farmed buff at Max")
        T.ok(not InSet("budget", 12451) and not InSet("budget", 8410), "none at Budget")
    end)

    T.test("boosts: alcohol is its own slot beside Well Fed food", function()
        local S = T.Login({
            class = "WARRIOR", level = 60,
            globals = { Auctionator = (FakeAuctionator({ [21151] = 2991 })) },
        })
        local Bo = S.ns.Boosts
        for _, id in ipairs({ 20709, 21114, 21151, 18269 }) do
            local fam = Bo:FamilyOf("item:" .. id)
            T.ok(fam and fam.label == "Stamina drinks", "drink " .. id)
            T.eq(Bo.ExGroups(fam)[1], "drink")
        end
        T.eq(Bo:FamilyOf("item:18284").label, "Spirit drinks")
        local ctx = Bo:Context("")
        T.eq(Pick(Bo:Picks(ctx), "Stamina drinks").best[1], 21151, "Black Label is the strongest")
        local slots = {}
        for _, c in ipairs(Bo:BuildSet(ctx, "luxury").picks) do slots[c.slot] = c.r[1] end
        T.eq(slots.drink, 21151, "in the set")
        T.ok(slots.food and slots.food ~= 21151, "next to the food")
    end)

    T.test("boosts: quest enchants grouped by where they come from", function()
        local S = T.Login({ class = "WARRIOR", level = 60 })
        local items = {
            [11645] = { questRewards = { 4501 } }, [11643] = { questRewards = { 4502 } },
            [19782] = { questRewards = { 8100 } }, [11733] = { name = "Libram of Voracity" },
            [11734] = { name = "Libram of Tenacity" }, [19719] = { name = "Primal Hakkari Bindings" },
        }
        S.env.ItemDB = {
            Get = function(id, key) return items[id] and items[id][key] end,
            GetAllIds = function() return { 11645, 11643, 19782 } end,
        }
        local quests = {
            [4501] = { name = "Libram of Voracity", questLevel = 50, requiredLevel = 50,
                startedBy = { { 9836 } }, objectives = { nil, nil, { { 11733 } } } },
            [4502] = { name = "Libram of Tenacity", questLevel = 50, requiredLevel = 50,
                startedBy = { { 9836 } }, objectives = { nil, nil, { { 11734 } } } },
            [8100] = { name = "Presence of Might", questLevel = 60, requiredLevel = 58,
                startedBy = { { 15070 } }, requiredMinRep = { 270, 21000 }, objectives = { nil, nil, { { 19719 } } } },
        }
        S.env.QuestDB = { Get = function(id, key) return quests[id] and quests[id][key] end }
        local npcs = { [9836] = { name = "Mathredis Firestar" }, [15070] = { name = "Vinchaxa" } }
        S.env.NpcDB = { Get = function(id, key) return npcs[id] and npcs[id][key] end }
        S.Slash("/pedia", "boosts")
        S.ns.Open("boosts:armor")
        S.Advance(1)
        local head = FindSection(S, "Head enchant")
        T.ok(head, "a head enchant section")
        local text = SectionText(head)
        local lib, zan = text:find("From Mathredis Firestar", 1, true), text:find("From Zandalar Tribe, Revered", 1, true)
        T.ok(lib and zan, "a heading per source: " .. text)
        T.ok(text:find("Libram of Voracity", 1, true) and text:find("Primal Hakkari Bindings", 1, true),
            "what each quest wants you to bring")
    end)

    T.test("sources: WoW Forever quest rewards QuestieDB does not link", function()
        local S = T.Login({ class = "WARRIOR", level = 60 })
        local items = { [275688] = { name = "Power Recycler" }, [118] = { questRewards = { 7 } } }
        S.env.ItemDB = { Get = function(id, key) return items[id] and items[id][key] end }
        local quests = {
            [92011] = { name = "Rubble Rummage", questLevel = 58, requiredLevel = 54 },
            [92109] = { name = "My First Alchemy Set", questLevel = 10, requiredLevel = 10 },
            [7] = { name = "Kobold Camp Cleanup", questLevel = 4, requiredLevel = 2 },
        }
        S.env.QuestDB = { Get = function(id, key) return quests[id] and quests[id][key] end }
        local src = S.ns.GetSources(275688)
        T.eq(#src.quests, 1, "one quest gives the Power Recycler")
        T.eq(src.quests[1].name, "Rubble Rummage", "from Wowhead's Forever quest list")
        local names = {}
        for _, q in ipairs(S.ns.RewardQuests(118)) do names[#names + 1] = q.name end
        table.sort(names)
        T.eq(table.concat(names, ","), "Kobold Camp Cleanup,My First Alchemy Set", "Questie's own quests kept")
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
    T.test("required for quests: an item the quest hands you (Sealed Blood Container)", function()
        local S = T.Login()
        local quests = { [8922] = { name = "A Supernatural Device", questLevel = 60, sourceItemId = 21985 } }
        S.env.ItemDB = { Get = function() return nil end }
        S.env.QuestDB = {
            Get = function(id, key) return quests[id] and quests[id][key] end,
            GetAllIds = function() return { 8922 } end,
        }
        S.ns.StartQuestScan()
        S.Advance(1)
        S.Slash("/pedia", "")
        S.ns.Open("item:21985")
        S.Advance(1)
        local sec = FindSection(S, "Required for quests")
        T.ok(sec and SectionText(sec):find("A Supernatural Device", 1, true), "shows the quest it is for")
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
        -- Questie's own quest links ("[[58] Of Lost Honor]")
        S.Advance(1)
        S.env.SetItemRef("questie:306:Player-1-0001", "[[58] Of Lost Honor]", "LeftButton")
        T.eq(S.ns.UI.stack[S.ns.UI.pos], "quest:306", "Questie chat link opens it")
    end)
    T.test("faction pages: Alt-click a reputation row for the items it unlocks", function()
        local S = T.Login()
        S.env.IsAltKeyDown = function() return true end
        S.env.C_Reputation = {
            GetFactionDataByID = function(id)
                if id == 529 then
                    return { name = "Argent Dawn", reaction = 6, currentStanding = 14641,
                        currentReactionThreshold = 9000, nextReactionThreshold = 21000 }
                end
            end,
            GetFactionDataByIndex = function(i) if i == 2 then return { factionID = 529 } end end,
        }
        -- a newer client's row keeps the faction in its data
        local row = { elementData = { factionID = 529 }, GetParent = function() end }
        S.mouseFoci = { { GetParent = function() return row end } }
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        local UI = S.ns.UI
        T.eq(UI.stack[UI.pos], "faction:529", "reputation row opens the faction")
        T.eq(UI.hdrName._text, "Argent Dawn", "faction name")
        T.ok(UI.hdrSub._text:find("Honored", 1, true) and UI.hdrSub._text:find("5641 / 12000", 1, true),
            "your standing and progress")
        local sec = FindSection(S, "Needs this reputation")
        T.ok(sec, "items section")
        local text = SectionText(sec)
        T.ok(text:find("Revered", 1, true), "items grouped by standing")
        T.ok(text:find("(you have it)", 1, true), "standings you have are marked")
        -- trade factions: their vendors, listed by hand (Merchant's Favor goods need no standing)
        local npcs = { [256389] = { name = "Tamelyn Aldridge" }, [256729] = { name = "Nina Surefire" } }
        S.env.NpcDB = { Get = function(id, key) return npcs[id] and npcs[id][key] end }
        S.env.ItemDB = { Get = function() return nil end }
        S.ns.Open("faction:2586")
        S.Advance(1)
        local vend = FindSection(S, "Vendors")
        T.ok(vend, "trade faction has a Vendors section")
        local vt = SectionText(vend)
        T.ok(vt:find("Tamelyn Aldridge", 1, true) and vt:find("Nina Surefire", 1, true), "its vendors are listed")
        T.ok(vend.areas[1] and vend.areas[1]._shown, "vendor rows open the vendor's page")
        -- and what they sell, once the items are read
        local sold = { [2589] = { 256729 }, [2592] = { 256729 } }
        S.env.ItemDB = {
            Get = function(id, key) if key == "vendors" then return sold[id] end end,
            GetAllIds = function() return { 2589, 2592 } end,
        }
        S.ns.Open("faction:529")
        S.ns.Open("faction:2586")
        S.Advance(1)
        S.Advance(1)
        local sale = FindSection(S, "For sale")
        T.ok(sale and SectionText(sale):find("Nina Surefire", 1, true), "goods grouped by vendor")
        T.ok(sale.title._text:find("(2)", 1, true), "both items for sale")
        S.Advance(1)
        -- an older client's row: the index in the list, by the bar's name
        S.Advance(1)
        S.ns.Open("item:2589")
        S.Advance(1)
        local bar = { index = 2, GetName = function() return "ReputationBar3" end, GetParent = function() end }
        S.mouseFoci = { bar }
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "faction:529", "old-style reputation bar opens it too")
    end)
    T.test("alt-click chat links through the chat frame's own click script", function()
        local chat = { _scripts = {} }
        function chat:HookScript(name, fn) self._scripts[name] = fn end
        local S = T.Login({ globals = { ChatFrame1 = chat } })
        S.env.IsAltKeyDown = function() return true end
        local click = chat._scripts.OnHyperlinkClick
        T.ok(click, "chat frame click hooked")
        click(chat, "questie:307:Player-1-0001", "[Lost]", "LeftButton")
        T.eq(S.ns.UI.stack[S.ns.UI.pos], "quest:307", "quest opens from the chat frame")
        -- the same click also reaching SetItemRef opens it once, not twice
        local depth = #S.ns.UI.stack
        S.env.SetItemRef("questie:307:Player-1-0001", "[Lost]", "LeftButton")
        T.eq(#S.ns.UI.stack, depth, "one click, one page")
        S.Advance(1)
        click(chat, "item:2589", "|cffffffff|Hitem:2589|h[Linen Cloth]|h|r", "LeftButton")
        T.ok(tostring(S.ns.UI.stack[S.ns.UI.pos]):find("item:2589"), "item opens from the chat frame")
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

    T.test("plan: enchants and potions follow the spending level, rage potions for warriors", function()
        local A = FakeAuctionator({
            -- enchanting materials: the formulas cost their reagents
            [14344] = 30000, [12811] = 20000, [16204] = 500, [16203] = 4000, [11178] = 2000,
            [11177] = 1500, [16202] = 1000, [11176] = 300, [11175] = 1000, [11174] = 300,
            [5631] = 50, [5633] = 800, [13442] = 3000, -- rage potions
            [13446] = 2500,   -- Major Healing Potion
            [13444] = 2000,   -- Major Mana Potion: not for a warrior
        })
        local S = T.Login({ class = "WARRIOR", level = 60, globals = { Auctionator = A } })
        local Bo = S.ns.Boosts
        S.ns.db.boosts.tier = "max"
        S.Slash("/pedia", "boosts")
        S.Advance(1)
        T.ok(not FindSection(S, "How it works"), "no How it works note")
        local up = FindSection(S, "Enchants and upgrades")
        T.ok(up, "enchants on the plan")
        local text = SectionText(up)
        -- the formulas, never the "PTR Only" enchant scrolls (item IDs 273xxx)
        local function Slots(set)
            local by = {}
            for _, c in ipairs(set.picks) do
                by[c.slot] = c
                T.ok(c.r.spell or c.bound or c.r[1] < 273000 or c.r[1] > 274000, "no PTR scroll: " .. c.r[1])
            end
            return by
        end
        local maxBy = Slots(Bo:BuildUpgrades(Bo:Context(""), "max"))
        T.ok(maxBy.s32 and maxBy.s32.r.spell and maxBy.s32.price, "max: a priced glove formula")
        T.ok(maxBy.wperm and maxBy.wperm.r.spell, "max: a weapon formula")
        T.ok(text:find("quest", 1, true), "quest enchants on the plan")
        local pots = SectionText(FindSection(S, "Potions"))
        T.ok(pots:find("Rage", 1, true), "a rage row for warriors")
        T.ok(pots:find("Mighty Rage Potion", 1, true), "max: the strongest rage potion")
        T.ok(pots:find("Major Healing Potion", 1, true), "a healing potion")
        T.ok(not pots:find("Mana Potion", 1, true), "no mana potion for a warrior")

        T.Pick(S, Bo.tierDrop, "Budget")
        text = SectionText(FindSection(S, "Enchants and upgrades"))
        local budgetBy = Slots(Bo:BuildUpgrades(Bo:Context(""), "budget"))
        for _, c in pairs(budgetBy) do
            T.ok(c.bound or (c.price and c.price <= 8 * 60 * 60), "budget: each under 2.9g")
        end
        T.ok(not (budgetBy.s32 and maxBy.s32 and budgetBy.s32.price > maxBy.s32.price), "budget: no dearer gloves")
        pots = SectionText(FindSection(S, "Potions"))
        T.ok(pots:find("Mighty Rage Potion", 1, true), "budget: 30s is cheap at level 60")

        local set = Bo:BuildUpgrades(Bo:Context("warrior 20"), "budget")
        for _, c in ipairs(set.picks) do T.ok(c.price <= 8 * 20 * 20, "budget at 20 keeps each under 32s") end
        local low = Bo:BuildPotions(Bo:Context("warrior 20"), "budget")
        for _, c in ipairs(low) do T.ok(c.r[1] ~= 13442, "no Mighty Rage Potion at level 20") end

        -- casters get mana potions, no rage
        local mage = Bo:BuildPotions(Bo:Context("mage 60"), "max")
        local labels = {}
        for _, c in ipairs(mage) do labels[c.label] = c.r[1] end
        T.ok(labels.Mana, "mage: a mana potion")
        T.ok(not labels.Rage, "mage: no rage potion")
        -- the scan prices the enchant scrolls and the rage potions
        local scan = {}
        for _, id in ipairs(Bo:ScanItems()) do scan[id] = true end
        T.ok(scan[13442] and not scan[273623], "scan includes rage potions, no PTR enchant scrolls")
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
    T.test("creature pages: Alt-click a mob or its unit frame for its loot", function()
        local S = T.Login()
        local items = {
            [2589] = { npcDrops = { 46 } },                -- Linen Cloth
            [159] = { npcDrops = { 46 }, vendors = { 7 } }, -- Refreshing Spring Water
            [4536] = { vendors = { 7 } },                  -- Shiny Red Apple
        }
        S.env.ItemDB = {
            Get = function(id, key) return items[id] and items[id][key] end,
            GetAllIds = function() return { 159, 2589, 4536 } end,
        }
        local npcs = {
            [46] = { name = "Murloc Forager", minLevel = 9, maxLevel = 10, questStarts = { 501 } },
            [7] = { name = "Innkeeper Test", minLevel = 30, subName = "Innkeeper", friendlyToFaction = "AH" },
        }
        S.env.NpcDB = { Get = function(id, key) return npcs[id] and npcs[id][key] end }
        S.env.QuestDB = { Get = function(id, key)
            if id == 501 then return ({ name = "Fins Wanted", questLevel = 9 })[key] end
        end }
        S.env.IsAltKeyDown = function() return true end

        -- Alt + Left-Click on a mob in the world
        S.units.mouseover = { guid = "Creature-0-1-2-3-46-0000ABCD" }
        S.mouseFoci = { S.env.WorldFrame }
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        local UI = S.ns.UI
        T.eq(UI.stack[UI.pos], "npc:46", "creature page open")
        T.eq(UI.hdrName._text, "Murloc Forager", "name in the header")
        T.ok(UI.hdrSub._text:find("Level 9-10", 1, true), "level in the header")
        local drops = FindSection(S, "Drops")
        T.ok(drops and drops.title._text:find("(2)", 1, true), "two drops after the loot scan")
        local shown = {}
        for _, b in ipairs(drops.slots) do if b._shown then shown[b.link] = true end end
        T.ok(shown["item:2589"] and shown["item:159"], "Linen Cloth and Spring Water")
        T.ok(not FindSection(S, "Sells"), "sells nothing")
        local q = FindSection(S, "Starts quests")
        T.ok(q and SectionText(q):find("Fins Wanted", 1, true), "the quest it starts")

        -- a player is not a creature
        S.units.mouseover = { guid = "Player-1-0ABC", player = true }
        S.Advance(1)
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "npc:46", "no page for players")

        -- the target frame: a vendor lists what it sells
        S.units.mouseover = nil
        S.units.target = { guid = "Creature-0-1-2-3-7-0000BEEF" }
        local frame = S.env.CreateFrame("Button", "TargetFrame", S.env.UIParent)
        frame.unit = "target"
        S.mouseFoci = { frame }
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "npc:7", "target frame opens the target")
        T.ok(UI.hdrSub._text:find("<Innkeeper>", 1, true), "title in the header")
        local sells = FindSection(S, "Sells")
        T.ok(sells and sells.title._text:find("(2)", 1, true), "sells two items")
        T.ok(not FindSection(S, "Drops"), "no empty Drops section for a vendor")

        -- in combat the game hides who the target is: a note, no error
        S.units.target = { guid = S.SECRET, creatureID = S.SECRET }
        local said = {}
        S.env.print = function(...) said[#said + 1] = table.concat({ ... }, " ") end
        S.Advance(1)
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "npc:7", "page unchanged")
        T.ok(said[1] and said[1]:find("hides which creature", 1, true), "says the creature is hidden")
        -- UnitCreatureID is used when it answers
        S.units.target = { guid = S.SECRET, creatureID = 46 }
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "npc:46", "creature ID without the GUID")

        -- the item page links back: Dropped by row opens the creature
        S.ns.Open("item:2589")
        S.Advance(1)
        local by = FindSection(S, "Dropped by")
        T.ok(by and by.areas[1] and by.areas[1]._shown, "creature row is clickable")
        by.areas[1]._scripts.OnClick(by.areas[1])
        S.Advance(1)
        T.eq(UI.stack[UI.pos], "npc:46", "row opens the creature page")

        -- target-and-skull button on the Dropped by row
        S.ns.Open("item:2589")
        S.Advance(1)
        by = FindSection(S, "Dropped by")
        local tb = by.tbtns and by.tbtns[1]
        T.ok(tb and tb._shown, "creature row has a target button")
        tb._scripts.OnEnter(tb)
        local o = S.env.RonisItemPediaTargetButton
        T.ok(o and o._shown, "secure button moves over it")
        local name = tb.row.name
        T.eq(o:GetAttribute("macrotext"), "/cleartarget\n/targetexact " .. name .. "\n/tm [exists] 8"
            .. "\n/run RonisItemPedia_TargetMissing(\"" .. name .. "\")", "macro targets and marks")
        -- nothing targeted: says so; a hidden (secret) answer: stays quiet
        local said = {}
        S.env.print = function(...) said[#said + 1] = table.concat({ ... }, " ") end
        S.units.target = nil
        S.env.RonisItemPedia_TargetMissing(name)
        T.ok(said[1] and said[1]:find("not close enough", 1, true), "says when not found")
        S.units.target = { name = name }
        S.env.RonisItemPedia_TargetMissing(name)
        T.eq(#said, 1, "quiet when found")
        -- in combat the secure button is not moved
        o:Hide()
        S.inCombat = true
        tb._scripts.OnEnter(tb)
        T.ok(not o._shown, "not moved in combat")
        S.inCombat = false
    end)
    T.test("creature pages: objective of quests, quest items, own and common loot", function()
        local S = T.Login()
        local many = {}
        for k = 1, 30 do many[k] = 1000 + k end
        many[31] = 46
        local items = {
            [2589] = { npcDrops = many },         -- Linen Cloth: common loot
            [5784] = { npcDrops = { 46, 47 } },   -- Slimy Murloc Scale: its own loot
            [730] = { npcDrops = { 46 } },        -- Murloc Eye: a quest wants it
        }
        S.env.ItemDB = {
            Get = function(id, key) return items[id] and items[id][key] end,
            GetAllIds = function() return { 730, 2589, 5784 } end,
        }
        S.env.NpcDB = { Get = function(id, key)
            if id == 46 then return ({ name = "Murloc Forager", minLevel = 9 })[key] end
        end }
        local quests = {
            [601] = { name = "Murloc Menace", questLevel = 9, objectives = { { { 46, 10 } } } },
            [602] = { name = "Eyes Wanted", questLevel = 10, objectives = { nil, nil, { { 730, 8 } } } },
        }
        S.env.QuestDB = {
            Get = function(id, key) return quests[id] and quests[id][key] end,
            GetAllIds = function() return { 601, 602 } end,
        }
        S.ns.StartQuestScan()
        S.Advance(1)
        S.Slash("/pedia", "")
        S.ns.Open("npc:46")
        S.Advance(1)
        local function Plain(x) return (x:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        local obj = FindSection(S, "Objective of")
        T.ok(obj, "Objective of section")
        local text = Plain(SectionText(obj))
        T.ok(text:find("Kill:  [9] Murloc Menace", 1, true), "kill objective: " .. text)
        T.ok(text:find("Loot Murloc Eye:", 1, true) and text:find("Eyes Wanted", 1, true), "loot objective")
        local drops = FindSection(S, "Drops")
        T.ok(drops and drops.title._text:find("(3)", 1, true), "three drops")
        local dt = Plain(SectionText(drops))
        local qi, own, common = dt:find("Quest items", 1, true), dt:find("Its own loot", 1, true), dt:find("Common loot", 1, true)
        T.ok(qi and own and common and qi < own and own < common, "three groups in order: " .. dt)
        local tips = {}
        for _, b in ipairs(drops.slots) do if b._shown then tips[b.link] = b.extra or "" end end
        T.ok(tips["item:730"]:find("For Eyes Wanted", 1, true), "quest item says its quest")
        T.ok(tips["item:2589"]:find("Dropped by 31 creatures", 1, true), "common loot says how many drop it")
    end)
    T.test("quest pages: how many items to bring", function()
        local S = T.Login()
        S.env.ItemDB = { Get = function() return nil end }
        local quests = {
            [801] = { name = "Cloth Run", questLevel = 5, objectives = { nil, nil, { { 2589 } } } },
            [802] = { name = "Said in Text", questLevel = 5, objectives = { nil, nil, { { 2589 } } },
                objectivesText = { "Bring 12 Linen Cloth to me." } },
        }
        S.env.QuestDB = { Get = function(id, key) return quests[id] and quests[id][key] end }
        local onQuest = { [801] = true }
        S.env.C_QuestLog.IsOnQuest = function(q) return onQuest[q] or false end
        S.env.C_QuestLog.GetQuestObjectives = function(q)
            if q == 801 then return { { type = "item", text = "Linen Cloth: 3/10", numRequired = 10, numFulfilled = 3 } } end
        end
        local function BringCount()
            local sec = FindSection(S, "Objectives")
            for _, b in ipairs(sec.slots) do
                if b._shown and b.link == "item:2589" then return b.count._text end
            end
        end
        S.Slash("/pedia", "")
        S.ns.Open("quest:801")
        S.Advance(1)
        T.eq(BringCount(), "3/10", "taken quest: have / need from the quest log")
        -- turned in: the number seen in the log is kept
        onQuest[801] = nil
        S.ns.Open("quest:802")
        S.Advance(1)
        T.eq(BringCount(), "12", "number from the objective text")
        S.ns.Open("quest:801")
        S.Advance(1)
        T.eq(BringCount(), "10", "number remembered from the quest log")
    end)
    T.test("quest pages: rewards before the objectives", function()
        local S = T.Login()
        local items = { [2589] = { questRewards = { 701 } }, [159] = { questRewards = { 701 } } }
        S.env.ItemDB = {
            Get = function(id, key) return items[id] and items[id][key] end,
            GetAllIds = function() return { 159, 2589 } end,
        }
        S.env.QuestDB = { Get = function(id, key)
            if id == 701 then
                return ({ name = "Paid in Cloth", questLevel = 5, objectivesText = { "Do it." },
                    reputationReward = { { 72, 250 } } })[key]
            end
        end }
        S.env.C_Reputation = { GetFactionDataByID = function(id) if id == 72 then return { name = "Stormwind" } end end }
        S.Slash("/pedia", "")
        S.ns.Open("quest:701")
        S.Advance(1)
        local UI = S.ns.UI
        local order = {}
        for i = 1, UI.nsec do order[#order + 1] = UI.sections[i].title._text end
        local rewards = FindSection(S, "Rewards")
        T.ok(rewards, "Rewards section")
        local ri, oi
        for i, title in ipairs(order) do
            if title == "Rewards" then ri = i elseif title == "Objectives" then oi = i end
        end
        T.ok(ri and oi and ri < oi, "rewards before objectives: " .. table.concat(order, ", "))
        local shown = {}
        for _, b in ipairs(rewards.slots) do if b._shown then shown[b.link] = true end end
        T.ok(shown["item:2589"] and shown["item:159"], "both reward items")
        T.ok(SectionText(rewards):find("reputation with Stormwind", 1, true), "reputation")
    end)
end
