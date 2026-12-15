# Roni's ItemPedia

## v0.9.0

- **How many to bring** on quest pages: the items under Objectives show the
  number the quest wants ("3/10" while you have the quest). QuestieDB has
  no numbers, so they come from your quest log, are remembered after the
  quest is turned in, or are read from the quest text.
- **Faction pages**: Alt + Left-Click a faction in the Reputation window to
  see every item that needs a standing with it, grouped from Exalted down,
  with your own standing and progress at the top. Standings you already
  have are marked. A Vendors section lists who sells for the faction; for
  the trade factions (Azeroth Commerce Authority, Durotar Supply and
  Logistics) that is the whole camp, since their recipes and mount cost
  Merchant's Favor and need no standing. "For sale" below shows every
  item those vendors sell, grouped by vendor.
- **Items a quest hands you** (like the Sealed Blood Container from "A
  Supernatural Device") now list that quest under "Required for quests".
- **Target and mark** button on "Dropped by" rows: the skull icon targets
  the nearest creature of that name and puts a skull on it, so you can
  find the mob you farm. It works out of combat, when the creature is close
  enough to see.
- **Alt-click quest links in chat**: Questie rewrites quest links in chat
  (the ones with the level in front, like "[[58] Of Lost Honor]"), and
  Alt-click ignored those. They now open the quest page, and item and quest
  links are also caught from the chat window itself.
- **Rewards of WoW Forever's new quests** now show where they come from.
  QuestieDB knows these quests but does not link their reward items, so
  items like the Power Recycler (from "Rubble Rummage" in Mount Hyjal)
  had no source at all. A list of the rewards of every quest Wowhead marks
  as new on WoW Forever (765 items) now fills the gap on item pages, in
  Boosts and on quest pages.
- **Stat weights from Wowhead**: the spec dropdown on the Boosts page now
  lists Wowhead's WoW Forever stat-weight presets for your class (Fury
  DPS, Threat Tank, Mitigation Tank, Combat, Daggers, Feral Tank...),
  and your set, plan and camp score buffs with those weights instead of
  our own hand-made ones. Fury warriors now value Strength twice as much
  as Agility. Paladins also get a Protection Tank spec, which uses the
  warrior Threat Tank weights because Wowhead has no paladin tank preset.
  A few stats the presets leave out keep small values of our own: weapon
  damage from stones and oils, haste (as much as crit), mana per 5 sec.
  for casters and hunters, and a little Stamina and armor.
- **Farmed buffs** join the elixirs: Juju Power, Juju Might and the other
  Jujus, the Blasted Lands buffs (R.O.I.D.S., Ground Scorpok Assay...) and
  Spirit of Zanza. They are bound, so they show "farm" (or "quest")
  instead of a price, and the plan picks them at Max and Luxury only.
- **Alcohol** has its own slot in Boosts: Rumsey Rum Light, Dark and Black
  Label, Gordok Green Grog and Kreeg's Stout Beatdown. Their buffs stack
  with Well Fed, but the rum was listed as Well Fed food, where stronger
  Stamina food hid it, and the two ogre drinks were missing. Your set now
  suggests a drink next to the food.
- **Dragonbreath Chili** shows in Food as an "Extra food buff" that stacks
  on top of Well Fed, for classes that fight in melee.
- **Haste** is read from the client data: Arcanum of Rapidity and Iron
  Counterweight now count their attack speed.
- The "PTR Only" test items are gone from the item data: the 180
  "Enchant ..." scrolls (item IDs 273xxx) that showed as the best enchant
  with no price, and a few others. Enchants now show the enchanting
  formula and what its materials cost.
- **Regeneration elixirs** in Boosts: Troll's Blood Elixirs now count as
  health per 5 sec. and Mageblood and Elixir of Wicked Regeneration as mana
  per 5 sec. (the item data read their hour-long regeneration as a heal).
  "Health per 5 sec. elixirs" show for every class, the mana ones for mana
  users.
- Elixirs with two stats about as big join both families: Elixir of Brute
  Force now tops the **Stamina elixirs** as well as sitting among the
  Strength ones. Your set still counts it once.
