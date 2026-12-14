-- Minimal mock of the WoW Forever client for Roni's ItemPedia's offline tests.
--
-- mock.NewSession(opts) builds a fresh global environment for one login.
-- Addon files run inside it with their own globals; saved variables are
-- carried between sessions like the real client does. Frames only have the
-- methods defined here: calling anything else fails, like a typo would.
--
-- opts = {
--   saved  = { RonisItemPediaDB = ... },  -- from a previous session
--   class  = "MAGE" (default), level = 40, race = 1 (Human),
--   profs  = { { line = 333, name = "Enchanting", rank = 150 }, ... },
--   cached = { [itemID] = true }: items GetItemInfo answers for (the rest
--            are "not cached yet", like most items on a fresh client)
-- }
-- Session controls: S.Advance(sec), S.Fire(event, ...), S.Slash(cmd, msg).
local mock = {}

local CLASS_IDS = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11,
}

local function Builtins(S)
    return {
        string = string, table = table, math = math,
        pairs = pairs, ipairs = ipairs, next = next, select = select, type = type,
        tostring = tostring, tonumber = tonumber, pcall = pcall, xpcall = xpcall,
        error = error, assert = assert, setmetatable = setmetatable,
        getmetatable = getmetatable, rawget = rawget, rawset = rawset, rawequal = rawequal,
        unpack = table.unpack, format = string.format, strlen = string.len,
        strlower = string.lower, strupper = string.upper, strsub = string.sub, strfind = string.find,
        floor = math.floor, max = math.max, min = math.min, tinsert = table.insert,
        tremove = table.remove, sort = table.sort,
        strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        time = function() return 1800000000 + math.floor(S.now) end,
        print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
            S.printLog[#S.printLog + 1] = table.concat(parts, " ")
        end,
    }
end

function mock.NewSession(opts)
    local S = { now = 0, timers = {}, frames = {}, printLog = {}, missing = {}, opts = opts }
    local env = {}
    local builtins = Builtins(S)
    S.env = env

    setmetatable(env, { __index = function(_, k)
        local v = builtins[k]
        if v ~= nil then return v end
        S.missing[k] = true -- read of a global the mock does not define
        return nil
    end })
    env._G = env
    for k, v in pairs(opts.saved or {}) do env[k] = v end
    for k, v in pairs(opts.globals or {}) do env[k] = v end -- other addons (Auctionator, TSM_API)

    -------------------------------------------------------------------------
    -- Time, timers, events
    -------------------------------------------------------------------------
    env.GetTime = function() return S.now end
    env.IsPlayerMoving = function() return S.moving or false end
    env.C_Timer = {
        After = function(sec, fn) S.timers[#S.timers + 1] = { due = S.now + sec, fn = fn } end,
        -- a 0 second ticker runs once a frame; a frame is 0.01 s here
        NewTicker = function(sec, fn, iterations)
            local ticker, n = { cancelled = false }, 0
            function ticker:Cancel() self.cancelled = true end
            function ticker:IsCancelled() return self.cancelled end
            local step = math.max(sec or 0, 0.01)
            local function Tick()
                if ticker.cancelled then return end
                n = n + 1
                fn(ticker)
                if not ticker.cancelled and not (iterations and n >= iterations) then
                    S.timers[#S.timers + 1] = { due = S.now + step, fn = Tick }
                end
            end
            S.timers[#S.timers + 1] = { due = S.now + step, fn = Tick }
            return ticker
        end,
    }
    function S.Advance(sec)
        local target = S.now + (sec or 0)
        while true do
            local best, bi
            for i, t in ipairs(S.timers) do
                if t.due <= target and (not best or t.due < best.due) then best, bi = t, i end
            end
            if not best then break end
            table.remove(S.timers, bi)
            S.now = math.max(S.now, best.due)
            best.fn()
        end
        S.now = target
    end
    function S.Fire(event, ...)
        for _, f in ipairs(S.frames) do
            if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
        end
    end

    -------------------------------------------------------------------------
    -- Widgets
    -------------------------------------------------------------------------
    local Region = {}
    Region.__index = function(self, k)
        local m = Region[k]
        if m then return m end
        if type(k) == "string" and k:sub(1, 1) == "_" then return nil end
        local kindMethods = rawget(self, "_kindMethods")
        if kindMethods and kindMethods[k] then return kindMethods[k] end
        return nil -- addon's own fields on frames
    end

    local function IsVisible(self)
        if not self._shown then return false end
        if self._parent then return IsVisible(self._parent) end
        return true
    end
    local function FireShow(self)
        if self._scripts and self._scripts.OnShow then self._scripts.OnShow(self) end
        for _, c in ipairs(self._children or {}) do
            if c._shown then FireShow(c) end
        end
    end
    local function FireHide(self)
        if self._scripts and self._scripts.OnHide then self._scripts.OnHide(self) end
        for _, c in ipairs(self._children or {}) do
            if c._shown then FireHide(c) end
        end
    end

    function Region:Show()
        if self._shown then return end
        self._shown = true
        if IsVisible(self) then FireShow(self) end
    end
    function Region:Hide()
        if not self._shown then return end
        local was = IsVisible(self)
        self._shown = false
        if was then FireHide(self) end
    end
    function Region:SetShown(v) if v then self:Show() else self:Hide() end end
    function Region:IsShown() return self._shown end
    function Region:IsVisible() return IsVisible(self) end
    function Region:SetPoint(...) self._points[#self._points + 1] = { ... } end
    function Region:GetPoint(i)
        local p = self._points[i or 1]
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end
    function Region:ClearAllPoints() self._points = {} end
    function Region:SetAllPoints() end
    function Region:SetSize(w, h) self._w, self._h = w, h end
    function Region:SetWidth(w) self._w = w end
    function Region:SetHeight(h) self._h = h end
    function Region:GetWidth() return self._w or 0 end
    function Region:GetHeight() return self._h or 0 end
    function Region:GetLeft() return S.left or 600 end
    function Region:GetTop() return S.top or 400 end
    function Region:GetParent() return self._parent end
    function Region:GetName() return self._name end
    function Region:SetAlpha(a) self._alpha = a end
    function Region:GetAlpha() return self._alpha or 1 end
    function Region:IsMouseOver() return self._mouseOver or false end

    local FontStringMethods = {
        SetText = function(self, t) self._text = t end,
        GetText = function(self) return self._text end,
        SetJustifyH = function() end, SetJustifyV = function() end,
        SetWordWrap = function() end, SetTextColor = function(self, r, g, b) self._color = { r, g, b } end,
        GetTextColor = function(self) local c = self._color or { 1, 1, 1 } return c[1], c[2], c[3], 1 end,
        SetFontObject = function() end,
        GetStringHeight = function(self)
            local len = #(tostring(self._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            local per = math.max(1, math.floor((self._w or 200) / 6))
            return 13 * math.max(1, math.ceil(len / per))
        end,
        GetStringWidth = function(self) return 6 * #tostring(self._text or "") end,
    }
    local TextureMethods = {
        SetTexture = function(t, p) t._texture = p end,
        SetColorTexture = function() end, SetTexCoord = function() end,
    }

    local FrameMethods = {}
    function FrameMethods:SetScript(name, fn) self._scripts[name] = fn end
    function FrameMethods:GetScript(name) return self._scripts[name] end
    function FrameMethods:HookScript(name, fn)
        local old = self._scripts[name]
        self._scripts[name] = function(...) if old then old(...) end fn(...) end
    end
    function FrameMethods:RegisterEvent(e) self._events[e] = true end
    function FrameMethods:UnregisterEvent(e) self._events[e] = nil end
    function FrameMethods:EnableMouse() end
    function FrameMethods:SetMovable() end
    function FrameMethods:RegisterForDrag() end
    function FrameMethods:SetClampedToScreen() end
    function FrameMethods:SetFrameStrata() end
    function FrameMethods:SetToplevel() end
    function FrameMethods:SetFrameLevel(l) self._level = l end
    function FrameMethods:GetFrameLevel() return self._level or 1 end
    function FrameMethods:GetCenter() return 0, 0 end
    function FrameMethods:GetEffectiveScale() return 1 end
    function FrameMethods:SetAttribute(k, v) self._attrs = self._attrs or {}; self._attrs[k] = v end
    function FrameMethods:GetAttribute(k) return self._attrs and self._attrs[k] end
    function FrameMethods:EnableMouseWheel() end
    function FrameMethods:StartMoving() end
    function FrameMethods:StopMovingOrSizing() end
    function FrameMethods:SetScrollChild(c) self._scrollChild = c end
    function FrameMethods:SetVerticalScroll(v) self._vscroll = v end
    function FrameMethods:GetVerticalScroll() return self._vscroll or 0 end
    function FrameMethods:CreateFontString(name)
        local fs = setmetatable({ _type = "FontString", _shown = true, _points = {}, _parent = self,
            _kindMethods = FontStringMethods, _name = name }, Region)
        self._children[#self._children + 1] = fs
        if name then env[name] = fs end
        return fs
    end
    function FrameMethods:CreateTexture()
        local t = setmetatable({ _type = "Texture", _shown = true, _points = {}, _parent = self,
            _kindMethods = TextureMethods }, Region)
        self._children[#self._children + 1] = t
        return t
    end
    local BackdropMethods = {
        SetBackdrop = function(self, b) self._backdrop = b end,
        SetBackdropColor = function() end, SetBackdropBorderColor = function() end,
    }
    local ButtonMethods = {
        RegisterForClicks = function() end,
        SetText = function(self, t) self._text = t end,
        GetText = function(self) return self._text end,
        SetEnabled = function(self, v) self._enabled = v and true or false end,
        IsEnabled = function(self) return self._enabled end,
        SetNormalTexture = function() end, SetPushedTexture = function() end,
        SetDisabledTexture = function() end, SetHighlightTexture = function() end,
        Click = function(self, button)
            if self._enabled and self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton", false) end
        end,
    }
    local CheckButtonMethods = {
        SetChecked = function(self, v) self._checked = v and true or false end,
        GetChecked = function(self) return self._checked end,
        Click = function(self, button)
            if not self._enabled then return end
            self._checked = not self._checked
            if self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton", false) end
        end,
    }
    local EditBoxMethods = {
        SetText = function(self, t)
            self._text = tostring(t or "")
            if self._scripts.OnTextChanged then self._scripts.OnTextChanged(self, false) end
        end,
        GetText = function(self) return self._text or "" end,
        SetAutoFocus = function() end, SetMaxLetters = function() end, SetJustifyH = function() end,
        SetFontObject = function() end,
        HasFocus = function(self) return self._focus or false end,
        SetFocus = function(self) self._focus = true end,
        ClearFocus = function(self) self._focus = false end,
    }
    -- typing into an edit box (OnTextChanged with userInput = true)
    function S.Type(box, text)
        box._text = text
        box._scripts.OnTextChanged(box, true)
    end
    local TooltipMethods = {
        SetOwner = function(self, owner) self._owner = owner; self._lines = {} end,
        GetOwner = function(self) return self._owner end,
        ClearLines = function(self) self._lines = {} end,
        SetHyperlink = function(self, link) self._link = link; self._lines = { "name", "line for " .. link } end,
        SetText = function(self, t) self._lines = { t } end,
        AddLine = function(self, t) self._lines[#self._lines + 1] = t end,
        NumLines = function(self) return #(self._lines or {}) end,
        GetItem = function() return nil end,
    }

    local function Merge(...)
        local out = {}
        for i = 1, select("#", ...) do
            for k, v in pairs((select(i, ...))) do out[k] = v end
        end
        return out
    end

    local KNOWN_TEMPLATES = {
        BackdropTemplate = true, UIPanelButtonTemplate = true, UICheckButtonTemplate = true,
        InputBoxTemplate = true, UIPanelScrollFrameTemplate = true, UIPanelCloseButton = true,
        GameTooltipTemplate = true, SecureActionButtonTemplate = true,
    }

    function env.CreateFrame(kind, name, parent, template)
        if template then
            for t in template:gmatch("[^,%s]+") do
                if not KNOWN_TEMPLATES[t] then error("mock: unknown template " .. t, 2) end
            end
        end
        local methods = { FrameMethods }
        if template and template:find("BackdropTemplate") then methods[#methods + 1] = BackdropMethods end
        if kind == "Button" then methods[#methods + 1] = ButtonMethods end
        if kind == "CheckButton" then
            methods[#methods + 1] = ButtonMethods
            methods[#methods + 1] = CheckButtonMethods
        end
        if kind == "EditBox" then methods[#methods + 1] = EditBoxMethods end
        if kind == "GameTooltip" then methods[#methods + 1] = TooltipMethods end
        local f = setmetatable({
            _type = kind, _name = name, _parent = parent, _shown = true, _points = {},
            _scripts = {}, _events = {}, _children = {}, _enabled = true,
            _kindMethods = Merge(table.unpack(methods)),
        }, Region)
        if parent then table.insert(parent._children, f) end
        S.frames[#S.frames + 1] = f
        if name then env[name] = f end
        if template and template:find("UICheckButtonTemplate") then f.Text = f:CreateFontString() end
        if template and template:find("UIPanelScrollFrameTemplate") then
            f.ScrollBar = env.CreateFrame("Slider", name and (name .. "ScrollBar"), f)
        end
        if kind == "GameTooltip" and name then
            for i = 1, 30 do
                f:CreateFontString(name .. "TextLeft" .. i)
                f:CreateFontString(name .. "TextRight" .. i)
            end
        end
        return f
    end

    env.UIParent = env.CreateFrame("Frame", "UIParent")
    env.WorldFrame = env.CreateFrame("Frame", "WorldFrame")
    env.UISpecialFrames = {}
    env.Minimap = env.CreateFrame("Frame", "Minimap", env.UIParent)
    env.GetCursorPosition = function() return 0, 0 end
    env.GameTooltip = env.CreateFrame("GameTooltip", "GameTooltip", env.UIParent)
    env.GameTooltip:Hide()
    env.GameTooltip_Hide = function() env.GameTooltip:Hide() end
    S.addonFolders = { RonisItemPedia = true }
    env.C_AddOns = {
        DoesAddOnExist = function(name) return S.addonFolders[name] or false end,
        GetAddOnMetadata = function(name, key)
            if name == "RonisItemPedia" and key == "Version" then return S.addonVersion or "@project-version@" end
        end,
    }
    env.SlashCmdList = {}
    env.hooksecurefunc = function(a, b, c)
        local tbl, name, fn = env, a, b
        if type(a) == "table" then tbl, name, fn = a, b, c end
        local old = tbl[name]
        tbl[name] = function(...)
            local r = { old(...) }
            fn(...)
            return table.unpack(r)
        end
    end
    env.SetItemRef = function() end
    env.InCombatLockdown = function() return S.inCombat or false end
    env.HandleModifiedItemClick = function() end
    env.IsAltKeyDown = function() return false end
    env.GetMouseFoci = function() return S.mouseFoci or {} end
    env.IsModifiedClick = function() return false end
    env.GetMouseButtonClicked = function() return "LeftButton" end
    env.BreakUpLargeNumbers = function(n)
        local s = tostring(n)
        return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
    end

    -------------------------------------------------------------------------
    -- Player
    -------------------------------------------------------------------------
    local class = opts.class or "MAGE"
    env.UnitClass = function() return class:sub(1, 1) .. class:sub(2):lower(), class, CLASS_IDS[class] end
    env.UnitRace = function() return "Human", "Human", opts.race or 1 end
    env.UnitLevel = function() return opts.level or 40 end
    env.UnitName = function(u)
        if u and u ~= "player" and S.units[u] then return S.units[u].name end
        return "Tester", "Mock"
    end
    env.GetRaidTargetIndex = function(u) return S.units[u] and S.units[u].mark end
    env.SetRaidTarget = function(u, i) if S.units[u] then S.units[u].mark = i end end
    env.GetRealmName = function() return "Mock" end
    env.UnitFactionGroup = function() return "Alliance", "Alliance" end
    -- other units: S.units[unit] = { guid = "Creature-0-1-2-3-<npcID>-<spawn>", player = bool }
    S.units = {}
    env.UnitExists = function(u) return S.units[u] ~= nil end
    env.UnitGUID = function(u) return S.units[u] and S.units[u].guid end
    env.UnitIsPlayer = function(u) return S.units[u] and S.units[u].player or false end
    env.UnitCreatureID = function(u) return S.units[u] and S.units[u].creatureID end
    -- a value the client hides from addons: indexing it errors like the real one
    S.SECRET = setmetatable({}, { __index = function() error("attempt to index a secret string value") end })
    env.issecretvalue = function(v) return v == S.SECRET end
    local profs = opts.profs or {}
    env.GetProfessions = function()
        return profs[1] and 1 or nil, profs[2] and 2 or nil, nil, nil, nil, nil
    end
    env.GetProfessionInfo = function(i)
        local p = profs[i]
        if not p then return nil end
        return p.name, 136240, p.rank, 300, 0, 0, p.line
    end
    env.C_SkillInfo = { GetSkillLineInfoByID = function() return nil end }
    env.C_Reputation = { GetFactionDataByID = function() return nil end }
    env.C_SpellBook = { IsSpellKnown = function() return false end }

    -------------------------------------------------------------------------
    -- Items and spells. Names, qualities and icons the client knows offline
    -- come from the addon's own data; GetItemInfo only answers for cached ones.
    -------------------------------------------------------------------------
    S.itemRequests = 0
    local cached = opts.cached or {}
    env.C_Item = {
        GetItemInfo = function(ref)
            local id = type(ref) == "number" and ref or tonumber(tostring(ref):match("item:(%d+)") or "")
            if type(ref) == "string" and not ref:find("item:") then return nil end
            S.itemRequests = S.itemRequests + 1
            if not (id and cached[id]) then return nil end
            local name, quality = S.ns.ItemMeta(id)
            return name, "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. name .. "]|h|r", quality, 60, 55,
                "Armor", "Plate", 1, "INVTYPE_HEAD", 134400, 12345, 4, 4, 2
        end,
        GetItemIconByID = function() return 134400 end,
        GetItemCount = function() return 0 end,
        RequestLoadItemDataByID = function() end,
        GetItemSubClassInfo = function(c, s) return "Sub " .. c .. "/" .. s end,
    }
    env.C_Container = {
        GetContainerNumSlots = function(bag) return S.bagSlots and S.bagSlots[bag] or 0 end,
        -- bags 1-4 sit in inventory slots 31-34, the reagent bag in 35
        ContainerIDToInventoryID = function(bag) return 30 + bag end,
        GetContainerItemLink = function() return nil end,
    }
    env.C_Spell = {
        GetSpellInfo = function(id) return { name = "Spell " .. id, iconID = 136243 } end,
        GetSpellLink = function(id) return "|Hspell:" .. id .. "|h[Spell " .. id .. "]|h" end,
    }
    env.C_CurrencyInfo = { GetCoinTextureString = function(c) return c .. "c" end }
    env.C_QuestLog = {
        GetNumQuestLogEntries = function() return 0 end,
        GetInfo = function() return nil end,
        IsQuestFlaggedCompleted = function() return false end,
    }
    env.C_Map = { GetBestMapForUnit = function() return nil end }
    env.GetInventoryItemID = function(_, slot) return S.equipped and S.equipped[slot] end
    -- a fake auction house: S.ah = { [itemID] = { { unitPrice, quantity }, ... } }
    env.C_AuctionHouse = {
        MakeItemKey = function(id) return { itemID = id } end,
        IsThrottledMessageSystemReady = function() return true end,
        SendSearchQuery = function(key)
            S.ahQueries = (S.ahQueries or 0) + 1
            env.C_Timer.After(0.05, function() S.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID) end)
        end,
        GetNumCommoditySearchResults = function(id) return #((S.ah or {})[id] or {}) end,
        GetCommoditySearchResultInfo = function(id, i)
            local r = ((S.ah or {})[id] or {})[i]
            return r and { unitPrice = r[1], quantity = r[2] } or nil
        end,
        GetNumItemSearchResults = function() return 0 end,
        GetItemSearchResultInfo = function() return nil end,
    }

    -------------------------------------------------------------------------
    -- Loading
    -------------------------------------------------------------------------
    function S.Load(addonDir, addonName)
        local toc = assert(READFILE(addonDir .. "/" .. addonName .. ".toc"))
        local ns = {}
        S.ns = ns
        for line in toc:gmatch("[^\r\n]+") do
            if not line:match("^%s*#") and line:match("%S") then
                local file = line:gsub("\\", "/"):match("^%s*(.-)%s*$")
                local src = assert(READFILE(addonDir .. "/" .. file), "missing file " .. file)
                local chunk, err = load(src, "@" .. addonName .. "/" .. file, "t", env)
                if not chunk then error(err, 0) end
                chunk(addonName, ns)
            end
        end
        return ns
    end

    function S.Login(addonDir, addonName)
        S.Load(addonDir, addonName)
        S.Fire("ADDON_LOADED", addonName)
        S.Fire("PLAYER_LOGIN")
        S.Fire("PLAYER_ENTERING_WORLD", true, false)
    end

    function S.Slash(cmd, msg)
        for k, fn in pairs(env.SlashCmdList) do
            for i = 1, 9 do
                if env["SLASH_" .. k .. i] == cmd then return fn(msg or "") end
            end
        end
        error("unknown slash command " .. cmd)
    end

    return S
end

-- Deep copy of saved variables between sessions (data only, like the client).
function mock.CopySaved(v)
    if type(v) ~= "table" then
        if type(v) == "function" or type(v) == "userdata" then return nil end
        return v
    end
    local out = {}
    for k, x in pairs(v) do out[mock.CopySaved(k)] = mock.CopySaved(x) end
    return out
end

-- Every function the mock defines, as "Name" or "C_X.Name" (for the API check).
function mock.DefinedFunctions(env)
    local out = {}
    for k, v in pairs(env) do
        if type(k) == "string" and type(v) == "function" then out[#out + 1] = k end
        if type(k) == "string" and k:match("^C_") and type(v) == "table" then
            for k2, v2 in pairs(v) do
                if type(v2) == "function" then out[#out + 1] = k .. "." .. k2 end
            end
        end
    end
    table.sort(out)
    return out
end

return mock
