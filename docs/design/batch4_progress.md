# Batch 4 progress

Started 2026-12-04 09:58 CST. Two parts: a stress perf scenario in the ship gates, then six original features (Fishing; Grappling hook and wings; Boss summons and a second boss; Minimap and full map; Hammer slopes; Pets and mounts). Comfort rules apply; every colour is capped at 246. Old saves need sensible defaults. GEN_VERSION treatment matches earlier batches if worldgen changes. Shots stay under 200 KB. Ship each feature live with the APK through all the gates, including the new stress perf. Report back after features 1–3.

Update this file after every sub-step.

## Status

- Stress perf scenario: live (1c48008) with APK
- Feature 1 Fishing: live (87c00a8) with APK
- Feature 2 Grappling hook and wings: not started
- Feature 3 Boss summons and a second boss: not started
- Features 4–6: deferred until the next resume

## Log

- 09:58 CST: started batch 4. First: add a stress perf scenario (High Cinderblight, Hollow Wake night with roaming spawns, Gloamsee + Veinlight, 4+ townsfolk housed), record a 5-run median baseline, and require both the official walk and this scenario under the 35% budget on every ship.

## Stress perf baseline (10:01–10:06 CST, 5-run median, current HEAD plus the new scenario)

Record: `docs/perf/baseline/stress_median.json` and the committed gate record `docs/perf/stress_perf.json`.

Setup (every run): High Cinderblight (34 blight cells, crater x=318 on seed 4242), Hollow Wake night (clock frozen at 800 s), Gloamsee + Veinlight on, 5 townsfolk housed (Peddler in the starter house plus Salvewright, Versebroker, Wortstill, Latchwright in rooms along the east approach), 10 roaming enemies, 15 s walk toward the crater and back.

- full:   12.69, 13.55, 12.50, 11.70, 11.53  → median 12.50 ms
- mobile: 11.45, 12.10, 11.82, 11.96, 11.92  → median 11.92 ms
- low:    10.83, 10.41, 10.27, 10.28, 10.23  → median 10.28 ms
- median overhead: 16.0%

Well under the 35% budget. Absolute times sit under 16.7 ms on this host, but the required stress gate is the 35% ratio plus a valid setup (4+ housed, Wake, both buffs, blight present). The 16.7 ms cap stays on the official day walk, which is the quieter scene.

`tools/perf_render.sh` now runs walk, then stress, 5-run median each. Smoke tests both `docs/perf/render_perf.json` and `docs/perf/stress_perf.json`.

## Log (continued)

- 10:01 CST: dry-run of the stress director: housed=5, blight=34, enemies=10, wake/veinlight/gloamsee all on, no script errors.
- 10:06 CST: recorded the 5-run stress median (16.0% overhead).
- 10:07–10:08 CST: tests green twice (606 passed, including the new stress record check). Classic checksum a8af3b38d855a819e7ce2ba79a57d97a.
- 10:09 CST: tools/check.sh PASS (HUD cover overview 18519). tools/check_highlights.sh HIGHLIGHTS OK (0 px above 246).
- 10:17 CST: official tools/perf_render.sh PERF OK both scenarios:
  - walk: 4.8% (mobile 8.93 / low 8.52 ms)
  - stress: 13.9% (mobile 11.57 / low 10.16 ms), housed 5, blight 34, wake + both buffs on
- 10:17 CST: committed and pushed 1c48008.
- 10:20 CST: ship29 LIVE OK 1c48008. APK uploaded to v0.2.0-beta-android.
- Next was feature 1 (Fishing).
- 10:22–10:35 CST: Fishing implemented (Rillrod, Glowgrub, biome tables, still wait, still water overlay). Tests 622 green twice. check.sh PASS (HUD cover 18520). Highlights OK. Official perf: walk 23.9%, stress 14.3% (both under 35%). Shots in docs/shots/render/batch4/fishing.png and fishing_catch.png (~134 KB, 0 px above 246). Next: commit, push, ship30, then feature 2.
