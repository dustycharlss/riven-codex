# Slice gaps — paste-ready numbers

Systems that pass 2 (local commit `e672b49`) still leaves as stubs or as "treat all hours as night." This file does **not** change live code or `data/*`. Fern implements; Chaz owns the numbers. Where a rule already lives in `HOUSE_RAIDS.md` or `data/defences.json`, this file restates it so the remaining work has one paste-ready block.

**Sources read 2026-11-29, late evening CT (America/Chicago):** `scripts/raids/raid_director.gd` (no wall target, no pack-up, no clock; `eligible()` comments "every hour counts as night"), `scripts/entities/trader_npc.gd` (shop is `"Wares soon, traveller."`; no hurtbox; `"Not attackable"`), `data/defences.json`, `data/blocks.json` (drops: `dirt`, `stone`, `cutstone`, `wood`, `ember_ore`; `ice` drops nothing; `plank` is a tile that drops `wood`; `ash_coin` is a drop, not a block), `data/cards.json`, `data/enemies.json`, `data/sfx.json`, incoming art under `/workspace/assets-incoming/riven/` (house is plank-only; trader has `idle` / `talk` / `shop_open` / `shop_loop`; no `defend`; ten live card chips, no `chip_downbeat`).

Currency is **`ash_coin`**. Motion comfort is a hard constraint: no default camera shake, no zoom, no punch-in, no flicker, no strobe, no sirens, no red full-screen flashes. Lighting and weather only ever **lerp**.

---

## 1. Raider wall-breaching

Consistent with `HOUSE_RAIDS.md` §3, §5, §6, and §8.2 #6, and with the live cap already in `RaidDirector.wall_break_cap`. Live `target_for()` only considers the door, barricades / totems, and the chest — **walls are not a target yet**. This is the missing brain.

### 1.1 When a hole may be started

Raiders path **closed door → barricade in that doorway → chest**. They start a wall hole only when **all** of the following are true:

1. Every door on the lot is still sealed (closed and not broken).
2. A shared lot timer `path_blocked_s` has been running for **8.0 s** while at least one raider is attacking a sealed door or a barricade in that doorway.
3. `walls_broken < RaidDirector.wall_break_cap(house_wall_tiles())`, which is already live: `floor(wall_tiles * 0.25)`, **maximum 6**.
4. Character difficulty allows a break of that wall's material (`HOUSE_RAIDS.md` §3 / live `stone_rule`):

| | Standard | Hard | Relentless |
|--|----------|------|------------|
| Plank doors / walls | Can damage and break | Can damage and break | Can damage and break (flammable 1.25× fire still applies) |
| Stone doors | Can dent only (floor at `damaged_at`) | Can dent only | Can break |
| Stone walls | Cannot reduce below `damaged` | Cannot break (floor = `damaged_at`) | Can break, still under the 25% cap |

If the difficulty forbids a break, raiders keep hitting the door. They never retarget the bed, the crafting bench, the trader, or the nave.

### 1.2 Which tile, who hits it

- Pick the nearest **solid house wall tile** on the door's face, preferring a cell **adjacent to the doorway**. Never the floor, never a cell under or behind the bed, never a window-only cell (windows are cosmetic: a random intact window on that face may swap to `window/broken` when the wall is first hit, with no hole).
- Promote that cell to a `RaidPiece` of kind `plank_wall` or `stone_wall` with the HP table below. Further hits go to that piece.
- **Only melee raiders start a hole:** `cinderhide`, `keywarden`. `pitchurn` may add damage to an *already chosen* wall from its 8-tile glob range. `glasschoir` never breaches.
- Reset `path_blocked_s` when a 1-tile hole opens (piece HP reaches 0, cell becomes air / broken-edge autotile). Raiders then path through that hole to the chest. A new hole is only considered if that path is repaired shut and they are blocked again for another 8.0 s, and the cap still has room.
- Once the cap is reached, further wall hits **dent only** (cannot go below 1 HP). Doors and barricades are not in the cap.

### 1.3 Paste-ready wall table and rules blob

