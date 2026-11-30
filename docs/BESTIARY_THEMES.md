# Bestiary themes — Riven Codex

Calamity-style *themes and archetypes* only. Every name, silhouette and attack here is original. Rating target: T (teen) —
no gore; defeated foes crumble into ash, cinders, glass dust or scrap.

Telegraph language (shared with `docs/design/ENEMY_ROSTER.md`): **diamond crest = parry**, **down-chevron + floor line = jump**,
**side chevron = dodge**, **pulsing white double outline = delayed strike**. Shapes, never colour alone.

| Theme (archetype) | Biome | Original concepts | Silhouette | Tells → answer |
|---|---|---|---|---|
| Elemental-corrupted beasts | Ashwood | **Cinderhide Stalker** *(prototype enemy, live)*, Pitchurn Spitter, Sootveil Cinderling swarm | low quadruped with ember seams; walking urn | rear + diamond → parry the Maul; drop flat + ember line → jump the Tail Sweep; lid tips + side chevron → dodge the glob |
| Eldritch abyss / deep-sea horrors | deep caves, later Abyss | Lantern-Angler, Drowned Choirling, Tidewrit Eel | lure light on a long stalk; hunched gill-silhouettes | lure dims then flares → dodge; jaw-unhinge hold (white pulse) → late parry |
| Giant segmented worm bosses | Cutstone depths | **Gravel Psalter** (boss), Burrow Litany (mini) | chain of carved plates, head with a bell | ground ripple line → jump; head rears with diamond → parry the bite; segments flash in order → dodge the tail lash |
| Fallen deity bosses | Embercantor nave | **The Embercantor** (Boss 01, see `docs/design/BOSS_01.md`), The Hollow Saint | robed giant with a cracked halo | halo fills → parry; kneel + floor glyph → jump; hand sweep with chevron → dodge |
| Profaned fire guardians | Ashwood heart | Ashwarden Sentinel, Pyre Lancer | tall shield-bearer, lance of flame | shield lifts + diamond → parry; lance couches + chevron → dodge |
| Mechanical / plague-tech monstrosities | deepest Cutstone, later Foundry | Choir-Iron Automata, Rustbloom Crawler, Gearwasp swarm | iron husk with stained-glass inlay; spore-tank crawler | piston vents (floor line) → jump; arm cocks with diamond → parry; volley charge → dodge |
| Biome mini-bosses | each biome | Keywarden Prime (Cutstone), Mother Cinderhide (Ashwood), Glasschoir Matriarch | larger, recoloured, one extra attack each | same language; one new delayed variant per mini-boss |

## Slice roster (live in `data/enemies.json`)
- **Cinderhide Stalker** — Maul (parry, 35% delayed), Tail Sweep (jump).
- **Pitchurn Spitter** — Pitch Glob projectile (dodge; *not* parryable), Kiln Stomp (jump).
- **Keywarden Husk** — Lockstep Slam (parry), Pavement Cleave (dodge, 40% delayed), Cobble Rake (jump).
- **Glasschoir Moth** — Glass Dive (dodge), Shard Fan (lands, jump).

**Art:** Squid's strips for all four slice enemies and the Embercantor are wired (`assets/enemies/`, `assets/boss/`), drawn 1:1 on the
16 px grid with the answer glyphs from `assets/enemies/glyphs/`. As house raiders these same ids get a slightly sootier modulate (no new creatures).
