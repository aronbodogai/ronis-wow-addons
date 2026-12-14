-- Test runner (run by run.js inside fengari). Returns the number of failures.
local function Require(name)
    local src = assert(READFILE(TEST_DIR .. "/" .. name .. ".lua"))
    return assert(load(src, "@" .. name .. ".lua"))()
end

local mock = Require("wowmock")
local T = { mock = mock, sessions = {}, ADDON = "RonisItemPedia", DIR = ADDON_DIR }

---------------------------------------------------------------------------
-- Assertions
---------------------------------------------------------------------------
local function Fmt(v)
    if type(v) == "string" then return ("%q"):format(v) end
    return tostring(v)
end
function T.eq(got, want, what)
    if got ~= want then
        error(("%s: expected %s, got %s"):format(what or "value", Fmt(want), Fmt(got)), 2)
    end
end
function T.ok(v, what)
    if not v then error((what or "assertion") .. " failed", 2) end
end

---------------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------------
-- T.Login(opts, saved) -> session; saved = table of saved variables
function T.Login(opts, saved)
    opts = opts or {}
    opts.saved = mock.CopySaved(saved or {})
    local S = mock.NewSession(opts)
    T.sessions[#T.sessions + 1] = S
    S.Login(T.DIR, T.ADDON)
    return S
end
function T.Logout(S)
    return { RonisItemPediaDB = mock.CopySaved(S.env.RonisItemPediaDB) }
end

-- Opens the window on the Browse tab.
function T.Browse(S)
    S.Slash("/pedia", "")
    local UI = S.ns.UI
    for _, t in ipairs(UI.tabs) do
        if t.tabName == "Browse" then t._scripts.OnClick(t) end
    end
    S.Advance(1)
    return S.ns.Browse
end

-- Links in the left list, in order.
function T.List(S)
    local out = {}
    for _, b in ipairs(S.ns.UI.listSlots) do
        if b._shown then out[#out + 1] = b.link or b.tipLink end
    end
    return out
end
function T.Has(S, link)
    for _, l in ipairs(T.List(S)) do
        if l == link then return true end
    end
    return false
end
function T.Count(S) return S.ns.Browse.panel.count._text end

-- Opens a dropdown and clicks the option whose text starts with `text`.
function T.Pick(S, dropdown, text)
    dropdown._scripts.OnClick(dropdown)
    local popup = S.env.RonisItemPediaPopup
    T.ok(popup and popup._shown, "popup opened")
    local seen, prefix = {}, nil
    for _, row in ipairs(popup.rows) do
        if row._shown then
            local t = (row.text._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            seen[#seen + 1] = t
            local exact = t == text or t:match("^(.-)%s%s%d+$") == text -- "Plate  123" (count)
            if exact then prefix = row; break end
            if not prefix and t:sub(1, #text) == text then prefix = row end
        end
    end
    if not prefix then error(("no option %q in: %s"):format(text, table.concat(seen, ", ")), 2) end
    prefix._scripts.OnClick(prefix)
    S.Advance(1)
end

-- The filter field widgets (Browse.lua's B.fields) by field name.
function T.Field(S, name)
    for _, f in ipairs(S.ns.Browse.fields) do
        if f.field == name then return f end
    end
    error("no field " .. name, 2)
end
function T.Shown(S, name)
    local f = T.Field(S, name)
    return f.widgets[1]._shown
end
function T.Set(S, name, text, which)
    local f = T.Field(S, name)
    local box = f.widgets[which == "max" and 3 or 1]
    S.Type(box, text)
    S.Advance(1)
end
function T.Check(S, name)
    T.Field(S, name).widgets[1]:Click()
    S.Advance(1)
end

---------------------------------------------------------------------------
-- Run specs
---------------------------------------------------------------------------
local tests = {}
function T.test(name, fn) tests[#tests + 1] = { name = name, fn = fn } end
local specFn = Require("spec")
specFn(T)

-- What the API check needs from each session, kept after the test so the
-- sessions themselves (each holds the addon's data) can be freed.
local usedFns, usedMissing = {}, {}
local function Summarize()
    for _, S in ipairs(T.sessions) do
        for _, fn in ipairs(mock.DefinedFunctions(S.env)) do usedFns[fn] = true end
        for name in pairs(S.missing) do usedMissing[name] = true end
    end
    T.sessions = {}
end

local failures = 0
for _, t in ipairs(tests) do
    local ok, err = xpcall(t.fn, debug.traceback)
    Summarize()
    if ok then
        print("ok   " .. t.name)
    else
        failures = failures + 1
        print("FAIL " .. t.name .. "\n     " .. tostring(err):gsub("\n", "\n     "))
    end
end

---------------------------------------------------------------------------
-- API check against the Forever client's API dump
---------------------------------------------------------------------------
-- Globals that are not functions (FrameXML tables and strings) or that the
-- addon only reads behind a nil check (other clients, other addons).
local ALLOWED = {
    RonisItemPediaDB = true, RonisHubDB = true, ADDON = true,
    ITEM_QUALITY_COLORS = true, RAID_CLASS_COLORS = true, LOCALIZED_CLASS_NAMES_MALE = true,
    NUM_BAG_SLOTS = true, ITEM_BIND_ON_PICKUP = true, ITEM_BIND_ON_EQUIP = true, ITEM_BIND_ON_USE = true,
    ITEM_BIND_QUEST = true,
    GetItemInfo = true, GetItemIcon = true, GetItemCount = true, GetContainerNumSlots = true,
    GetContainerItemLink = true, GetSpellInfo = true, IsPlayerSpell = true, IsSpellKnown = true,
    GetCoinTextureString = true, ChatEdit_InsertLink = true, GetItemQualityColor = true,
    IsQuestFlaggedCompleted = true,
    ItemRefTooltip = true, Auctionator = true, QuestieLoader = true, Questie = true, QuestDB = true, ItemDB = true, NpcDB = true, ObjectDB = true,
    LibStub = true, MinimapButtonFrame = true, TSM_API = true,
    bit = true, -- the client's Lua library, not an API function
}
ALLOWED.NUM_CHAT_WINDOWS = true -- chat frames: UI globals, not API functions
for i = 1, 10 do ALLOWED["ChatFrame" .. i] = true end
for q = 0, 7 do ALLOWED["ITEM_QUALITY" .. q .. "_DESC"] = true end
if FOREVER_API then
    local bad, seenMock, missingReads = {}, {}, {}
    Summarize()
    for fn in pairs(usedFns) do
        if not FOREVER_API[fn] and not seenMock[fn] and not fn:match("^RonisItemPedia") then
            seenMock[fn] = true
            bad[#bad + 1] = "mock defines " .. fn .. ", which the Forever client does not have"
        end
    end
    for name in pairs(usedMissing) do missingReads[name] = true end
    for name in pairs(missingReads) do
        if FOREVER_API[name] then
            bad[#bad + 1] = "addon reads " .. name .. " (exists on Forever) but the mock lacks it - extend wowmock.lua"
        elseif not ALLOWED[name] and not name:match("^SLASH_") and not name:match("^RonisItemPedia")
            and not name:match("^RonisHub") then
            bad[#bad + 1] = "addon reads global " .. name .. ", which is not in the Forever API (typo or missing API?)"
        end
    end
    table.sort(bad)
    if #bad == 0 then
        print("ok   API check: mock and addon only use functions the Forever client has")
    else
        failures = failures + 1
        print("FAIL API check:\n     " .. table.concat(bad, "\n     "))
    end
else
    print("skip API check (no Forever API dump)")
end

return failures
