# Character Creator — Riven Codex

Design spec for the character creator. Fern implements this in Godot 4.7 (GDScript, GL Compatibility). Squid delivers the paper-doll art listed in §9. This document does not change existing code; conflicts with the current prototype are called out in §11.

Related data proposal: `docs/design/creator_options.proposed.json`. Fern's `data/character_options.json` already says this file supersedes it once it lands. Promote the proposed file to `res://data/creator_options.json` (or replace `character_options.json` in place) after acceptance.

This spec extends the code that is already in the repo. Do not add a second save layer or a second paper-doll type. Hook the new creator UI into:

- `CharacterData` (`scripts/character/character_data.gd`) and `Saves` (`scripts/save/saves.gd`)
- `PaperDoll` + `HeroLayers` + `shaders/palette_swap.gdshader`
- `Session` autoload (already holds the picked character and world)
- `GameData.origins` / `GameData.difficulties` from `data/origins.json`
- `WorldSettings` for the frozen world tier

User decisions this spec honours:

- Free deckbuilding: deck size 1–100, starting hand of 5.
- Characters and worlds are saved separately (Terraria-style). Characters travel between worlds.
- House raids happen.
- World tier is fixed when a world is created and is not chosen here.
- Motion-sickness-safe previews: no fast spins, no camera shake, no zoom punches, bloom off or very low.

---

## 1. Role in the boot flow

The prototype currently boots straight into `res://scenes/main.tscn` and generates a world. The creator lives in a new menu chain that must not break the existing smoke test (which instantiates `main.tscn` directly).

```
Title
  → Character Select
       → New Character  →  Character Creator  →  write user:// save  →  Character Select
       → Load / Delete / Rename
  → World Select  (pick or create a world, including its fixed tier)
  → Play  (main.tscn, with Session.character applied to Player)
```

`main.gd` already boots from `Session.character` and `Session.world_settings`, falling back to `CharacterData.from_origin("emberborn", "Wanderer")` and a generated world. The creator should write a `CharacterData`, call `Saves.save_character()`, and set `Session.character`. `--skip-menu` and the smoke test can keep today's direct boot.

The creator itself is one Control scene with four category tabs, not a stack of isolated screens. A live preview is always visible. Footer actions (Randomize, Undo, Confirm, Back) are always visible.

---

## 2. Screen layout (640×360, integer scale)

Base resolution matches `project.godot`: 640×360, `stretch/mode=viewport`, `stretch/scale_mode=integer`, nearest-neighbour (`textures/canvas_textures/default_texture_filter=0`). Layout in these pixels so PC and Android share one UI.

```
+------------------------------------------------------------------+
|  [Appearance] [Identity] [Origin] [Difficulty]     Name: ________ |
+---------------------------+--------------------------------------+
|                           |  category options (scroll)           |
|     PREVIEW  (SubViewport |                                      |
|      pixel-perfect,       |  swatches / cards                    |
|      no camera motion)    |                                      |
|                           |                                      |
|     calm plinth, soft     |                                      |
|     static light          |                                      |
+---------------------------+--------------------------------------+
|  [Randomize]  [Undo]              [Back]            [Confirm]    |
+------------------------------------------------------------------+
```

- **Preview pane** — left ~38% (about 244×280 inside the chrome). Contains a `SubViewport` of **128×160**, displayed at **2×** (256×320 clipped to the pane). `canvas_item_default_texture_filter` nearest. No `Camera2D` motion, no shake, no zoom. A single static `PointLight2D` (warm, energy ~1.0) and a dark stone plinth. Backdrop is a still, moody gradient in the Calamity register (deep violet-black, a slow 30s cloud drift at most). Bloom is off in the preview viewport.
- **Category tabs** — top of the right pane, 44×28 minimum hit targets, 8 px gaps. The active tab is outlined, not colour-only.
- **Options** — `ScrollContainer` with a wider grabber. Option tiles are at least **40×40** game pixels (roughly 48–60 dp on a typical phone at 2× integer scale).
- **Name field** — always visible in the top chrome so the player can type at any time. On Android this uses the system IME via `LineEdit`.
- **Footer** — Randomize and Undo sit on the left; Back and Confirm on the right, with at least 48 px of empty space between the two groups so a Confirm tap cannot hit Randomize.

Portrait Android: the same Control reflows — preview docks to the top (full width, 128×160 at 2×), tabs and options fill the lower half, footer stays at the bottom. Detect with `size.x < size.y`.

### 2.1 Preview motion

The doll starts in **idle** (6-frame breathe, ~800 ms per cycle, looping).

Every **4.0 s** of idle, it plays **turn** once: a 6-frame, **1.8 s** yaw from facing-right to facing-left (or the reverse), then resumes idle facing the new side. The turn is a authored clip, not a scale-X snap and not a continuous spin. No after-images, no hit-stop, no screen flash.

Optional pose chips under the preview (Idle, Turn, Run, Cast) play that clip once (Run loops slowly at 0.7× speed while held). They never auto-cycle.

Randomize crossfades nothing; the doll simply swaps layers on the current frame. No bounce or shake.

### 2.2 Randomize, Undo, Confirm

