# Summoner

Original staves and a hard-capped minion roost. Minions are combat allies, not companions (companions stay cosmetic pets and mounts). Official strips and staff icons were copied from `/workspace/assets-incoming/riven-refine/`; that folder is never edited. A kind with no strip still falls back to a code-drawn 16×16 placeholder.

Comfort: no camera shake or zoom, no flash or pulse, colours at or under 246. Orbit is 90 px/s; a dash is at most 160 px/s on the Palegleam wisp. Camera follow stays at or under 150 px/s.

## Staves

Staves stack to 1. Use (R / USE) raises one minion of that staff's kind, then a 1.2 s settle. A raise is refused when the roost is full.

| Staff | Station | Craft | Minion |
| --- | --- | --- | --- |
| Ashiron Crozier | bench | 8 cutstone, 6 wood | Ashward |
| Emberlock Crook | Emberkiln | 8 ember ore, 4 cutstone | Cindrel |
| Cantor Hymnstaff | Tinker's Anvil | 8 ember ore, 6 cutstone, 2 ember resin | Psalmspark |
| Palegleam Scepter | Tinker's Anvil | 4 palegleam, 4 cutstone, 2 rime shard | Gleamwisp |
| Wickcall Lantern | found | The Veilwick always drops one | Reedwight |

## Roost

Base slots: 1. Palewick Charm, Hollowwake Token, and the Cantor set (Choirward) each add 1. The hard cap is 4, even if more gear asks for it. Live minions are not saved; a reload starts with an empty roost.

## AI

A minion orbits the raiser, then dashes to the nearest foe in 110 px. It never acquires a trader, a townsfolk (`is_town`), or anything outside the `enemies` group. A foe's swing can clip a minion. The hurtbox is 16×16.

The dash holds 0.18 s so the windup tell can read, then the lunge starts. On raise, `vanish` plays backwards as a smooth appear (skipped when motion is reduced). On dismiss it plays forwards and ends on the empty frame.

Roost sparks use the darkened (lit) colours of the strips, capped at 246. Staff icons in the hotbar are capped at or under the matching pick so they do not read brighter than the tools.

## Caps

At most 4 minions and 12 roost sparks (short alpha fades, no flash). The official stress scene fills the roost.
