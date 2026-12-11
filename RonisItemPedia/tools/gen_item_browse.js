#!/usr/bin/env node
// Generates RonisItemPedia/Data/ItemBrowse.lua: what the item browser filters
// on (category, slot, levels, weapon damage, armor, stats, effects,
// requirements) for every item, plus the slot and stats of every enchanting
// formula. Taken from the WoW Forever client's DB2 tables, so the browser
// works for items the game has not cached yet.
//
// Usage:
//   node tools/gen_item_browse.js <dir-with-csvs> <build> > Data/ItemBrowse.lua
// Needed tables (https://wago.tools/db2/<Table>/csv?build=<build>):
//   Item, ItemSparse, ItemEffect, ItemXItemEffect, SpellEffect, SpellName,
//   SpellMisc, SpellDuration,
//   SpellEquippedItems, SpellItemEnchantment, SkillLine, SkillLineAbility, RandPropPoints,
//   ItemArmorQuality, ItemArmorShield, ItemArmorTotal, ArmorLocation,
//   ItemDamageOneHand, ItemDamageOneHandCaster, ItemDamageTwoHand,
//   ItemDamageTwoHandCaster, ItemDamageRanged, ItemDamageThrown,
//   ItemDamageWand, ItemDamageAmmo, SpellCategories, SpellCooldowns.
"use strict";
const fs = require("fs");
const path = require("path");

const [dir, build] = process.argv.slice(2);
if (!dir || !build) {
  console.error("usage: gen_item_browse.js <csv-dir> <build>");
  process.exit(1);
}

function parseCSV(text) {
  const rows = [];
  let row = [], field = "", quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"') {
        if (text[i + 1] === '"') { field += '"'; i++; } else quoted = false;
      } else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ",") { row.push(field); field = ""; }
    else if (c === "\n") { row.push(field.replace(/\r$/, "")); rows.push(row); row = []; field = ""; }
    else field += c;
  }
  if (field !== "" || row.length) { row.push(field); rows.push(row); }
  const head = rows.shift();
  return rows.filter(r => r.length === head.length).map(r => Object.fromEntries(head.map((h, i) => [h, r[i]])));
}

const load = name => parseCSV(fs.readFileSync(path.join(dir, name + ".csv"), "utf8"));
const num = v => Number(v) || 0;
const byKey = (rows, key = "ID") => new Map(rows.map(r => [num(r[key]), r]));
const groupBy = (rows, key) => {
  const m = new Map();
  for (const r of rows) {
    const k = num(r[key]);
    if (!m.has(k)) m.set(k, []);
    m.get(k).push(r);
  }
  return m;
};

// Same filter as gen_item_names.js: internal and placeholder items.
const JUNK = /^(Monster - |OLD|TEST|Test |QA|DEPRECATED|Deprecated|zz|Unused|\[PH\])|\[PH\]|\bDEPRECATED\b|\(old\)|\(test\)|\(PTR Only\)|\[DNT\]/i;

// --- flags (keep in sync with Browse.lua) -----------------------------------
const F = {
  USE: 1, EQUIP: 2, PROC: 4, SET: 8, ENCHANT: 16, TEMP_ENCHANT: 32,
  HEALS: 64, MANA: 128, BUFF: 256, LEARN: 512, UTILITY: 1024,
};
// Utility effects of a Use: spell, as a mask in v3 (keep in sync with Boosts.lua)
const UT = {
  BREATH: 1, WATER_WALK: 2, SLOW_FALL: 4, INVIS: 8, DETECT_INVIS: 16, DETECT_STEALTH: 32, SWIM: 64,
  SPEED: 128, FREE_ACTION: 256, PHYS_IMMUNE: 512, IMMUNE: 1024, CURE_POISON: 2048, CURE_DISEASE: 4096,
  CURE_CURSE: 8192, CURE_MAGIC: 16384, DETECT_UNDEAD: 32768, DETECT_DEMON: 65536, FEAR_IMMUNE: 131072,
  ABSORB: 262144, // any damage; one school: the bits below
  ABSORB_HOLY: 524288, ABSORB_FIRE: 1048576, ABSORB_NATURE: 2097152, ABSORB_FROST: 4194304,
  ABSORB_SHADOW: 8388608, ABSORB_ARCANE: 16777216,
};
const ABSORB_SCHOOL = { 2: UT.ABSORB_HOLY, 4: UT.ABSORB_FIRE, 8: UT.ABSORB_NATURE, 16: UT.ABSORB_FROST,
  32: UT.ABSORB_SHADOW, 64: UT.ABSORB_ARCANE };
// dispel type -> cure (7: all of them)
const CURE = { 1: UT.CURE_MAGIC, 2: UT.CURE_CURSE, 3: UT.CURE_DISEASE, 4: UT.CURE_POISON,
  7: UT.CURE_MAGIC | UT.CURE_CURSE | UT.CURE_DISEASE | UT.CURE_POISON };