- **Randomize** pushes the current full creator state onto the undo stack, then rolls every unlocked slot: body, head, face, eyes, hair style, all palettes, facial hair, top, bottom, boots, cape, accent, and origin (which also applies that origin's starting outfit and deck preview). Name, pronouns, voice, and difficulty are left alone unless the player holds Randomize for 0.8 s (a "full random" that also rolls voice and difficulty, still never the name).
- Each category and each appearance slot has a **lock** toggle (padlock icon, 24×24 inside a 40×40 button). Locked slots are skipped.
- **Undo** pops the stack (max 30 snapshots). There is no Redo in v1. Empty stack disables the button.
- **Back** asks "Discard this character?" if any field changed, then returns to Character Select without writing a file.
- **Confirm** validates (§4), writes the character JSON (§6), and returns to Character Select with the new entry selected.

---

## 3. Appearance — layered paper doll

The hero is a modular paper doll, not a single sheet. Visual height is about **52 px** on a **64×64** frame, sitting on the current 16 px tile grid (`World.TILE = 16`). That is 3.25 tiles, in the 48–64 px hero range from the art direction.

### 3.1 Slots

| z (back → front) | Slot id        | What it is                         | Variants (v1) | Colour via palette          |
|-----------------|----------------|------------------------------------|---------------|-----------------------------|
| 0               | `cape_back`    | Cape / cloak behind the body       | 4 incl. none  | cape                        |
| 1               | `body`         | Torso, arms, legs (skin)           | 3 body types  | skin                        |
| 2               | `boots`        | Footwear                           | 4             | boots                       |
| 3               | `bottom`       | Skirt, trousers, wrap              | 5             | cloth_bottom                |
| 4               | `top`          | Shirt, coat, harness               | 6             | cloth_top                   |
| 5               | `head`         | Skull / cranium silhouette         | 4             | skin (same map as body)     |
| 6               | `face`         | Jaw, cheeks, nose, mouth           | 4             | skin (same map as body)     |
| 7               | `eyes`         | Eye shapes; blink on idle          | 4             | iris                        |
| 8               | `facial_hair`  | Beard, moustache, none             | 5 incl. none  | hair (same map as hair)     |
| 9               | `hair`         | Hair styles, including close-crop  | 8             | hair                        |
| 10              | `cape_front`   | Clasps, collar, front drape        | same as back  | cape                        |
| 11              | `accent`       | Rune / glow mark                   | 4 incl. none  | accent (plus optional Light2D) |

`cape_back` and `cape_front` share one variant id. Variant `none` means the node is hidden (no empty sheet required).

Body types (`compact`, `standard`, `tall`) share the same 64×64 canvas and the same foot baseline. They change silhouette only. Collision stays `Player.SIZE = Vector2(10, 26)` for all three so movement feel does not fork.

Skin on `body`, `head`, and `face` always uses the **same** skin palette id. Hair and facial hair share the hair palette id.

### 3.2 Palette-swap shader (no per-colour sprite sheets)

Use the shader that is already in the repo: `res://shaders/palette_swap.gdshader`. `PaperDoll` already assigns a unique `ShaderMaterial` per layer and sets `c0`…`c3`. Do not add a second shader for v1.

Layer art is **grayscale index** PNGs, not authored colour. The red channel is the ramp index:

| R (0–255) | Uniform | Meaning        |
|-----------|---------|----------------|
| 0         | `c0`    | outline / dark |
| 85        | `c1`    | shade          |
| 170       | `c2`    | base           |
| 255       | `c3`    | highlight      |

Alpha is coverage. `HeroLayers.ramp(base_hex)` currently derives the four stops from a single colour (`darkened(0.72)`, `darkened(0.3)`, base, `lightened(0.28)`). That is fine as a fallback. Skin, hair, and accent palettes in `creator_options.proposed.json` also ship an authored `stops4` array so undertones stay readable. Prefer `stops4` when present.

No per-colour sprite sheets, no `modulate` that collapses contrast. The shader is a Compatibility `canvas_item` program and must stay that way.

A later upgrade (not required for Squid's first drop) can extend the shader to 8 stops or a 16×1 palette texture. Authoring 4-stop index art now will still work if that happens.

Accent layers may also enable a small `PointLight2D` child tinted with the accent colour, energy ≤ 0.6 in the creator (higher in dark caves, never a pulsing strobe).

Palette files and `stops4` format are in §9.4.

---

## 4. Identity

### 4.1 Name

- Length 1–20 characters after trim.
- Allowed: Unicode letters and marks, numbers, inner spaces, hyphen `-`, apostrophe `'`.
- No leading or trailing spaces or punctuation; no consecutive spaces.
- Unique among saved characters, compared case-insensitively after trim.
- The display name is not the filename. The file key is a UUID (§6).
- Invalid names disable Confirm and show a one-line reason under the field ("Name too short", "Name already used", "Can't use that character").

### 4.2 Pronouns

Presets, plus a custom row:

| id       | subject | object | possessive | possessive_pronoun | reflexive  |
|----------|---------|--------|------------|--------------------|------------|
| `he`     | he      | him    | his        | his                | himself    |
| `she`    | she     | her    | her        | hers               | herself    |
| `they`   | they    | them   | their      | theirs             | themself   |
| `any`    | they    | them   | their      | theirs             | themself   |
| `custom` | (typed) | (typed)| (typed)    | (typed)            | (typed)    |

`any` is offered for players who do not want a locked set; copy uses `they/them`. Custom fields are required if `custom` is selected. These strings are for future dialogue and UI; the prototype has no voiced lines yet.

### 4.3 Voice set (placeholders)

Four placeholder ids for Beans to replace later. The creator lists them by name and plays nothing in v1 (or a single soft confirmation tick, not a voice line).

| id      | Label        | Note                          |
|---------|--------------|-------------------------------|
| `reed`  | Reed         | Mid, clear                    |
| `ember` | Ember        | Lower, warm                   |
| `stone` | Stone        | Low, dry                      |
| `glass` | Glass        | Higher, bright                |

Store the id only. No audio paths until Beans delivers them.

---

## 5. Starting choices — four origins

Keep the origin **ids already loaded** by `GameData` and `CharacterData.from_origin()`: `emberborn`, `riftrunner`, `pale_warden`, `oathbound`. Decks, owned extras (`collection`), and starting items below match `data/origins.json`. This spec adds a cosmetic outfit (using the modular slots in §3), a short lean, and default palettes. Origins are not classes. After creation the player may freely add and remove cards (deck size 1–100, no copy limit; `Deck.validate()` already enforces this).

`data/cards.json` now has ten cards, including `glass_bind` (Bind), `guard_breaker` (Oath) and `vein_draw` (Siphon), so Pale Warden and Oathbound can actually lean on-tag. Starting decks are copied into `CharacterData.deck` and `collection` by `CharacterData.set_origin()`.

Shared rules: `charge_max` 5, `charge_start` 3, hand size 5. `CharacterData.max_hp()` already reads `origins[id].stats.max_hp`.

### 5.1 Emberborn  (`emberborn`) — Ignite lean

- Weapon flavour: gauntlets (cosmetic until a weapon layer exists).
- Deck: `cinder_snap` ×3, `flare_thrust` ×2, `red_hour`, `gale_lift`, `slip_cut`, `rime_wall`, `vein_draw`
- Collection extras: `red_hour`, `glass_bind`
- Items: `wood: 10`
- Stats: `max_hp` 95, `spell_damage` +0.08 (new; not yet applied in combat code).
- Outfit: `top: scorched_wrap`, `bottom: ash_ties`, `boots: ember_soles`, `cape: cinder_mantle`, `accent: chest_rune`. Accent palette `ember`.
- Blurb (from data): "Raised in the Ashwood burn. Ignite pressure and big cash-outs."

### 5.2 Riftrunner  (`riftrunner`) — Step lean

- Weapon flavour: blade.
- Deck: `slip_cut` ×2, `rift_step` ×2, `gale_lift` ×3, `cinder_snap`, `flare_thrust`, `rime_wall`
- Collection extras: `slip_cut`, `red_hour`
- Items: `dirt: 10`
- Stats: `max_hp` 90, `run_speed` +0.06, `dodge_recover_delta` −0.03 s (new modifiers).
- Outfit: `top: wind_harness`, `bottom: stride_wraps`, `boots: light_treads`, `cape: gale_cape`, `accent: eye_glow`. Accent palette `volt`.
- Blurb: "A courier between broken worlds. Blinks, air stalls, juggles."

### 5.3 Pale Warden  (`pale_warden`) — Bind lean

- Weapon flavour: staff.
- Deck: `glass_bind` ×3, `rime_wall` ×3, `gale_lift`, `cinder_snap`, `slip_cut`, `guard_breaker`
- Collection extras: `rime_wall`, `vein_draw`
- Items: `stone: 10`
- Stats: `max_hp` 105, `ice_wall_melt` +0.25 (new).
- Outfit: `top: rime_coat`, `bottom: pale_trousers`, `boots: frost_treads`, `cape: glass_cape`, `accent: arm_rune`. Accent palette `ice`.
- Blurb: "Gatekeeper of the cold terraces. Roots, walls, space control."

### 5.4 Oathbound  (`oathbound`) — Oath / Siphon lean

- Weapon flavour: hammer.
- Deck: `guard_breaker` ×3, `vein_draw` ×3, `flare_thrust`, `cinder_snap`, `rime_wall`, `gale_lift`
- Collection extras: `guard_breaker`, `rift_step`
- Items: `cutstone: 10`
- Stats: `max_hp` 115 (already the sturdiest origin). No extra damage lean.
- Outfit: `top: layered_vest`, `bottom: trail_wrap`, `boots: buckle_boots`, `cape: page_cloak`, `accent: chest_rune`. Accent palette `gold`. Cloth `page` / `trail`.
- Blurb: "Sworn to a fallen order. Armored heavies and siphoning hits."

Leans stay small except for the HP spread that is already in `origins.json` (90–115). Origin outfit is applied when the origin is selected, but every slot stays editable unless the player locks it. Confirm stores the origin id and the final appearance independently.

The Origin tab shows the 10-card list (names + costs + tags from `GameData.cards`), the collection extras, and the stat lines. Selecting an origin should call `CharacterData.set_origin()`.

---

## 6. Difficulty per character, vs world tier

Two independent sliders. They must not be collapsed into one.

### 6.1 World tier  (not chosen here)

Picked once on **world creation**, then frozen. Any character who enters that world faces that world's numbers. A strong character in a low-tier world still fights low-tier enemies and receives that world's loot.

World tier scales **world-side** values only: enemy HP, damage, poise, spawn density, boss phases, loot quality. `WorldSettings` already implements this (`tier_hp_mult`, `tier_damage_mult`, `tier_parry_window_mult`, `raid_frequency`).

**Naming conflict:** `WorldSettings.TIER_NAMES` is currently `["Standard", "Hard", "Relentless"]` — the same words the user chose for **character** difficulty. Those labels must be split. Keep Standard / Hard / Relentless on the character. Rename the world tiers (suggested: `Settled`, `Wild`, `Riven`) in `WorldSettings` so a Standard character in a Wild world is not a contradiction. The enum can stay 0/1/2; only the displayed names and docs need to change.

`Settings` already states that assists never change world tier or loot. Character difficulty must follow the same loot rule. `WorldSettings.tier_parry_window_mult()` tightens the parry window on higher world tiers; that is a world-side rule and should stay on the world, not be copied onto the character.

### 6.2 Character difficulty  (chosen here, travels with the character)

Stored on the character file. It scales **player-side** pressure in every world that character enters. Default: **Standard**. This is not an accessibility assist; wide parry / wide cue / auto-cue stay in `Settings` and remain available on every difficulty.

`data/origins.json` currently lists character difficulties as `standard`, `keepsake`, and `hardcore`. That does not match the user decision. Replace them with `standard`, `hard`, and `relentless` as below. **Keepsake** (keep everything on death) is an assist, not a difficulty, and belongs in `Settings` if it is kept at all. **Hardcore** (lock the character out of that world) is a different rule and is not Relentless.

|                    | Standard                         | Hard                                      | Relentless                                      |
|--------------------|----------------------------------|-------------------------------------------|-------------------------------------------------|
| Incoming damage    | 1.00×                            | 1.35×                                     | 1.70×                                           |
| Mercy i-frames     | 0.50 s (today's `MERCY_TIME`)    | 0.30 s                                    | 0.15 s                                          |
| Out-of-combat regen| Slow, to full                    | Slow, to 50%                              | None except at a bed / house                    |
| Death              | Keep inventory, gravestone mark  | Drop a recoverable pack at the death site | Drop all inventory at the death site            |
| House raids        | Night-time, telegraphed          | More frequent, tougher raiders            | Can strike in weather, can break doors          |
| Starting Charge    | 3                                | 3                                         | 2                                               |
| Loot               | World tier only                  | World tier only                           | World tier only                                 |

Assists do not lower these multipliers. Relentless is the "I want this to hurt" option; a player who needs a wider parry window can still turn that assist on.

The Difficulty tab explains this split in one short paragraph: "Worlds have their own tier, set when they are made. This only changes how hard the world is on this character."

---

## 7. Save format

Characters and worlds are already saved separately by `Saves`:

```
user://characters/<slug>.json   # CharacterData.to_dict()
user://worlds/<slug>.json       # WorldSettings + tile diff + houses + traders + raid state
```

Keep these directories. The character carries appearance, identity, origin, difficulty, deck, collection, inventory, and a pointer to a house that lives inside a world file (`Saves.world_to_dict()` already has a `houses` and `raids` bag).

### 7.1 Paths and ids

`Saves.slug(name)` is the current filename. That collides on rename and on two characters with names that slug the same way. Extend `CharacterData` with a stable `id` (UUID) and prefer `user://characters/<id>.json`, keeping the slug as a display-only field in an optional `user://characters/index.json`. Until that lands, Confirm must still reject a name whose slug already exists.

Write atomically: serialize to `<path>.tmp`, flush, then rename. `Saves._write()` currently opens the destination directly.

`index.json`, if added, holds `{ "save_version": 1, "entries": [ { "id", "name", "origin", "difficulty", "updated_at", "portrait" } ] }`. Portrait is an optional 64×80 PNG snapshot of the preview, written at Confirm.

### 7.2 Character file JSON Schema (draft 2020-12)

This is an extension of `CharacterData.to_dict()`. New fields are optional to read, required to write from the new creator. `from_dict()` today does `c.appearance[k] = int(ap[k])`, which will break once appearance values become string ids — that cast must become "int or string."


```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "riven-codex.character.v1",
  "title": "Riven Codex character",
  "type": "object",
  "required": [
    "save_version", "id", "created_at", "updated_at",
    "identity", "appearance", "origin", "difficulty",
    "deck", "collection", "inventory"
  ],
  "properties": {
    "save_version": { "const": 1 },
    "schema": { "const": 1 },
    "id": { "type": "string", "format": "uuid" },
    "created_at": { "type": "string", "format": "date-time" },
    "updated_at": { "type": "string", "format": "date-time" },
    "identity": {
      "type": "object",
      "required": ["name", "pronouns", "voice"],
      "properties": {
        "name": { "type": "string", "minLength": 1, "maxLength": 20 },
        "pronouns": {
          "type": "object",
          "required": ["id", "subject", "object", "possessive", "possessive_pronoun", "reflexive"],
          "properties": {
            "id": { "enum": ["he", "she", "they", "any", "custom"] },
            "subject": { "type": "string", "minLength": 1, "maxLength": 16 },
            "object": { "type": "string", "minLength": 1, "maxLength": 16 },
            "possessive": { "type": "string", "minLength": 1, "maxLength": 16 },
            "possessive_pronoun": { "type": "string", "minLength": 1, "maxLength": 16 },
            "reflexive": { "type": "string", "minLength": 1, "maxLength": 16 }
          }
        },
        "voice": { "enum": ["reed", "ember", "stone", "glass"] }
      }
    },
    "appearance": {
      "type": "object",
      "required": [
        "body", "head", "face", "eyes", "hair", "facial_hair",
        "top", "bottom", "boots", "cape", "accent",
        "palette"
      ],
      "properties": {
        "body": { "type": "string" },
        "head": { "type": "string" },
        "face": { "type": "string" },
        "eyes": { "type": "string" },
        "hair": { "type": "string" },
        "facial_hair": { "type": "string" },
        "top": { "type": "string" },
        "bottom": { "type": "string" },
        "boots": { "type": "string" },
        "cape": { "type": "string" },
        "accent": { "type": "string" },
        "palette": {
          "type": "object",
          "required": ["skin", "hair", "iris", "cloth_top", "cloth_bottom", "boots", "cape", "accent"],
          "additionalProperties": { "type": "string" }
        }
      }
    },
    "origin": { "enum": ["emberborn", "riftrunner", "pale_warden", "oathbound"] },
    "origin_id": { "description": "alias of origin, if present" },
    "difficulty": { "enum": ["standard", "hard", "relentless"] },
    "modifiers": {
      "type": "object",
      "properties": {
        "max_hp": { "type": "number" },
        "spell_damage": { "type": "number" },
        "ignite_bonus": { "type": "integer" },
        "ice_wall_melt": { "type": "number" },
        "run_speed": { "type": "number" },
        "dodge_recover_delta": { "type": "number" }
      }
    },
    "deck": {
      "type": "array",
      "minItems": 1,
      "maxItems": 100,
      "items": { "type": "string" }
    },
    "inventory": {
      "type": "object",
      "additionalProperties": { "type": "integer", "minimum": 0 }
    },
    "selected_item": { "type": "string" },
    "play_stats": {
      "type": "object",
      "additionalProperties": { "type": "integer", "minimum": 0 }
    },
    "house": {
      "type": ["object", "null"],
      "properties": {
        "world_id": { "type": "string", "format": "uuid" },
        "cell": {
          "type": "object",
          "required": ["x", "y"],
          "properties": { "x": { "type": "integer" }, "y": { "type": "integer" } }
        }
      }
    },
    "last_world_id": { "type": ["string", "null"] },
    "spawn": {
      "type": ["object", "null"],
      "properties": {
        "world_id": { "type": "string" },
        "x": { "type": "number" },
        "y": { "type": "number" }
      }
    }
  }
}
```

House tiles, chests, and raid state live in the **world** file. The character only stores the binding. Inventory in the pack travels with the character; chests do not.

Write atomically: serialize to `<uuid>.json.tmp`, flush, then rename over the destination, then update `index.json` the same way.

---

## 8. Godot implementation plan

Do not add a parallel doll, shader, or save API. Extend what is already there. New files are only the missing UI.

| Path | Role |
|------|------|
| `scenes/menus/character_creator.tscn` | **New.** The screen |
| `scripts/ui/character_creator.gd` | **New.** Tab controller, locks, randomize, undo, validate, confirm |
| `scripts/ui/creator_preview.gd` | **New.** Idle / turn director inside the SubViewport |
| `scripts/character/paper_doll.gd` | **Extend.** Already a `class_name PaperDoll` used by `Player` and ready for the preview. Grow the layer list; later swap `Sprite2D` for `AnimatedSprite2D` when clips land |
| `scripts/character/hero_layers.gd` | **Extend.** Today: 16×32 placeholders, layers `accent_back, body, outfit, hair, accent, eyes`. Point it at the new options file and 64×64 frames |
| `scripts/character/character_data.gd` | **Extend.** Add `id`, identity (pronouns, voice), house binding; allow string appearance ids; keep `to_dict` / `from_dict` / `set_origin` |
| `scripts/save/saves.gd` | **Extend.** Atomic writes, optional index, prefer UUID filenames |
| `scripts/autoload/session.gd` | **Unchanged.** Creator sets `Session.character` on confirm |
| `shaders/palette_swap.gdshader` | **Keep.** 4-stop grayscale index shader already wired |
| `data/character_options.json` / `data/origins.json` | Replace options with the proposed file; keep origin ids, replace the `difficulties` block |
| `scripts/systems/world_settings.gd` | Rename displayed world-tier labels off Standard / Hard / Relentless |

`GameData.reload()` already loads `origins.json`. Once the proposed options file is promoted, `HeroLayers.opts()` should read it (it already reads `character_options.json`).

### 8.1 Scene tree — creator

```
CharacterCreator (Control, full rect)          scripts/ui/character_creator.gd
├─ Backdrop (ColorRect / TextureRect, still)
├─ PreviewFrame (Panel)
│  └─ SubViewportContainer (stretch, 2× integer)
│     └─ SubViewport (128×160, disable_3d, transparent_bg = false,
│        render_target_update_mode = UPDATE_ALWAYS,
│        canvas_item_default_texture_filter = NEAREST)
│        └─ PreviewRoot (Node2D)               scripts/ui/creator_preview.gd
│           ├─ Plinth (Sprite2D)
│           ├─ Doll (PaperDoll)
│           └─ SoftLight (PointLight2D)
├─ Chrome (Control)
│  ├─ NameRow (Label + LineEdit)
│  ├─ Tabs (HBoxContainer of Buttons)
│  ├─ OptionsPane (ScrollContainer)
│  │  └─ OptionsList (VBox / Grid)
│  ├─ PoseChips (HBox: Idle, Turn, Run, Cast)
│  └─ Footer (Randomize, Undo, Back, Confirm)
└─ DiscardDialog (ConfirmationDialog)
```

All buttons are `Button` or `TextureButton` with `custom_minimum_size` ≥ 40×40, `focus_mode = FOCUS_ALL` so a gamepad can move between them. `LineEdit` virtual-keyboard is left on for Android.

### 8.2 Scene tree — PaperDoll

Prefer **stacked `AnimatedSprite2D`** over `Skeleton2D`. At 64×64, skeletal meshes fight the pixel grid, cloth bones are more work than they are worth, and every layer already shares a frame index. `Skeleton2D` can be revisited later for a cloth-sim cape; it is not the v1 path.

```
PaperDoll (Node2D)                             scripts/character/paper_doll.gd  (already exists)
└─ Layers (Node2D)                             y = 0; parent offset applied by owner
   ├─ CapeBack     (AnimatedSprite2D)
   ├─ Body         (AnimatedSprite2D)
   ├─ Boots        (AnimatedSprite2D)
   ├─ Bottom       (AnimatedSprite2D)
   ├─ Top          (AnimatedSprite2D)
   ├─ Head         (AnimatedSprite2D)
   ├─ Face         (AnimatedSprite2D)
   ├─ Eyes         (AnimatedSprite2D)
   ├─ FacialHair   (AnimatedSprite2D)
   ├─ Hair         (AnimatedSprite2D)
   ├─ CapeFront    (AnimatedSprite2D)
   ├─ Accent       (AnimatedSprite2D)
   └─ AccentLight  (PointLight2D, optional)
```

Each `AnimatedSprite2D`:

- `centered = false`, `offset = Vector2(-32, -56)` so the **foot-plant** (32, 56) sits on the local origin.
- `texture_filter = TEXTURE_FILTER_NEAREST`.
- `SpriteFrames` built at load (or cached) from the strips in §8.3. Animation names are identical across layers: `idle`, `turn`, `run`, `jump`, `dodge`, `parry`, `light_attack`, `cast`.
- A `ShaderMaterial` with the existing `palette_swap.gdshader`. Set `c0`…`c3` from the slot's `stops4` (or `HeroLayers.ramp()` as fallback).

Today `PaperDoll` uses still `Sprite2D`s (one 16×32 frame, `centered = true`). Keep that for the first creator preview if clips are not ready. When Squid's strips land, replace each layer with `AnimatedSprite2D`, `centered = false`, `offset = Vector2(-32, -56)` so the **foot-plant** (32, 56) sits on the local origin.

`PaperDoll.play(anim, speed, from_start)` sets the same animation on every visible layer and seeks them to the same frame each tick (`frame` + `frame_progress`) so layers cannot drift. Facing is `scale.x = facing` on the `PaperDoll` root, never a per-sprite flip, and only after a `turn` clip finishes (or immediately when loading in-game).

In-game, `Player.setup()` already parents a `PaperDoll` and calls `doll.apply(character.appearance)` and `deck.setup(character.deck, …)`. Align the doll at local `(0, 13)` so the 64×64 foot-plant meets the bottom of the 10×26 hurtbox (origin is the body centre; feet are at `+13` y). Hide or skip `Player._draw()` once the doll is visible so the placeholder rectangle does not draw on top of the sprite.

### 8.3 Animation sync and state mapping

| Player state / event        | Doll animation   | Notes                                              |
|----------------------------|------------------|----------------------------------------------------|
| `S.FREE`, grounded, idle   | `idle`           |                                                    |
| `S.FREE`, grounded, moving | `run`            |                                                    |
| airborne                   | `jump`           | Hold the apex / fall frame by vertical velocity    |
| `S.DODGE`                  | `dodge`          |                                                    |
| `S.PARRY` / `PARRY_WHIFF`  | `parry`          | Whiff can freeze the last frame                    |
| `S.ATTACK` (light)         | `light_attack`   | v1 is one swing; 3-hit string is a later art pass  |
| `S.CAST`                   | `cast`           |                                                    |
| creator only               | `turn`           | Not used in gameplay                               |

Heavy attack, hurt, and death are **not** in the v1 art list. Reuse `light_attack` / idle until a follow-up sheet lands.

### 8.4 How saves talk to the rest

Use `Saves` and `CharacterData`, not a new autoload.

- `Saves.list_saves(Saves.CHAR_DIR)` already lists character files.
- `Saves.load_character(path)` / `save_character(c)` already round-trip `CharacterData`. Extend them for atomic write, UUID paths, and `Deck.validate()` on load (unknown ids dropped with a `push_warning`; deck must remain ≥ 1).
- Add `Saves.is_name_taken(name, except_id) -> bool` (slug + case-insensitive display name).
- On Confirm: build / update a `CharacterData`, `Saves.save_character(c)`, set `Session.character = c`.

`Settings` gains `text_scale` (`0.85 | 1.0 | 1.25 | 1.5`, default `1.0`) and `reduce_motion` for the creator and later menus. Gameplay HUD can adopt text scale in a separate pass.

---

## 9. Art asset list for Squid

Art direction: HD-2D (Octopath-like crisp pixels, hero ~52 px tall) with a dark, saturated Calamity-mod mood — glowing runes, moody cloth, readable silhouettes on both pale Ashwood and dark caves. Outlines are a near-black violet, not pure #000. No motion-sickness effects in the sheets themselves (no smear frames that read as camera shake, no strobing accent frames).

### 9.1 Canvas, pivot, import

- **Frame size:** 64×64 px, 1× scale (not authored at 2×). Transparent background.
- **Foot-plant / pivot:** (32, 56). Horizontal centre, 8 px of ground padding under the feet. Head of a `standard` body reaches about y = 4 (52 px tall). `compact` is shorter (~46 px); `tall` may use y = 2–3 but must not clip the top of the frame.
- **Facing:** all frames face **right**. The game flips with `scale.x`.
- **Padding:** cape, hair, and the dodge lean may use the full 64 px width; do not let a limb or cape exit the frame, including during `light_attack` and `cast`.
- **Import (Godot):** nearest, no mipmaps, filter off, `fix_alpha_border` on, uncompressed or lossless, `canvas_item`. A `.import` preset should be documented when the first sheet lands.
- **Current prototype size is 16×32**, feet at y=29, path `res://assets/hero/<layer>_<index>.png` (`HeroLayers.W/H`). That is a placeholder under the 48–64 px art direction. Squid should author **64×64**. `HeroLayers` and `PaperDoll` offsets must be updated when the first real sheet lands. `tools/import_hero_art.sh` is mentioned in `hero_layers.gd` but is not in the repo yet; a copy step from `/workspace/assets-incoming/riven/hero-modular/` is fine.

### 9.2 Animations every layer must cover

Every non-`none` variant of every slot ships **all eight** clips, same frame counts, same timing, so `PaperDoll` can sync by frame index.

| Animation      | Frames | Strip size | Suggested duration | Content                                              |
|----------------|--------|------------|--------------------|------------------------------------------------------|
| `idle`         | 6      | 384×64     | 0.80 s loop        | Slow breathe. Eyes may blink on frame 5.             |
| `turn`         | 6      | 384×64     | 1.80 s, once       | Calm yaw, right → left. No spin. Preview-only.       |
| `run`          | 8      | 512×64     | 0.56 s loop        | Contact on frames 1 and 5.                           |
| `jump`         | 6      | 384×64     | held by code       | take-off, rise, apex, hang, fall, pre-land           |
| `dodge`        | 4      | 256×64     | 0.22 s             | Matches `Player.DODGE_TIME`. Low smear, readable pose|
| `parry`        | 4      | 256×64     | 0.13 s + hold      | Guard bracket up; last frame is a hold               |
| `light_attack` | 6      | 384×64     | ~0.29 s            | One forward swing (startup, active, recover)         |
| `cast`         | 6      | 384×64     | 0.45 s             | Matches `cast_time`. Hands / chest open for a glyph  |

**Strip layout:** one horizontal PNG per animation, frames left-to-right, no padding between frames, no atlas packing in v1.

**Optional later (not required now):** `light_attack_2`, `light_attack_3`, `heavy_attack`, `hurt`, `dead`.

### 9.3 Naming conventions

```
assets/player/layers/<slot>/<variant_id>/<anim>.png
assets/player/palettes/<palette_group>/<palette_id>.png
```

`HeroLayers.texture()` today loads `res://assets/hero/<layer>_<index>.png`. Point it at the new tree (or keep a short alias during the first drop). Do not invent a third path.

- Slot and variant ids are `snake_case`, and match `creator_options.proposed.json` exactly.
- Cape uses two slots that share a variant id: `cape_back/page_cloak/idle.png` and `cape_front/page_cloak/idle.png`.
- Do not ship `none` variants.
- A slot's source palette is the exact ramp the artist painted with.

Examples:

```
assets/player/layers/hair/windswept/idle.png
assets/player/layers/top/adept_coat/cast.png
assets/player/layers/cape_back/cinder_mantle/run.png
assets/player/palettes/source/hair.png
assets/player/palettes/hair/copper.png
assets/player/palettes/skin/bronze.png
```

### 9.4 Palette-map format (matches the existing shader)

Author every layer as a **grayscale index** PNG. Only these four greys appear in the RGB channels; alpha is coverage.

| Grey R,G,B | Shader uniform | Role           |
|------------|----------------|----------------|
| `0`        | `c0`           | outline / dark |
| `85`       | `c1`           | shade          |
| `170`      | `c2`           | base           |
| `255`      | `c3`           | highlight      |

Do not paint authored colour into the sprite. Colour comes from the palette.

Each named swatch in `creator_options.proposed.json` has:

- `stops4`: four hex colours, `[c0, c1, c2, c3]`, written into the shader uniforms.
- `ramp`: an optional 8-stop list reserved for a later shader upgrade. Ignore it in v1.
- a 4×1 PNG under `assets/player/palettes/<group>/<id>.png` (left to right = c0…c3), nearest, no mips, no premultiply. Useful as a preview chip and as an alternative to JSON.

`HeroLayers.ramp(base_hex)` remains the fallback when `stops4` is missing.

Eye whites and teeth, if needed, should be a **separate unshaded layer** (the current 4-stop shader remaps every grey, including what would have been a locked colour). Do not bake `#F4F0E8` into an index layer and expect it to pass through.

Accent palettes should stay readable for glow without strobing. Keep the lightest stop below full white (`#FFF`) so caves do not flare.

### 9.5 Variant list (v1 complete)

**body** (skin palette): `compact`, `standard`, `tall`

**head** (skin): `round`, `oval`, `square`, `long`

**face** (skin): `soft`, `sharp`, `broad`, `narrow`

**eyes** (iris palette): `almond`, `round`, `lidded`, `narrow`

**hair** (hair palette): `close_crop`, `short_crop`, `windswept`, `long_straight`, `long_wave`, `bun`, `undercut`, `braid`

**facial_hair** (hair palette): `none`, `stubble`, `short_beard`, `full_beard`, `moustache`

**top** (cloth_top): `adept_coat`, `scorched_wrap`, `rime_coat`, `wind_harness`, `sleeveless_tunic`, `layered_vest`

**bottom** (cloth_bottom): `trail_wrap`, `ash_ties`, `pale_trousers`, `stride_wraps`, `split_skirt`

**boots** (boots): `buckle_boots`, `ember_soles`, `frost_treads`, `light_treads`

**cape** (cape, back + front): `none`, `page_cloak`, `cinder_mantle`, `glass_cape`, `gale_cape`

**accent** (accent): `none`, `chest_rune`, `arm_rune`, `eye_glow`

### 9.6 Sheet count

Non-none variants: 3 body + 4 head + 4 face + 4 eyes + 8 hair + 4 facial_hair + 6 top + 5 bottom + 4 boots + 4 cape_back + 4 cape_front + 3 accent = **53** variants.

8 clips each = **424** PNG strips.

Plus palettes: 6 source maps (skin, hair, iris, cloth — cloth_top and cloth_bottom can share one source ramp — boots, cape, accent) and the target maps listed in the proposed JSON (~12 skin + 14 hair + 8 iris + 8 cloth_top + 8 cloth_bottom + 6 boots + 6 cape + 8 accent).

### 9.7 Recommended first delivery (so Fern can wire the scene before every variant lands)

If the full 424 strips cannot land in one drop, ship this vertical slice first. The doll and shader must work with it.

1. All 6 source palette maps and every target palette PNG.
2. One complete variant per slot, all 8 animations: `body/standard`, `head/oval`, `face/soft`, `eyes/almond`, `hair/windswept`, `facial_hair/none` (omit), `top/adept_coat`, `bottom/trail_wrap`, `boots/buckle_boots`, `cape_back+front/page_cloak`, `accent/chest_rune`.
3. Then the remaining origin outfits (`scorched_wrap`, `rime_coat`, `wind_harness` and their bottoms, boots, capes) so the four arcana look distinct.
4. Then the rest of the catalogue.

A still 64×80 plinth (`assets/player/preview/plinth.png`) and a still preview backdrop (`assets/player/preview/backdrop.png`) should ride along with slice 1.

---

## 10. Accessibility

- **Colour-blind-safe swatches.** Every palette chip is a 40×40 tile with (1) the mid-ramp colour, (2) a unique 2-bit pattern (solid, dots, stripes, cross-hatch, diamond, plus, bars, check) drawn in the dark and light stops, (3) the palette's short name in 8–10 px type under the chip. Colour is never the only signal. Origin tags (Ignite / Bind / Step) also use an icon, not just the card colour. A "Safe palettes" toggle (stored in `Settings`) hides the most CVD-colliding hair and accent pairs (wine vs forest, rust vs copper, volt vs ice) and keeps a reduced set that survives deuteranopia, protanopia, and tritanopia checks.
- **Large touch targets.** Minimum **40×40** game pixels, **8 px** gaps. Scrollbars are at least 16 px wide. Footer Confirm is visually heavier and spatially separated from Randomize. Tabs can be flicked or tapped.
- **Text scale.** `Settings.text_scale` of 0.85 / 1.0 / 1.25 / 1.5 scales every label, tab, blurb, and name field in this scene. At 1.0, body copy is **10 px** (not the 8 px gameplay HUD). At 1.5, the options list scrolls rather than overlapping the preview. Line height follows the scale.
- **Motion.** Preview rules in §2.1 are part of accessibility. No shake, no fast turn, no bloom pulses. The auto-turn can be disabled with a "Reduce motion" checkbox on the preview pane (also a `Settings` flag); the doll then stays in idle facing right unless the player taps Turn.
- **Focus and contrast.** Keyboard and gamepad focus rings are 2 px, light-on-dark, not red-only. Body copy contrast against the dark chrome meets a 4.5:1 target.

---

## 11. Conflicts with the current prototype

The prototype moved under this document while it was being written. Several earlier gaps are already closed (hand size 5, deck 1–100, `CharacterData` / `Saves` / `PaperDoll` / `Session`, three new cards). These are the remaining mismatches. This document has not changed any existing file.

1. **World tier and character difficulty share the same names.** `WorldSettings.TIER_NAMES` is `["Standard", "Hard", "Relentless"]`. The user asked for those words on the **character**. `data/origins.json` instead lists character difficulties as `standard`, `keepsake`, `hardcore`. Keep Standard / Hard / Relentless on the character (see §6). Rename the world tiers (suggested: Settled / Wild / Riven). Treat Keepsake as an assist, not a difficulty.

2. **Appearance is a thin placeholder.** `character_options.json` only has body (Lean/Broad), outfit (3), hair (4), accent (Scarf/Cape/None), and single-hex palettes. `HeroLayers` paints 16×32 index placeholders (`W=16`, `H=32`, feet at y=29) and loads `res://assets/hero/<layer>_<index>.png`. `PaperDoll` has six still `Sprite2D`s. This spec asks Squid for a 64×64 modular doll with separate head, face, eyes, hair, facial hair, top, bottom, boots, cape back/front, and accent, plus the eight animation clips. `HeroLayers`, `PaperDoll`, and `CharacterData.appearance` (integer indices, `from_dict` casts every value to `int`) all need to grow. The options file itself says the proposed JSON supersedes it.

3. **No character-creator UI yet.** There is no `character_creator.tscn`. `main.tscn` is still the boot scene. `Session.character` is filled with a default Emberborn named Wanderer when unset. The flow in §1 still needs to be built.

4. **Identity, house binding, and stable ids are missing.** `CharacterData` has `name`, `origin`, `difficulty`, `appearance`, `deck`, `collection`, `inventory`, `playtime_s`, `worlds_visited`. It has no UUID, pronouns, voice, or house pointer. `Saves` names files with `slug(name)`, so a rename overwrites or orphans a file. Writes are not atomic.

5. **Origin outfits and extra stat leans are not applied.** `set_origin()` already copies deck, collection, items, and `max_hp`. It does not apply a cosmetic outfit or the proposed `spell_damage` / `run_speed` / `ice_wall_melt` / `dodge_recover_delta` modifiers. Those modifiers are not read in combat yet. Keep the existing origin ids (`emberborn`, `riftrunner`, `pale_warden`, `oathbound`); do not rename them to Grey Page / Ash Vow / etc.

6. **Placeholder player art still draws.** `Player._draw()` still paints the 26 px cloak-and-scarf figure. A doll is parented at `z_index = -1`, so the placeholder can sit on top of the sprite. Hurtbox stays `Vector2(10, 26)`. A 52 px doll must be offset to the feet; melee reach may need a later pass.

7. **`Player` constants vs origin leans.** `RUN_SPEED` and `DODGE_DEAD_TIME` are still constants. Origin motion leans need them to become data.

8. **Animation clips do not exist.** `PaperDoll` is still frames, not `AnimatedSprite2D`. The eight clips in §9.2 are a Squid delivery, then a `PaperDoll` upgrade. The 3-hit light string plus heavy still has only one planned `light_attack` clip.

9. **HUD tightness at hand size 5.** The HUD already sizes chips from `d.hand.size()` (64×40). Five chips plus on-screen touch (`spell_1`…`spell_5` already exist) will crowd a 640-wide bar. Worth a layout pass, not a rules change. The HUD comment still says "hand of 3". `deck.gd`'s file header still says "hand of 3" even though the code is 5.

10. **Missing design docs this file expected to sit beside.** `data/enemies.json` references `docs/BESTIARY_THEMES.md`. Fern also mentioned `docs/ART_DIRECTION.md` and `ARCHITECTURE.md`. Those are not in the repo yet (`docs/design/` now has this spec, the proposed options file, and `ENEMY_ROSTER.md`). Palette mood follows in-code comments and card / enemy colours.

11. **World parry tightening.** `WorldSettings.tier_parry_window_mult()` shortens the parry window on higher world tiers. That is a world-side rule and is consistent with a frozen world tier, but it should be documented on the world-create screen so it is not mistaken for character difficulty.

---

## 12. Implementation order for Fern (after acceptance)

1. Promote `creator_options.proposed.json` so it replaces `data/character_options.json` (or is loaded beside it). Keep origin ids in `data/origins.json`; replace the `difficulties` block with `standard` / `hard` / `relentless`. Rename `WorldSettings.TIER_NAMES`.
2. Extend `HeroLayers` / `PaperDoll` to the full slot list and 64×64 (placeholders are fine until Squid's first delivery). Keep `shaders/palette_swap.gdshader`. Prefer authored `stops4` ramps.
3. Build `scenes/menus/character_creator.tscn` and the two new UI scripts. Confirm writes through `CharacterData` + `Saves` and sets `Session.character`. Keep `main.tscn` as the test boot.
4. Extend `CharacterData` / `Saves` for identity, UUID, house binding, string appearance ids, and atomic writes. Hide `Player._draw()` when a doll is showing.
5. Apply origin outfits and the small stat leans in `set_origin()` / combat. World-create screen copy should explain the renamed world tier vs character difficulty.
6. House-raid *gameplay* is a later milestone; world saves already reserve `houses` and `raids`.
