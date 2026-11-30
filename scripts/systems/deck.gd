## Spell deck: 10-card draw pile, hand of 3 fixed slots, discard, reshuffle wind-up, Charge.
## Pure logic (no nodes) so it is unit-testable. GDD: "Spell decks".
class_name Deck
extends RefCounted

signal hand_changed
signal charge_changed(value: float)
signal reshuffle_started(duration: float)
signal reshuffled

var draw_pile: Array[String] = []
var discard: Array[String] = []
var hand: Array[String] = ["", "", "", "", ""]   # "" = empty slot (hand of 5)
var charge: float = 3.0
var charge_max: float = 5.0
var reshuffle_timer: float = 0.0
var reshuffle_windup: float = 1.5
var rng := RandomNumberGenerator.new()
var reserved_slot := -1       # slot being cast from; nothing else may fill it until finish_play
var bonus_draws := 0          # parry draws that found no free slot; paid out when a slot frees up

func setup(cards: Array, p_seed: int = 0) -> void:
	rng.seed = p_seed
	var hand_size: int = int(GameData.rule("hand_size", 5))
	hand.resize(hand_size)
	hand.fill("")
	discard.clear()
	draw_pile.clear()
	for c in cards:
		draw_pile.append(String(c))
	_shuffle(draw_pile)
	charge_max = float(GameData.rule("charge_max", 5))
	charge = float(GameData.rule("charge_start", 3))
	reshuffle_windup = float(GameData.rule("reshuffle_windup", 1.5))
	reshuffle_timer = 0.0
	for i in hand.size():
		_fill_slot(i)
	hand_changed.emit()
	charge_changed.emit(charge)

func total_cards() -> int:
	var n := draw_pile.size() + discard.size()
	for c in hand:
		if c != "":
			n += 1
	return n

func card_def(id: String) -> Dictionary:
	return GameData.cards.get(id, {})

func cost_of(slot: int) -> int:
	if slot < 0 or slot >= hand.size() or hand[slot] == "":
		return 999
	return int(card_def(hand[slot]).get("cost", 1))

func can_play(slot: int) -> bool:
	return slot >= 0 and slot < hand.size() and hand[slot] != "" and charge + 0.001 >= cost_of(slot)

## Spend Charge and remove the card from hand. Caller resolves the effect, then calls finish_play().
func begin_play(slot: int) -> String:
	if not can_play(slot):
		return ""
	var id := hand[slot]
	add_charge(-cost_of(slot))
	hand[slot] = ""
	reserved_slot = slot
	hand_changed.emit()
	return id

func finish_play(slot: int, id: String) -> void:
	discard.append(id)
	reserved_slot = -1
	_fill_slot(slot)
	_pay_bonus()
	hand_changed.emit()

## Parry reward: draw into the first empty slot if the hand has room. Returns true if a card was drawn.
func draw_one() -> bool:
	for i in hand.size():
		if hand[i] == "" and i != reserved_slot:
			_fill_slot(i)
			hand_changed.emit()
			if hand[i] != "":
				return true
	if reserved_slot >= 0 or draw_pile.is_empty():
		bonus_draws = mini(bonus_draws + 1, 2)   # queued: fires as soon as a slot is free
	return false

func _pay_bonus() -> void:
	while bonus_draws > 0:
		var placed := false
		for i in hand.size():
			if hand[i] == "" and i != reserved_slot and not draw_pile.is_empty():
				hand[i] = draw_pile.pop_back()
				placed = true
				break
		if not placed:
			return
		bonus_draws -= 1

var gain_mult := 1.0   # Kindling Band (gear): Charge gains x1.1 (spending is never scaled)

func add_charge(v: float) -> void:
	charge = clampf(charge + (v * gain_mult if v > 0.0 else v), 0.0, charge_max)
	charge_changed.emit(charge)

## Scribe's Clasp: grow / shrink the hand in place. A new slot draws at once; a removed slot's card goes back on top of
## the draw pile (never lost). The slot being cast from is never removed.
func set_hand_size(n: int) -> void:
	n = clampi(n, 1, 9)
	if n == hand.size():
		return
	while hand.size() > n and hand.size() - 1 != reserved_slot:
		var c := String(hand.pop_back())
		if c != "":
			draw_pile.append(c)
	while hand.size() < n:
		hand.append("")
		_fill_slot(hand.size() - 1)
	hand_changed.emit()

func update(delta: float) -> void:
	if reshuffle_timer > 0.0:
		reshuffle_timer -= delta
		if reshuffle_timer <= 0.0:
			reshuffle_timer = 0.0
			draw_pile.append_array(discard)
			discard.clear()
			_shuffle(draw_pile)
			for i in hand.size():
				if hand[i] == "" and i != reserved_slot:
					_fill_slot(i)
			_pay_bonus()
			reshuffled.emit()
			hand_changed.emit()

func _fill_slot(i: int) -> void:
	if draw_pile.is_empty():
		if not discard.is_empty() and reshuffle_timer <= 0.0:
			reshuffle_timer = reshuffle_windup
			reshuffle_started.emit(reshuffle_windup)
		return
	hand[i] = draw_pile.pop_back()

func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t

## Free deckbuilding rules (user decision): 1..100 cards, any owned card, copy limit only if max_copies > 0.
static func validate(cards: Array) -> String:
	var lo := int(GameData.rule("deck_min", 1))
	var hi := int(GameData.rule("deck_max", 100))
	if cards.size() < lo:
		return "Deck needs at least %d card(s)" % lo
	if cards.size() > hi:
		return "Deck can hold at most %d cards" % hi
	var max_copies := int(GameData.rule("max_copies", 0))
	var counts := {}
	for c in cards:
		if not GameData.cards.has(c):
			return "Unknown card: %s" % c
		counts[c] = int(counts.get(c, 0)) + 1
		if max_copies > 0 and counts[c] > max_copies:
			return "Too many copies of %s" % c
	return ""
