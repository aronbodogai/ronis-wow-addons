-- Roni's ItemPedia - the Bags page of the Boosts tab ("boosts:bags").
--
-- Your own bags (the four bag slots and the reagent bag slot), the bigger
-- bags you could buy with their price and price per extra slot, and the
-- special bags your class and professions use: soul bags for warlocks,
-- quivers and ammo pouches for hunters, herb, enchanting, mining,
-- leatherworking... bags for the professions that fill them, and reagent
-- bags for anyone with a profession. Prices come from the auction house
-- (the boost price scan includes bags) or a vendor. Bag records are the
-- item browser's (containers: class 1, quivers: class 11; V1 = slots).
local _, ns = ...

local Bo = ns.Boosts
local B = ns.Browse
local UI = ns.UI

local FD = B.FIELD
local ID, CLASS, SUB, REQ, V1 = FD.ID, FD.CLASS, FD.SUB, FD.REQ, FD.V1
local N = B.N

local BAG_ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local EMPTY_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
local MAX_BIGGER = 6  -- rows of bigger bags
local MAX_SPECIAL = 3 -- rows per special bag

-- Special bags: who they are for and what they hold. A bag with `skills`
-- is shown when you have one of those professions (any profession for
-- `anySkill`); one with `classes` for those classes.
local SPECIAL = {
    { key = "soul", class = 1, sub = 1, label = "Soul bag", holds = "Soul Shards only",
      classes = { WARLOCK = true } },
    { key = "quiver", class = 11, sub = 2, label = "Quiver", holds = "arrows only, faster ranged attacks",
      classes = { HUNTER = true }, ammo = "arrow" },
    { key = "ammo", class = 11, sub = 3, label = "Ammo pouch", holds = "bullets only, faster ranged attacks",
      classes = { HUNTER = true }, ammo = "bullet" },
    { key = "reagent", class = 1, sub = 11, label = "Reagent bag",
      holds = "crafting materials only, in its own bag slot", anySkill = true, reagentSlot = true },
    { key = "herb", class = 1, sub = 2, label = "Herb bag", holds = "herbs only", skills = { 182, 171 } },
    { key = "enchant", class = 1, sub = 3, label = "Enchanting bag", holds = "enchanting materials only",
      skills = { 333 } },
    { key = "mining", class = 1, sub = 6, label = "Mining bag", holds = "ore, bars and stone only",
      skills = { 186, 164, 202 } },
    { key = "leather", class = 1, sub = 7, label = "Leatherworking bag", holds = "leather and hides only",
      skills = { 165, 393 } },
    { key = "engineering", class = 1, sub = 4, label = "Engineering bag", holds = "engineering parts only",
      skills = { 202 } },
    { key = "gem", class = 1, sub = 5, label = "Gem bag", holds = "gems only", skills = { 755 } },
    { key = "inscription", class = 1, sub = 8, label = "Inscription bag", holds = "inscription materials only",
      skills = { 773 } },
}
Bo.BAG_SPECIAL = SPECIAL

local SKILL_NAME = {
    [182] = "Herbalism", [171] = "Alchemy", [333] = "Enchanting", [186] = "Mining", [164] = "Blacksmithing",
    [202] = "Engineering", [165] = "Leatherworking", [393] = "Skinning", [755] = "Jewelcrafting",
    [773] = "Inscription",
}

-- what kind of bag a record is: "bag" for an ordinary one, a SPECIAL key
-- otherwise
local KIND_OF = {}
for _, sp in ipairs(SPECIAL) do KIND_OF[sp.class * 100 + sp.sub] = sp.key end
local function KindOf(r)
    if r[CLASS] == 1 and r[SUB] == 0 then return "bag" end
    return KIND_OF[r[CLASS] * 100 + r[SUB]]
end

