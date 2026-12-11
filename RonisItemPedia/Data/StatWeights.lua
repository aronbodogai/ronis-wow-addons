-- Stat weights per spec, copied from Wowhead's WoW Forever item search
-- (the class presets of "Create weight scale" on
-- https://www.wowhead.com/forever/items). Taken 2026-12-08; to refresh, open
-- that page and run WH.Weights.getPresets() in the browser console.
--
-- Keys are Wowhead's stat filter IDs, kept as Wowhead has them; BoostSet.lua
-- maps them to our stat IDs and scales them.
--   20 Strength, 21 Agility, 22 Stamina, 23 Intellect, 24 Spirit,
--   37 melee attack power, 38 ranged attack power, 41 armor, 42 defense,
--   43 block value, 45 dodge, 46 parry, 50 healing, 52 arcane, 54 frost,
--   56 nature, 57 shadow spell power, 61 mana per 5 sec., 94 spell
--   penetration, 96 crit, 119 hit, 123 spell power, 134 melee DPS,
--   137 melee speed, 138 ranged DPS, 141 ranged speed, 235 feral attack power
local _, ns = ...

ns.STAT_WEIGHT_SOURCE = "Wowhead (WoW Forever item search presets)"
ns.STAT_WEIGHTS = {
    -- [classID] = { { label, weights }... }: Wowhead's presets, the damage
    -- spec first (the default)
    [1] = { -- Warrior
        { "Fury DPS", { [20] = 4, [21] = 2, [37] = 2, [96] = 40, [119] = 40, [134] = 28, [137] = 100 } },
        { "Threat Tank", { [20] = 7, [21] = 4, [37] = 4, [42] = 1, [43] = 3, [46] = 28, [96] = 81, [119] = 100, [134] = 28 } },
        { "Mitigation Tank", { [20] = 0, [21] = 6, [22] = 6, [41] = 0, [42] = 16, [43] = 3, [45] = 100, [46] = 100 } },
    },
    [2] = { -- Paladin
        { "Retribution DPS", { [20] = 4, [21] = 2, [37] = 2, [96] = 30, [119] = 40, [134] = 28, [137] = 100 } },
        { "Healer", { [23] = 5, [50] = 5, [61] = 15, [96] = 100, [123] = 5 } },
    },
    [3] = { -- Hunter
        { "DPS", { [21] = 3, [38] = 1, [96] = 29, [119] = 22, [138] = 14, [141] = 100 } },
    },
    [4] = { -- Rogue
        { "Combat", { [20] = 2, [21] = 4, [37] = 2, [96] = 46, [119] = 36, [134] = 28, [137] = 100 } },
        { "Daggers", { [20] = 2, [21] = 4, [37] = 2, [96] = 40, [119] = 32, [134] = 28, [137] = 100 } },
    },
    [5] = { -- Priest
        { "Shadow DPS", { [23] = 0, [57] = 10, [96] = 24, [119] = 100, [123] = 10 } },
        { "Healer", { [23] = 33, [24] = 24, [50] = 29, [61] = 100, [123] = 29 } },
        { "Tier 2 Healer", { [23] = 33, [24] = 34, [50] = 29, [61] = 100, [123] = 29 } },
    },
    [7] = { -- Shaman
        { "Enhancement DPS", { [20] = 4, [21] = 2, [37] = 2, [96] = 47, [119] = 48, [134] = 28, [137] = 100 } },
        { "Elemental DPS", { [23] = 1, [56] = 10, [94] = 27, [96] = 80, [119] = 100, [123] = 10 } },
        { "Healer", { [23] = 20, [50] = 17, [61] = 100, [123] = 17 } },
    },
    [8] = { -- Mage
        { "DPS", { [23] = 1, [54] = 7, [94] = 30, [96] = 81, [119] = 100, [123] = 7 } },
    },
    [9] = { -- Warlock
        { "DPS", { [23] = 1, [57] = 5, [96] = 65, [119] = 100, [123] = 5 } },
    },
    [11] = { -- Druid
        { "Feral DPS", { [20] = 11, [21] = 10, [37] = 5, [96] = 100, [119] = 68, [235] = 5 } },
        { "Feral Tank", { [21] = 6, [22] = 16, [41] = 2, [42] = 12, [45] = 100 } },
        { "Balance DPS", { [23] = 1, [52] = 11, [96] = 74, [119] = 100, [123] = 11 } },
        { "Healer", { [23] = 3, [24] = 5, [50] = 10, [61] = 30, [96] = 100, [123] = 10 } },
    },
}
