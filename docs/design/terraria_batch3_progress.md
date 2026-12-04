# Terraria batch 3 progress

Started 2026-12-04 09:04 CST. Five approved extras. Ship live with the APK (tests twice, check.sh, 246, perf <35%, push, publish LIVE OK, APK, gh release upload --clobber to v0.2.0-beta-android). Version stays 0.2.0-beta. Comfort: no flash/pulse, colours capped at 246, touch targets ≥40 px, camera never zooms. Original names only. Never modify /workspace/assets-incoming. Work stays on this box.

Combined ships are allowed. Update this file after every sub-step.

## Status

- 1) Rescued tinkerer NPC (Latchwright): SHIPPED
- 2) Two new Wortalembic draughts (Mossstep, Gloamsee): SHIPPED
- 3) Cinderblight biome: SHIPPED
- 4) Guaranteed small ore vein near spawn: SHIPPED
- 5) One-line danger preview on World Create: SHIPPED

## Design calls

- Tinkerer: **Latchwright**. Found bound in a cave (per world, own gen stream, no tile writes). Interact to free them; they then move into a queued room at dawn like the other townsfolk. Shop sells tinker goods (ember bars, Tinker's Anvil, a couple of gear recipes). Likes the Peddler. Art is a brass/soot recolour of the Peddler rig, cap 246.
- Draughts: **Mossstep Draught** (no fall damage while active, 45 s). **Gloamsee Tincture** (gentle lift of dark areas, 60 s, fades in and out over 2.5 s, never flashes or pulses, channels capped at 246).
- Cinderblight: density 0–3, default **Off** (0), not on any named preset, in GEN_KEYS. Old saves with no key stay Off. Places a crater and a blighted seed when > 0; slow spread at runtime, blocked by cutstone / bedrock / a 12-tile buffer around spawn, house, traders, and the nave; never eats ore.
- Guaranteed vein: 4 ember-ore tiles in the first cave within 80 tiles of spawn, only when `ore_abundance <= 0.6` (Scarce / Harsh). Gated on the new gen version so old worlds keep their terrain.
- GEN_VERSION 8 → 9 for the vein and the blight crater. Old worlds get a one-time steady note, same treatment as the chest note.
- Danger preview: one plain, steady line on World Create, updated with the steppers: difficulty × world tier, raids, thick/off spawns, Cinderblight if on.

## Log

- 09:04 CST: started batch 3. Design calls above.
- 09:20 CST: Latchwright art and bound sprite, Mossstep and Gloamsee icons, FeltDanger and Cinderblight scripts, WorldSettings slider, WorldGen GEN_VERSION 9 plus vein / blight / Latchwright passes.
- 10:15 CST: Wired World, Saves, TownNpcs, TraderNPC, shop prices, draughts, StatusSet, Player (fall-safe + gloam fade), main (interact, light lift, blight tick, gen9 note), and World Create (Cinderblight stepper beside Hollow Wake, felt-danger line). Tests and shots written, not yet run.
- 12:06 CST: Tests green twice (605 passed). check.sh PASS, HUD cover 18,519 <= 22,141. Highlights 0 px above 246 (8 HUD-on shots). Perf OK, mobile overhead 33.9 % (limit 35 %). Shots in docs/shots/render/batch3/. Shipping as ship27.
- 12:28 CST: ship27 LIVE OK 6047b8b at https://dustycharlss.github.io/riven-codex/index.html. APK built, signed, and uploaded to v0.2.0-beta-android. All five extras are live.
