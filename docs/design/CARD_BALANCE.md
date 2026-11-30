# Card Balance — Riven Codex

Vertical-slice spell deck, retuned against **live** `data/cards.json` as of 2026-11-29 evening (Fern has already landed the free-deckbuilding rules and three new cards). This file does not overwrite that JSON. The only proposed add is the Embercantor unlock **Downbeat**, in `docs/design/cards.proposed.json`.

**Sources:** `data/cards.json` (updated 20:58), `data/origins.json`, `scripts/systems/deck.gd`, `scripts/systems/spells.gd`, `scripts/entities/bolt.gd`, `scripts/entities/player.gd`, `scripts/entities/enemy.gd`, `scripts/ui/hud.gd`, `scripts/ui/touch_controls.gd`, `tests/smoke_test.gd`, `docs/design/CHARACTER_CREATOR.md`.

---

## 0. Rules — live, not a proposal

`data/cards.json` `_doc` already records the user decision of 2026-11-29:

> Deckbuilding is free: any owned cards, deck 1–100 cards, no copy limit. Hand of 5.

| Rule | Live value | Frames at 60 fps |
|------|------------|------------------|
| `hand_size` | **5** | — |
| `deck_min` / `deck_max` | **1 / 100** | — |
| `max_copies` | **0** (no limit) | — |
| `charge_max` / `charge_start` | 5 / 3 | Relentless characters start at 2 (`origins.json` / `CHARACTER_CREATOR.md` §6.2). |
| `reshuffle_windup` | 1.5 s | 90 f |
| `cast_time` | 0.45 s | **27 f**. Missed cue still casts at base value. |
| `cue_time` | 0.28 s | **17 f** |
| `cue_window` | 0.07 s | **±4 f** (8 f total). Assist-wide ×1.7 ≈ ±7 f. Auto-cue in `Settings`. |
| Parry window | 0.13 s (assist 0.20) | 8 f / 12 f. Reward +2 Charge, plus `draw_one` into an empty slot. **WorldSettings.tier_parry_window_mult** also tightens this on `wild` / `riven` (0.85× / 0.75×) — see conflicts. |
| Dodge i-frames | 0.20 s + 0.16 s dead | 12 f + 10 f. +1 Charge. |
| Jump-dodge (low) | — | +1 Charge if airborne when a `low` hit would connect. |
| Melee Charge | +0.2 per connecting hit | Defense pays more than offense. |
| Ignite | 2 HP/s / stack, 4 s, max 5 | In `enemy.gd`, not in JSON. |

An earlier designer default for this pass was a **20-card / 4-card-hand / max_copies 3** fixed deck. That is **superseded** by the live user decision and should not be pasted over `rules`. Origin starters stay 10 cards (`data/origins.json`). The Grey-Page-style `starter_deck` in `cards.json` is still the original 10 (seven unique ids) and is what `tests/smoke_test.gd` asserts (`"deck has 10 cards, hand of 5"`).

`Deck.setup` and the player now loop `deck.hand.size()`. Touch already has `spell_1..5`. A `for i in 3` in `player.gd` `_draw` is only dodge afterimages, not a hidden 3-slot assumption.

**Parry +CARD quirk (live):** `begin_play` empties a slot, `finish_play` refills it at 0.45 s, and you cannot parry during `CAST`. `draw_one` only fills empty slots, so the "+CARD" bonus almost never happens outside a reshuffle. Flag for a later pass. Do not balance the slice around it.

---

## 1. The live cards (ten uniques)

Damage is **(live)**. Relative to Cinderhide **60 HP / 30 poise**, player 100 HP, Maul 15.

### 1.1 Original seven (numbers unchanged since morning)

| Id | Tag | Cost | Kind | Base (live) | Cue (live) | vs Cinderhide |
|----|-----|------|------|-------------|------------|---------------|
| `cinder_snap` | Ignite | 1 | `bolt` | 10 dmg, Ignite +1, burns wood | +4 dmg, Ignite +1 | 6 un-cued to kill; the workhorse. |
| `flare_thrust` | Ignite | 2 | `lunge_burst` | 14 + **8 per Ignite stack**, then clears stacks | Refund 1 Charge | On 2 stacks: 30 dmg, half a stalker, net cost 1 if cued. Do not nerf. |
| `red_hour` | Ignite | 4 | `launch_heavy` | 30 dmg, launch 300, execute if ≥2 Ignite and HP ≤35% | +10 (40) | Two un-cued kills a Cinderhide. Boss Phase 3 payoff. |
| `rime_wall` | Bind | 2 | `ice_wall` | Height 3, freeze 1.6 s, ledge 3, melt 12 s | Width 4, melt 20 s | Utility / platform. |
| `gale_lift` | Step | 1 | `wind_launch` | 6 dmg, launch 330, range 44 | Launch +80, +4 dmg | Juggle, not a killer. |
| `slip_cut` | Step | 1 | `blink_behind` | Range 96, 5 dmg | Refund 1 | Reposition. Cued, it is free. |
| `rift_step` | Step | 2 | `blink_through` | Distance 80, 10 dmg | Stagger 0.8 s | Wave clear / escape. |