| Kind | HP | `damaged_at` (60%) | Floor HP | On break | SFX (already exists) |
|------|----|--------------------|----------|----------|----------------------|
| Plank wall | **90** | 54 | 0 | 1-tile hole | `raid_wall_break_plank` |
| Stone wall | **200** | 120 | 0, or `damaged_at` on Standard / Hard | 1-tile hole (Relentless only) | `raid_wall_break_stone` |
| Plank door (live) | **60** | 36 | 0 | open path | `raid_door_break_plank` |
| Stone door (live) | **140** | 84 | `damaged_at` on Standard / Hard | open path (Relentless) | `raid_door_break_stone` |

Fire against plank walls / doors still deals **1.25×**. Stone is not flammable.

```json
"wall_breach": {
  "path_blocked_s": 8.0,
  "max_wall_tiles_broken_ratio": 0.25,
  "max_wall_tiles_broken_abs": 6,
  "starters": ["cinderhide", "keywarden"],
  "ranged_contributors": ["pitchurn"],
  "never": ["glasschoir"],
  "never_target": ["bed", "crafting_bench", "trader", "nave", "window"],
  "prefer_adjacent_to_doorway": true,
  "plank_wall": {"hp": 90, "damaged_at": 54, "flammable": true, "fire_mult": 1.25},
  "stone_wall": {"hp": 200, "damaged_at": 120, "flammable": false}
}
```

---

## 2. Pack-up refund (defences and furniture)

Live `interact()` only repairs, toggles a door, or stashes / takes the chest. `HOUSE_RAIDS.md` already promised a pack-up; this extends it to furniture and gives Fern the refund table.

### 2.1 How to pack

- **Hold interact 0.8 s** on a legal piece to pack it (a short fill bar, same style as the live 1.2 / 2.0 s repair bar, colour `#9fe0a0`). A tap still does the live action: repair if the piece is damaged / broken and the pack has the mats, else door toggle, else chest stash / take.
- Packing is allowed on the owner's lot only. It is allowed during a raid **only** for barricades (so a self-barricaded bed cannot soft-lock the player) and not while a raider is mid-hit on that piece (`state_t` in attack-active against it).
- Refund the craft cost into the player's inventory, rounded **down** per material, then at least **1** of any material whose craft count was ≥ 2 and whose raw refund is > 0.

| Condition | Refund of craft cost |
|-----------|----------------------|
| Intact (`hp > damaged_at`) | **100%** |
| Damaged (`0 < hp ≤ damaged_at`, `damaged_at` is 60% of max) | **50%** |
| Broken (`hp = 0`) | **25%** |

Worked example, intact vs damaged `barricade` (craft `wood` 12, `stone` 2): intact returns 12 wood + 2 stone; damaged returns 6 wood + 1 stone; broken returns 3 wood + 1 stone (the stone hits the "at least 1" floor).

### 2.2 What can be packed

| Piece | Pack? | Notes |
|-------|-------|-------|
| `spike_trap`, `ward_totem`, `barricade` | Yes | Refund vs live `data/defences.json` `craft`. |
| `plank_door`, `stone_door` | Yes, if another door remains or the doorway is left as a 1-tile gap | Lets the player upgrade plank → stone without deleting the only exit. |
| House wall tiles | Yes, one tile at a time | Refund vs the wall recipe in §6. Cannot pack the last two side-wall columns of the starter box into a void (keep a closed envelope, or convert to a doorway). |
| `furniture/crafting_bench` | Yes, if at least one bench remains on the lot **or** the player is packing it in order to move it (place again is free of the "already have one" cap if this was the last) | Max 1 bench per lot after the move. |
| `chest` | Yes, only if **empty** | Never pack a chest with items in it. The starter house chest can be packed once empty; the player must place another before they can stash again. |
| `furniture/bed` | **No**, if it is the only bed on the lot | Prevents a spawn soft-lock. A second bed can be packed. |
| `window/*`, `decor/wall_lantern`, `decor/banner`, `decor/potted_fern` | Yes | Cosmetic; refund vs §6. |

Paste-ready:

```json
"pack_up": {
  "channel_s": 0.8,
  "intact": 1.0,
  "damaged": 0.5,
  "broken": 0.25,
  "round": "down",
  "min_one_if_craft_ge": 2,
  "allowed_during_raid": ["barricade"],
  "block_if_raider_active_hit": true,
  "bed": "cannot_pack_last",
  "chest": "empty_only"
}
```