// --- stats ------------------------------------------------------------------
// Item stat types are the client's own ITEM_MOD ids. Ids 200+ are ours, for
// things only spells and enchants give.
const ST = {
  MANA: 0, HEALTH: 1, AGI: 3, STR: 4, INT: 5, SPI: 6, STA: 7, DEFENSE: 12, DODGE: 13,
  PARRY: 14, BLOCK: 15, HIT: 31, CRIT: 32, AP: 38, RAP: 39, HEALING: 41, SPELL_DMG: 42,
  MP5: 43, HP5: 46, BLOCK_VALUE: 48, ARMOR: 50, FIRE_RES: 51, FROST_RES: 52, HOLY_RES: 53,
  SHADOW_RES: 54, NATURE_RES: 55, ARCANE_RES: 56, WEAPON_SKILL: 37,
  HOLY_DMG: 84, FIRE_DMG: 85, NATURE_DMG: 86, FROST_DMG: 87, SHADOW_DMG: 88, ARCANE_DMG: 89,
  HASTE: 36, FISHING: 117, WEAPON_DMG: 200, RUN_SPEED: 201, FERAL_AP: 202,
};
// spell school mask bit -> resistance / school damage stat
const SCHOOL_RES = { 1: ST.ARMOR, 2: ST.HOLY_RES, 4: ST.FIRE_RES, 8: ST.NATURE_RES, 16: ST.FROST_RES, 32: ST.SHADOW_RES, 64: ST.ARCANE_RES };
const SCHOOL_DMG = { 2: ST.HOLY_DMG, 4: ST.FIRE_DMG, 8: ST.NATURE_DMG, 16: ST.FROST_DMG, 32: ST.SHADOW_DMG, 64: ST.ARCANE_DMG };
// Weapon skill lines (swords, axes, bows, guns, maces, 2H swords, staves, 2H maces,
// 2H axes, daggers, thrown, crossbows, wands, polearms, fist weapons, unarmed)
const WEAPON_SKILLS = new Set([43, 44, 45, 46, 54, 55, 136, 160, 162, 172, 173, 176, 226, 228, 229, 473]);
// SPELL_AURA_MOD_STAT misc value -> stat
const AURA_STAT = { 0: ST.STR, 1: ST.AGI, 2: ST.STA, 3: ST.INT, 4: ST.SPI };
// enchant resistance index -> stat (0 is armor)
const ENCH_RES = [ST.ARMOR, ST.HOLY_RES, ST.FIRE_RES, ST.NATURE_RES, ST.FROST_RES, ST.SHADOW_RES, ST.ARCANE_RES];

// --- load -------------------------------------------------------------------
const items = byKey(load("Item"));
const sparse = load("ItemSparse");
const itemEffects = byKey(load("ItemEffect"));
const itemXEffect = groupBy(load("ItemXItemEffect"), "ItemID");
const spellEffects = groupBy(load("SpellEffect"), "SpellID");
const spellNames = new Map(load("SpellName").map(r => [num(r.ID), r.Name_lang]));
const equipped = byKey(load("SpellEquippedItems"), "SpellID");
const enchantments = byKey(load("SpellItemEnchantment"));
// buff durations: SpellMisc.DurationIndex -> SpellDuration.Duration (ms)
const spellDurIndex = new Map(load("SpellMisc").map(r => [num(r.SpellID), num(r.DurationIndex)]));
const durations = new Map(load("SpellDuration").map(r => [num(r.ID), num(r.Duration)]));
// longest aura a spell (or a spell it triggers, like Well Fed after eating) puts up, in ms
function durationOf(spell, depth = 0) {
  let best = durations.get(spellDurIndex.get(spell)) || 0;
  if (depth < 2) for (const f of spellEffects.get(spell) || []) {
    const t = num(f.EffectTriggerSpell);
    if (t > 0) best = Math.max(best, durationOf(t, depth + 1));
  }
  return best;
}