- **Head, shoulder and leg enchants from quests** show in Armor enchants:
  Lesser Arcanums (Voracity, Constitution, Rumination, Tenacity),
  Arcanum of Focus and Rapidity, the Zandalar idols and signets and the
  Naxxramas Scourge enchants, labelled like the formulas ("Head, Legs -
  Stamina"). They are bound, so instead of a price they name the quest
  that gives them. In Armor enchants they are grouped under where they
  come from ("From Mathredis Firestar", "From Zandalar Tribe, Revered"),
  each with what the quest wants you to bring. **Your plan** suggests them for head, shoulders and
  legs at every spending level (they cost no gold), from the level their
  quest needs.
- The window title shows the addon version beside the name, small and grey
  ("dev" for a copy that was not packaged).
- The Bags page lists **Bigger bags from quests**: bind-on-pickup bags
  that a quest gives, such as Explorer's Knapsack, Thawpelt Sack, Demon
  Hide Sack and the Argent Dawn Supply Bag. A bag shows when it beats your
  smallest bag and its quest is open to you at your level, with the quest
  name and level (click to open the quest). It leaves the list once you
  turn the quest in or carry the bag. Needs QuestieDB.
- Quest pages list the **Rewards** before the objectives: the reward items
  (all of them, since Questie does not say which ones are a choice) and the
  reputation the quest gives.
- **Creature pages**: Alt + Left-Click a creature in the world or on its
  unit frame (target, party, nameplates) to see what it drops and sells,
  where it is, and the quests it starts and ends. Drop chances show on the
  icons when Questie has them. The "Dropped by", "Sold by" and quest
  giver rows on other pages open the creature too. The loot list comes
  from QuestieDB, read once in the background on the first creature page.
  - **Objective of**: the quests that ask you to kill it or bring
    something it drops ("Kill", "Loot Murloc Eye"), with where you stand
    with each quest.
  - Drops come in three groups: **Quest items**, **Its own loot** (items
    few creatures drop) and **Common loot** (dropped by more than 25
    creatures: cloth, junk, world drops). The tooltip says which quest an
    item is for and how many creatures drop it.
- The Boosts plan replaces its "How it works" note with two lists that
  follow the spending level:
  - **Enchants and upgrades**: the best permanent enchant, armor kit or
    scope for each slot, with its one-time cost. Budget keeps each one
    cheap; Best value buys a point when it is worth the silver. Two-hand
    enchants only when you hold a two-hander, shield and off-hand enchants
    only when you hold one.
  - **Potions**: the best potion made for your class (rage potions for
    warriors, Thistle Tea for rogues), a combat potion for your spec, a
    healing potion and, for mana users, a mana potion.
- Scan boost prices also prices enchant scrolls, armor kits, enchanting
  materials, your class potions and the explosives you can use.
- **Explosives** on the Boosts tab: dynamite, bombs and grenades, mana
  bombs, sapper charges, sheep and mines, and Flash Bomb, with their damage
  ("340-460 Fire, a stun") and ranked by it. They share one 1 minute
  cooldown, so you pick one; Goblin Sapper Charge also says its own 5
  minute cooldown. Engineering explosives need your Engineering rank; the
  SAF-T and EZ-Thro ones need none. Damage and cooldowns come from the
  client data.
- The Potions page also lists Dragonfire Potion (its fire damage and the
  burn after it), Rage and Great Rage Potion (how much rage), and Dark Rune
  and Thistle Tea, which have their own 2 minute cooldown apart from the
  potions.
- Item, recipe and enchant data updated to the current client (build
  1.60.1.71309): the new items, and the recent food changes (Murloc Fin
  Soup, Boiled Clams and the other clam dishes).
- Rogue poisons are bind on pickup in this build, so they are no longer on
  the auction house. Boosts still lists them for rogues and prices them by
  their reagents ("in reagents"); Scan boost prices prices the reagents.
- Fixed: the plan's class potion row could pick poisons, scrolls or gadgets.
  It only shows rage and energy potions now.
- Fixed: Bandages picked Linen Bandage whatever your First Aid, because
  every bandage up to Heavy Mageweave has item level 1. Bandages now rank by
  the First Aid they need, and the next one shows the rank that opens it
  ("Skill 20", hover: "Next: at First Aid 20").

## v0.8.1

- The window fades while you move, like the world map, so you can see
  where you are going. Hover it (or the filter panel beside it) and it is
  solid again; it turns solid when you stop.
- Fixed: the back and forward buttons could miss clicks under the title
  bar, and mouse buttons 4/5 only worked over the bare window background.
  They now work anywhere over the window.

## v0.8.0

- **Bags** on the Boosts tab: your bags with their slots (and empty bag
  slots), the bigger bags you could buy with their price and the price per
  extra slot, and the bags your class and professions use: a soul bag for
  warlocks, a quiver or ammo pouch for hunters (whichever your ranged
  weapon fires), herb, enchanting, mining and leatherworking bags for the
  professions that fill them, and a reagent bag if you have a profession.
  **Scan boost prices** at the auction house now prices these bags too.
- **The Boosts tab, redesigned.** It opens on **Your plan**: your set and
  the best camp features side by side, with what the set costs an hour and
  how old the prices are at the top. The list on the left now names its
  pages: Your plan, then Weapon, Armor enchants, Elixirs and flasks,
  Scrolls, Food, Potions, Utility and Bandages, each with how many kinds of
  boost it has. Spending level and spec are dropdowns in the page header.
  The Boost Filters panel is gone: the Armor enchants page has a section per
  slot. Boosts in your set are marked "in your set" on their page, and back
  and forward move between the Boosts pages.
- **Your set** on the Boosts page: one food, one weapon stone or oil, and
  the elixirs and scrolls that stack (never two on the same stat), picked for
  your spec at a spending level: **Budget** (nearly free), **Best value**
  (upgrades worth their price at your level), **Max** (strongest on sale)
  or **Luxury** (adds health, armor and regeneration, and a flask from 50).
  Each item shows its price, cost per hour and duration; the set shows its
  total per hour. Pick the spending level and spec in the page header.
  Buff durations now come from the client data.
- **Camp** on the Boosts page: the camp features best for your spec
  (Lodestone, Sharpening Wheel, First Aid Kit, Faction Banner, Incense
  Candle, Camp Chair, Fish Bowl, Mana Well, Enchanted Lute), what each gives
  at your level, which profession crafts it and what it costs. A Basic
  Campfire holds three. Elixirs and scrolls in your set that a camp buff
  replaces are marked. Buff amounts come from the client data at level 60
  and are scaled down by level as an estimate.
- **Scan boost prices**: a button on the auction house frame looks up every
  boost item for your class and level (food, stones and oils, elixirs,
  scrolls, flasks, potions) and saves the price of the cheapest tenth of
  each listing with the time. Boosts and the item browser use these before
  Auctionator and TSM. An addon can only read the auction house while it is
  open, so the scan is as fresh as your last visit.

- **Item browser.** The new **Browse** tab (or `/pedia browse`) lists every
  item in the game and every enchanting formula, with a filter panel beside
  the window. Pick a category, type and slot (Weapons / Two-Handed Axes,
  Armor / Plate / Head, Enchants / Wrist...), then narrow it down with
  filters for that category:
  - all: quality, required level, item level, **Usable by me** (class, race,
    armor and weapon types, profession ranks, reputation), **My level or
    lower**, tradable, crafted by a profession
  - weapons: DPS, speed, min. and max. damage
  - armor: armor; bags and quivers: slots
  - weapons and armor: chance on hit / proc, Use: effect, Equip: effect,
    part of a set
  - consumables: restores health, restores mana, gives a stat buff, utility
    effect (water breathing, slow fall...)
  - recipes and enchants: skill; trade goods: used by a profession
  - up to three stats with a minimum (Stamina at least 10, Spell Damage,
    Fire Resistance...). Spell damage also counts spell power.
  - with Auctionator or TradeSkillMaster installed: auction price range
    (type gold, like 2.5, or 2g50s) and "has an auction price". Prices come
    from Auctionator's last scan, or TSM's market value.
  Sort by item level, required level, quality, name, AH price, DPS, armor,
  skill or the first stat, either way. Filters are remembered. The search
  box narrows the results by name.
- **Boosts.** The new **Boosts** tab (or `/pedia boosts`) shows what is worth
  using at your class and level: armor kits, sharpening stones and
  weightstones, wizard and mana oils, poisons, enchants (formulas and
  enchant scrolls), elixirs, scrolls, buff food, potions, bandages, food and
  drink. For each kind it picks the best one you can use, with the weaker
  and cheaper ones and the next one to come beside it, and their auction
  prices (enchants: what the reagents cost). Type a level or class in the
  search box (40, mage 40) to plan ahead. Boosts are grouped by what you
  pick one of: weapon enchant, stone/oil/poison (on top of the enchant),
  one enchant or armor kit per armor slot, flask, Well Fed food, potions
  (shared cooldown); elixirs and scrolls of different kinds stack.
  **Utility** boosts for every class have their own groups: water breathing,
  water walking, slow fall, invisibility and detection, speed and swim
  speed, Free Action, Limited Invulnerability, protection potions, cures
  (Anti-Venom, Restorative Potion) and gadgets like the Parachute Cloak.
  Utility potions share the potion cooldown; the rest stack.
- Kits, stones, oils, elixirs and other boosts show their **Alternatives** on
  their own page: the whole family with level, price and the one that is
  best for you.
- The item browser knows more about consumables: rogue poisons, armor
  elixirs (Elixir of Defense), Well Fed food stats, which weapons a stone
  fits, and neck, off-hand and finger enchants.
- Enchanting formulas have their own page: reagents, where to learn it and
  the description. Enchant icons under **Used in** open it too.
- **Map pin.** Map buttons now put a pin on the world map at the nearest
  spawn, as OneForAll does, besides Questie's spawn pins. The pin only shows
  on its own zone's map; hover it for the name and coordinates, click it to
  remove it. In combat the map isn't opened, but the place is still marked.
- **Required for quests** and quest rewards say where you stand with each
  quest: completed, ready to turn in, in quest log or not done. An open
  item page updates when you accept, finish or turn in one of its quests.
  Quests that are part of a chain say which step ("chain 2/4").
- **Alt + Left-Click a quest** in the quest log, in Questie's tracker or a
  quest link in chat to open its page: chain, what it needs first, what it
  opens, objectives and where to hand it in.
- **Your alts' quest items.** Every character now remembers what its quest
  log asks for. The **Quests** tab lists, after your own, the tradable items
  your other characters' quests need, under each character's name, so you
  can buy, craft or mail them. A **Characters** panel beside the window
  picks whose items show. Log in once on each character to add it.
- **Vendor prices.** Items sold by vendors show what they cost next to the
  **Sold by** title ("10c", "25c for 5"), and recipe items under **Learn
  from** show their price before the vendor. Prices come from the client's
  item data, before reputation discounts.
- **Quest pages.** Click any quest row to open the quest: its chain with
  every step and your status, the objective text, items to bring, mobs to
  kill, who gives it and where to turn it in (with map buttons), the quests
  it needs first, the quests it opens, and the other quests of its zone.
  The **Quests** tab shows your quest log on the right; type in the search
  box to find any quest by name. `/pedia quest <name or ID>` does the same.
  Needs Questie.
- The **Quests** tab also lists the quest items you can't trade (Gnoll Paw
  and other loot), under their own **Not tradable** header below the
  tradable ones. Search keeps the two groups apart.