Live `starter_deck` (also the default if no origin is applied):

```
cinder_snap ×2, flare_thrust, red_hour, rime_wall ×2,
gale_lift ×2, slip_cut, rift_step
```

### 1.2 Three cards already in the live pool

These are not proposals. They already have `Spells` branches and appear in origin decks.

| Id | Tag | Cost | Kind | Base (live) | Cue (live) | Notes |
|----|-----|------|------|-------------|------------|-------|
| `glass_bind` | Bind | 2 | `bolt` | 6 dmg, `root` 1.2 s | `root` +0.8 s (2.0 s), **no** extra damage | Control bolt. Fills the Bind gap that the morning data had. |
| `guard_breaker` | Oath | 2 | `armored_heavy` | 18 dmg, **40 poise**, 0.3 s mercy armour during the swing | +25 poise (65 total) | The poise tool. |
| `vein_draw` | Siphon | 2 | `siphon_hit` | 10 dmg, heal **6** if it hits | Heal +4 (10) | The sustain tool. Matters more on Relentless (no out-of-combat regen except a bed). |

**Glass Bind implementation note:** `bolt.gd` applies `root` as `opts["stagger"] = root`. That is a 1.2–2.0 s *stagger* (the live stagger state is 0.9 s in `enemy.gd` — if `opts.has("stagger")` forces `S.STAGGER` and the duration stays 0.9 s, the 1.2 / 2.0 values may currently be ignored as a duration). **(Conflict.)** Either honour `stagger` as a duration, or document that Bind is "force stagger for the live 0.9 s." Until that is fixed, Glass Bind is "6 damage + a stagger proc," which is still useful and still should not be replaced by a new ice bolt.

**Guard Breaker is hot.** 40 poise un-cued staggers a Cinderhide (30) and a Pitchurn (16, proposal) in one swing, nearly staggers a Keywarden (50), and is half an Embercantor (80). Cued 65 poise staggers the Keywarden outright and is a serious boss chunk. Combined with 18 damage (heavier than a melee heavy at 16) and 0.3 s of mercy, this may outclass "parry twice" as the stagger plan. **Do not nerf in this pass without a playtest**, but watch it: a proposed ceiling if it feels cheap is poise 28 / cue +16 (still a Cinderhide stagger, no longer a one-button Keywarden stagger). Leave the live numbers in JSON for now.

**Vein Draw** heals 6–10 on a 10-damage connect. Against a Maul (15) it is a partial refund, not a full negate, which is healthy. It does not apply through a miss. Keep as-is.

**Slice "about 8":** the teaching set is the original seven plus `glass_bind` (the eighth, Bind control). `guard_breaker` and `vein_draw` are in the pool and in origin starters (Oathbound, Pale Warden, Emberborn) — they ship, they are just not in the default `starter_deck`. Do **not** add a ninth starter id (`rime_needle` was considered in an earlier draft; `glass_bind` already covers Bind-bolt space).

### 1.3 Origin starters (live, `data/origins.json`)

All 10 cards, `max_copies` 0 so triples are legal.

| Origin | Deck (live) |
|--------|-------------|
| `emberborn` | Snap ×3, Flare ×2, Red Hour, Gale, Slip, Rime Wall, **Vein Draw** |
| `riftrunner` | Slip ×2, Rift ×2, Gale ×3, Snap, Flare, Rime Wall |
| `pale_warden` | **Glass Bind ×3**, Rime Wall ×3, Gale, Snap, Slip, **Guard Breaker** |
| `oathbound` | **Guard Breaker ×3**, **Vein Draw ×3**, Flare, Snap, Rime Wall, Gale |

Oathbound can open a fight with three Guard Breakers — another reason to watch that card on poise-light fodder.

---

## 2. Proposed unlock — Downbeat

Reward from the Embercantor (`BOSS_01.md` §6.1). One copy is added to the character **collection**, and to the deck if `deck.size() < 100`; otherwise it goes in the nave / house chest. Not in any starter. Still absent from live `data/cards.json`.

The **card cue** is the ordinary spell window (`cue_time` 0.28 s / 17 f, `cue_window` ±0.07 s / ±4 f, resolve at `cast_time` 0.45 s / 27 f). That is *not* the boss-side Downbeat Cue (`±6` f of `staff_downbeat` active start, already live in `boss.gd`). Landing both on one cast is allowed.

```
id:            downbeat
name:          Downbeat
tag:           Choir
element:       arcane          (live frame_arcane.png; ceremonial gold, not fire, no Ignite)
cost:          2
kind:          tempo_slam      (new Spells branch; do NOT reuse lunge_burst — that detonates Ignite —
                               and do not reuse armored_heavy, which is Guard Breaker's identity)
damage:        16
poise:         20
cue_refund:    1
hitbox:        _front_rect 32 × 28, mid, no launch, no root, no heal, no Ignite
color:         #ffe08a
desc:          A staff-fall slam. Heavy poise damage.
cue:           Refund 1 Charge
unlock:        embercantor
```