// --- what a Use: does besides stats: cooldown lock, damage, power ------------
// SpellMisc.SchoolMask -> school bit; SpellCategories / SpellCooldowns for
// spells whose item effect names no category (the new Forever potions).
const spellSchool = new Map(load("SpellMisc").map(r => [num(r.SpellID), num(r.SchoolMask)]));
const spellCategory = new Map(load("SpellCategories").map(r => [num(r.SpellID), num(r.Category)]));
const spellCooldown = new Map(load("SpellCooldowns").map(r => [num(r.SpellID), r]));
// tags (keep in sync with Boosts.lua USE_TAG)
const UTAG = { STUN: 1, SELF_DAMAGE: 2, MANA_BURN: 4, SUMMON: 8, FEAR: 16 };
// Damage, damage over time, power gained and tags of a Use: spell. Follows
// triggered and missile spells one level (Caustic Smog Potion).
function useEffectOf(spell, depth = 0, out = { dmin: 0, dmax: 0, dot: 0, school: 0, ptype: -1, pmin: 0, pmax: 0, tags: 0 }) {
  for (const e of spellEffects.get(spell) || []) {
    const effect = num(e.Effect), aura = num(e.EffectAura), misc = num(e.EffectMiscValue_0);
    const base = num(e.EffectBasePointsF), vari = num(e.Variance);
    const self = num(e.ImplicitTarget_0) === 1;
    const trigger = num(e.EffectTriggerSpell);
    const lo = Math.round(base * (1 - vari / 2)), hi = Math.round(base * (1 + vari / 2));
    if (trigger && depth < 1 && (effect === 32 || effect === 64 || effect === 148)) useEffectOf(trigger, depth + 1, out);
    if (effect === 2) { // school damage
      if (self) out.tags |= UTAG.SELF_DAMAGE;
      else if (!out.dmax) { out.dmin = lo; out.dmax = hi; out.school = spellSchool.get(spell) || 1; }
    } else if (effect === 30) { // energize: mana 0, rage 1, energy 3
      if (out.ptype < 0) { out.ptype = misc; out.pmin = misc === 1 ? Math.round(lo / 10) : lo; out.pmax = misc === 1 ? Math.round(hi / 10) : hi; }
    } else if (effect === 62) { // power burn (Arcane Bomb)
      out.tags |= UTAG.MANA_BURN;
      if (!out.dmax) { out.dmin = lo; out.dmax = hi; out.school = spellSchool.get(spell) || 64; }
    } else if (effect === 28 || effect === 41 || effect === 42 || effect === 50) {
      out.tags |= UTAG.SUMMON;
    } else if (effect === 6 || effect === 35 || effect === 65) {
      if (aura === 12) out.tags |= UTAG.STUN;
      if (aura === 7) out.tags |= UTAG.FEAR;
      if (aura === 3 && !self) { // periodic damage: the total
        const period = num(e.EffectAuraPeriod), dur = durations.get(spellDurIndex.get(spell)) || 0;
        out.dot += period > 0 ? base * Math.floor(dur / period) : 0;
        if (!out.school) out.school = spellSchool.get(spell) || 1;
      }
    }
  }
  return out;
}
// { cat, catSec, ownSec } of a Use: item effect
function lockOf(e) {
  const spell = num(e.SpellID);
  let cat = num(e.SpellCategoryID), catMs = num(e.CategoryCoolDownMSec), ownMs = num(e.CoolDownMSec);
  const cd = spellCooldown.get(spell);
  if (cat <= 0) { cat = spellCategory.get(spell) || 0; catMs = cd ? num(cd.CategoryRecoveryTime) : 0; }
  if (ownMs <= 0) ownMs = cd ? num(cd.RecoveryTime) : 0;
  return { cat: Math.max(cat, 0), catSec: Math.max(Math.round(catMs / 1000), 0), ownSec: Math.max(Math.round(ownMs / 1000), 0) };
}
const rpp = byKey(load("RandPropPoints"));
// Forever splits some professions into tiers ("First Aid" 2942 under 129):
// requirements use the profession's own skill line.
const skillParent = new Map();
for (const r of load("SkillLine")) if (num(r.ParentSkillLineID) > 0) skillParent.set(num(r.ID), num(r.ParentSkillLineID));
const usedParents = new Map();
function skillLine(id) {
  const p = skillParent.get(id);
  if (p) { usedParents.set(id, p); return p; }
  return id;
}
const armorQuality = byKey(load("ItemArmorQuality"));
const armorShield = byKey(load("ItemArmorShield"), "ItemLevel");
const armorTotal = byKey(load("ItemArmorTotal"), "ItemLevel");
const armorLocation = byKey(load("ArmorLocation"));
const damage = {};
for (const t of ["OneHand", "OneHandCaster", "TwoHand", "TwoHandCaster", "Ranged", "Thrown", "Wand", "Ammo"]) {
  damage[t] = byKey(load("ItemDamage" + t), "ItemLevel");
}

// --- spell classification ---------------------------------------------------
function addStat(stats, type, value) {
  if (!value) return;
  stats.set(type, (stats.get(type) || 0) + Math.round(value));
}

