## Spellbook: free deck editing (CARD_BALANCE rules: deck 1-100 cards, hand 5, no copy limit). Same 360x260
## list panel as the shop / bench. "deck" tab removes copies, "cards" tab adds owned copies. The hand is rebuilt
## once when the book closes (Charge kept), so a fight never reshuffles under the player mid-edit.
class_name SpellbookPanel
extends ListPanel

var changed := false

func _ready() -> void:
	skin = "bench"
	super._ready()
	set_tabs(["deck", "cards"], 14)
	art_rect = _icon_rect(null, Vector2(68, 52))
	art_rect.position = Vector2(COL_X + 16, 122)
	art_rect.visible = false
	_panel.add_child(art_rect)

var art_rect: TextureRect   # the selected card's art (assets/cards/art/art_<id>.png)

static func card_art(id: String) -> Texture2D:
	var path := "res://assets/cards/art/art_%s.png" % id
	return ui_tex(path) if id != "" and ResourceLoader.exists(path) else null

func select(id: String) -> void:
	msg = ""   # a new pick shows its card art
	super.select(id)

func refresh() -> void:
	super.refresh()
	if art_rect:
		art_rect.texture = card_art(sel)
		art_rect.visible = art_rect.texture != null and msg == ""

func open_book() -> String:
	var why := can_edit()
	if why != "":
		return why
	_title.text = "Spellbook"
	tab = "deck"
	changed = false
	open_panel()
	return ""

func can_edit() -> String:
	var p: Player = main.player
	if p.character == null:
		return "No character"
	if main.raids and main.raids.state == "active":
		return "Not during a raid"
	if main.arena and main.arena.sealed:
		return "Not in the nave fight"
	if main.get("field") and main.field.sealed:
		return "Not during a boss fight"
	if p.state == Player.S.CAST or p.deck.reserved_slot >= 0:
		return "Finish the cast first"
	return ""

func _ch() -> CharacterData:
	return main.player.character

static func card_name(id: String) -> String:
	return String(GameData.cards.get(id, {}).get("name", id))

func header() -> String:
	return "Deck %d / %d   (min %d)   hand %d" % [_ch().deck.size(), int(GameData.rule("deck_max", 100)), int(GameData.rule("deck_min", 1)), int(GameData.rule("hand_size", 5))]

func rows() -> Array:
	var out: Array = []
	var c := _ch()
	var ids: Array = []
	if tab == "deck":
		for id in c.deck:
			if not ids.has(id):
				ids.append(id)
	else:
		ids = c.collection.keys()
		ids.sort()
	var lo := int(GameData.rule("deck_min", 1))
	var hi := int(GameData.rule("deck_max", 100))
	for id in ids:
		var n_deck := c.copies_in_deck(String(id))
		var owned := int(c.collection.get(id, 0))
		if tab == "deck":
			out.append({"id": id, "name": card_name(String(id)), "info": "x%d in deck" % n_deck, "price": "remove", "enabled": c.deck.size() > lo, "color": "#a98bff"})
		else:
			out.append({"id": id, "name": card_name(String(id)), "info": "owned %d · in deck %d" % [owned, n_deck], "price": "add", "enabled": n_deck < owned and c.deck.size() < hi, "color": "#ffe08a"})
	return out

func _max_qty(id: String) -> int:
	if id == "":
		return 1
	var c := _ch()
	if tab == "deck":
		return maxi(mini(c.copies_in_deck(id), c.deck.size() - int(GameData.rule("deck_min", 1))), 1)
	return maxi(mini(int(c.collection.get(id, 0)) - c.copies_in_deck(id), int(GameData.rule("deck_max", 100)) - c.deck.size()), 1)

func do_confirm(t: String, id: String, q: int) -> String:
	var c := _ch()
	var done := 0
	var err := ""
	for i in q:
		err = c.remove_from_deck(id) if t == "deck" else c.add_to_deck(id)
		if err != "":
			break
		done += 1
	if done > 0:
		changed = true
		Sfx.play("ui_click")
	if err != "" and done == 0:
		return err
	return "%s %s x%d." % ["Removed" if t == "deck" else "Added", card_name(id), done]

func _on_closed() -> void:
	if changed:
		main.player.rebuild_deck()
	changed = false
