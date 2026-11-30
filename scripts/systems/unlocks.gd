## Card unlocks shared by the Embercantor reward, bench card pages and Peddler pages (BOSS_01 §6.1, SLICE_GAPS §6.3).
## Adds the id to character.collection; if the deck is under deck_max (100) also adds one copy to the deck
## (and to the live discard pile so it shuffles in); otherwise the copy goes to the house chest. Never eaten.
class_name Unlocks
extends RefCounted

## Returns "deck", "collection" (no character deck room and no chest), "chest", or "" if nothing happened.
static func grant_card(main: Node, id: String) -> String:
	var p: Player = main.player
	if p == null or p.character == null or not GameData.cards.has(id):
		return ""
	var ch: CharacterData = p.character
	ch.grant_card(id)
	if ch.deck.size() < int(GameData.rule("deck_max", 100)) and ch.add_to_deck(id) == "":
		p.deck.discard.append(id)
		Sfx.play("card_draw")
		return "deck"
	if main.raids and main.raids.chest:
		main.raids.chest.items["card_" + id] = int(main.raids.chest.items.get("card_" + id, 0)) + 1
		return "chest"
	return "collection"

static func knows(main: Node, id: String) -> bool:
	var p: Player = main.player
	return p != null and p.character != null and p.character.collection.has(id)