- The "(known)" mark on recipes asks the game's spellbook. Before, this
  check never ran on Forever (it has no IsPlayerSpell).

## v0.7.0

- **One minimap button for all Roni's addons.** Click it for a window with a
  tab per addon. Tabs of Roni's addons you don't have are greyed out;
  hovering one says whether it is not installed or turned off.
  The ItemPedia tab opens the item window and resets its position.

## v0.6.0

Roni's MailMats is its own download again. Since v0.5.0 this project shipped
the "Roni's One For All" bundle (ItemPedia, MailMats and the `/roni`
helper); from now on it contains only Roni's ItemPedia. If you use MailMats,
install it from its own project page.

- The search box finds any item in the game, not only the ones in your bags
  or Recent list. Matches from the open tab come first.
- New **Quests** tab: the tradable items the quests in your quest log ask
  for, so you can check whether you can buy them. Hover one to see which
  quest needs it.
- New **Reagent for spells** section: class spells that use the item, such as
  Water Walking (Fish Oil) or the warlock spells that use a Soul Shard.
- Items the game has not sent details for yet show their name and every
  section right away instead of "Retrieving item info...". Items that are
  not in the WoW: Forever data at all say so.
- If one section fails to draw, the others still show and the error is
  printed in chat.

## v0.5.0

