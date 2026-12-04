# Beta checklist (Grok Bot, 2026-11-30; updated for 0.2.0-beta)

SLICE_GAPS.md has no beta list of its own, and its §1–§7 gaps are live now (wall breaching, pack-up, clock, trader
HP / bolt / downed, Relentless weather, bench, Peddler shop, Downbeat grant). This list covers what a tester needs from
a playable beta that doesn't need new art or a design call. Status: done / open (owner).

## Saves
- [x] Atomic writes (.tmp, then rename); the .tmp is checked to parse back and to be the full length before it replaces anything.
- [x] The previous good save is kept as `<file>.bak`. A corrupt or truncated save loads from it, and character select says "Recovered N save(s) from backup".
- [x] A save whose main file is gone still lists from its .bak; garbage files in the save folders are skipped.
- [x] Autosave every 120 s of play, only at a calm moment (no raid, sealed nave, live spell ice, or downed player; retried after 5 s).
- [x] Saves when the window closes (desktop), when the app is backgrounded (Android), and when the browser tab is hidden (web).
- [x] Web: the guarded publish smoke hides the tab, reloads the page and checks that the character and world are still there.

## Comfort (unchanged rules)
- [x] Slow camera, no shake or zoom, no flashing. The autosave note is a steady corner "Saved", with no floating text or blink.

## Touch
- [x] The HUD always shows the selected pack item, including back walls picked with BLK.
- [x] World Creation: `◀ value ▶` 40 px step buttons on two tabs (World / Tuning, two columns); nothing scrolls at 640x360 (Chaz).
- [x] Steppers use Squid's step-button art: disabled at a value's min / max, both disabled (label greyed) when locked.