// What an aura-applying spell gives: stats (Map) and flags. `consumable`
// treats short regeneration auras (eating, drinking) as restoring
// health/mana; a long one (Troll's Blood, Mageblood: an hour) is a buff
// with health or mana per 5 sec. like gear.
// `value` replaces the effect amounts: Forever food uses an aura that triggers
// "Well Fed" with the food's own amount (aura 227).
function classifySpell(spellID, consumable, depth = 0, out = { stats: new Map(), flags: 0 }, value) {
  const effects = spellEffects.get(spellID) || [];
  const name = spellNames.get(spellID) || "";
  const dmg = new Map(); // school mask -> amount (to merge damage + healing into spell power)
  let healing = 0;
  const restores = consumable && (durations.get(spellDurIndex.get(spellID)) || 0) < 120000;
  for (const e of effects) {
    const effect = num(e.Effect), aura = num(e.EffectAura), misc = num(e.EffectMiscValue_0);
    const pts = value ?? num(e.EffectBasePointsF);
    const trigger = num(e.EffectTriggerSpell);
    if (effect === 10 || effect === 136) out.flags |= F.HEALS;
    if ((effect === 30 || effect === 137) && misc === 0) out.flags |= F.MANA;
    if (effect === 64 && trigger && depth < 1) classifySpell(trigger, consumable, depth + 1, out);
    if (effect !== 6 && effect !== 35 && effect !== 65) continue; // apply aura (self, party, raid)
    switch (aura) {
      case 8: case 21: { // periodic health / mana: a long one is per 5 sec.
        const period = num(e.EffectAuraPeriod);
        const per5 = !restores && period > 0 ? pts * 5000 / period : 0;
        if (aura === 8) { if (per5 > 0) addStat(out.stats, ST.HP5, per5); else out.flags |= F.HEALS; }
        else if (misc === 0) { if (per5 > 0) addStat(out.stats, ST.MP5, per5); else out.flags |= F.MANA; }
        break;
      }
      case 20: out.flags |= F.HEALS; break;
      case 161: addStat(out.stats, ST.HP5, pts); break; // health regen, in combat too (Troll's Blood)
      // melee attack speed in percent (Arcanum of Rapidity, Juju Flurry); 140, the
      // ranged twin that comes along, is left out so it is not counted twice
      case 138: case 192: case 319: addStat(out.stats, ST.HASTE, pts); break;
      case 84: if (restores) out.flags |= F.HEALS; else addStat(out.stats, ST.HP5, pts); break;
      case 85: if (misc === 0) { if (restores) out.flags |= F.MANA; else addStat(out.stats, ST.MP5, pts); } break;
      case 23: case 42:
        // a proc: on gear, and on food that breathes fire (Dragonbreath Chili)
        if (aura === 42 && (!consumable || useEffectOf(trigger).dmax > 0)) out.flags |= F.PROC;
        if (trigger && depth < 1 && consumable) classifySpell(trigger, consumable, depth + 1, out);
        break;
      case 227: // periodic trigger with value: food that gives Well Fed
        if (trigger && depth < 1 && consumable) classifySpell(trigger, consumable, depth + 1, out, pts);
        break;
      case 29:
        if (misc === -1) for (const s of Object.values(AURA_STAT)) addStat(out.stats, s, pts);
        else if (AURA_STAT[misc] !== undefined) addStat(out.stats, AURA_STAT[misc], pts);
        break;
      case 99: addStat(out.stats, /feral/i.test(name) ? ST.FERAL_AP : ST.AP, pts); break;
      case 124: addStat(out.stats, ST.RAP, pts); break;
      case 13: if (misc & 126) dmg.set(misc & 126, (dmg.get(misc & 126) || 0) + pts); break;
      case 135: healing += pts; break;
      case 22: case 674: // resistances; 674 is the newer "base resistance" aura (Elixir of Defense)
        for (const [bit, stat] of Object.entries(SCHOOL_RES)) if (misc & Number(bit)) addStat(out.stats, stat, pts);
        break;
      case 54: case 55: addStat(out.stats, ST.HIT, pts); break;
      case 52: case 57: case 71: case 290: addStat(out.stats, ST.CRIT, pts); break;
      case 49: addStat(out.stats, ST.DODGE, pts); break;
      case 47: addStat(out.stats, ST.PARRY, pts); break;
      case 51: addStat(out.stats, ST.BLOCK, pts); break;
      case 158: addStat(out.stats, ST.BLOCK_VALUE, pts); break;
      case 30: // skill: defense, weapon skills and fishing count; mining, skinning... do not
        if (misc === 95) addStat(out.stats, ST.DEFENSE, pts);
        else if (WEAPON_SKILLS.has(misc)) addStat(out.stats, ST.WEAPON_SKILL, pts);
        else if (misc === 356) addStat(out.stats, ST.FISHING, pts);
        break;
      case 34: addStat(out.stats, ST.HEALTH, pts); break;
      case 35: if (misc === 0) addStat(out.stats, ST.MANA, pts); break;
      case 31: case 129: if (pts > 0) addStat(out.stats, ST.RUN_SPEED, pts); break;
    }
  }
  for (const [mask, amount] of dmg) {
    if (mask === 126 || mask === 127) {
      // "+X damage and healing" is spell power; damage only is spell damage
      if (healing && Math.abs(healing - amount) < 1) { addStat(out.stats, 45, amount); healing = 0; }
      else addStat(out.stats, ST.SPELL_DMG, amount);
    } else if (SCHOOL_DMG[mask]) {
      addStat(out.stats, SCHOOL_DMG[mask], amount);
    } else {
      addStat(out.stats, ST.SPELL_DMG, amount);
    }
  }
  if (healing) addStat(out.stats, ST.HEALING, healing);
  if (consumable && out.stats.size) out.flags |= F.BUFF;
  return out;
}

