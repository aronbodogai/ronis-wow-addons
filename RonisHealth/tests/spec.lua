-- Specs for Roni's Health. Each login is a fresh mocked client session;
-- saved variables are carried between sessions like the real client does.
return function(T)
    local test, eq, ok, contains = T.test, T.eq, T.ok, T.contains
    local MIN = 60

    local function Click(btn) btn:Click() end
    local function Card(S, kind) return T.Card(S, kind) end

    -----------------------------------------------------------------------
    -- Timing
    -----------------------------------------------------------------------
    test("eye reminder shows after 20 minutes of play, not before", function()
        local S = T.Login()
        S.Advance(20 * MIN - 3)
        ok(not T.Shown(S, "eye"), "eye card hidden at 19:57")
        S.Advance(4)
        ok(T.Shown(S, "eye"), "eye card shown at 20:01")
        ok(not T.Shown(S, "squat"), "squat card not yet")
        eq(#S.sounds, 1, "one sound")
        eq(S.flashes, 1, "taskbar flash")
    end)

    test("squat reminder shows after 40 minutes and stacks under the eye card", function()
        local S = T.Login()
        S.Advance(40 * MIN + 2)
        ok(T.Shown(S, "eye"), "eye card still waiting")
        ok(T.Shown(S, "squat"), "squat card shown")
        local p = Card(S, "squat")._points[1]
        ok(p[5] < 0, "squat card placed below the eye card")
        eq(Card(S, "squat").title:GetText(), "Squat break: 8-10 squats")
        eq(Card(S, "squat").reason:GetText(), "40 min of play since your last squat break.")
    end)

    test("an open reminder stops its own clock until answered", function()
        local S = T.Login()
        S.Advance(20 * MIN + 2)
        S.Advance(30 * MIN) -- left on screen for half an hour
        ok(T.Shown(S, "eye"), "still showing")
        Click(Card(S, "eye").skip)
        ok(not T.Shown(S, "eye"), "skipped")
        S.Advance(20 * MIN - 5)
        ok(not T.Shown(S, "eye"), "full interval after skipping")
        S.Advance(6)
        ok(T.Shown(S, "eye"), "back after 20 more minutes")
    end)

    -----------------------------------------------------------------------
    -- Card buttons
    -----------------------------------------------------------------------
    test("eye Start counts 20 seconds down, then counts the break", function()
        local S = T.Login()
        S.Advance(20 * MIN + 2)
        local c = Card(S, "eye")
        eq(c.primary:GetText(), "Start 20 s")
        Click(c.primary)
        ok(not c.primary:IsEnabled(), "button locked while counting")
        S.Advance(5)
        eq(c.primary:GetText(), "Look away... 15")
        ok(T.Shown(S, "eye"), "still showing during countdown")
        S.Advance(16)
        ok(not T.Shown(S, "eye"), "closed after 20 s")
        eq(S.ns.db.stats.today.eye, 1, "eye break counted")
        eq(S.sounds[#S.sounds], 8960, "finish sound")
    end)

    test("input during the eye countdown adds 2 seconds, never past 20", function()
        local S = T.Login()
        S.Advance(20 * MIN + 2)
        local c = Card(S, "eye")
        Click(c.primary)
        contains({ c.why:GetText() }, "adds 2 seconds")
        S.Advance(5)
        eq(c.primary:GetText(), "Look away... 15")
        S.Key("W")
        S.Advance(1)
        eq(c.primary:GetText(), "Look away... 17 (+2)", "key press")
        S.Key("A"); S.Key("S"); S.Key("D")
        S.Advance(1)
        eq(c.primary:GetText(), "Look away... 19 (+2)", "once per second at most")
        S.SetCursor(200, 0)
        S.Advance(1)
        eq(c.primary:GetText(), "Look away... 20 (+2)", "cursor move, capped at 20")
        S.SetCursor(205, 3)
        S.Advance(1)
        eq(c.primary:GetText(), "Look away... 19", "a nudge of the mouse is not input")
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        S.Advance(1)
        eq(c.primary:GetText(), "Look away... 20 (+2)", "mouse click")
        S.Move()
        S.Advance(1)
        eq(c.primary:GetText(), "Look away... 20 (+2)", "walking")
        S.Advance(20)
        ok(not T.Shown(S, "eye"), "done after 20 quiet seconds")
        eq(S.ns.db.stats.today.eye, 1)
        -- the watcher stops with the card
        local before = #S.frames
        S.Key("W")
        S.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        eq(#S.frames, before)
    end)

    test("squat Done records the reps", function()
        local S = T.Login()
        S.ns.SetLevel("strong")
        S.Advance(40 * MIN + 2)
        Click(Card(S, "squat").primary)
        ok(not T.Shown(S, "squat"), "closed")
        eq(S.ns.db.stats.today.squat, 1)
        eq(S.ns.db.stats.today.reps, 13, "the bottom of the 13-15 range")
        eq(S.ns.db.stats.total.reps, 13)
    end)

    test("snooze brings the reminder back after the snooze time", function()
        local S = T.Login()
        S.Advance(20 * MIN + 2)
        eq(Card(S, "eye").snooze:GetText(), "Snooze 5 min")
        Click(Card(S, "eye").snooze)
        S.Advance(5 * MIN - 3)
        ok(not T.Shown(S, "eye"), "quiet during snooze")
        S.Advance(4)
        ok(T.Shown(S, "eye"), "back after 5 minutes")
    end)

    test("More shows the longer explanation and grows the card", function()
        local S = T.Login()
        S.Slash("/health", "eye")
        local c = Card(S, "eye")
        ok(not c.more:IsShown(), "explanation hidden at first")
        local h = c:GetHeight()
        Click(c.moreButton)
        ok(c.more:IsShown(), "explanation shown")
        ok(c:GetHeight() > h + 100, "card grew")
        eq(c.moreButton:GetText(), "Less")
        Click(c.moreButton)
        ok(not c.more:IsShown(), "hidden again")
        eq(c:GetHeight(), h, "back to its size")
    end)

    -----------------------------------------------------------------------
    -- When not to interrupt
    -----------------------------------------------------------------------
    test("a reminder due in combat waits until combat ends", function()
        local S = T.Login()
        S.Advance(19 * MIN)
        S.SetCombat(true)
        S.Advance(5 * MIN)
        ok(not T.Shown(S, "eye"), "no card in combat")
        contains(S.ns.StatusLines(), "waiting until combat ends")
        S.SetCombat(false)
        S.Advance(4)
        ok(not T.Shown(S, "eye"), "not right after the fight")
        contains(S.ns.StatusLines(), "waiting for a calm moment")
        S.Advance(12)
        ok(T.Shown(S, "eye"), "shown once things are calm")
    end)

    test("an open card steps aside when a fight starts and returns after", function()
        local S = T.Login()
        S.Advance(20 * MIN + 2)
        ok(T.Shown(S, "eye"))
        S.SetCombat(true)
        ok(not T.Shown(S, "eye"), "hidden in combat")
        S.Advance(MIN)
        S.SetCombat(false)
        S.Advance(16)
        ok(T.Shown(S, "eye"), "back after combat")
    end)

    -----------------------------------------------------------------------
    -- Dungeons and raids
    -----------------------------------------------------------------------
    local function Buttons(card)
        local out = {}
        for _, b in ipairs(card.buttons) do out[#out + 1] = b:GetText() end
        return table.concat(out, ", ")
    end

    test("reminders are held inside a dungeon and summed up after leaving", function()
        local S = T.Login()
        S.SetInstance("party", "The Deadmines")
        S.Advance(50 * MIN)
        ok(not T.Shown(S, "eye") and not T.Shown(S, "squat"), "nothing pops up inside")
        contains(S.ns.StatusLines(), "held in The Deadmines, 2 missed so far")
        S.SetInstance(nil)
        S.Advance(2)
        ok(T.Shown(S, "summary"), "summary after leaving")
        ok(not T.Shown(S, "eye") and not T.Shown(S, "squat"), "one summary, not a pile of cards")
        local c = Card(S, "summary")
        eq(c.title:GetText(), "Back from The Deadmines")
        eq(c.action:GetText(), "You were inside for 50 min and missed 2 eye breaks and 1 squat break.")
        eq(Buttons(c), "Eye break now, Squat break now, Dismiss")
        eq(S.ns.db.stats.today.missed, 3, "missed breaks in the stats")
        Click(c.eyeButton)
        ok(T.Shown(S, "eye"), "eye card opened")
        ok(T.Shown(S, "summary"), "summary stays for the squat break")
        Click(c.squatButton)
        ok(T.Shown(S, "squat"), "squat card opened")
        ok(not T.Shown(S, "summary"), "summary closes once every break is opened")
    end)

    test("leaving restarts the missed reminders' clocks", function()
        local S = T.Login()
        S.SetInstance("raid", "Molten Core")
        S.Advance(25 * MIN)
        S.SetInstance(nil)
        S.Advance(2)
        local c = Card(S, "summary")
        eq(c.action:GetText(), "You were inside for 25 min and missed 1 eye break.")
        eq(Buttons(c), "Eye break now, Dismiss")
        Click(c.dismiss)
        ok(not T.Shown(S, "summary"), "dismissed")
        S.Advance(20 * MIN - 5)
        ok(not T.Shown(S, "eye"), "a full 20 minutes after leaving")
        S.Advance(6)
        ok(T.Shown(S, "eye"), "then the eye reminder")
    end)

    test("a short run with nothing missed shows no summary", function()
        local S = T.Login()
        S.SetInstance("party")
        S.Advance(10 * MIN)
        S.SetInstance(nil)
        S.Advance(5)
        ok(not T.Shown(S, "summary"), "no summary")
        S.Advance(10 * MIN)
        ok(T.Shown(S, "eye"), "eye clock kept running inside: due 20 minutes after login")
    end)

    test("leaving in combat holds the summary until the fight ends", function()
        local S = T.Login()
        S.SetInstance("party")
        S.Advance(21 * MIN)
        S.SetCombat(true)
        S.SetInstance(nil)
        S.Advance(MIN)
        ok(not T.Shown(S, "summary"), "not in combat")
        S.SetCombat(false)
        S.Advance(4)
        ok(T.Shown(S, "summary"), "after combat")
    end)

    test("a /reload inside the dungeon keeps the run", function()
        local S = T.Login()
        S.SetInstance("party", "Wailing Caverns")
        S.Advance(30 * MIN)
        local saved = T.Logout(S)
        local S2 = T.Login({ epoch = S.epoch + S.now + 20 }, saved)
        S2.SetInstance("party", "Wailing Caverns")
        S2.Advance(15 * MIN)
        S2.SetInstance(nil)
        S2.Advance(2)
        local c = Card(S2, "summary")
        ok(T.Shown(S2, "summary"), "summary after the reload")
        eq(c.action:GetText(), "You were inside for 45 min and missed 2 eye breaks and 1 squat break.")
    end)

    test("a turned-off reminder gets no button", function()
        local S = T.Login()
        S.SetInstance("party")
        S.Advance(45 * MIN)
        S.ns.SetEnabled("squat", false)
        S.SetInstance(nil)
        S.Advance(2)
        local c = Card(S, "summary")
        eq(c.action:GetText(), "You were inside for 45 min and missed 2 eye breaks.")
        eq(Buttons(c), "Eye break now, Dismiss")
    end)

    test("with the option off reminders show inside and there is no summary", function()
        local S = T.Login()
        S.ns.db.quietInstances = false
        S.SetInstance("party")
        S.Advance(20 * MIN + 2)
        ok(T.Shown(S, "eye"), "shown in the dungeon")
        Click(Card(S, "eye").skip)
        S.SetInstance(nil)
        S.Advance(5)
        ok(not T.Shown(S, "summary"), "no summary")
    end)

    test("going AFK restarts the eye timer; squats only pause", function()
        local S = T.Login()
        S.Advance(15 * MIN)
        S.SetAFK(true)
        S.Advance(2)
        contains(S.ns.StatusLines(), "Eye breaks %(20%-20%-20%): in 20:00")
        S.Advance(60 * MIN)
        ok(not T.Shown(S, "eye") and not T.Shown(S, "squat"), "nothing while AFK")
        S.SetAFK(false)
        S.Advance(2)
        -- eye starts over from 20 minutes; squat kept its 25 minutes
        S.Advance(20 * MIN - 10)
        ok(not T.Shown(S, "eye"), "eye restarted from 20 minutes")
        S.Advance(25 * MIN - 20 * MIN + 12)
        ok(T.Shown(S, "squat"), "squat after 40 minutes of play")
    end)

    test("an eye card left open when you go AFK goes away", function()
        local S = T.Login()
        S.Advance(20 * MIN + 2)
        ok(T.Shown(S, "eye"))
        S.SetAFK(true)
        S.Advance(2)
        ok(not T.Shown(S, "eye"), "gone")
        eq(S.ns.Stats().today.eye or 0, 0, "not counted as done")
        S.SetAFK(false)
        S.Advance(20 * MIN - 10)
        ok(not T.Shown(S, "eye"), "fresh 20 minutes")
    end)

    test("/health pause and resume", function()
        local S = T.Login()
        S.Slash("/health", "pause 30")
        S.Advance(25 * MIN)
        ok(not T.Shown(S, "eye"), "paused")
        contains(S.ns.StatusLines(), "^Paused for")
        S.Slash("/health", "resume")
        S.Advance(20 * MIN + 2)
        ok(T.Shown(S, "eye"), "running again")
    end)

    -----------------------------------------------------------------------
    -- Saved data
    -----------------------------------------------------------------------
    test("a quick /reload keeps the countdown", function()
        local S = T.Login()
        S.Advance(12 * MIN)
        local saved = T.Logout(S)
        local S2 = T.Login({ epoch = S.epoch + S.now + 30 }, saved)
        S2.Advance(8 * MIN - 5)
        ok(not T.Shown(S2, "eye"), "not early")
        S2.Advance(8)
        ok(T.Shown(S2, "eye"), "due 8 minutes after the reload")
    end)

    test("coming back after a long break starts fresh", function()
        local S = T.Login()
        S.Advance(18 * MIN)
        local saved = T.Logout(S)
        local S2 = T.Login({ epoch = S.epoch + S.now + 3600 }, saved)
        S2.Advance(10 * MIN)
        ok(not T.Shown(S2, "eye"), "full 20 minutes again")
    end)

    test("settings and stats survive relogging and stay inside the limits", function()
        local S = T.Login()
        S.ns.SetLevel("gentle")
        S.ns.SetInterval("squat", 30)
        S.ns.Record("eye")
        local saved = T.Logout(S)
        saved.RonisHealthDB.squat.reps = 99
        saved.RonisHealthDB.eye.interval = 1
        local S2 = T.Login({ epoch = S.epoch + 7200 }, saved)
        local db = S2.ns.db
        eq(db.squat.level, "gentle")
        eq(db.squat.move, "chair")
        eq(db.squat.reps, 20, "reps clamped")
        eq(db.eye.interval, 10, "interval clamped")
        eq(db.squat.interval, 30)
        eq(db.stats.total.eye, 1, "all-time stats kept")
    end)

    test("a new day starts today's stats over", function()
        local S = T.Login()
        S.ns.Record("squat", 10)
        local saved = T.Logout(S)
        local S2 = T.Login({ epoch = S.epoch + 2 * 86400 }, saved)
        eq(S2.ns.db.stats.today.squat, 0)
        eq(S2.ns.db.stats.total.squat, 1)
    end)

    -----------------------------------------------------------------------
    -- Settings
    -----------------------------------------------------------------------
    test("changing the interval keeps the time already played", function()
        local S = T.Login()
        S.Advance(15 * MIN)
        S.ns.SetInterval("eye", 30)
        S.Advance(15 * MIN - 5)
        ok(not T.Shown(S, "eye"), "not before 30 minutes in total")
        S.Advance(8)
        ok(T.Shown(S, "eye"), "due at 30 minutes")
    end)

    test("turning a reminder off hides it and stops it", function()
        local S = T.Login()
        S.Advance(20 * MIN + 2)
        S.ns.SetEnabled("eye", false)
        ok(not T.Shown(S, "eye"))
        S.Advance(60 * MIN)
        ok(not T.Shown(S, "eye"), "stays off")
        contains(S.ns.StatusLines(), "Eye breaks %(20%-20%-20%): off")
    end)

    test("options window: levels set move and reps, steppers obey limits", function()
        local S = T.Login()
        S.Slash("/health", "")
        local win = S.env.RonisHubFrame
        ok(win:IsShown(), "window open")
        local gentle
        for _, f in ipairs(S.frames) do
            if f._type == "Button" and f._parent == S.env.RonisHealthOptions and f:GetText() == "Gentle" then gentle = f end
        end
        ok(gentle, "Gentle button")
        Click(gentle)
        eq(S.ns.db.squat.reps, 5)
        eq(S.ns.db.squat.move, "chair")
        ok(not gentle:IsEnabled(), "chosen level is greyed out")
        S.Slash("/health", "squat")
        eq(Card(S, "squat").title:GetText(), "Squat break: 3-5 chair stands")
        S.Slash("/health", "")
        ok(not win:IsShown(), "toggled closed")
    end)

    test("every level and move has its texts", function()
        local S = T.Login()
        for _, key in ipairs(S.ns.LEVEL_ORDER) do
            local l = S.ns.LEVELS[key]
            ok(l and l.name and l.desc and S.ns.MOVES[l.move], "level " .. key)
            ok(l.reps >= 5 and l.reps <= 20, "level reps in 5-20: " .. key)
        end
        for _, key in ipairs(S.ns.MOVE_ORDER) do
            local m = S.ns.MOVES[key]
            ok(m and m.name and m.unit and m.short and m.how, "move " .. key)
        end
    end)

    test("texts are plain ASCII and avoid overclaiming", function()
        local S = T.Login()
        local all = {}
        local function Add(s) all[#all + 1] = s end
        for _, kind in ipairs({ "eye", "squat" }) do
            local t = S.ns.TEXT[kind]
            Add(t.name); Add(t.why)
            for _, key in ipairs(S.ns.LEVEL_ORDER) do
                S.ns.SetLevel(key)
                Add(t.Title(S.ns.db)); Add(t.Action(S.ns.db)); Add(t.More(S.ns.db))
            end
        end
        Add(S.ns.TEXT.disclaimer)
        for _, l in pairs(S.ns.LEVELS) do Add(l.desc) end
        for _, m in pairs(S.ns.MOVES) do Add(m.short); Add(m.how) end
        for _, s in ipairs(all) do
            ok(not s:find("[\128-\255]"), "non-ASCII character in: " .. s)
            local low = s:lower():gsub("not prevent", "")
            for _, bad in ipairs({ "prevents? eye", "cures?", "proven", "undoes", "blue light damage" }) do
                ok(not low:find(bad), ("overclaim %q in: %s"):format(bad, s))
            end
        end
        -- the eye card asks for a few full blinks, not a count of 20
        ok(not S.ns.TEXT.eye.Action(S.ns.db):find("20 times"), "no blink count")
    end)

    -----------------------------------------------------------------------
    -- Smart timing: natural pauses, calm moments, weekly progression
    -----------------------------------------------------------------------
    test("a flight brings a squat break forward after 30 of its 40 minutes", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(20 * MIN)
        S.TakeFlight("Stormwind", "Sentinel Hill")
        S.Advance(2)
        ok(not T.Shown(S, "squat"), "too early at 20 min")
        S.Land()
        S.Advance(11 * MIN)
        S.TakeFlight("Sentinel Hill", "Lakeshire")
        S.Advance(2)
        ok(T.Shown(S, "squat"), "offered on a flight at 31 min")
        local c = Card(S, "squat")
        contains({ c.reason:GetText() }, "You took a flight")
        contains({ c.reason:GetText() }, "31 min since your last squat break")
        eq(c.snooze:GetText(), "Not now", "an early card can be turned down")
        ok(not c.skip:IsShown(), "no skip on an early card")
        Click(c.snooze)
        ok(not T.Shown(S, "squat"), "closed")
        eq(S.ns.db.stats.today.skipped or 0, 0, "Not now is not a skip")
        S.Land()
        S.Advance(9 * MIN + 5)
        ok(T.Shown(S, "squat"), "regular reminder still comes at 40 min")
    end)

    test("flight time from OneForAll sets the reps: longer flight, more squats", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        local times = { Lakeshire = 180, Goldshire = 60 }
        S.SetOneForAll(function(slot) return times[S.env.TaxiNodeName(slot)] end)
        S.Advance(31 * MIN)
        S.TakeFlight("Stormwind", "Lakeshire")
        S.Advance(2)
        local c = Card(S, "squat")
        eq(c.title:GetText(), "Squat break: 2 x 10 squats", "two rounds on a 3 min flight")
        contains({ c.reason:GetText() }, "You took a flight %(about 3:00%)")
        Click(c.primary)
        eq(S.ns.db.stats.today.reps, 20)
        S.Advance(3 * MIN)
        S.Land()
        S.Advance(31 * MIN)
        S.TakeFlight("Lakeshire", "Goldshire")
        S.Advance(2)
        eq(Card(S, "squat").title:GetText(), "Squat break: 10 squats", "one round on a 1 min flight")
    end)

    test("without OneForAll a flight is estimated from its length", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(31 * MIN)
        -- 3850 yards at 22 yd/s + 5 s = 180 s
        S.TakeFlight("Stormwind", "Ironforge", 3850)
        S.Advance(2)
        local c = Card(S, "squat")
        eq(c.title:GetText(), "Squat break: 2 x 10 squats", "two rounds on a long route")
        contains({ c.reason:GetText() }, "about 3:00 by its length")
    end)

    test("a OneForAll error falls back to the length", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.SetOneForAll(function() error("boom") end)
        S.Advance(31 * MIN)
        S.TakeFlight("Stormwind", "Ironforge", 3850)
        S.Advance(2)
        contains({ Card(S, "squat").reason:GetText() }, "by its length")
    end)

    test("very short flights do not pop up a card", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(35 * MIN)
        S.TakeFlight("A", "B", 500) -- about 28 s
        S.Advance(2)
        ok(not T.Shown(S, "squat"), "short flight skipped")
    end)

    test("a landing where the taxi flag stays up still ends the flight", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.TakeFlight("A", "B", 3000)
        S.Advance(10)
        ok(S.ns.OnFlight(), "flying")
        S.LandStuck()
        S.Advance(2)
        ok(not S.ns.OnFlight(), "slowed below taxi speed: landed")
        S.Advance(31 * MIN)
        ok(not T.Shown(S, "squat"), "no new flight while the flag is stuck")
        S.TakeFlight("B", "C", 3000)
        S.Advance(2)
        ok(T.Shown(S, "squat"), "the next flight is noticed")
    end)

    test("a long crafting queue brings a nearly due break, sized to the queue", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(31 * MIN)
        S.Craft(1, 5)
        ok(not T.Shown(S, "squat"), "one craft is not a pause")
        S.Craft(10, 3) -- 10 x 3 s + gaps = 35 s
        ok(not T.Shown(S, "squat"), "35 s is too short")
        S.Craft(40, 3) -- 40 x 3 s + 39 x 0.5 s = 140 s
        ok(T.Shown(S, "squat"), "long queue")
        local c = Card(S, "squat")
        contains({ c.reason:GetText() }, "You queued up crafting %(40 crafts, about 2:20%)")
        eq(c.title:GetText(), "Squat break: 2 x 10 squats")
    end)

    test("sitting down with /sit, /sleep or the sit key brings a nearly due break", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(20 * MIN)
        S.Emote("SIT")
        ok(not T.Shown(S, "squat"), "not near due yet")
        S.Move(); S.Stop()
        S.Advance(11 * MIN)
        S.Emote("SIT")
        ok(T.Shown(S, "squat"), "shown the moment you sit")
        contains({ Card(S, "squat").reason:GetText() }, "^You sat down:")
        Click(Card(S, "squat").snooze) -- Not now
        S.PressSit() -- stand
        S.PressSit() -- sit again
        ok(not T.Shown(S, "squat"), "not offered again right after Not now")
        S.Move(); S.Stop()
        S.Advance(5 * MIN)
        S.Emote("SLEEP")
        ok(T.Shown(S, "squat"), "offered again later")
        contains({ Card(S, "squat").reason:GetText() }, "^You lay down:")
    end)

    test("the sit key while mounted is not sitting", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(31 * MIN)
        S.mounted = true
        S.PressSit()
        ok(not T.Shown(S, "squat"), "mounted")
        S.mounted = false
        S.PressSit()
        ok(T.Shown(S, "squat"), "on foot")
    end)

    test("lying on the sleeping bag: resting starts while standing still", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(31 * MIN)
        S.Move()
        S.SetResting(true) -- walked into an inn
        S.Advance(2)
        ok(not T.Shown(S, "squat"), "walking into an inn is not lying down")
        S.SetResting(false)
        S.Stop()
        S.SetResting(true)
        S.Advance(2)
        ok(T.Shown(S, "squat"), "rested spot while still")
        contains({ Card(S, "squat").reason:GetText() }, "sleeping bag")
    end)

    test("sitting at a camp says so", function()
        local S = T.Login({}, { RonisHealthDB = { eye = { enabled = false } } })
        S.Advance(10 * MIN)
        S.SetAuras({ "Welcoming Campfire" })
        S.Advance(2)
        S.Advance(21 * MIN)
        S.PressSit()
        ok(T.Shown(S, "squat"))
        contains({ Card(S, "squat").reason:GetText() }, "at the campfire")
    end)

    test("campfire, sleeping bag and food say why the break came", function()
        local cases = {
            { "Cozy Fire", "You sat down at the campfire" },
            { "Well-Rested", "You lay down on your sleeping bag" },
            { "Food", "You sat down to eat or drink" },
        }
        for _, case in ipairs(cases) do
            local S = T.Login()
            S.Advance(16 * MIN)
            S.SetAuras({ "Power Word: Fortitude", case[1] })
            S.Advance(2)
            ok(T.Shown(S, "eye"), case[1] .. ": eye break at 16 of 20 min")
            ok(not T.Shown(S, "squat"), case[1] .. ": squat not near due")
            contains({ Card(S, "eye").reason:GetText() }, case[2])
        end
    end)

    test("an aura that stays on does not keep popping cards", function()
        local S = T.Login()
        S.Advance(16 * MIN)
        S.SetAuras({ "Cozy Fire" })
        S.Advance(2)
        Click(Card(S, "eye").snooze) -- Not now
        S.Advance(MIN)
        ok(not T.Shown(S, "eye"), "not offered again while still at the fire")
        eq(S.ns.AuraMoment("Fire Shield"), nil, "other fire buffs do not count")
    end)

    test("busy questing: a due break waits for a calm moment, at most 5 minutes", function()
        local S = T.Login()
        S.Advance(19 * MIN + 50)
        -- fight after fight with quests in between
        local shownAt
        for i = 1, 14 do
            S.SetCombat(true); S.Advance(15); S.SetCombat(false)
            S.TurnInQuest()
            S.Advance(10)
            if T.Shown(S, "eye") then shownAt = i break end
        end
        ok(shownAt and shownAt >= 11, "held for about 5 minutes of fighting, shown at round " .. tostring(shownAt))
        contains({ Card(S, "eye").reason:GetText() }, "You have been busy")
    end)

    test("a quiet stretch after a fight shows the waiting break with its reason", function()
        local S = T.Login()
        S.Advance(19 * MIN + 55)
        S.SetCombat(true); S.Advance(30); S.SetCombat(false)
        S.Advance(5)
        ok(not T.Shown(S, "eye"), "waits after the fight")
        S.Advance(15)
        ok(T.Shown(S, "eye"), "shown when calm")
        eq(Card(S, "eye").reason:GetText(), "You were busy when this came due, so it waited for a calm moment.")
    end)

    test("calm waiting can be turned off", function()
        local S = T.Login({}, { RonisHealthDB = { smart = { calm = false } } })
        S.Advance(19 * MIN + 55)
        S.SetCombat(true); S.Advance(10); S.SetCombat(false)
        S.Advance(4)
        ok(T.Shown(S, "eye"), "right after combat like before")
    end)

    test("squat range grows week by week when you keep up, and drops when you skip", function()
        local DAY = 24 * 3600
        local S = T.Login()
        local lo, hi = S.ns.RepRange()
        eq(lo .. "-" .. hi, "8-10", "week 1")
        for _ = 1, 5 do S.ns.Done("squat", 8) end
        local saved = T.Logout(S)
        S = T.Login({ epoch = 1800000000 + 7 * DAY + 60 }, saved)
        lo, hi = S.ns.RepRange()
        eq(lo .. "-" .. hi, "9-12", "week 2 after keeping up")
        contains(S.printLog, "now 9%-12 squats")
        for _ = 1, 5 do S.ns.Done("squat", 9) end
        saved = T.Logout(S)
        S = T.Login({ epoch = 1800000000 + 14 * DAY + 120 }, saved)
        lo, hi = S.ns.RepRange()
        eq(lo .. "-" .. hi, "10-13", "week 3")
        S.ns.Done("squat", 10)
        S.ns.Skip("squat"); S.ns.Skip("squat")
        saved = T.Logout(S)
        S = T.Login({ epoch = 1800000000 + 21 * DAY + 180 }, saved)
        lo, hi = S.ns.RepRange()
        eq(lo .. "-" .. hi, "9-12", "back down after a week of skipping")
        S.ns.SetLevel("standard")
        lo, hi = S.ns.RepRange()
        eq(lo .. "-" .. hi, "8-10", "picking a level starts over")
    end)

    test("a quiet week keeps the range; progression off shows a single number", function()
        local DAY = 24 * 3600
        local S = T.Login()
        S.ns.Done("squat", 8)
        local saved = T.Logout(S)
        S = T.Login({ epoch = 1800000000 + 8 * DAY }, saved)
        local lo, hi = S.ns.RepRange()
        eq(lo .. "-" .. hi, "8-10", "one break is not enough to go up")
        S.ns.db.smart.progress = false
        S.Slash("/health", "squat")
        eq(Card(S, "squat").title:GetText(), "Squat break: 10 squats")
    end)

    test("options window has the smart timing switches and the weekly line", function()
        local S = T.Login()
        S.Slash("/health", "")
        local texts = {}
        for _, f in ipairs(S.frames) do
            if f._type == "CheckButton" and f.Text then texts[#texts + 1] = f.Text:GetText() end
        end
        contains(texts, "natural pauses")
        contains(texts, "calm moment")
        contains(texts, "each week")
        local found
        for _, f in ipairs(S.env.RonisHealthOptions._children) do
            if f._type == "FontString" and tostring(f._text):find("This week: 8%-10 squats") then found = true end
        end
        ok(found, "weekly progress line")
    end)

    test("new texts stay plain ASCII", function()
        local S = T.Login()
        local all = { S.ns.TEXT.timing, S.ns.TEXT.squat.More(S.ns.db) }
        for _, m in ipairs({ "flight", "campfire", "bedroll", "food" }) do
            all[#all + 1] = S.ns.WhyNow("squat", { moment = m, window = 100, early = true, elapsed = 1900 })
        end
        for _, t in ipairs(all) do ok(not t:find("[\128-\255]"), "ASCII: " .. t:sub(1, 40)) end
    end)

    test("two skips in a row bring an orange line, Done clears it", function()
        local S = T.Login()
        local function InPool(kind, text)
            for _, m in ipairs(S.ns.TEXT.nag[kind]) do
                if text:sub(-#m) == m then return true end
            end
            return false
        end
        S.Advance(20 * MIN + 2)
        ok(not Card(S, "eye").nag:IsShown(), "no line on the first card")
        Click(Card(S, "eye").skip)
        S.Advance(20 * MIN + 2)
        ok(not Card(S, "eye").nag:IsShown(), "one skip: still nothing")
        Click(Card(S, "eye").skip)
        S.Advance(20 * MIN + 2)
        local c = Card(S, "eye")
        ok(c.nag:IsShown(), "two skips: line shown")
        contains({ c.nag:GetText() }, "^Skipped 2 in a row%. ")
        ok(InPool("eye", c.nag:GetText()), "a line from the eye list")
        Click(c.skip)
        S.Advance(20 * MIN + 2)
        contains({ Card(S, "eye").nag:GetText() }, "^Skipped 3 in a row%. ")
        Click(Card(S, "eye").snooze)
        S.Advance(5 * MIN + 2)
        contains({ Card(S, "eye").nag:GetText() }, "^Skipped 3 in a row", "snooze is not a skip")
        S.ns.Done("eye")
        S.ns.HideReminder("eye")
        S.Advance(20 * MIN + 2)
        ok(not Card(S, "eye").nag:IsShown(), "done: run over")
        eq(S.ns.db.streak.squat, 0, "squats counted apart")
        -- the run survives a relog
        S.ns.db.streak.squat = 4
        local S2 = T.Login(nil, T.Logout(S))
        S2.Advance(40 * MIN + 2)
        contains({ Card(S2, "squat").nag:GetText() }, "^Skipped 4 in a row%. ")
        ok(InPool("squat", Card(S2, "squat").nag:GetText()), "a line from the squat list")
    end)

    test("escalation lines: a dozen each, short, never the same twice running", function()
        local S = T.Login()
        for _, kind in ipairs({ "eye", "squat", "bed" }) do
            local pool = S.ns.TEXT.nag[kind]
            eq(#pool, 12, kind .. " has a dozen")
            for _, m in ipairs(pool) do ok(#m <= 50, "short: " .. m) end
            S.ns.db.streak[kind] = 5
            local last
            for _ = 1, 40 do
                local t = S.ns.Nag(kind)
                ok(t ~= last, "no repeat")
                last = t
            end
            S.ns.db.streak[kind] = 1
            eq(S.ns.Nag(kind), nil, kind .. ": one is not a run")
        end
    end)

    test("/health test winds the clocks so the next flight brings both breaks", function()
        local S = T.Login()
        S.Slash("/health", "test")
        contains(S.printLog, "3/4 of the way")
        S.TakeFlight("Stormwind", "Goldshire")
        S.Advance(2)
        ok(T.Shown(S, "squat"), "squat on the flight")
        ok(T.Shown(S, "eye"), "eye on the flight")
    end)

    -----------------------------------------------------------------------
    -- Bedtime
    -----------------------------------------------------------------------
    local function At(h, m) return os.time({ year = 2027, month = 1, day = 5, hour = h, min = m, sec = 0 }) end
    local BED_ON = { RonisHealthDB = { bedtime = { enabled = true }, eye = { enabled = false }, squat = { enabled = false } } }
    local function Bed(S) return T.Card(S, "bed") end
    local function BedShown(S) return T.Shown(S, "bed") end

    test("bedtime is on by default", function()
        local S = T.Login({ epoch = At(22, 29) })
        ok(S.ns.db.bedtime.enabled, "on for a new install")
        S.Advance(2 * MIN)
        ok(BedShown(S), "wind-down card")
    end)

    test("v0.4.0 saved bedtime off: turned on once, then your choice sticks", function()
        local old = { RonisHealthDB = { bedtime = { enabled = false } } }
        local S = T.Login({ epoch = At(12, 0) }, old)
        ok(S.ns.db.bedtime.enabled, "turned on once")
        S.Slash("/health", "bed off")
        local S2 = T.Login({ epoch = At(12, 0) }, T.Logout(S))
        ok(not S2.ns.db.bedtime.enabled, "off stays off after a reload")
    end)

    test("22:30 says no new dungeon, 23:00 says bedtime, then every 10 minutes", function()
        local S = T.Login({ epoch = At(22, 29) }, BED_ON)
        S.Advance(50)
        ok(not BedShown(S), "not before 22:30")
        S.Advance(20)
        ok(BedShown(S), "wind-down card at 22:30")
        eq(Bed(S).title:GetText(), "22:30: wind-down time")
        contains({ Bed(S).action:GetText() }, "Don't start a new dungeon tonight")
        contains({ Bed(S).action:GetText() }, "brush your teeth or shower")
        Click(Bed(S).ok)
        S.Advance(20 * MIN)
        ok(not BedShown(S), "said once")
        S.Advance(10 * MIN)
        ok(BedShown(S), "bedtime at 23:00")
        eq(Bed(S).title:GetText(), "23:00: bedtime")
        S.Advance(15 * MIN)
        eq(Bed(S).title:GetText(), "23:00: bedtime", "an open card just stays")
        Click(Bed(S).ok)
        S.Advance(10 * MIN - 5)
        ok(not BedShown(S), "quiet for 10 minutes")
        S.Advance(6)
        ok(BedShown(S), "back after 10 minutes")
        eq(Bed(S).title:GetText(), "23:25: still up")
    end)

    test("in a dungeon at 22:30 the card waits until you come out", function()
        local S = T.Login({ epoch = At(22, 20) }, BED_ON)
        S.SetInstance("party", "Deadmines")
        S.Advance(15 * MIN)
        ok(not BedShown(S), "nothing inside")
        S.SetInstance(nil)
        S.Advance(2)
        ok(BedShown(S), "shown on the way out")
        eq(Bed(S).title:GetText(), "22:35: out of the dungeon")
        contains({ Bed(S).action:GetText() }, "Leave the next one for tomorrow")
        Click(Bed(S).ok)
        -- went in anyway and came out again
        S.SetInstance("party", "Wailing Caverns")
        S.Advance(10 * MIN)
        S.SetInstance(nil)
        S.Advance(2)
        ok(BedShown(S), "reminded again after the next one")
    end)

    test("Not tonight stops everything until the next evening", function()
        local S = T.Login({ epoch = At(22, 59) }, BED_ON)
        S.Advance(2 * MIN)
        ok(BedShown(S))
        Click(Bed(S).tonight)
        ok(not BedShown(S), "closed")
        contains(S.ns.StatusLines(), "off for tonight")
        S.Advance(90 * MIN) -- past midnight: still the same night
        ok(not BedShown(S), "quiet after midnight")
        S.Advance(22 * 3600) -- next evening, 22:31
        ok(BedShown(S), "back the next evening")
    end)

    test("Not tonight two nights running: the third night's card pushes back", function()
        local S = T.Login({ epoch = At(22, 59) }, BED_ON)
        S.Advance(2 * MIN)
        ok(not Bed(S).nag:IsShown(), "first night: plain")
        Click(Bed(S).tonight)
        S.Advance(23 * 3600 + 30 * MIN) -- next night, 23:01
        ok(BedShown(S))
        ok(not Bed(S).nag:IsShown(), "one night is not a run")
        Click(Bed(S).tonight)
        S.Advance(24 * 3600) -- third night
        ok(BedShown(S))
        contains({ Bed(S).nag:GetText() }, '^"Not tonight" 2 nights running%. ')
        -- this night it was only OK'd: the run ends
        Click(Bed(S).ok)
        S.Advance(24 * 3600)
        ok(BedShown(S))
        ok(not Bed(S).nag:IsShown(), "a night not turned down ends the run")
        eq(S.ns.db.streak.bed, 0)
    end)

    test("bedtime still comes while AFK; the status says the clocks are stopped", function()
        local S = T.Login({ epoch = At(22, 25) }, BED_ON)
        S.SetAFK(true)
        S.Advance(6 * MIN)
        ok(BedShown(S), "wind-down card while AFK")
        contains(S.ns.StatusLines(), "You are AFK")
    end)

    test("a long dungeon across bedtime: summary right on the way out", function()
        local S = T.Login({ epoch = At(21, 40) }, { RonisHealthDB = { bedtime = { enabled = true } } })
        S.Advance(10 * MIN)
        S.SetInstance("party", "The Drowned City")
        for _ = 1, 25 do
            S.SetCombat(true); S.Advance(2 * MIN)
            S.SetCombat(false); S.Advance(3 * MIN)
        end
        S.SetAFK(true); S.Advance(10 * MIN); S.SetAFK(false)
        S.SetInstance(nil)
        S.Advance(2)
        ok(T.Shown(S, "summary"), "summary on the way out")
        contains({ T.Card(S, "summary").title:GetText() }, "Drowned City")
        ok(BedShown(S), "bedtime card too")
    end)

    test("an error in one tick does not stop the clock; reported once", function()
        local S = T.Login({ epoch = At(21, 0) })
        local real = S.ns.WatchMoments
        S.ns.WatchMoments = function() error("boom") end
        S.Advance(20 * MIN + 2)
        ok(T.Shown(S, "eye"), "eye break still came")
        local said = 0
        for _, l in ipairs(S.printLog) do if l:find("hit an error") then said = said + 1 end end
        eq(said, 1, "said once")
        eq(#S.errors, 1, "error window once")
        contains({ S.ns.db.lastError }, "boom")
        S.ns.WatchMoments = real
        -- even the whole tick failing keeps the loop going
        local tick = S.ns.Tick
        S.ns.Tick = function() error("bang") end
        S.Advance(5)
        S.ns.Tick = tick
        T.Card(S, "eye").skip:Click()
        S.Advance(20 * MIN + 2)
        ok(T.Shown(S, "eye"), "clock still running")
        S.Slash("/health", "error")
        contains(S.printLog, "boom")
        contains(S.printLog, "Last error, %d+%-%d+%-%d+ %d+:%d+:")
        S.Slash("/health", "error-clear")
        S.Slash("/health", "error")
        contains(S.printLog, "No error recorded")
    end)

    test("bedtime card shows today in a dashboard that counts up", function()
        local S = T.Login({ epoch = At(20, 0) }, { RonisHealthDB = { bedtime = { enabled = true } } })
        S.Advance(20 * MIN + 2)
        T.Card(S, "eye").primary:Click()
        S.Advance(21)                          -- eye break done
        S.Advance(20 * MIN)                    -- squat card at 40 min
        T.Card(S, "squat").primary:Click()     -- 8 reps
        S.Advance(10 * MIN)
        S.SetAFK(true); S.Advance(30 * MIN); S.SetAFK(false) -- not play time
        S.SetInstance("party", "Deadmines"); S.Advance(15 * MIN); S.SetInstance(nil)
        S.Advance(2)
        S.ns.HideReminder("eye"); S.ns.Skip("eye")
        if T.Shown(S, "summary") then T.Card(S, "summary").dismiss:Click() end
        S.Advance(At(22, 30) - At(20, 0) - S.now + 2)
        ok(BedShown(S), "wind-down card")
        local d = S.ns.DashText()
        local played = S.ns.DayStats().played
        ok(played > 115 * MIN and played < 121 * MIN, "about 2 h played, AFK left out: " .. played)
        contains({ d.played }, "^1h 5%dm$")
        eq(d.reps, "8")
        eq(d.eye, "1")
        eq(d.skipped, "1")
        contains({ d.line }, "1 squat set")
        contains({ d.line }, "1 dungeon")
        contains({ d.line }, "Solid day")
        ok(Bed(S).dash:IsShown(), "tiles shown")
        S.ns.ShowBedtime("bed", 23 * 60)
        eq(S.ns.DashText().played, "0m", "counts up from zero")
        S.Advance(1)
        contains({ S.ns.DashText().played }, "^[12]h %d%dm$", "and lands on the total")
    end)

    test("a play day runs 06:00 to 06:00", function()
        local S = T.Login({ epoch = At(23, 50) })
        S.Advance(20 * MIN)                     -- 00:10
        eq(S.ns.Stats().day, "2027-01-05", "after midnight: still the evening before")
        ok(S.ns.DayStats().played > 19 * MIN)
        S.Advance(6 * 3600)                     -- 06:10
        local p = S.ns.DayStats().played
        ok(p > 9 * MIN and p < 11 * MIN, "new day at 06:00: " .. p)
    end)

    test("secret buffs (combat, instances) are not read and cause no error", function()
        local S = T.Login()
        S.Advance(31 * MIN)
        S.secretAuras = true
        S.SetAuras({ "Cozy Fire" })
        S.Advance(5)
        ok(not T.Shown(S, "squat"), "campfire not seen while buffs are secret")
        eq(S.ns.db.lastError, nil, "no error")
        S.secretAuras = false
        S.Advance(2)
        ok(T.Shown(S, "squat"), "seen once they can be read")
        -- the client says not secret but the read still fails
        T.Card(S, "squat").skip:Click()
        S.SetAuras({})
        S.auraErrors = true
        S.Advance(60)
        eq(S.ns.db.lastError, nil, "a failing read is skipped too")
    end)

    test("hidden (secret) AFK, combat, taxi, resting and speed cause no error", function()
        local S = T.Login()
        S.secretFlags = true
        S.Advance(20 * MIN + 2)
        ok(T.Shown(S, "eye"), "clock ran; hidden AFK counts as not AFK")
        S.PressSit()
        S.TakeFlight("Stormwind", "Goldshire")
        S.Advance(30)
        eq(S.ns.db.lastError, nil, "no error")
        S.secretFlags = false
        S.Advance(2)
        eq(S.ns.db.lastError, nil)
    end)

    test("with BugSack every error goes to it, chat says so once", function()
        local S = T.Login()
        S.loadedAddons["!BugGrabber"] = true
        S.ns.WatchMoments = function() error("boom") end
        S.Advance(5)
        ok(#S.errors >= 4, "each one to BugSack: " .. #S.errors)
        local said = 0
        for _, l in ipairs(S.printLog) do if l:find("BugSack") then said = said + 1 end end
        eq(said, 1, "chat once")
    end)

    test("only in towns: a due break waits out in the world, shows in town", function()
        local S = T.Login()
        S.ns.db.smart.townOnly = true
        S.Move()                                -- out questing, not standing still
        S.Advance(25 * MIN)
        ok(not T.Shown(S, "eye"), "not out in the world, even after 5 min")
        contains(S.ns.StatusLines(), "Eye breaks %(20%-20%-20%): due, waiting until you are in town or on a flight")
        S.SetResting(true)                      -- walked into a city
        S.Advance(2)
        ok(T.Shown(S, "eye"), "shows in town")
        contains({ T.Card(S, "eye").reason:GetText() }, "out in the world")
    end)

    test("only in towns: a flight counts as town", function()
        local S = T.Login()
        S.ns.db.smart.townOnly = true
        S.Move()
        S.Advance(41 * MIN)
        ok(not T.Shown(S, "squat"))
        S.TakeFlight("Stormwind", "Goldshire")
        S.Advance(2)
        ok(T.Shown(S, "squat"), "squat on the flight")
    end)

    test("only in towns is off by default and in the options", function()
        local S = T.Login()
        eq(S.ns.db.smart.townOnly, false)
        S.ns.ToggleOptions()
        local box
        for _, f in ipairs(S.frames) do
            if f._type == "CheckButton" and f.Text and tostring(f.Text:GetText()):find("Only remind me in towns") then box = f end
        end
        ok(box, "checkbox")
        box:Click()
        eq(S.ns.db.smart.townOnly, true)
    end)

    test("only in towns: bedtime cards wait for town too", function()
        local S = T.Login({ epoch = At(22, 25) }, BED_ON)
        S.ns.db.smart.townOnly = true
        S.Advance(10 * MIN)
        ok(not BedShown(S), "no wind-down out in the world")
        S.SetResting(true)
        S.Advance(2)
        ok(BedShown(S), "wind-down in town")
        Click(Bed(S).ok)
        S.SetResting(false)
        S.Advance(30 * MIN)                     -- 23:05
        ok(not BedShown(S), "no bedtime card out in the world")
        S.TakeFlight("Stormwind", "Goldshire")
        S.Advance(2)
        ok(BedShown(S), "bedtime card on the flight")
    end)

    test("bedtime waits for a fight to end", function()
        local S = T.Login({ epoch = At(22, 59) }, BED_ON)
        S.SetCombat(true)
        S.Advance(2 * MIN)
        ok(not BedShown(S), "not in combat")
        S.SetCombat(false)
        S.Advance(2)
        ok(BedShown(S), "after the fight")
    end)

    test("bedtime times: 12-hour clock, limits, bed after wind-down", function()
        local S = T.Login({ epoch = At(12, 0) }, BED_ON)
        eq(S.ns.TimeText(22 * 60 + 30), "22:30")
        S.cvars.timeMgrUseMilitaryTime = false
        eq(S.ns.TimeText(22 * 60 + 30), "10:30 PM")
        eq(S.ns.TimeText(30), "12:30 AM")
        S.ns.SetBedTime("windDown", 23 * 60 + 30)
        eq(S.ns.db.bedtime.bed, 23 * 60 + 45, "bedtime pushed after wind-down")
        S.ns.SetBedTime("bed", 3 * 60)
        eq(S.ns.db.bedtime.bed, 2 * 60, "latest is 02:00")
        S.ns.SetBedTime("windDown", 17 * 60)
        eq(S.ns.db.bedtime.windDown, 19 * 60, "earliest is 19:00")
    end)

    test("options window turns bedtime on and steps the times", function()
        local S = T.Login({ epoch = At(12, 0) })
        S.Slash("/health", "")
        local check
        for _, f in ipairs(S.frames) do
            if f._type == "CheckButton" and f.Text and tostring(f.Text:GetText()):find("wind down") then check = f end
        end
        ok(check, "bedtime checkbox")
        Click(check)
        ok(not S.ns.db.bedtime.enabled, "off")
        Click(check)
        ok(S.ns.db.bedtime.enabled, "on")
        local found
        for _, f in ipairs(S.frames) do
            if f.value and f.value:GetText() == "22:30" then found = f end
        end
        ok(found, "wind-down stepper shows 22:30")
        Click(found.plus)
        eq(S.ns.db.bedtime.windDown, 22 * 60 + 45)
        S.Slash("/health", "bed off")
        ok(not S.ns.db.bedtime.enabled, "/health bed off")
    end)

    -----------------------------------------------------------------------
    -- Roni's addons hub: minimap button and tabbed window
    -----------------------------------------------------------------------
    test("minimap button opens the Roni's window on the Health tab", function()
        local S = T.Login()
        local hub = S.env.RonisHub
        local b = S.env.RonisHubMinimapButton
        ok(b and b:IsShown(), "minimap button")
        b._scripts.OnClick(b, "LeftButton")
        ok(S.env.RonisHubFrame:IsShown(), "window open")
        eq(hub.selected, "health")
        ok(S.env.RonisHealthOptions:IsVisible(), "Health options on the page")
        ok(not hub.tabs.health:IsEnabled(), "current tab is greyed like a pressed tab")
        b._scripts.OnClick(b, "LeftButton")
        ok(not S.env.RonisHubFrame:IsShown(), "click again closes")
        S.Slash("/health", "")
        ok(S.env.RonisHubFrame:IsShown(), "/health opens it too")
    end)

    test("tabs of Roni's addons that are not installed are greyed out and say why", function()
        local S = T.Login()
        S.Slash("/health", "")
        local hub = S.env.RonisHub
        ok(not hub.tabs.itempedia:IsEnabled(), "ItemPedia greyed")
        ok(not hub.tabs.mailmats:IsEnabled(), "MailMats greyed")
        hub.tabs.itempedia._scripts.OnEnter(hub.tabs.itempedia)
        contains(S.env.GameTooltip._lines, "Not installed")
        S.addonFolders.RonisMailMats = true
        hub.tabs.mailmats._scripts.OnEnter(hub.tabs.mailmats)
        contains(S.env.GameTooltip._lines, "turned off in the AddOns list")
    end)

    test("another Roni's addon registering gets a working tab", function()
        local S = T.Login()
        local hub = S.env.RonisHub
        local built = 0
        local mmDB = {}
        hub:Register("mailmats", { db = mmDB, build = function(page)
            built = built + 1
            page.marker = true
            return 120
        end })
        S.Slash("/health", "")
        ok(hub.tabs.mailmats:IsEnabled(), "MailMats tab active")
        Click(hub.tabs.mailmats)
        eq(hub.selected, "mailmats")
        ok(hub.pages.mailmats.marker, "its page was built")
        ok(not S.env.RonisHealthOptions:IsVisible(), "Health page hidden")
        Click(hub.tabs.health)
        Click(hub.tabs.mailmats)
        eq(built, 1, "built once")
        eq(mmDB.hub.tab, "mailmats", "last tab saved in every addon")
        eq(S.ns.db.hub.tab, "mailmats")
    end)

    test("the minimap button keeps its place and can be hidden", function()
        local saved
        do
            local S = T.Login()
            local b = S.env.RonisHubMinimapButton
            S.env.GetCursorPosition = function() return 0, 50 end -- straight above
            b._scripts.OnDragStart(b)
            b._scripts.OnUpdate(b)
            b._scripts.OnDragStop(b)
            eq(math.floor(S.ns.db.hub.angle + 0.5), 90)
            S.env.RonisHub:SetButtonShown(false)
            ok(not b:IsShown(), "hidden")
            saved = T.Logout(S)
        end
        local S = T.Login({}, saved)
        local b = S.env.RonisHubMinimapButton
        ok(not b:IsShown(), "stays hidden after relog")
        eq(math.floor(S.env.RonisHub:Get("angle") + 0.5), 90)
    end)

    test("loading the hub file again keeps the registered addons", function()
        local S = T.Login()
        local hub = S.env.RonisHub
        local src = assert(READFILE(T.DIR .. "/RonisHub.lua"))
        assert(load(src, "@RonisHub.lua", "t", S.env))()
        ok(S.env.RonisHub == hub, "same table")
        ok(hub.addons.health, "Health still registered")
    end)

    test("every Roni's addon ships the same RonisHub.lua", function()
        local mine = assert(READFILE(T.DIR .. "/RonisHub.lua"))
        for _, folder in ipairs({ "RonisItemPedia", "RonisMailMats" }) do
            local other = READFILE(T.DIR .. "/../" .. folder .. "/RonisHub.lua")
            ok(other, folder .. " has RonisHub.lua")
            ok(other == mine, folder .. "/RonisHub.lua matches RonisHealth/RonisHub.lua")
        end
    end)
end
