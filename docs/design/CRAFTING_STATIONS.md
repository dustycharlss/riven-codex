# Crafting stations and the recipe browser (Terraria batch 2, STEP 2)

Original names. The four stations a recipe can ask for are:

| Station id | In the world | Notes |
|---|---|---|
| `hand` | always | C / pause Craft, and the PACK list |
| `bench` | Workbench (`crafting_bench`) | existing house kit |
| `kiln` | **Emberkiln** (`emberkiln`) | new 1×1 house kit, smelting |
| `anvil` | Tinker's Anvil (`tinker_anvil`) | existing tier-2 station (no second anvil; this is the anvil) |

You have to be within 4 tiles of the right furniture (hands are always in reach). The PACK craft list and the station panels only show what you can make now.

## Emberkiln

- Bench recipe (house tab): 8 cutstone, 4 ember ore, 4 wood. One per lot. Furniture only: not a door, not a light, not part of room validity.
- Use / E opens the Emberkiln panel.
- **Ember bar**: 3 ember ore → 1 bar, at the kiln. First bars can also come from any ember ore you already have (Peddler / chests / drops).
- **Emberlock Pick** (STEP 1) now needs the Emberkiln, same ingredients as before (8 ember ore, 6 cutstone).

Art: `assets/house/emberkiln_32.png` and `assets/icons/ember_bar.png`, drawn for this step, cap 246. No files were taken from assets-incoming.

## PACK recipe browser

A 40 px **Recipes** button sits under Close in the PACK. Arm it, then tap or click a stack (or the held stack) to open a Guide-style panel: whether the item is crafted and where, its ingredients, and every recipe that uses it. Tap a row (or Open) to follow that item; Back returns. Long-press stays Split. This is the phone-touch path (the button and every row are 40 px). Recipes disarms when the guide opens so the next tap isn't captured.

`RecipeBook` lists every Bench, Gear and MinePicks recipe.

## Design calls made

- The brief's "anvil or Tinker's Anvil" is one station: the existing Tinker's Anvil. A second early anvil was not added (no art, and the Ashiron Pick already uses the workbench).
- Emberlock moved from the workbench to the Emberkiln so the kiln sits on the pick upgrade path. Splinter stays hand, Ashiron stays bench, Cantor stays the Tinker's Anvil after the Embercantor.
- Long-press in the PACK stays Split; the recipe browser is a toggle plus a tap, which works on touch without fighting half-stacks.