// Utility effects of a spell (UT mask): what it does besides stats and
// restoring. Follows triggered spells one level (Restorative Potion, Well Fed).
function utilityOf(spellID, depth = 0) {
  let u = 0;
  for (const e of spellEffects.get(spellID) || []) {
    const effect = num(e.Effect), aura = num(e.EffectAura), misc = num(e.EffectMiscValue_0);
    const pts = num(e.EffectBasePointsF), trigger = num(e.EffectTriggerSpell);
    if (trigger && depth < 1 && (effect === 64 || aura === 23 || aura === 227)) u |= utilityOf(trigger, depth + 1);
    if (effect === 38) u |= CURE[misc] || 0;
    if (effect !== 6 && effect !== 35 && effect !== 65) continue;
    switch (aura) {
      case 82: u |= UT.BREATH; break;
      case 104: u |= UT.WATER_WALK; break;
      case 105: u |= UT.SLOW_FALL; break;
      case 18: u |= UT.INVIS; break;
      case 19: u |= UT.DETECT_INVIS; break;
      case 17: u |= UT.DETECT_STEALTH; break;
      case 58: if (pts > 0) u |= UT.SWIM; break;
      case 31: case 129: if (pts > 0) u |= UT.SPEED; break;
      case 77: // mechanic immunity: root, snare, stun (Free Action); fear
        if (misc === 7 || misc === 11 || misc === 12) u |= UT.FREE_ACTION;
        else if (misc === 5) u |= UT.FEAR_IMMUNE;
        break;
      case 39: // school immunity: physical (Limited Invulnerability), all (Petrification)
        if ((misc & 127) === 127) u |= UT.IMMUNE;
        else if (misc & 1) u |= UT.PHYS_IMMUNE;
        break;
      case 44: if (misc === 6) u |= UT.DETECT_UNDEAD; else if (misc === 3) u |= UT.DETECT_DEMON; break;
      case 69: u |= ABSORB_SCHOOL[misc] || UT.ABSORB; break;
    }
  }
  return u;
}

// Enchant slots, as a mask of slot groups (keep in sync with Browse.lua).
const SLOT = {
  HEAD: 1, SHOULDER: 2, BACK: 4, CHEST: 8, WRIST: 16, HANDS: 32, WAIST: 64, LEGS: 128, FEET: 256,
  WEAPON: 512, TWOHAND: 1024, SHIELD: 2048, RANGED: 4096, NECK: 8192, OFFHAND: 16384, FINGER: 32768,
};
const INV_SLOT = { 1: SLOT.HEAD, 3: SLOT.SHOULDER, 16: SLOT.BACK, 5: SLOT.CHEST, 20: SLOT.CHEST, 9: SLOT.WRIST,
  10: SLOT.HANDS, 6: SLOT.WAIST, 7: SLOT.LEGS, 8: SLOT.FEET, 14: SLOT.SHIELD, 2: SLOT.NECK, 23: SLOT.OFFHAND,
  11: SLOT.FINGER };
const ONE_HAND = [0, 4, 7, 13, 15], TWO_HAND = [1, 5, 6, 8, 10, 17], RANGED = [2, 3, 18];
const ARMOR_SLOTS = SLOT.HEAD | SLOT.SHOULDER | SLOT.BACK | SLOT.CHEST | SLOT.WRIST | SLOT.HANDS | SLOT.WAIST | SLOT.LEGS | SLOT.FEET;

function enchantSlots(spellID) {
  const q = equipped.get(spellID);
  if (!q) return 0;
  const cls = num(q.EquippedItemClass), inv = num(q.EquippedItemInvTypes), sub = num(q.EquippedItemSubclass);
  let mask = 0;
  if (cls === 2) {
    if (ONE_HAND.some(s => sub & (1 << s))) mask |= SLOT.WEAPON;
    if (TWO_HAND.some(s => sub & (1 << s))) mask |= SLOT.TWOHAND;
    if (RANGED.some(s => sub & (1 << s))) mask |= SLOT.RANGED;
  } else if (cls === 4) {
    for (const [t, s] of Object.entries(INV_SLOT)) if (inv & (1 << Number(t))) mask |= s;
    if (sub & (1 << 6)) mask |= SLOT.SHIELD;
    if (!mask) mask = ARMOR_SLOTS;
  }
  return mask;
}

// Weapon types an enchant item accepts, as an item subclass mask (sharpening
// stones: edged weapons, weightstones: blunt ones); 0 for any or not a weapon.
function enchantWeapons(spellID) {
  const q = equipped.get(spellID);
  return q && num(q.EquippedItemClass) === 2 ? num(q.EquippedItemSubclass) : 0;
}