Released as part of Roni's One For All.

- Fixed: the v0.4.0 download also contained the MailMats folder inside the
  ItemPedia folder. It was never loaded; it is now its own proper folder.

## v0.4.0

- New **Required for quests** section: every quest that asks for the item,
  with quest level, required level, zone and quest giver. Quests your
  faction cannot take are hidden, ones you already finished are greyed out
  and listed last.
- Map button on each quest: pins the quest giver and opens the world map.
- Recipes show their skill levels (learn, yellow, green, grey) and whether
  you already know them.
- **Learn from** under each recipe in Created by: the recipe item with its
  nearest vendor (or how it drops), or the nearest trainers of your faction
  for trainer recipes, each with a map button.
- **Quest reward** rows now show level, required level, zone and quest
  giver, with a map button to the giver. Other-faction quests are hidden.

## v0.3.0

First public release.

- **Alt + Left-Click** any item (bags, bank, character sheet, loot, vendors,
  chat links, quest rewards, Bagnon...) to open a Factoriopedia-style item window.
- **Created by** and **Used in**: every WoW Forever profession recipe (2212),
  taken from the game client's own data. Patterns, plans and formulas show
  the recipe they **Teach**.
- **Dropped by**, **Contained in**, **Gathered from**, **Sold by** and
  **Quest reward** from Questie's database (Questie recommended), sorted
  nearest first with distance, drop chance when Questie knows it, and a
  map button that pins every spawn and opens the world map.
- Properties (vendor price, Auctionator price, how many you own...) and the
  full item tooltip.
- Clickable icons everywhere, back/forward history (mouse buttons 4/5),
  search, Bags and Recent lists. `/pedia` toggles the window.