## Android
- [x] Debug APK for sideloading (`tools/build_android.sh`); not for any store.
- [ ] Not yet run on a real phone (no device / emulator on the box).
- [x] Every target on the title, character select and creator tabs is at least 40x40 (name box, Aa, tabs, Lock, footer, Keepsake, < Title).
- [x] Creator: one Custom pronoun button (the data's blank "Custom" duplicate is skipped).

## QA / tooling
- [x] `tools/check.sh` boots both the game and the title screen and fails on any engine error or leak at quit.
- [x] Title-screen shot runs (`--shot=title|select|worlds`) stay silent, so they no longer report "2 resources still in use".
- [x] The title shows the project version (`application/config/version`) for bug reports.
- [x] Version `0.2.0-beta` (Chaz).

## Audio (Beans)
- [x] Beans pack 6 wired in: torch / candle place, back-wall place / remove, room_valid (once), frost_loop (2.5 s cross-fade),
  footstep_ice, ice_slide, thin_ice_crack, and torch_crackle (only with Flame flicker on).
- [x] Beans pack 7: ice_form, ice_melt, ice_break, torch_pack, candle_pack at their real triggers (tests).
- [x] `frost_cave_loop`: Beans' final 60 s seamless take (Loop on); Frost caves cross-fade to it, with hysteresis at the cave mouth.

## Lit pixel art (rendering support for Squid's refine pass)
- [x] Position-hash tile variants; nearest filtering and pixel snap (camera, sprites, parallax).
- [x] CanvasTexture normal maps when `_n.png` exists, flat fallback; soft top-left DirectionalLight2D.
- [x] Per-biome LUT grade shader on the world tile layers, identity by default.
- [x] Bloom = steady emissive halos only, still off by default; Haze toggle (far parallax only).
- [x] Tiers + Low graphics toggle + phone watchdog; `tools/perf_render.sh` official walk + stress scenario (High Cinderblight, Hollow Wake night, Gloamsee + Veinlight, 4+ housed), both under 35 % overhead.
- [x] Squid's refine step 2 (tiles): variant rows, `_n` normal maps, `_e` emissive layer, painted parallax, LUTs
  (+ caves), mining cursor, sun 0.8 + highlight cap 246 (`tools/check_highlights.sh`).
- [x] Auto-tiling with Squid's edge / corner pieces: rounded canopy, cliff side lips, leaves edge_s_b, snow_dirt fill_c.
- [x] Forest / cave 1-wide shapes use Squid's gapfix col_* / row_* / single (+ col_mid_b) pieces.
- [x] Canopies are 3-5 rows, leafy (world v7), painted with Squid's leafy redraw (row 35 variants: fill_d/e, edge_n_b/c, edge_s_c, edge_w_b, edge_e_b, col_mid_b).
- [x] Light halos use the house `_e` masks (flame pixels only), steady.
- [x] Refined sun disc (246) + sun_disc_e in the bloom pass.
- [x] Squid's refine step 4 (UI + cards): skin, creator, HUD parts + steady cue frame, hover pieces, icons 256x192.
- [x] Step 5 (Chaz): leafy crowns (3-5 rows, tiers / notches / holes / twigs, per-tree shape) in world v7; v6 saves load cell for cell (fixture test); 2-tile headroom, house + raider lanes clear.
- [x] Step 5 (Chaz): Squid's HUD layout: inventory plate, shop rows + glyph steppers in a right column; footprint <= the old HUD (tested); 40 px targets; keyboard / pad focus walk.
- [x] Squid's gapfix: sun disc 246 + sun_disc_e bloom pass (Bloom only), forest / cave 1-wide pieces (fallback removed), warmer back walls (torch room B/R 0.875 -> 0.590), house / stone / defences .tres paths.
- [x] Back walls re-ramped warm (Squid gapfix): torch room interior B/R 0.875 -> 0.590.
- [x] Near parallax stays 0.3 (Chaz: 0.08 / 0.2 / 0.3).
- [x] Squid's refine step 3 (characters): `_n` on every strip, `_e` emissive pass (creatures, boss, NPC, hero accent),
  refined hero palettes, Glasschoir hurtbox re-checked (20x14 unchanged, 91 % covered, core inside), Keywarden <= 63 px.
- [ ] Character emissive halos are the mask only (no extra bloom glow per character yet).
- [ ] Perf on a real phone (box numbers are llvmpipe).

## Chaz's calls (2026-11-30, kept and locked by tests)
- Cave background: the darkened cobble in natural caves; Squid's stone_32 bricks only for the player's stone back wall.
- Frozen pools: at most 2 rows deep.
- Light pools: the softer setting (cap 2.0, x0.9 of Squid's mock).

## Step 6 (2026-11-30)
- [x] HUD plate 82 % uniform, contrast worst 6.7:1; coverage 19,670 px (8.54 %) after the 20 s hint fade, gated in check.sh
- [x] Touch cluster tucked bottom-right (Chaz review): clear of the hand row / card hit areas / deck plate, both hands + d-pad
- [x] Squid's twig pieces (288-295) round the crowns, peer patch applied
- [x] Touch controls with Squid's art (DODGE / PARRY / HVY art landed 10:13), left-handed, d-pad, size / opacity
- [x] 11 new cards (ranges, areas, buffs, debuffs), status icons, area preview, starter decks + loot rebalanced
- [x] Enemy range bands + state machine (melee plant, Pitchurn keeps / retreats, Cinderhide rushes, rest after attacks)

## Step 7: gear (2026-11-30)
- [x] 3 wearable + 2 trinket slots (3rd after the first boss), equip from the Inventory (V / PACK), steady stat lines
- [x] 16 original items: 6 mobility, 6 utility, 4 light combat trinkets; no doubles; raiders unaffected
- [x] Crafting by hand / bench / Tinker's Anvil; rime shard + ember resin; 2 seeded trader recipes each dawn
- [x] Squid's wearables final (5 pieces x 8 clips x 3 body types, 15 icons, 2x1 anvil, dust puff, vine, slot frames);
      Kindling Band / Bramble Brooch / Steadyhand Locket icons landed 11:06 (sheet 256x96); no gear placeholders left
- [x] Old saves migrate with empty slots; tests for equip, gating, double jump, glide, grapple, ice grip, saves, touch UI

## Pack rework (user 2026-11-30 11:14)
- [x] Terraria-style 8-slot hotbar (tap / wheel / [ ] / Q), steady brass selection; clear of the hand and both clusters
- [x] Grid pack (4 rows) with armor + trinket columns, Sort, Split, trash, held stack, nearby-station crafting list
- [x] Tap pick / place / swap, long-press / Split half, double-tap quick-equip; desktop click / Shift+click / right-click
- [x] Stacks 999 (gear 1); full grid leaves drops; old saves fill the grid in order; layout saves as is
- [x] Fall damage toggle (Comfort, on by default); Keeper's Satchel 15 % seeded bonus drop; 1x1 Tinker's Anvil

## Gulth (user / Chaz 2026-11-30 11:41)
- [x] Gulth replaces ash_coin on screen (id kept: saves 1:1); HUD counter by the hotbar; stacks in the grid
- [x] Enemy drops by toughness as steady coins; Peddler buys at base, sells ~3x; recipes rebalanced (3.0 raids)
- [x] Seeded worldgen chests (ruins, caves, deep caves; Frost / Ashwood / Cutstone), open once per world, v8 worlds only
- [x] Squid's Gulth batch wired (assets/gulth): coin icon, 16 / 12 px HUD coins, still world coin (face frame only), Cutstone / Ashwood / Frost chests closed / open, Sell tab icon
- [x] Text counts toward the 246 cap: HUD text, card tags, panels, floats and every theme colour capped (hue kept, >= 4.5:1); check_highlights now also renders 8 HUD-on shots (0 px over)
- [x] Hotbar keys (Chaz 12:48): wheel and [ ] cycle; no Ctrl / Shift / Alt + digit (Shift = parry only); cards keep 1-6; pad d-pad left / right stay movement (conflict reported, no hotbar binding); LB / RB are spell_2 / parry, so the pad hotbar stays on Back (Chaz 12:59)
- [x] Parry held blocks every card cast (keys 1-6, touch CAST, pad LB): `Player.try_cast` gate
- [x] v7-and-older worlds: a one-time steady "Chests appear in new worlds." note, remembered per world
- [x] The user's own pickaxe Use / Mine touch button (12:27): byte-identical in single/ + atlas, same size / place, <= 246; Squid's kept in squid_fallback/

## Mining tiers (batch 2 STEP 1, 2026-12-04)
- [x] Four original picks (Splinter 35, Ashiron 55, Emberlock 80, Cantor 110) with recipes at hand / bench / Tinker's Anvil
- [x] Stone / cutstone / ember ore need min_pick 35 / 55 / 80; bare hands still mine dirt and wood; bedrock stays unbreakable
- [x] The best pick in the pack is used automatically; a too-strong tile shows a steady "Needs a stronger pick." note
- [x] Cantor Pick is the Embercantor-tier tool (boss beaten, Tinker's Anvil); first Emberlock uses Peddler / chest / drop ore
- [x] 32 px icons capped at 246; no new world tiles; old saves unchanged

## Crafting stations (batch 2 STEP 2, 2026-12-04)
- [x] Recipes require the matching station in reach: hand, Workbench, Emberkiln, or Tinker's Anvil
- [x] Emberkiln (1x1 house kit) smelts Ember bars (3 ember ore) and crafts the Emberlock Pick
- [x] PACK recipe browser (Recipes toggle, then tap a stack): what makes it and what it makes; 40 px; works on touch
- [x] Art capped at 246; old saves unchanged (new furniture is crafted)

## Town NPC roster (batch 2 STEP 3, 2026-12-04)
- [x] Four original townsfolk: Ashpack Peddler (existing camp trader), Salvewright, Versebroker, Wortstill
- [x] Move-in at dawn into a queued room: Salvewright after half HP, Versebroker after nearing the nave, Wortstill after holding ember ore
- [x] Neighbour happiness is a small price bonus only (90 % buy / 110 % sell); a lone Peddler keeps base / 3x prices
- [x] Salvewright mends wounds for Gulth; Versebroker sells pages; Wortstill trades reagents
- [x] Art is an original palette on the Peddler rig, colours capped at 246; plaques name who lives there

## Buff potions (batch 2 STEP 4, 2026-12-04)
- [x] Wortalembic (1x1 house kit, workbench recipe) is the alchemy station; Use / E opens it
- [x] Stillflasks (2 from 1 cutstone) and five original draughts mix at the alembic: Reedpace, Shellbrew, Mendwort Tea, Veinlight Tincture, Hymnbrew
- [x] Herbs are gatherable worldgen props (Ashsprig, Rimefrond, Cinderspore), not new solid tiles; gathered cells persist; GEN_VERSION stays 8
- [x] Drinking uses the usual Use / place; timers are the existing steady HUD bars; shell is a new 0.8x hits-taken buff, not Ward
- [x] Veinlight marks ember ore and unopened chests in 24 tiles with a steady #c8b46a outline, no flash or pulse
- [x] Art and highlight colours capped at 246; old saves unchanged (new furniture and herbs)

## The Hollow Wake (batch 2 STEP 5, 2026-12-04)
- [x] Rare original night event, The Hollow Wake, rolled 1 in 7 dusks when the world toggle is On
- [x] Announced in steady HUD text: "The Hollow Wake has begun." / "The Hollow Wake fades." (no fade, no flash, no pulse)
- [x] Extra roam spawns and a unique Wakeshard drop (ordinary foes only) while it is active
- [x] World Creation World-tab On/Off stepper, 40 px; default On for new worlds and for old saves with no key
- [x] A modest steady indigo veil lerps with dusk / dawn; colours capped at 246; GEN_VERSION stays 8

## Batch 3 (Latchwright, draughts, Cinderblight, first-cave vein, danger preview, 2026-12-04)
- [x] Latchwright: bound in a cave, freed on interact, moves into a valid room at dawn; tinker shop and likes the Peddler
- [x] Mossstep Draught: no fall damage while active; Gloamsee Tincture: gentle, steady lift of dark areas, fades over a few seconds, never flashes or pulses, colours capped at 246
- [x] Cinderblight: density Off/Low/Normal/High on World Creation, default Off (old saves too), crater + slow spread, 12-tile buffer, never eats ore
- [x] Guaranteed 4-tile ember vein in the first cave within 80 tiles of spawn, Scarce/Harsh only (`ore_abundance <= 0.6`)
- [x] One-line, steady danger preview on World Create (difficulty × tier, raids, roaming, Cinderblight)
- [x] GEN_VERSION 9 for the vein and blight crater; Classic Off-blight tiles match v8; old worlds get a one-time note (after the chest note if both are due)