// What a SpellItemEnchantment gives.
function classifyEnchant(enchantID, out) {
  const en = enchantments.get(enchantID);
  if (!en) return;
  for (let i = 0; i < 3; i++) {
    const type = num(en["Effect_" + i]), pts = num(en["EffectPointsMin_" + i]), arg = num(en["EffectArg_" + i]);
    if (type === 1) out.flags |= F.PROC;
    else if (type === 2) addStat(out.stats, ST.WEAPON_DMG, pts);
    else if (type === 3) {
      const sub = classifySpell(arg, false);
      for (const [s, v] of sub.stats) addStat(out.stats, s, v);
      out.flags |= sub.flags & F.PROC;
      if (!sub.stats.size && !(sub.flags & F.PROC)) out.flags |= F.EQUIP;
    } else if (type === 4) addStat(out.stats, ENCH_RES[arg] ?? ST.ARMOR, pts);
    else if (type === 5) addStat(out.stats, arg, pts);
    else if (type === 7) out.flags |= F.USE;
  }
}

// Spell that enchants an item: { slots, stats, flags } or null.
function enchantSpell(spellID) {
  for (const e of spellEffects.get(spellID) || []) {
    const effect = num(e.Effect);
    // 53 permanent, 54 temporary, 360 temporary from a newer client (rogue poisons)
    if (effect === 53 || effect === 54 || effect === 360) {
      const out = { stats: new Map(), flags: effect === 53 ? F.ENCHANT : F.TEMP_ENCHANT, slots: enchantSlots(spellID),
        weapons: enchantWeapons(spellID) };
      classifyEnchant(num(e.EffectMiscValue_0), out);
      return out;
    }
  }
  return null;
}

// --- item math --------------------------------------------------------------
// Stat budget column: 0 head/chest/legs/2H/ranged, 1 shoulder/waist/feet/hands/
// trinket, 2 neck/wrist/finger/shield/back/off-hand, 3 one-hand, 4 wand/gun/relic.
const BUDGET_SLOT = {
  1: 0, 4: 0, 5: 0, 7: 0, 15: 0, 17: 0, 20: 0, 25: 0,
  3: 1, 6: 1, 8: 1, 10: 1, 12: 1,
  2: 2, 9: 2, 11: 2, 14: 2, 16: 2, 23: 2,
  13: 3, 21: 3, 22: 3,
  24: 4, 26: 4, 28: 4,
};
function budget(ilvl, quality, inv) {
  const row = rpp.get(ilvl);
  const col = BUDGET_SLOT[inv];
  if (!row || col === undefined) return 0;
  const tier = quality >= 4 ? "Epic" : quality === 3 ? "Superior" : "Good";
  return num(row[`${tier}_${col}`]);
}

function weaponDPS(it, s, ilvl, quality, inv) {
  const caster = (num(s.Flags_1) & 0x200) !== 0;
  const sub = num(it.SubclassID);
  let table;
  if (inv === 17) table = caster ? "TwoHandCaster" : "TwoHand";
  else if (inv === 13 || inv === 21 || inv === 22) table = caster ? "OneHandCaster" : "OneHand";
  else if (inv === 15 || inv === 25 || inv === 26) table = sub === 19 ? "Wand" : sub === 16 ? "Thrown" : "Ranged";
  else if (inv === 24) table = "Ammo";
  const row = table && damage[table].get(ilvl);
  if (!row) return 0;
  return num(row["Quality_" + quality]) + (table === "Ammo" ? 0 : num(s.QualityModifier));
}

const ARMOR_MATERIAL = { 1: ["Cloth", "Clothmodifier"], 2: ["Leather", "Leathermodifier"], 3: ["Mail", "Chainmodifier"], 4: ["Plate", "Platemodifier"] };
function armorValue(sub, ilvl, quality, inv, extra) {
  let armor = 0;
  if (sub === 6) {
    const row = armorShield.get(ilvl);
    if (row) armor = Math.floor(num(row["Quality_" + quality]) + 0.5);
  } else if (ARMOR_MATERIAL[sub]) {
    const [col, mod] = ARMOR_MATERIAL[sub];
    const total = armorTotal.get(ilvl), loc = armorLocation.get(inv === 20 ? 5 : inv), q = armorQuality.get(ilvl);
    if (total && loc && q) armor = Math.floor(num(total[col]) * num(loc[mod]) * num(q["Qualitymod_" + quality]) + 0.5);
  }
  return armor + Math.round(extra);
}

