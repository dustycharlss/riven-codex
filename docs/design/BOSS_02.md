# Boss 02 — The Rimelock

Id: `rimelock`. Arena: the Frost Cistern (`cistern`). Batch 4, feature 3. Original name and design; not a choir copy of the Embercantor, and not a Terraria boss.

The Rimelock is a lock-shaped warden of packed rime and cut-ice plates, seated on a still plinth in a reserved frost cistern. It keeps the cistern gates closed during the fight. The camera stays calm: no zoom, no punch-in, no freeze, no default shake. Every colour, including the HP bar and banner, stays at or under 246. Nothing flashes or pulses.

Sources: `scripts/systems/world_gen.gd` (`GEN_VERSION` 10, `_place_cistern`), `scripts/systems/cistern_arena.gd`, `scripts/entities/rimelock.gd`, `data/enemies.json` (`rimelock`), `data/slice.json` (Navechime, Cistern Chime), this file.

## 1. Role

A second world boss, placed in a reserved cistern that prefers a frost reach (and is still placed when frost density is Off). Beating it is recorded on the character (`bosses_beaten` includes `rimelock`) and on the world's cistern structure (`defeated`). Old worlds made at GEN_VERSION < 10 keep their terrain and show a one-time note: they do not gain a cistern until a new world is made.

## 2. Stats (Settled / Standard)

| | Value |
|--|--------|
| HP | 500 |
| Poise | 70 |
| Speeds | 16 (phase 1, seated) / 24 (phase 2) / 20 (phase 3) |
| Facing | Toward the player, snapped, min 0.4 s between flips |
| Size | 48 × 80 px (same footprint so the cistern frames both at zoom 1) |
| Colour | body `#3a4650`, glow `#9eb8c8` (both under 246) |
| Phase gates | 60% / 30% HP, 1.5 s transition (super armour, 0 damage, no flash) |

World tier multiplies HP / damage with the live knobs, same as the Embercantor. Character difficulty multiplies incoming damage only.

## 3. The Frost Cistern

Mandatory reserved hall, never scaled by structure density. Own `"cistern"` stream. Placed after the ice post-pass and before chests, so gen 9 worlds stay tile-identical.

- Prefers a frost-reach band wide enough for the hall, away from the spawn valley, the house lot, the nave, and trader camps.
- If no frost reach fits, it is still placed west of spawn (or the first open band that fits), with an ice floor so the room reads as a cistern.
- Flat ICE floor (two solid rows), ICE ceiling, clear interior tall enough for the 80 px boss and the 52 px hero (same clear height family as the nave).
- End walls with gate openings. The gates close when the fight arms, and open again on a win or when the player dies inside.
- No shutter columns (that is the Embercantor's nave). One low ice shelf on each side is enough cover, still, no bounce.

`ArenaSpec` numbers can be reused for inner width, clear height, and gate height; the floor material is ice, not cutstone.

House raids do not apply while the cistern is sealed, same as the nave.

## 4. The fight

Armed only after the cistern seals. Until then the Rimelock is parked on its plinth (no physics while chunks may be unloaded).

**Phase 1 (seated, no chase).** *Rime Lance:* a pale chevron holds on a floor tile near the player for 0.6 s, then a 2-tile-tall still ice spike is up for 0.4 s (no pulse, no flash). *Lock Sweep:* a horizontal reach across the plinth, windup 0.55 s, active 0.15 s, recovery 0.6 s.

**Phase 2 (walks a short centre band).** *Twin Lances:* two still spikes, one near the player and one mirrored. *Cistern Tide:* a low ice line that travels both ways along the floor (low profile, both directions, no splash).

**Phase 3.** Once, an *Open Lock* window of 3 s (the lock face is still and pale; damage taken is increased, no flash). Then *Rime Veil:* a standing cone of cold in front of the boss (no ignite, no flicker).

Idle gaps 1.0–1.4 s. All tells are held shapes (chevron, line, cone), never a strobe. Downed state holds the last death frame (cold plates, still lock face).

## 5. Summons

Crafted at the bench, in the same family as the Raidbell (a crafted start item, not a worn warning trinket). Each is a consumable chime: a successful use spends one. They do not start a fight from across the world.

- **Navechime** (`navechime`). Bench. Craft: 2 cutstone, 2 ember_ore, 4 ash_coin. Use inside the nave to arm and seal the Embercantor, including a rematch after a win. Refused if a fight is already sealed, if the player is not in the nave, or if the nave is missing (old worlds still have a nave).
- **Cistern Chime** (`cistern_chime`). Bench. Craft: 2 ice, 2 rime_shard, 4 ash_coin. Use inside the cistern to arm and seal the Rimelock, including a rematch after a win. Refused if already sealed, if the player is not in the cistern, or if this world has no cistern (pre-gen-10 worlds).

## 6. Drops

On death, in front of the plinth (world-tier bump on coins, same rule as the Embercantor):

| Item | Count |
|--|--|
| ash_coin | 50–70 |
| rime_shard | 2–4 |
| stillplate | 3–6 (unique cistern plate, a material) |

`bosses_beaten` gains `rimelock`. The cistern is marked defeated on the world. No camera cue, no victory flash.

## 7. Comfort and colour

- Camera zoom stays `(1, 1)`. Follow never outruns a run (`CameraRig.MAX_FOLLOW_SPEED`). Default shake stays 0; the fight never calls `add_shake`.
- Touch targets stay ≥ 40 px. No colour channel above 246, including the HP bar, banner, lances, and icons.
- Old saves: missing `gen10_note_shown` defaults false; missing `rimelock` in `bosses_beaten` means unbeaten; a world with `gen_version` < 10 has no cistern and cannot use a Cistern Chime.

## 8. GEN_VERSION

`GEN_VERSION` becomes 10: mandatory frost cistern for the Rimelock (own stream; older worlds keep their terrain). Classic Off-blight gold for gen 9 stays `a8af3b38d855a819e7ce2ba79a57d97a`. New worlds take a new checksum. One-time note on an old world: "New worlds may have a frost cistern for the Rimelock."
