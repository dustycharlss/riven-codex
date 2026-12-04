# Batch 6 progress

User picks (via Chaz): weather, armor sets, townsfolk quests. Same comfort and ship gates as batch 5. All names original. GEN_VERSION stays 10 unless worldgen output changes.

## 3:32 PM CST — Batch 6 started

Starting Feature 1 (Weather): rain, snow in the frost biome, and storms, with a forecast hint, weather-only fishing and critters/foes, a settings toggle to turn weather off, and a storm in the official stress scenario. Particles stay slow and few. Storms have no lightning flash and no shake. Darkening ramps over 2 s or more, brightness cap 246. Relentless overcast / ash haze stays as it is.

## 3:43 PM CST — Feature 1 (Weather) tests and shots passed; official perf running

Rain, snow (rain in frost columns), storms; forecast on the biome line ("Rain", "Snow", "Storm", or "… due" within 45 s). Weather-only catches Dripfin / Stillwhisk / Squallscale. Weather-only critters Puddleskip / Stillmoth (harmless) and foes Rillskulk / Rimegnat / Galescour. Comfort → "Weather (rain, snow, storms)" toggle (default on). Fades 2.5 s; tints only darken; no lightning, no flash, no shake. The official stress scenario now runs a full storm. Design docs/design/WEATHER.md.

- Tests 743/743 twice
- HUD cover 21,884
- Highlights OK
- Shots: docs/shots/render/batch6/rain.png (183,269), snow.png (67,449), storm.png (182,397); max channel 246

## 3:51 PM CST — Feature 1 official gates passed

- Official walk 24.4% (mobile 12.58 / low 10.11 ms)
- Official stress with an active storm 28.0% (mobile 17.26 / low 13.48; housed 5, blight 34, enemies 11, Wake + both buffs) — under the ~30% trim line, no trim

Committing and publishing next.

## 3:54 PM CST — Feature 1 live

LIVE OK `0ab54ea` at 3:54 PM CST. APK 74,163,262 bytes uploaded 3:54 PM CST to `v0.2.0-beta-android`.

Starting Feature 2 (Armor sets).

## 4:11 PM CST — Feature 2 (Armor sets) tests and shot passed; gates running

Ashiron (bench), Emberlock (Emberkiln), Cantor (anvil, needs the Cantor Pick), Stillplate (anvil), Rillwader (bench, fishing). Helm, body, legs each; flat armor per hit; full-set bonus in the tooltip and bench row. Design docs/design/ARMOR_SETS.md.

- Tests 752/752 twice
- Shot: docs/shots/render/batch6/armor.png (192,599); max channel 246

## 4:22 PM CST — Feature 2 official gates passed

- HUD cover 21,884; highlights OK
- Official walk 23.0% (mobile 11.39 / low 9.26 ms)
- Official stress (with storm) 28.8% (mobile 15.79 / low 12.26; housed 5, blight 34, enemies 11, Wake + both buffs) — under ~30%, no trim

Committing and publishing next.

## Feature 2 live
- LIVE OK b4efa37 (4:23 PM CST); APK 74,182,862 bytes uploaded 4:24 PM CST.


## Feature 3: Townsfolk quests (stress 29.8%, walk 26.9%; tests 765 twice; HUD 21,884; highlights OK)
- Quests class, data/quests.json, QuestPanel (Pause → Quest Board), kill and mine hooks, daily catch, 5 quest furniture pieces, 2 pet cosmetics, Lodegrub rare bait.
- Tests 765/765.
- Shots:
  - docs/shots/render/batch6/quests.png (109,230 bytes)
  - docs/shots/render/batch6/quest_rewards.png (67,718 bytes, quantized)
- LIVE OK fea1211 at 4:41 PM CST. APK uploaded at 4:42 PM CST.
- Untracked docs/perf/stress_perf_last_fail.json, which had been committed by mistake. The file is still on disk.

## Batch 6 complete