---

## 3. Day / night clock

There is still no world clock (`raid_director.eligible()` treats every hour as night; the backdrop is a fixed dusk). Use the lengths already named in `HOUSE_RAIDS.md` §2.2, and fill in lighting and raid interaction.

### 3.1 Length

One cycle is **1080 s (18 min)** of play time:

| Phase | Length | Inclusive of the fade? |
|-------|--------|------------------------|
| Day | **720 s** (12 min) | The last **60 s** is dusk (lerp into night). |
| Night | **360 s** (6 min) | The last **60 s** is dawn (lerp into day). |

Dusk and dawn do not add extra time on top of 720 / 360. Persist `clock_s` in the world save (`0..1079`). Changing abundance, seed, or world tier does not reset the clock on an existing world.

### 3.2 What changes

- **Raids (Standard / Hard):** a raid may only *arm* (leave `idle` for the omen / warning) during dusk or night, i.e. `clock_s` in `[660, 1080)` or wrap — specifically day last 60 s plus the whole night. If the interval elapses during full day, **hold** `next_raid_in_s` at `0` and wait for dusk; do not eat the grace and do not roll a new interval.
- **Raids (Relentless):** may arm at any hour, as already specified.
- **A raid already in `warning` or `active` at dawn finishes.** Do not cancel it, do not skip the 10 s horn, do not despawn raiders because the sun came up.
- **The Embercantor nave** ignores the clock (already blocked by `arena.sealed`).
- **Roaming spawns** (not raids) may use a mild night bump: pack chance **× 1.20** at night, **× 1.00** by day. No HP or damage change from the clock. World tier and character difficulty stay the only combat multipliers.
- **The Ashpack Peddler** stays at the stall all hours (no "closed at night"). Shop UI is only blocked while they are away on a raid assist (§4).

### 3.3 Motion-sick-safe lighting

