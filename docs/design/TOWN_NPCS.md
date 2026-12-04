# Town NPC roster (Terraria batch 2, STEP 3)

Original names. The Ashpack Peddler stays the camp trader who can move into the starter house on day 1. Three more townsfolk join the roster. They have no camps: they arrive at dawn when their condition is met and a room has been queued with Check room.

| Id | Name | Role | Moves in when | Shop |
|---|---|---|---|---|
| `peddler` | Ashpack Peddler | general goods | always (camp trader, existing) | materials, kits, 2 seeded recipes (unchanged) |
| `salvewright` | Salvewright | healer | the player has been at or below half HP (`needed_mend`) | **Mend wounds** (heals to full) plus torches and candles |
| `versebroker` | Versebroker | hymn pages | the player has come within 16 tiles of the Embercantor nave (`heard_nave`) | two spell pages (ones you don't already know) |
| `wortstill` | Wortstill | reagents | the player has held ember ore (`held_ember`) | ember ore / resin, rime, ice, candles |

Unlock flags live on the character (`play_stats`), so they travel with you. The first time a flag trips, a steady HUD line says that townsfolk would take a vacant room at dawn.

Camp traders still get first claim on queued rooms and on the starter house, so day-1 Peddler behaviour is unchanged. A town NPC who is evicted leaves the map (they are not sent to a camp) and can move in again later.

## Happiness (price bonus only)

No unhappy penalty: a lone Peddler keeps the existing base / 3× prices. A housed NPC is **at ease** when a liked neighbour lives within 40 tiles, and then buy prices are 90 % (rounded, min 1) and sell prices are 110 % (rounded, at least the base).

- The Peddler likes company (any other housed townsfolk).
- The Salvewright likes the Peddler.
- The Versebroker and the Wortstill like each other.

The shop title reads `Name · at ease` when the bonus applies. Plaques use the short name ("Salvewright's room").

## Art

Each new townsfolk reuses the Peddler's animation rig (idle / talk / shop / defend / downed) with an original cloak-and-accent palette, colours capped at 246. No files were taken from assets-incoming. They can help on a raid if they are in range, same as the Peddler.

## Design calls

- Three new NPCs (four with the Peddler), inside the brief's 3–4 range.
- Happiness is neighbour-only, bonus-only, so existing Peddler price tests and a lone starter-house Peddler stay exact.
- The Salvewright is a paid mend, not a second general store. The Versebroker sells pages only and does not buy goods. The Wortstill buys and sells reagents (a hook for STEP 4 herbs later).
- Rooms are still queued with Check room; town NPCs do not auto-assign the starter house.