Why these numbers, against live `data/cards.json`:

- Cost 2 matches Flare Thrust, Rift Step, Glass Bind, Guard Breaker, and Vein Draw.
- 16 damage equals the live melee heavy and sits just under Guard Breaker (18). A cued Cinder Snap is 14; un-cued Red Hour stays the 4-cost 30-damage nuke.
- 20 poise is a quarter of the Embercantor’s live 80 and two-thirds of a Cinderhide’s 30 — it does **not** stagger a Cinderhide (needs 30) or a Keywarden (50) on its own. Guard Breaker (40 / 65 cued) remains the poise specialist, so this does not obsolete Oathbound.
- A cued refund of 1 Charge is the same language as Flare Thrust and Slip Cut, and the same +1 the boss already taught. No `cue_poise` and no `cue_damage`, so the card does not also compete with Guard Breaker on the cue.

Fallback if `tempo_slam` is not ready: a `_front_rect` 32×28 hit, 16 dmg, 20 poise, no launch, cue refund 1. Squid still needs `chip_downbeat.png` (and ideally `art_downbeat.png`); Beans can reuse `spell_arcane` until a dedicated `spell_downbeat_*` exists.

Paste-ready entry (same object as in `cards.proposed.json`):

```json
"downbeat": {
  "name": "Downbeat",
  "tag": "Choir",
  "element": "arcane",
  "cost": 2,
  "kind": "tempo_slam",
  "damage": 16,
  "poise": 20,
  "cue_refund": 1,
  "color": "#ffe08a",
  "desc": "A staff-fall slam. Heavy poise damage.",
  "cue": "Refund 1 Charge",
  "unlock": "embercantor"
}
```

---

## 3. Combat budget (settled / Standard)

| Target | HP | Snaps (10) | Red Hour (30/40) | Other |
|--------|----|------------|------------------|-------|
| Cinderhide (live) | 60 | 6 | 2 / 2 | Guard Breaker 18 staggers it (40 ≥ 30 poise). Glass Bind staggers, then a string. |
| Pitchurn (proposal) | 45 | 5 | 2 / 2 | One Guard Breaker + a Snap. |
| Glasschoir (proposal) | 36 | 4 | 2 / 1 | One Flare (14) + leftover, or a cued Snap + two lights. |
| Keywarden (proposal) | 110 | 11 | 4 / 3 | Un-cued Guard Breaker does not stagger (40 < 50); cued 65 does. Execute at 38.5 HP. |
| Embercantor (proposal) | 540 | 54 | 18 / 14 | 90–150 s at 30–40 dps. Execute from 189 HP with 2 Ignite, or during the 3 s Exposed Heart window with no stacks. Guard Breaker is 40–65 poise of 80: two un-cued or one cued + a parry (48) staggers. |

World tier multiplies *enemy* HP and damage only (`WorldSettings.tier_hp_mult` 1.0 / 1.35 / **1.8**, `tier_damage_mult` 1.0 / 1.25 / **1.6** — live, slightly higher than an earlier 1.70 / 1.40 draft). Cards do not get a hidden buff in `riven`. Character difficulty (incoming 1.00 / 1.35 / 1.70) stacks with that; World Select should say so.

---

## 4. What `cards.proposed.json` contains

- All ten live cards, unchanged.
- Live `starter_deck` and live `rules` (hand 5, deck 1–100, max_copies 0).
- New id `downbeat` only.

A safe merge is to copy `cards.downbeat` into `data/cards.json` (the fight is already live; the card is the missing reward). Do not paste older 20/4 rule blocks; they were withdrawn. Do not overwrite the ten live cards.

---

## 5. Conflicts with live data and code

1. **Glass Bind duration** may not actually last 1.2 / 2.0 s — `root` is fed to `take_hit` as `stagger`, and `enemy.gd` uses a fixed 0.9 s stagger clock.
2. **Guard Breaker poise** may be too good against fodder and against the Keywarden once cued. Playtest before changing.
3. **Parry +CARD** almost never fires (§0).
4. **`WorldSettings.tier_parry_window_mult`** tightens the parry window on higher *world tiers* (comment in code says "Hard+", which is the character-difficulty name). That mixes two sliders and fights the "assists / difficulty don't change world rules, world tier doesn't change player feel except incoming numbers" split. Prefer leaving parry width to character difficulty + `Settings` assists, not world tier. Flag for Fern.
5. Ignite tick math is still hardcoded.
6. `main.new_world` historically reset the deck to `GameData.starter_deck`. Character travel must keep the origin / built deck (`CHARACTER_CREATOR.md` conflict, `Session.character` should already be the hook).
7. HUD chip width at hand size 5 on a 640-wide bar with touch visible — `touch_controls.gd` already places five buttons; keep watching overflow on phones.

