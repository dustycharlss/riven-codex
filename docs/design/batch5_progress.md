# Batch 5 progress

Started 2026-12-04 13:56 CST. Three original features (Furniture sets and town buildings; Wiring; Base building), picked via Chaz. Comfort rules apply: camera follow at or under 150 px/s, zoom 1, no shake, no flashing, every colour at or under 246. Keep the official walk and stress perf budget (mobile overhead under 35%; trim if stress goes past about 30%). Old saves need sensible defaults. Shots stay under 200 KB. Ship each feature live with the APK through all the gates, including stress. Report after features 1–2, and again after feature 3.

Update this file after every sub-step. Commit and push each finished sub-step.

## Status

- Feature 1 Furniture sets and town buildings: ready to ship (official gates passed)
- Feature 2 Wiring: not started
- Feature 3 Base building: not started

## Log

- 13:56 CST: started batch 5. First: furniture sets (frost, ember, ruin, forest) with chairs, tables, beds, lamps, doors and banners; townsfolk rooms accept any set; a full matching set gives a small comfort bonus; prefab cottage / stall / tower plans that place a valid NPC house; a lodging view of rooms and who lives where.

- 14:06 CST: feature 1 implemented. Four sets (Rillwood, Emberhearth, Rimecrest, Cutarch), each with chair, table, bed, lamp, door and banner. Rooms accept any set. A full matching set grants a comfort price bonus (95/105, or 85/115 with neighbour ease). Dwelling / Stall / Spire plans place a valid NPC house. Lodging Board lists rooms. Tests 702/702 twice. check.sh PASS (HUD cover 21,884). Highlights OK. Shots docs/shots/render/batch5/furniture.png (182,699) and lodging.png (81,121). Official walk+stress running, then ship38.

- 14:15 CST: ship38 furniture official perf passed. Walk 23.8% (mobile 11.54 / low 9.32 ms; low under 16.7). Stress 16.4% (mobile 13.60 / low 11.68; housed 5, blight 34, enemies 11, Wake + both buffs) — under the ~30% trim line. Tests 702/702 twice. HUD cover 21,884. Highlights OK. Shots docs/shots/render/batch5/furniture.png (182,699) and lodging.png (81,121). Committing and publishing next, then feature 2 (wiring).

## 2:18 PM CST — Feature 1 live

LIVE OK `986d813` at 2:17 PM CST. APK 74,093,520 bytes uploaded 2:18 PM CST to `v0.2.0-beta-android`.
Site https://dustycharlss.github.io/riven-codex/index.html.

Starting Feature 2 (Wiring).