// --- items ------------------------------------------------------------------
const ALL_CLASSES = 0x5DF; // the nine classic classes (ids 1-9, 11)
// ItemNameDescription "PTR Only": test copies (the 180 "Enchant ..." scrolls
// of item IDs 273xxx) that no one can get on the live realms
const PTR_ONLY = 14451;
const records = [];
for (const s of sparse) {
  const name = (s.Display_lang || "").trim();
  if (!name || JUNK.test(name)) continue;
  if (num(s.ItemNameDescriptionID) === PTR_ONLY || /PTR Only/i.test(s.Description_lang || "")) continue;
  const id = num(s.ID);
  const it = items.get(id);
  if (!it) continue;
  const cls = num(it.ClassID), sub = num(it.SubclassID);
  const inv = num(it.InventoryType) || num(s.InventoryType);
  const ilvl = num(s.ItemLevel), req = num(s.RequiredLevel), quality = num(s.OverallQualityID);
  let flags = 0;
  const stats = new Map();
  let v1 = 0, v2 = 0, v3 = 0, v4 = 0;
  let util = 0;

  // stats from the item's own stat list
  const points = budget(ilvl, quality, inv);
  for (let i = 0; i < 10; i++) {
    const type = num(s["StatModifier_bonusStat_" + i]);
    const alloc = num(s["StatPercentEditor_" + i]);
    if (type < 0 || !alloc || !points) continue;
    addStat(stats, type, Math.floor(alloc * points * 0.0001 + 0.5));
  }

  // spells: use, equip, chance on hit, learn
  // consumables, and quest items used as one (Juju Power, Juju Might)
  const consumable = cls === 0 || cls === 12;
  let dur = 0;
  let use = null; // first Use: effect of consumables, trade goods and misc items
  for (const x of itemXEffect.get(id) || []) {
    const e = itemEffects.get(num(x.ItemEffectID));
    if (!e) continue;
    const trig = num(e.TriggerType), spell = num(e.SpellID);
    if (trig === 0 || trig === 5) {
      flags |= F.USE;
      if (!use && [0, 7, 15].includes(cls)) use = { ...lockOf(e), ...useEffectOf(spell) };
      util |= utilityOf(spell);
      if (consumable) dur = Math.max(dur, durationOf(spell));
      const ench = enchantSpell(spell);
      if (ench) {
        flags |= ench.flags;
        for (const [st, v] of ench.stats) addStat(stats, st, v);
        if (![1, 2, 4, 6, 11].includes(cls)) { v1 = ench.slots; v2 = ench.weapons; }
      } else if (consumable) {
        const c = classifySpell(spell, true);
        flags |= c.flags;
        for (const [st, v] of c.stats) addStat(stats, st, v);
      }
    } else if (trig === 1) {
      const c = classifySpell(spell, false);
      for (const [st, v] of c.stats) addStat(stats, st, v);
      flags |= c.flags & F.PROC;
      if (!c.stats.size && !(c.flags & F.PROC)) flags |= F.EQUIP;
    } else if (trig === 2) {
      flags |= F.PROC;
    } else if (trig === 6) {
      flags |= F.LEARN;
      if (cls === 9) {
        const learn = (spellEffects.get(spell) || []).find(f => num(f.Effect) === 36);
        if (learn) v1 = num(learn.EffectTriggerSpell);
      }
    }
  }
  if (num(s.ItemSet) > 0) flags |= F.SET;
  // weapons keep v3 for damage; recipes and quest items are no boosts
  if (util && ![2, 9, 12].includes(cls)) { flags |= F.UTILITY; v3 = util; }

  if (cls === 2 && num(s.ItemDelay) > 0) {
    const dps = weaponDPS(it, s, ilvl, quality, inv);
    const delay = num(s.ItemDelay);
    const avg = dps * delay / 1000, vari = num(s.DmgVariance);
    v1 = Math.round(dps * 10);
    v2 = delay;
    v3 = Math.floor(avg * (1 - vari / 2));
    v4 = Math.floor(avg * (1 + vari / 2) + 0.5);
  } else if (cls === 6) {
    v1 = Math.round(weaponDPS(it, s, ilvl, quality, 24) * 10);
  } else if (cls === 4) {
    v1 = armorValue(sub, ilvl, quality, inv, num(s.QualityModifier));
  } else if (cls === 1 || cls === 11) {
    v1 = num(s.ContainerSlots);
  }

  // requirements
  let classMask = num(s.AllowableClass);
  if (classMask === -1 || (classMask & ALL_CLASSES) === ALL_CLASSES) classMask = 0;
  let raceMask = num(s.AllowableRace_0);
  if (raceMask === -1) raceMask = 0;
  const reqT = [classMask, raceMask, skillLine(num(s.RequiredSkill)), num(s.RequiredSkillRank), num(s.MinFactionID), num(s.MinReputation)];

  const statList = [];
  for (const [st, v] of [...stats].sort((a, b) => a[0] - b[0])) if (v) statList.push(st, v);
  records.push({ id, fields: [id, cls, sub, inv, ilvl, req, flags, v1, v2, v3, v4], stats: statList, req: reqT,
    buy: num(s.BuyPrice), buyCount: num(s.VendorStackCount), dur: Math.round(dur / 1000), use });
}
records.sort((a, b) => a.id - b.id);

// --- enchanting formulas ----------------------------------------------------
const enchants = [];
for (const a of load("SkillLineAbility")) {
  if (num(a.SkillLine) !== 333) continue;
  const spell = num(a.Spell);
  const ench = enchantSpell(spell);
  if (!ench || !(ench.flags & F.ENCHANT)) continue;
  const statList = [];
  for (const [st, v] of [...ench.stats].sort((x, y) => x[0] - y[0])) if (v) statList.push(st, v);
  enchants.push([spell, ench.slots, ench.flags & ~F.ENCHANT, statList]);
}
enchants.sort((a, b) => a[0] - b[0]);

