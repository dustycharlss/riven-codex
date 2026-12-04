# The Hollow Wake (batch 2 STEP 5)

Rare night event. Original name, not a Terraria blood moon. Comfort: no flashing sky, no pulsing, every colour channel at or under 246. Announced in steady HUD text (the same plate as the old-world chest note: no fade, no motion, it simply goes after a few seconds).

## Name and announcement

- Event: **The Hollow Wake**
- Begins: `The Hollow Wake has begun.`
- Ends (dawn): `The Hollow Wake fades.`
- No extra bell on top of the ordinary dusk chime.

## When it happens

- Only if the world toggle **Hollow Wake** is On.
- Rolled once at dusk, 1 in 7 nights, seeded from `stream_seed("hollow_wake")` and the world's persisted `day_index` so the same night is stable across a save and reload.
- Starts at dusk (the 60 s dusk lerp already in the clock carries any veil in; nothing snaps or flashes).
- Ends at dawn (`day_began`). It never runs in the daytime.
- A mid-night load of an already-active night keeps it active and does not re-announce.

## Toggle and old saves

- World Creation, World tab: a 40 px On / Off stepper labelled **Hollow Wake**, under Size / Preset / Tier.
- Default **On** for new worlds.
- Old saves with no `hollow_wake` key keep **On** (`WorldSettings.hollow_wake` defaults to true; `from_dict` only overwrites keys that are present).
- Not a content-preset slider (it does not flip the preset to Custom). Not a GEN_VERSION bump.

## Extra spawns and unique drop

- While the Wake is active at dusk / night, roam spawn interval is divided by 1.75 (on top of the usual mild night bump). No new enemy kind, no raid change.
- Non-raider, non-boss foes killed during the event have a 28 % chance to drop **Wakeshard** (`wakeshard`), a unique material that only comes from the Wake. Peddler / pack treat it like other materials. Wortstill does not need to stock it.

## Look

- A modest, steady indigo veil on the surface modulate, lerped with `night_amount` (the same 60 s dusk / dawn fades). No sky flash, no pulse, no extra bloom.
- Veil colour `Color8(48, 52, 78)`, mix amount at most 0.45. Channels clamped to 246 after the mix.
- Wakeshard icon is still, capped at 246.

## Persistence

- `settings.hollow_wake` in the world settings dict.
- `world.day_index` (mirrors `WorldClock.day_index`) so rarity stays stable.
- `world.hollow_wake_active` and `world.hollow_wake_noted` (the begin note already shown for this activation).

## Design calls

- Name: The Hollow Wake (not a moon, not a blood-sky).
- Rarity: 1 in 7 nights, seeded, not a frequency slider.
- Toggle default On for old saves (the event is rare, so leaving it on is the milder surprise).
- Unique drop is Wakeshard; no new recipe in this step.
