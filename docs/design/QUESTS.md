# Townsfolk quests (batch 6, feature 3)

All names are original to Riven Codex.

## How it works
- There are five quest givers: the **Peddler** (always at camp), **Salvewright**, **Versebroker**, **Wortstill** and **Latchwright**.
- The four town folk show their asks once they have a home. Until then, their row reads "Not in town yet".
- Each giver has one active ask at a time and works through its list in `data/quests.json` in order. When the list ends it starts again, so every ask repeats.
- There are four kinds of ask:
  - **bring**: hand over items from your pack.
  - **mine**: break natural ore after the ask is active. Placed tiles don't count.
  - **beat**: defeat foes after the ask is active. Raiders don't count.
  - **build**: list one more valid room than you had when the ask began.
- **Daily catch**: one fish a world day, chosen from day_index and the seed. It pays 12 coin and a Lodegrub, once per day.
- Saved state lives in `World.quest_state`, under the save key `quests`. Old saves start empty.

## Rewards
- Ash coin on every ask.
- **Unique furniture**: Salve Shelf, Verse Lectern, Wort Still, Latch Clock and Pack Lantern.
  - These have no recipe. Each is 1×2 and needs a floor.
  - Packing one up gives it back whole.
  - Art is in `assets/house/quest_32.png`.
- **Pet cosmetics**: the Mossel Ribbon and the Rimefleck Scarf.
  - Use one to put it on its pet. Use it again to take it off.
  - The choice is saved on the character as `pet_cosmetic`.
- **Rare bait**: the Lodegrub. It goes on before Glowgrub and uses its own `lode` odds:

  | Odds | Lodegrub | Glowgrub |
  |---|---|---|
  | Rare | 16% | 8% |
  | Super rare | 1.2% | 0.5% |

## Quest Board
- Open it from Pause → Quest Board.
- It shows six rows: the daily catch plus the five givers.
- Each row shows the goal with progress, the reward and a 40 px **Turn in** button. The button is disabled until the ask is ready.
- Comfort: it's a steady plate with no flash or motion. Turning an ask in shows a plain note.
