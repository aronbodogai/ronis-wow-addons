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
end