// --- output -----------------------------------------------------------------
const trim = arr => { const a = arr.slice(); while (a.length && (a[a.length - 1] === 0 || a[a.length - 1] === "0")) a.pop(); return a; };
const luaList = arr => "{" + arr.join(",") + "}";
const res = [];
res.push("-- GENERATED by tools/gen_item_browse.js from the WoW Forever client DB2 tables");
res.push(`-- (build ${build}, CSV exports via wago.tools). Do not edit by hand.`);
res.push("local _, ns = ...");
res.push("");
res.push("-- Item records, built the first time the browser opens:");
res.push("--   { itemID, classID, subclassID, inventoryType, itemLevel, requiredLevel, flags,");
res.push("--     v1, v2, v3, v4, stats, requires }");
res.push("-- v1-v4: weapons DPS x10, speed (ms), min and max damage; armor: armor;");
res.push("--   ammo: DPS x10; bags and quivers: slots; enchanting items: slot mask and");
res.push("--   weapon subclass mask (0 = any);");
res.push("--   recipes: the spell taught; v3 of items with a utility Use: (water");
res.push("--   breathing, slow fall...): what it does, as a mask (see Boosts.lua).");
res.push("-- stats: { statType, value, ... }; requires: { classMask, raceMask, skillID,");
res.push("--   skillRank, factionID, standing }. Trailing zeros are left out.");
res.push("function ns.LoadBrowseData() return {");
for (const r of records) {
  const f = r.fields.slice();
  const reqT = trim(r.req);
  const tail = [];
  if (reqT.length) tail.push(r.stats.length ? luaList(r.stats) : 0, luaList(reqT));
  else if (r.stats.length) tail.push(luaList(r.stats));
  const line = tail.length ? f.concat(tail) : trim(f);
  res.push(luaList(line) + ",");
}
res.push("} end");
res.push("");
res.push("-- Enchanting formulas: { spellID, slotMask, flags, stats }");
res.push("function ns.LoadEnchantData() return {");
for (const [spell, slots, flags, st] of enchants) res.push(luaList(trim([spell, slots, flags, st.length ? luaList(st) : 0])) + ",");
res.push("} end");
res.push("");
res.push("-- How long a consumable's buff lasts, in seconds: { itemID, seconds, ... }");
res.push("-- (temporary weapon enchants have none in the client data)");
res.push("function ns.LoadBuffDurations() return {");
const durRows = records.filter(r => r.dur > 0);
for (let i = 0; i < durRows.length; i += 12) res.push(durRows.slice(i, i + 12).map(r => r.id + "," + r.dur).join(",") + ",");
res.push("} end");
res.push("");
res.push("-- Vendor buy prices in copper: { itemID, price, ... } and the stack size a");
res.push("-- purchase gives when it isn't 1: { [itemID] = count }");
res.push("function ns.LoadBuyPrices() return {");
const buyRows = records.filter(r => r.buy > 0);
for (let i = 0; i < buyRows.length; i += 12) res.push(buyRows.slice(i, i + 12).map(r => r.id + "," + r.buy).join(",") + ",");
res.push("}, {" + buyRows.filter(r => r.buyCount > 1).map(r => `[${r.id}]=${r.buyCount}`).join(",") + "} end");
res.push("");
res.push("-- What a Use: does besides stats, for consumables, trade goods and misc");
res.push("-- items: { [itemID] = { category, categorySeconds, ownSeconds, damageMin,");
res.push("--   damageMax, damageOverTime, schoolMask, powerType (-1 none, 0 mana,");
res.push("--   1 rage, 3 energy), powerMin, powerMax, tags } }. Items that share a");
res.push("-- category share its cooldown (24: explosives, 4: potions). tags: 1 stun,");
res.push("-- 2 damages you too, 4 burns mana, 8 summons, 16 fear.");
res.push("function ns.LoadUseEffects() return {");
const useRows = records.filter(r => r.use && (r.use.cat > 0 || r.use.dmax || r.use.dot || r.use.ptype >= 0 || r.use.tags));
for (const r of useRows) {
  const u = r.use;
  res.push(`[${r.id}]=` + luaList(trim([u.cat, u.catSec, u.ownSec, u.dmin, u.dmax, u.dot, u.school, u.ptype, u.pmin, u.pmax, u.tags])) + ",");
}
res.push("} end");
res.push("");
res.push("-- Skill lines the client may report instead of their profession: { [child] = parent }");
res.push("ns.SKILL_PARENT = {" + [...usedParents].sort((a, b) => a[0] - b[0]).map(([c, p]) => `[${c}]=${p}`).join(",") + "}");
process.stdout.write(res.join("\n") + "\n");
console.error(`${records.length} items, ${enchants.length} enchants`);
