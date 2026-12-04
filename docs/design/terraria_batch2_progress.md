# Terraria batch 2 progress

Started 2026-12-04 07:26 CST. Work in resumable chunks. Ship once per step (tests twice, check.sh, 246, perf <35%, push, publish LIVE OK, APK, gh release upload --clobber to v0.2.0-beta-android). Version stays 0.2.0-beta. Comfort: slow camera, no zoom/shake, bloom off, no flashing/pulsing, every colour capped at 246. Original names only. Never modify /workspace/assets-incoming. /workspace/tc, /workspace/boot-wip, /workspace/pm-rc-clone are read-only.

## Status

- STEP 0 audit: done (one designed gap finished: Custom preset label). Shipping as this commit.
- STEP 1 mining tiers: SHIPPED eb6c451, LIVE OK, APK uploaded 07:56 CST
- STEP 2 crafting stations: SHIPPED 6905d72, LIVE OK, APK uploaded 08:07 CST
- STEP 3 town NPC roster: SHIPPED ded4e2d, LIVE OK, APK uploaded 08:26 CST
- STEP 4 buff potions: SHIPPED 7235008, LIVE OK, APK uploaded 08:41 CST
- STEP 5 rare night event: SHIPPED f61674b, LIVE OK, APK uploaded 08:51 CST

## STEP 0 audit (docs vs code, 2026-12-04)

Compared `docs/design/WORLD_CREATION.md`, `BIOMES_WORLDGEN.md`, `HOUSE_RAIDS.md`, `SLICE_GAPS.md`, `ARCHITECTURE.md`, `BETA_CHECKLIST.md` and the live scripts. Most of those design docs still describe earlier gaps that have already shipped. Live truth is ARCHITECTURE + BETA_CHECKLIST + the code.

| Topic | Designed | Built? | Notes |
|---|---|---|---|
| World-creation sliders | Ten Tuning knobs, 40 px `◀ value ▶`, two tabs, raid 0 = Off, per-biome density, presets | Yes, except the Custom label (now finished) | Ore, biome size, Ashwood / Cutstone / Frost density, caves, structures, trader camps, enemy spawns, house raids. Size / Preset / Tier on the World tab. |
| Housing and trader move-in | Enclosed room, door, light, back wall, 12–150 air tiles, 3-wide floor with 2 tiles of headroom; starter house is valid on day 1; camp traders move in at dawn and leave if the room breaks | Yes (`scripts/systems/housing.gd`, Peddler only) | Later NPC kinds are STEP 3, not an unfinished Peddler feature. |
| Frost biome | Real biome, reach width, surface ice, frozen pools (max 2 rows), props, grade LUT, ambience | Yes | |
| Torches, candles, back walls | Hand/bench craft, place/remove, steady lights, wood/stone back walls required for a valid room | Yes | |
| Gear and trinkets | 3 wearable + 2 trinket slots (3rd after the Embercantor), 16 items, hand / bench / Tinker's Anvil, trader recipes | Yes | No furnace yet (STEP 2). |
| Gulth | On-screen name for `ash_coin`, HUD counter, shop, drops | Yes | |
| Chests | Seeded worldgen chests in ruins / caves / deep caves, biome art, open once, v8 worlds; v7 note | Yes | |
| Raidbell | Trinket, steady pip from 20 s before a raid, Peddler recipe | Yes | |

**Finished in STEP 0:** when any Tuning stepper leaves the named preset's values, `content_preset` becomes `"Custom"` and the World tab shows that name. Cycling Preset applies Classic / Rich / Harsh again. `apply_content("Custom")` only sets the label (it does not stomp the sliders back to Classic). Test in `_beta_pass2`.

**Left unbuilt on purpose (proposals, need a design call):**

1. Cinderblight (`WORLD_CREATION.md` §3.10) — designed default off, never accepted for a preset.
2. A guaranteed 4-tile Scarce / Harsh ore vein in the first cave within 80 tiles of spawn.
3. A one-line felt-danger preview on World Select / Create (wording was never specified).

Open BETA_CHECKLIST items that are not these systems: real-phone run, character emissive bloom, llvmpipe vs phone perf.

## Log

- 07:26 CST: started STEP 0 audit.
- 07:40 CST: audit complete; implemented Custom preset; shipping STEP 0 next.
- 07:40 CST (user): leave the three proposals unbuilt; do all five steps; put JAVA_HOME/bin on PATH; ship STEP 1 then STEP 2.
- 07:41 CST: started STEP 1 (mining tiers). Design choices in docs/design/MINING_TIERS.md as they land.
- 08:00 CST: STEP 1 tests 559/0 twice. JAVA_HOME/bin is on PATH in build_android.sh. Shipping STEP 1 next (shots under docs/shots/render/mining/).
- 07:56 CST: STEP 1 LIVE OK eb6c451, APK uploaded (PATH fix worked, APK_EXIT 0). Started STEP 2 (Emberkiln + PACK recipe browser).
- 08:10 CST: STEP 2 tests 565/0 twice. Shipping next (shots under docs/shots/render/stations/).
- 08:05 CST: STEP 2 gates: check.sh PASS (HUD cover 18519), HIGHLIGHTS OK, perf 12.9%. Committing then ship23.
- 08:07 CST: STEP 2 LIVE OK 6905d72, APK uploaded (73430215 bytes, APK_EXIT 0). STEPS 3–5 still pending.
- 08:07 CST: Started STEP 3 (town NPC roster). Design in docs/design/TOWN_NPCS.md.
- 08:24 CST: STEP 3 tests 577/0 twice. check.sh PASS (HUD 18519), HIGHLIGHTS OK, perf 18.2%. Shots under docs/shots/render/town/. Committing then ship24.
- 08:26 CST: STEP 3 LIVE OK ded4e2d, APK uploaded (73770856 bytes, APK_EXIT 0). Starting STEP 4 (buff potions).
- 08:26 CST: Started STEP 4 (buff potions). Design in docs/design/BUFF_POTIONS.md.
- 08:29 CST: STEP 4 wiring in: Wortalembic, herb props (`_rng("herbs")`, GEN_VERSION stays 8), stillflasks and five draughts, shell / veinlight, herbs_taken saves. Tests and shots next.
- 08:38 CST: STEP 4 tests 587/0 twice. check.sh PASS (HUD 18519), HIGHLIGHTS OK, perf 10.8%. Shots under docs/shots/render/potions/. Committing then ship25.
- 08:49 CST: STEP 5 tests 593/0 twice. check.sh PASS (HUD 18519), HIGHLIGHTS OK, perf 14.0%. Shots under docs/shots/render/wake/. Committing then ship26.
- 08:51 CST: STEP 5 LIVE OK f61674b, APK uploaded (73807271 bytes, APK_EXIT 0). Batch 2 STEPS 0–5 are all live.