Drive surface light with one `CanvasModulate` (the same node already used for cave dark and the nave's 1.5 s phase tint). **Lerp only. No flicker, no strobe, no lightning, no candle-twinkle, no star blink, no siren-coloured pulses.**

| Phase | Target modulate (surface) | Fade |
|-------|---------------------------|------|
| Day | `#fffaf0` (1.00, 0.98, 0.94) | — |
| Dusk | `#b89e8c` (0.72, 0.62, 0.55) | **60 s** lerp, day → this → night |
| Night | `#6b7584` (0.42, 0.46, 0.58) | — |
| Dawn | same dusk colour, reversed | **60 s** lerp, night → this → day |

Caves already darken toward ~0.28. **Do not multiply cave dark by the night modulate a second time** — take `min(surface, cave)` per-area, or apply the clock only to the surface / sky. Indoor house lots use the surface modulate (the wall lantern is decorative, not a second flashing light).

Sky: a static sun disc fades out over the same 60 s dusk; a static moon disc fades in. Clouds, if any, drift at ≤ **8 px/s**. No day/night camera move, no bloom spike, no automatic `screen_flash`. If `Settings.reduce_motion` is on, still do the 60 s colour lerp (that is the comfort path, not a motion effect).

Paste-ready:

```json
"clock": {
  "day_s": 720,
  "night_s": 360,
  "dusk_s": 60,
  "dawn_s": 60,
  "cycle_s": 1080,
  "raid_arm_standard_hard": "dusk_or_night",
  "raid_arm_relentless": "any",
  "raid_does_not_cancel_at_dawn": true,
  "night_roam_pack_mult": 1.20,
  "modulate": {
    "day": "#fffaf0",
    "dusk": "#b89e8c",
    "night": "#6b7584"
  },
  "min_fade_s": 60,
  "no_flicker": true,
  "sky_drift_px_s": 8
}
```

---

## 4. Trader HP and raid behaviour

The Ashpack Peddler already walks to the yard on `raid_call` and home on `raid_over`, and `RaidDirector` already fires a bolt. The live NPC has **no hurtbox**, reports `"Not attackable"`, and the shop is a placeholder. Keep the numbers from `HOUSE_RAIDS.md` §9; this is the implementation contract.

| Field | Value |
|-------|--------|
| Display name | Ashpack Peddler |
| Assist range (walk to the lot) | **80 tiles** from camp to lot centre |
| Bolt range | **8 tiles** |
| Bolt | **6** damage, no root, no poise, colour `#cfe8ff`, every **4.0 s**, nearest raider in range |
| HP | **80** × live `WorldSettings.tier_hp_mult` (Settled **80**, Wild **108**, Riven **144**) |
| Death | **Cannot die.** At 0 HP they are **downed**: kneel, `idle` at 0.4× playback, invulnerable, stop bolting. They stand up when the raid ends (2.0 s get-up), then walk home. |
| Targeting | Raiders **never retarget** the trader. Player attacks deal **0** and should not even produce a hitbox against them. Trader HP only drops when a raider attack rectangle **overlaps** them (splash / pathing, not a new AI target). |
| Clips | `talk` during `warning`, `idle` facing the nearest raider during `active`, `shop_loop` once they are home after a win. There is still **no defend / cast / downed clip** — do not fake a slash with `shop_open`. Until Squid adds them, the bolt is a 0.25 s line (already in `_draw_fx`) and the downed state is a lowered `idle`. |
| After a loss | Deliver the rebuild crate (**16 wood + 4 stone**, live / `HOUSE_RAIDS.md` §8.3), then go home. |
| Shop | Closed from the moment they leave the stall until they return and re-enter `shop_loop`. Cannot be pickpocketed. |

Documented live hazard: `range_tiles 80 * 0.0 + 8.0 * TILE` in the bolt helper looks like the walk range and the bolt range were crossed. Intended: walk **80** tiles, bolt **8** tiles.

```json
"trader_raid": {
  "hp": 80,
  "hp_scales_with": "tier_hp_mult",
  "assist_range_tiles": 80,
  "bolt_range_tiles": 8,
  "bolt_damage": 6,
  "bolt_interval_s": 4.0,
  "bolt_color": "#cfe8ff",
  "downed_at": 0,
  "cannot_die": true,
  "get_up_s": 2.0,
  "rebuild_crate": {"wood": 16, "stone": 4},
  "player_cannot_hit": true,
  "raiders_do_not_retarget": true
}
```

---

## 5. Relentless-tier weather (calm visuals only)

`origins.json` marks Relentless as `weather_and_door_break`. The **mechanical** half is already specified: raids may arm at any hour, and Relentless may break stone doors / walls under the cap. The **visual** half must stay gentle. Weather is a character-difficulty overlay on whatever world the Relentless character has entered; it does not change world-tier loot, HP, or damage, and it does not appear for Standard or Hard characters.

### 5.1 What it is allowed to do

Cycle, slowly, between three looks. Each state lasts **240–480 s** (ash-haze **180–300 s**), chosen when the state begins. Cross-fade **20 s**. No combat modifiers, no move-speed change, no accuracy change, no extra raid pressure beyond the rules in §1 and §3.

| Id | Look | Particles | Audio |
|----|------|-----------|-------|
| `clear` | slightly cooler daylight / night, otherwise the clock modulate in §3 | none | none new (existing biome loop) |
| `overcast` | clock modulate multiplied toward a soft grey (`#d8d4ce` by day, a slightly flatter night) | slow cloud sheets, drift ≤ **8 px/s**, opacity ≤ 0.35 | a very quiet bed, see Beans list |
| `ash_haze` | a faint warm-grey veil, opacity ≤ 0.20 | at most **8** ash motes on screen, fall / drift ≤ **12 px/s**, no spark, no ember pop | same quiet bed, maybe a barely-there sift |

### 5.2 What it must never do

Lightning, thunder stingers, rain sheets that strobe, wind that shoves the camera or the player, screen shake, bloom spikes, flashing windows, red skies, sirens, or a "storm is coming" alarm. If `Settings.reduce_motion` is on, hide the motes and keep only the 20 s colour lerp.

```json
"relentless_weather": {
  "applies_to": "character_difficulty == relentless",
  "states": ["clear", "overcast", "ash_haze"],
  "clear_s": [240, 480],
  "overcast_s": [240, 480],
  "ash_haze_s": [180, 300],
  "fade_s": 20,
  "cloud_drift_px_s": 8,
  "mote_max": 8,
  "mote_speed_px_s": 12,
  "combat_modifiers": false,
  "no_lightning": true,
  "no_camera_move": true
}
```

---

## 6. Crafting bench

Art already exists (`furniture/crafting_bench`, 2×1 in `house_32`). There is no recipe UI yet; defences are placed with a cycle key and paid from the pack. The bench is the menu for **defences, house pieces, and two card pages**. Materials are live drop ids from `blocks.json` only, plus `ash_coin` for the two card pages (it is the live currency, not a block). `ice` has no drop — no ice recipes. `plank` is a tile (`placeable.wood → 10`); inventory stores `wood`.

Open the menu with interact when standing at the bench, not during an active raid. Same 640×360 discipline as the shop (§7): 40×40 targets, a single scrolling list, one confirm.

### 6.1 Defences (already live in `data/defences.json`)

| Id | Craft | Max / lot |
|----|-------|-----------|
| `spike_trap` | 6 wood, 4 stone, 1 ember_ore | 8 |
| `ward_totem` | 4 wood, 10 cutstone, 2 ember_ore | 2 |
| `barricade` | 12 wood, 2 stone | 4 |

Crafting a defence **adds one to the pack** as a placeable item (or, until a pack-item exists, pays the cost and immediately arms the live placement ghost). It does not auto-place.

### 6.2 House pieces

Starter house already has one plank door, one chest, one bed, one bench. These recipes are how the player upgrades or rebuilds.

| Id | Craft | Notes |
|----|-------|-------|
| `plank_door` | 8 wood, 2 stone | Live HP 60. Replaces a doorway gap. |
| `stone_door` | 10 cutstone, 2 wood | Live HP 140. Upgrade: pack the plank door, then place this. |
| `plank_wall` | 2 wood | One house-atlas wall tile on the lot envelope. World `wood` placement already stamps a `plank` (id 10) tile in the wild; this recipe is specifically the house autotile. |
| `stone_wall` | 2 cutstone | Upgrades one plank house-wall tile in place (the plank tile is consumed, no pack-up refund on the swap). |
| `window` | 4 wood, 2 cutstone | Cosmetic; swaps a wall face to `window/intact`. |
| `chest` | 8 wood, 2 stone | Extra storage; pack only when empty. |
| `bed` | 10 wood, 4 dirt | Cannot pack the last one. A second bed is a second spawn marker; the latest placed bed is the active spawn. |
| `crafting_bench` | 8 wood, 4 stone | Max 1 per lot. |
| `wall_lantern` | 3 cutstone, 1 ember_ore | Decorative, no flicker. Max 4. |
| `banner` | 4 wood, 2 dirt | Decorative. Max 4. |
| `potted_fern` | 2 wood, 2 dirt | Decorative. Max 6. |

### 6.3 Two card pages

Each page can be crafted **once per character**. It adds the card to `character.collection`. If `deck.size() < 100`, also append one copy to the deck; otherwise leave it in the collection for the player to swap in later. If the collection already has the id (starter, shop, or a previous craft), the recipe shows as known and cannot be paid again. These are not a way to duplicate cards past `max_copies` (which is 0, meaning no cap, but the once-per-character gate is the intended brake).

| Id | Unlocks | Craft |
|----|---------|-------|
| `ember_page` | `cinder_snap` | 4 ember_ore, 6 wood, 12 ash_coin |
| `glass_page` | `glass_bind` | 6 cutstone, 2 ember_ore, 8 ash_coin |

Why these two: Cinder Snap is the slice's basic fire hit (cost 1, 10 dmg) and Glass Bind is the control card Pale Warden / Oathbound lean on. Neither is an unlock-only souvenir like Downbeat (that stays an Embercantor reward) or a 4-cost nuke like Red Hour.

Paste-ready recipe list:

```json
"bench_recipes": [
  {"id": "spike_trap", "tab": "defence", "craft": {"wood": 6, "stone": 4, "ember_ore": 1}},
  {"id": "ward_totem", "tab": "defence", "craft": {"wood": 4, "cutstone": 10, "ember_ore": 2}},
  {"id": "barricade", "tab": "defence", "craft": {"wood": 12, "stone": 2}},
  {"id": "plank_door", "tab": "house", "craft": {"wood": 8, "stone": 2}},
  {"id": "stone_door", "tab": "house", "craft": {"cutstone": 10, "wood": 2}},
  {"id": "plank_wall", "tab": "house", "craft": {"wood": 2}},
  {"id": "stone_wall", "tab": "house", "craft": {"cutstone": 2}, "replaces": "plank_wall"},
  {"id": "window", "tab": "house", "craft": {"wood": 4, "cutstone": 2}},
  {"id": "chest", "tab": "house", "craft": {"wood": 8, "stone": 2}},
  {"id": "bed", "tab": "house", "craft": {"wood": 10, "dirt": 4}},
  {"id": "crafting_bench", "tab": "house", "craft": {"wood": 8, "stone": 4}, "max_per_lot": 1},
  {"id": "wall_lantern", "tab": "house", "craft": {"cutstone": 3, "ember_ore": 1}, "max_per_lot": 4},
  {"id": "banner", "tab": "house", "craft": {"wood": 4, "dirt": 2}, "max_per_lot": 4},
  {"id": "potted_fern", "tab": "house", "craft": {"wood": 2, "dirt": 2}, "max_per_lot": 6},
  {"id": "ember_page", "tab": "page", "craft": {"ember_ore": 4, "wood": 6, "ash_coin": 12}, "unlocks": "cinder_snap", "once_per_character": true},
  {"id": "glass_page", "tab": "page", "craft": {"cutstone": 6, "ember_ore": 2, "ash_coin": 8}, "unlocks": "glass_bind", "once_per_character": true}
]
```

---

## 7. The Ashpack Peddler shop (real, not the placeholder)

Live `trader_npc.gd` opens with `"Wares soon, traveller."` Currency is **`ash_coin`**. Prices are calibrated to live drops: a Cinderhide is 1–3 coins (sometimes 0–1 ember_ore), a raid win is 4–8, the Embercantor is 15–25 coins plus 3–6 ore and 8–12 cutstone.

### 7.1 Buy prices and sell rates

One price list for every world. **Buy** is what the player pays. **Sell** is what the trader pays the player: **40% of buy, rounded down**. If the buy price is ≥ 3 and the raw 40% is 0, pay **1**. Dirt sells for **0** (the trader will not buy it). The trader never buys cards, unique items, or the last copy of a key.

| Item | Buy (`ash_coin`) | Sell |
|------|------------------|------|
| `dirt` | 1 | 0 |
| `wood` | 2 | 0 (buy < 3 and 40% rounds to 0) |
| `stone` | 3 | 1 |
| `cutstone` | 6 | 2 |
| `ember_ore` | 12 | 4 |
| `cinder_snap` page | 28 | cannot sell |
| `gale_lift` page | 36 | cannot sell |
| `glass_bind` page | 48 | cannot sell |
| `stone_door_kit` | 30 (gives the crafted stone door: 10 cutstone + 2 wood already paid for) | cannot sell the kit; packing the placed door refunds §2 |

### 7.2 Stock tables per world tier

Stock is rolled when the world is created and again at each restock. Ranges are inclusive. Card pages are **at most one** of that id, and only if the visiting character does not already have it in their collection (if they do, that slot is empty this cycle).

**Settled**

| Item | Stock |
|------|-------|
| `wood` | 24–40 |
| `stone` | 16–28 |
| `dirt` | 12–20 |
| `cutstone` | 4–10 |
| `ember_ore` | 1–3 |
| `cinder_snap` page | 50% chance of 1, else none |

**Wild**

| Item | Stock |
|------|-------|
| `wood` | 20–32 |
| `stone` | 20–32 |
| `dirt` | 8–16 |
| `cutstone` | 8–16 |
| `ember_ore` | 3–6 |
| `gale_lift` page | 50% chance of 1, else none |
| `stone_door_kit` | 1 |

**Riven**

| Item | Stock |
|------|-------|
| `wood` | 16–24 |
| `stone` | 24–36 |
| `dirt` | 6–12 |
| `cutstone` | 12–20 |
| `ember_ore` | 5–8 |
| `glass_bind` page | 50% chance of 1, else none |
| `stone_door_kit` | 1 |

Buying a card page uses the same collection / deck rule as §6.3 (add to collection; add to the deck if there is room under 100). The page is removed from stock.

### 7.3 Restock timing

- Restock every **720 s** of play (one in-game day), at **dawn** (`clock_s` crossing from night into day). If the clock is not in yet, use a 720 s timer from world load / last restock, saved as `shop_restock_at_s`.
- Materials refill toward a fresh roll of the tier's range (they can go up; leftover stock is not deleted, it is raised to `max(current, new_roll)`).
- A card-page slot restocks only if it was sold (or was empty). A kit slot the same.
- Visiting the shop does not force a restock. Leaving and returning the same day shows the same shelves. Raid assists do not restock.

### 7.4 UI flow, including touch

Viewport 640×360, integer scale, nearest-neighbour. All hit targets are at least **40×40**. No camera move when the shop opens. No shake, no flash.

1. The player presses interact (or the on-screen interact button) in front of the Peddler while they are at the stall in `idle` / `shop_loop`. The Peddler plays `shop_open` once, then loops `shop_loop`. If they are away on a raid assist, show `"They're at your house."` and do not open the panel.
2. A single panel, **360×260**, centred, leaving the top HUD (coins, hand) visible. Title: **Ashpack Peddler**. The player's `ash_coin` count is in the header, not only in the HUD.
3. Two tabs, **Buy** and **Sell**, each a 72×40 button at the top of the panel. Buy is the default.
4. A vertical list of rows **44 px** tall: icon (32×32), name, stock (Buy) or carried count (Sell), price in `ash_coin`. Rows that the player cannot afford (or cannot sell) stay visible but dim, and Confirm is disabled.
5. Quantity steppers **− / +**, 40×40, default qty 1, clamped to stock (Buy) or carried count (Sell). Confirm is a 96×40 button. Cancel / Close is a 40×40 **X** and also the interact key / the live cancel action / tap outside the panel.
6. On a successful buy or sell, play a UI tick, update the numbers in place, and leave the panel open for the next row. Do not auto-close. Do not animate the whole screen.
7. Touch and mouse use the same buttons. Focus / gamepad: tab, row, steppers, Confirm, Close, in that order. The existing `ui_click` event is enough for navigation ticks until Beans adds `shop_buy` / `shop_sell`.

```json
"shop": {
  "currency": "ash_coin",
  "buy": {"dirt": 1, "wood": 2, "stone": 3, "cutstone": 6, "ember_ore": 12,
          "cinder_snap": 28, "gale_lift": 36, "glass_bind": 48, "stone_door_kit": 30},
  "sell_rate": 0.40,
  "sell_round": "down",
  "sell_min_one_if_buy_ge": 3,
  "sell_exceptions": {"dirt": 0, "wood": 0},
  "no_sell": ["cinder_snap", "gale_lift", "glass_bind", "stone_door_kit", "cards", "uniques"],
  "restock_s": 720,
  "restock_at": "dawn",
  "restock_mode": "raise_to_new_roll",
  "stock_settled": {"wood": [24, 40], "stone": [16, 28], "dirt": [12, 20], "cutstone": [4, 10], "ember_ore": [1, 3], "cinder_snap": [0, 1, "p50"]},
  "stock_wild":    {"wood": [20, 32], "stone": [20, 32], "dirt": [8, 16],  "cutstone": [8, 16], "ember_ore": [3, 6], "gale_lift": [0, 1, "p50"], "stone_door_kit": [1, 1]},
  "stock_riven":   {"wood": [16, 24], "stone": [24, 36], "dirt": [6, 12],  "cutstone": [12, 20], "ember_ore": [5, 8], "glass_bind": [0, 1, "p50"], "stone_door_kit": [1, 1]},
  "panel_px": [360, 260],
  "row_h": 44,
  "min_target_px": 40
}
```

---

## 8. Art and SFX still needed

Only gaps. Already in `/workspace/assets-incoming/riven` or live `assets/sfx` (plank house set, trader `idle` / `talk` / `shop_open` / `shop_loop`, ten live card chips and frames, raid plank / stone break SFX, defence triggers, Embercantor tells, `ui_click`, `spell_arcane`) are **not** re-listed. Route new `raid_` events to the UI bus and new `defence_` / `shop_` / `craft_` / `pack_` events to Foley, matching `sfx.json` `prefix_buses`.

### 8.1 Squid list

1. **`chip_downbeat.png`** and **`art_downbeat.png`** — gold staff-fall slam, reuse `frame_arcane.png`. Needed before the reward can show in the hand.
2. **Stone house set** in the `house_32` atlas — `stone_door` (closed / open / damaged / broken) and `stone_wall/*` fills and edges, same layout as the plank set. SFX already distinguishes stone; art is still plank-only.
3. **Wall-hole / broken-edge autotile** for both plank and stone (the cell after a successful breach in §1). Can be a short extra row on the house atlas.
4. **Trader `defend` or `cast` clip**, plus a **`downed` / kneel** clip (or a lowered hold of `idle`). Do not invent a slash out of `shop_open`.
5. **Shop panel furniture** — 32×32 item icons for `dirt`, `wood`, `stone`, `cutstone`, `ember_ore`, `ash_coin`, and a `stone_door_kit` wrap; a 360×260 panel frame; Buy / Sell tab marks. Card pages can reuse the live chips.
6. **Crafting-bench menu frame** — can share the shop panel frame; plus small recipe-result icons for door, window, wall, lantern, banner, fern, bed, chest, bench, and the two page wraps (`ember_page`, `glass_page`).
7. **Pack-up ghost** — a pale 1-tile outline / lift pose for a defence or furniture piece being held (0.8 s). No flicker, no red X.
8. **Day / night sky** — static sun disc, static moon disc, a day sky band and a night sky band that the 60 s dusk / dawn lerp can cross-fade. No twinkling stars, no lightning layer.
9. **Relentless weather layers** — a soft overcast cloud sheet (drift, not a video loop that strobes) and a handful of ash-mote pixels (8 or fewer on screen). Calm only; no storm plate, no flashing windows.
10. **Optional, not blocking:** a second (non-last) bed variant so two beds are readable; a tiny house-pip already exists in code as a drawn polygon and does not need art.

### 8.2 Beans list

1. **`spell_downbeat_cast`** / **`spell_downbeat_cue`** — a short wood-and-bell staff fall, in the same family as `boss_embercantor_downbeat_hint` / `_cue`, but quieter and in the player's spell voice. Until then, reuse `spell_arcane`.
2. **`shop_open`**, **`shop_buy`**, **`shop_sell`**, **`shop_close`** — soft UI ticks, not a cash register sting. `ui_click` can stand in for open / close / navigate.
3. **`craft_succeed`**, **`craft_fail`** — a short bench knock / a muted deny. Foley bus.
4. **`pack_up`**, **`pack_place`** — lift and set-down, wood or stone variant if cheap; otherwise one pair. Foley. Can borrow the defence arm event reversed as a temp.
5. **`trader_bolt`**, **`trader_hurt`**, **`trader_downed`** — a soft glass tick for the `#cfe8ff` bolt, a cloth-and-wood hurt, a kneel-down. No scream, no death rattle (they cannot die).
6. **`weather_overcast_loop`** — a very quiet bed (target around −24 LUFS or lower under the biome loop), no thunder, no rain sting, no sudden swell. Mute or omit when `Settings.reduce_motion` is on if the loop has any pulse.
7. **`clock_dusk`** — *optional* one soft, distant bell at the start of the 60 s dusk. Never a siren, never a repeated chime, never on a 1-second tick. Skip if it cannot be made that gentle; the visual lerp is enough.
8. **Not needed from Beans for this pass:** new wall-break, door-break, or raid-horn events (already in the incoming raid set). Night does not need a new combat stinger.

---

## 9. Live conflicts (do not "fix" in this file)

1. `RaidDirector.target_for` never returns a wall. `interact()` never packs anything. `eligible()` has no clock.
2. `TraderNpc` is not attackable and has no shop inventory.
3. `data/cards.json` has no `downbeat`. `NaveArena._on_won` still `pass`es the collection grant.
4. House art is plank-only; stone SFX is ready.
5. `World.TILE` is still 16; the 32 px house / card art is incoming. Arena and shop / bench UI are specified in pixels and in tiles so both sizes work.