---------------------------------------------------------------------------
-- Bag records, built once
---------------------------------------------------------------------------
local bags, bagById
local function Bags()
    if bags then return bags, bagById end
    B:Load()
    bags, bagById = {}, {}
    for _, r in ipairs(B.records) do
        if not r.spell and (r[CLASS] == 1 or r[CLASS] == 11) and N(r, V1) > 0 and KindOf(r) then
            bags[#bags + 1] = r
            bagById[r[ID]] = r
        end
    end
    return bags, bagById
end

local function Slots(r) return N(r, V1) end

---------------------------------------------------------------------------
-- Your own bags: bags 1-4 and the reagent bag slot (5) when the client has
-- one. { bag, id, rec, slots, kind } with id nil for an empty slot.
---------------------------------------------------------------------------
local function InvSlot(bag)
    local CC = C_Container
    if not (CC and CC.ContainerIDToInventoryID) then return nil end
    local ok, inv = pcall(CC.ContainerIDToInventoryID, bag)
    return ok and type(inv) == "number" and inv or nil
end

function Bo:OwnBags()
    local _, byId = Bags()
    local out = {}
    for bag = 1, 5 do
        local inv = InvSlot(bag)
        if inv then
            local id = GetInventoryItemID and GetInventoryItemID("player", inv)
            local rec = id and byId[id]
            local slots = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
            if (slots or 0) == 0 and rec then slots = Slots(rec) end
            out[#out + 1] = {
                bag = bag, id = id, rec = rec, slots = id and slots or 0,
                kind = rec and KindOf(rec) or (id and "bag") or nil, reagentSlot = bag == 5,
            }
        end
    end
    return out
end

-- The ammo your ranged weapon fires: "arrow", "bullet" or nil
local function AmmoKind()
    local id = GetInventoryItemID and GetInventoryItemID("player", 18)
    if not id then return nil end
    B:Load()
    for _, r in ipairs(B.records) do
        if r[ID] == id and not r.spell then
            if r[CLASS] ~= 2 then return nil end
            if r[SUB] == 3 then return "bullet" end
            if r[SUB] == 2 or r[SUB] == 18 then return "arrow" end
            return nil
        end
    end
end

---------------------------------------------------------------------------
-- What to buy
---------------------------------------------------------------------------
local function Price(r)
    if Bo.BuyCost then return Bo:BuyCost(r) end
    return B.Price(r)
end

local function Candidates(ctx, kind)
    local out = {}
    for _, r in ipairs((Bags())) do
        if KindOf(r) == kind and N(r, REQ) <= ctx.level and B.Usable(r, ctx.p) then out[#out + 1] = r end
    end
    return out
end

-- Per slot count the cheapest bag (priced first), bigger than `base`,
-- biggest first. Bags you can't buy (bind on pickup) only count when
-- `anyBond` is set.
local function BySize(list, base, anyBond)
    local best = {}
    for _, r in ipairs(list) do
        local n = Slots(r)
        if n > base and (anyBond or ns.IsTradable(r[ID])) then
            local cur = best[n]
            local p, cp = Price(r), cur and Price(cur)
            if not cur or (p and (not cp or p < cp)) then best[n] = r end
        end
    end
    local out = {}
    for _, r in pairs(best) do out[#out + 1] = r end
    table.sort(out, function(a, b)
        if Slots(a) ~= Slots(b) then return Slots(a) > Slots(b) end
        return a[ID] < b[ID]
    end)
    return out
end

-- Bigger bags a quest gives (bind on pickup, so never on sale) whose quest
-- you can still do at your level: { { r, quests = { questRow } } },
-- biggest first. A bag you carry or whose quest you turned in is left out:
-- these bags are unique.
local function QuestBags(ctx, plan)
    if not ns.RewardQuests then return {} end
    local owned = {}
    for _, b in ipairs(plan.own) do
        if b.id then owned[b.id] = true end
    end
    local out = {}
    for _, r in ipairs(Candidates(ctx, "bag")) do
        if Slots(r) > plan.base and not owned[r[ID]] and not ns.IsTradable(r[ID]) then
            local open, done = {}, false
            for _, q in ipairs(ns.RewardQuests(r[ID])) do
                if ctx.own and q.status == "done" then
                    done = true
                elseif (tonumber(q.reqLevel) or 0) <= ctx.level then
                    open[#open + 1] = q
                end
            end
            if not done and #open > 0 then out[#out + 1] = { r = r, quests = open } end
        end
    end
    table.sort(out, function(a, b)
        if Slots(a.r) ~= Slots(b.r) then return Slots(a.r) > Slots(b.r) end
        return a.r[ID] < b.r[ID]
    end)
    return out
end

local function HasSkill(p, lines)
    for _, l in ipairs(lines) do
        if (p.skills[l] or 0) > 0 then return l end
    end
end

-- Does this special bag matter to the character? Second value: why.
local function SpecialFor(sp, ctx, ammo)
    if sp.classes then
        if not sp.classes[ctx.class] then return false end
        if ammo and sp.ammo and sp.ammo ~= ammo then return false end
        return true, ctx.own and ammo and ("your " .. (ammo == "arrow" and "bow" or "gun") .. " fires " .. ammo .. "s") or nil
    end
    if not ctx.own then return false end -- professions: your own only
    if sp.anySkill then
        if next(ctx.p.skills) then return true end
        return false
    end
    local l = HasSkill(ctx.p, sp.skills)
    if l then return true, "for your " .. (SKILL_NAME[l] or "profession") end
    return false
end

-- Everything the page shows:
-- { own = { ... }, total, base, bigger = { r }, quest = { { r, quests } },
--   special = { { sp, why, have, rows } } }
function Bo:BagPlan(ctx)
    local plan = { own = {}, total = 0, special = {} }
    local base
    if ctx.own then
        plan.own = self:OwnBags()
        plan.total = 16 -- the backpack
        for _, b in ipairs(plan.own) do
            plan.total = plan.total + b.slots
            if not b.reagentSlot then
                if not b.id then base = 0
                elseif b.kind == "bag" and (not base or b.slots < base) then base = b.slots end
            end
        end
    end
    plan.base = base or 0
    plan.bigger = BySize(Candidates(ctx, "bag"), plan.base)
    while #plan.bigger > MAX_BIGGER do table.remove(plan.bigger) end
    plan.quest = QuestBags(ctx, plan)
    local ammo = ctx.own and AmmoKind() or nil
    local reagentSlot = false
    for _, b in ipairs(plan.own) do
        if b.reagentSlot then reagentSlot = true end
    end
    for _, sp in ipairs(SPECIAL) do
        local ok, why = SpecialFor(sp, ctx, ammo)
        if ok and not (sp.reagentSlot and not reagentSlot) then
            local have
            for _, b in ipairs(plan.own) do
                if b.kind == sp.key and (not have or b.slots > have.slots) then have = b end
            end
            local rows = BySize(Candidates(ctx, sp.key), have and have.slots or 0, true)
            while #rows > MAX_SPECIAL do table.remove(rows) end
            plan.special[#plan.special + 1] = { sp = sp, why = why, have = have, rows = rows }
        end
    end
    return plan
end

-- Matches the search box's leftover words?
local function Matches(text, r)
    return text == "" or B:Name(r):lower():find(text, 1, true) ~= nil
end

-- For the left list: how many bags would be an upgrade, and an icon.
function Bo:BagRow(ctx)
    local ok, plan = pcall(self.BagPlan, self, ctx)
    if not ok then return nil end
    local text = ctx.text or ""
    local wordMatch = text == "" or ("bags"):find(text, 1, true) or ("quiver"):find(text, 1, true)
    local n, icon = 0, nil
    for _, r in ipairs(plan.bigger) do
        if wordMatch or Matches(text, r) then n = n + 1; icon = icon or r end
    end
    for _, e in ipairs(plan.quest) do
        if wordMatch or Matches(text, e.r) then n = n + 1; icon = icon or e.r end
    end
    for _, e in ipairs(plan.special) do
        for _, r in ipairs(e.rows) do
            if wordMatch or Matches(text, r) then n = n + 1; icon = icon or r end
        end
    end
    if n == 0 and not wordMatch then return nil end
    return { key = "bags", label = "Bags", count = n, icon = icon, iconTex = BAG_ICON }
end

-- Bags an auction house scan should price: the bigger ones for you and
-- your special bags.
function Bo:BagScanItems()
    local ok, plan = pcall(self.BagPlan, self, self:Context(""))
    if not ok then return {} end
    local out = {}
    local function add(r)
        if ns.IsTradable(r[ID]) then out[#out + 1] = r[ID] end
    end
    -- every bigger size, not only the cheapest of each: the scan finds it
    for _, r in ipairs(Candidates(self:Context(""), "bag")) do
        if Slots(r) > plan.base then add(r) end
    end
    for _, e in ipairs(plan.special) do
        for _, r in ipairs(e.rows) do add(r) end
    end
    return out
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function PerSlot(p, extra)
    if not p or extra <= 0 then return "" end
    return "  |cff8c8c8c" .. Bo.ShortCoin(math.floor(p / extra + 0.5)) .. "|cff8c8c8c a slot|r"
end

local function Row(s, cy, r, title, line, right)
    local CW = UI.CW
    local b = s:Slot(34)
    b:SetPoint("TOPLEFT", 10, -cy)
    Bo.SetRecordSlot(b, r)
    local t = s:Text("GameFontNormalSmall")
    t:SetPoint("TOPLEFT", 52, -cy - 1)
    t:SetWidth(CW - 52 - 70)
    t:SetWordWrap(false)
    t:SetText(title)
    local l = s:Text("GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", 52, -cy - 17)
    l:SetWidth(CW - 52 - 12)
    l:SetWordWrap(false)
    l:SetText(line)
    local p = s:Text("GameFontHighlightSmall")
    p:SetPoint("TOPRIGHT", s, "TOPRIGHT", -10, -cy - 1)
    p:SetJustifyH("RIGHT")
    p:SetText(right or "")
    return cy + 42
end

local function PriceText(r)
    local p, from = Price(r)
    if not ns.IsTradable(r[ID]) then return "|cff8c8c8cnot sold|r", nil end
    if not p then return Bo.ShortCoin(nil), nil end
    return Bo.ShortCoin(p) .. (from == "vendor" and " |cff8c8c8cvendor|r" or ""), p
end

local function DrawOwn(ui, plan, y)
    local TOP = UI.SECTION_TOP
    local s = ui:AcquireSection("Your bags  |cff8c8c8c" .. plan.total .. " slots|r", y)
    local x, size = 10, 34
    for _, b in ipairs(plan.own) do
        local slot = s:Slot(size)
        slot:SetPoint("TOPLEFT", x, -TOP)
        if b.id then
            ns.SetSlot(slot, "item:" .. b.id)
        else
            slot.link, slot.tipLink, slot.extra = nil, nil, nil
            slot.label = b.reagentSlot and "Empty reagent bag slot" or "Empty bag slot"
            slot.icon:SetTexture(EMPTY_ICON)
            slot.count:SetText("")
            slot:Show()
        end
        local lbl = s:Text("GameFontHighlightSmall")
        lbl:SetPoint("TOP", slot, "BOTTOM", 0, -2)
        lbl:SetText(b.id and tostring(b.slots) or "|cffff8040empty|r")
        x = x + size + 14
        if b.reagentSlot then
            local tag = s:Text("GameFontDisableSmall")
            tag:SetPoint("BOTTOM", slot, "TOP", 0, 2)
            tag:SetText("reagent")
        end
    end
    local note = s:Text("GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", x + 6, -TOP - 2)
    note:SetWidth(UI.CW - x - 16)
    note:SetJustifyH("LEFT")
    local parts = { "Backpack 16 and " .. #plan.own .. " bag slots." }
    if plan.base == 0 then
        parts[#parts + 1] = "|cffff8040An empty bag slot:|r any bag is an upgrade."
    else
        parts[#parts + 1] = "Smallest bag: " .. plan.base .. " slots."
    end
    note:SetText(table.concat(parts, " "))
    return UI.Finish(s, TOP + 56, y)
end

local function DrawBigger(ui, ctx, plan, y)
    local TOP = UI.SECTION_TOP
    local rows = {}
    for _, r in ipairs(plan.bigger) do
        if Matches(ctx.text, r) or ("bags"):find(ctx.text, 1, true) then rows[#rows + 1] = r end
    end
    local sub = ctx.own and (plan.base > 0 and ("than your " .. plan.base .. "-slot bag") or "for your empty slot")
        or "for any character"
    local s = ui:AcquireSection("Bigger bags  |cff8c8c8c" .. sub .. "|r", y)
    local cy = TOP
    -- best value: the least per extra slot
    local bestValue, bestPer
    for _, r in ipairs(rows) do
        local p = select(2, PriceText(r))
        local extra = Slots(r) - plan.base
        if p and extra > 0 and (not bestPer or p / extra < bestPer) then bestValue, bestPer = r, p / extra end
    end
    for i, r in ipairs(rows) do
        local text, p = PriceText(r)
        local extra = Slots(r) - plan.base
        local tags = ""
        if i == 1 then tags = tags .. "  |cff40ff40biggest|r" end
        if r == bestValue and #rows > 1 then tags = tags .. "  |cff40ff40best value|r" end
        cy = Row(s, cy, r, Bo.NameText(r) .. tags,
            Slots(r) .. " slots" .. (ctx.own and ("  |cff40ff40+" .. extra .. "|r") or "") .. PerSlot(p, ctx.own and extra or Slots(r)),
            text)
    end
    if #rows == 0 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText("No bigger bag on sale for your level. Your bags are the biggest there are.")
        cy = cy + 18
    end
    return UI.Finish(s, cy, y)
end

local function QuestLevelText(q)
    local lv = tonumber(q.level)
    local req = tonumber(q.reqLevel)
    if lv and req and req ~= lv then return "level " .. lv .. ", needs " .. req end
    if lv or req then return "level " .. (lv or req) end
    return ""
end

-- Bigger bags from quests: one row per bag, then a line per quest that
-- gives it (click to open the quest).
local function DrawQuest(ui, ctx, plan, y)
    local TOP = UI.SECTION_TOP
    local list = {}
    for _, e in ipairs(plan.quest) do
        if Matches(ctx.text, e.r) or ("bags"):find(ctx.text, 1, true) or ("quest"):find(ctx.text, 1, true) then
            list[#list + 1] = e
        end
    end
    if #list == 0 then return y end
    local s = ui:AcquireSection("Bigger bags from quests  |cff8c8c8cbind on pickup, one of each|r", y)
    local cy = TOP
    for _, e in ipairs(list) do
        local r = e.r
        local extra = Slots(r) - plan.base
        cy = Row(s, cy, r, Bo.NameText(r),
            Slots(r) .. " slots" .. (ctx.own and ("  |cff40ff40+" .. extra .. "|r") or ""),
            "|cffffd100quest reward|r")
        for _, q in ipairs(e.quests) do
            local t = s:Text("GameFontHighlightSmall")
            t:SetPoint("TOPLEFT", 52, -cy + 4)
            t:SetWidth(UI.CW - 52 - 12)
            t:SetWordWrap(false)
            local status = q.status == "active" and "  |cff40c0ffin your quest log|r"
                or q.status == "ready" and "  |cff40ff40ready to turn in|r" or ""
            local where = q.zone and ("  |cff8c8c8c" .. q.zone .. "|r") or ""
            t:SetText("|cffffd100" .. q.name .. "|r  |cff8c8c8c" .. QuestLevelText(q) .. "|r" .. where .. status)
            local a = s:LinkArea("quest:" .. q.quest, q)
            a:SetPoint("TOPLEFT", 48, -cy + 6)
            a:SetSize(UI.CW - 52 - 8, 16)
            cy = cy + 16
        end
        cy = cy + 4
    end
    return UI.Finish(s, cy, y)
end

local function DrawSpecial(ui, ctx, e, y)
    local TOP = UI.SECTION_TOP
    local sp = e.sp
    local s = ui:AcquireSection(sp.label .. "  |cff8c8c8c" .. sp.holds .. "|r", y)
    local cy = TOP
    local head = s:Text("GameFontHighlightSmall")
    head:SetPoint("TOPLEFT", 10, -cy)
    head:SetWidth(UI.CW - 20)
    head:SetJustifyH("LEFT")
    local why = e.why and (" (" .. e.why .. ")") or ""
    if e.have then
        head:SetText("You have " .. (e.have.rec and Bo.NameText(e.have.rec) or "one") .. ", "
            .. e.have.slots .. " slots" .. why .. ".")
    elseif not ctx.own then
        head:SetText("For a " .. Bo.ClassLabel(ctx.class) .. ".")
    else
        head:SetText("You have none" .. why .. "."
            .. (sp.reagentSlot and " It goes in the reagent bag slot, so it costs no bag slot." or " It takes one of your bag slots."))
    end
    cy = cy + 18
    for _, r in ipairs(e.rows) do
        local text, p = PriceText(r)
        local extra = Slots(r) - (e.have and e.have.slots or 0)
        cy = Row(s, cy, r, Bo.NameText(r),
            Slots(r) .. " slots" .. (e.have and ("  |cff40ff40+" .. extra .. "|r") or "") .. PerSlot(p, extra),
            text)
    end
    if #e.rows == 0 then
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -cy)
        t:SetText(e.have and "Yours is the biggest you can use." or "None you can use at this level.")
        cy = cy + 18
    end
    return UI.Finish(s, cy, y)
end

-- The page body; returns the new y.
function Bo:DrawBags(ui, ctx, y)
    local plan = self:BagPlan(ctx)
    if ctx.own then y = DrawOwn(ui, plan, y) end
    y = DrawBigger(ui, ctx, plan, y)
    y = DrawQuest(ui, ctx, plan, y)
    for _, e in ipairs(plan.special) do y = DrawSpecial(ui, ctx, e, y) end
    if not ctx.own then
        local s = ui:AcquireSection("Profession bags", y)
        local t = s:Text("GameFontDisableSmall")
        t:SetPoint("TOPLEFT", 10, -UI.SECTION_TOP)
        t:SetWidth(UI.CW - 20)
        t:SetJustifyH("LEFT")
        t:SetText("Herb, enchanting, mining and reagent bags follow your own professions: clear the class and level in the search box to see them.")
        y = UI.Finish(s, UI.SECTION_TOP + 30, y)
    end
    return y
end

-- Equipping a bag or turning in a quest redraws the page
local ev = CreateFrame("Frame")
ev:RegisterEvent("BAG_CONTAINER_UPDATE")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:SetScript("OnEvent", function()
    if UI.stack and UI.stack[UI.pos] == "boosts:bags" and UI.OnDataChanged then UI:OnDataChanged(true) end
end)
