## Milestone 1: 2-card elemental combos (data/cards.json "combos").
##   Shatter  frost -> arcane   bonus damage on the foe ahead
##   Gust     fire  -> gale     a wider push that spreads Burn
##   Chain    shadow -> frost   the hit chains to nearby foes
## The second card must land within `window` seconds of the first. Buffs and utility cards never take part.
## The bonus scales with deck focus: a 15-25 card deck built around the pair hits hardest; a 100-card pile barely does.
class_name SpellCombos
extends RefCounted

const FOCUS_LO := 15
const FOCUS_HI := 25
const BASE := 0.5
const SPAN := 1.0

static func list() -> Array:
	return GameData.combos.get("list", [])

static func window() -> float:
	return float(GameData.combos.get("window", 3.0))

static func def(id: String) -> Dictionary:
	for cb: Dictionary in list():
		if String(cb.id) == id:
			return cb
	return {}

## The element a card brings to a combo ("" for buffs, utility cards and unknown ids).
static func element_of(card_id: String) -> String:
	var c: Dictionary = GameData.cards.get(card_id, {})
	if c.is_empty() or bool(c.get("utility", false)) or String(c.get("kind", "")) == "buff":
		return ""
	return String(c.get("element", ""))

static func find(prev_el: String, next_el: String) -> Dictionary:
	if prev_el == "" or next_el == "":
		return {}
	for cb: Dictionary in list():
		if String(cb.from) == prev_el and String(cb.to) == next_el:
			return cb
	return {}

## 1.0 for a 15-25 card deck; falls off toward a tiny deck and toward a 100-card pile.
static func size_weight(n: int) -> float:
	if n <= 0:
		return 0.0
	if n < FOCUS_LO:
		return lerpf(0.5, 1.0, float(n) / float(FOCUS_LO))
	if n <= FOCUS_HI:
		return 1.0
	return lerpf(1.0, 0.25, clampf(float(n - FOCUS_HI) / float(100 - FOCUS_HI), 0.0, 1.0))

## How much of the deck is this combo's pair, balanced: 2 x the smaller side / deck size (1.0 = an even split).
static func focus(cards: Array, cb: Dictionary) -> float:
	if cards.is_empty():
		return 0.0
	var a := 0
	var b := 0
	for id: Variant in cards:
		var el := element_of(String(id))
		if el == String(cb.from):
			a += 1
		elif el == String(cb.to):
			b += 1
	return clampf(2.0 * float(mini(a, b)) / float(cards.size()), 0.0, 1.0)

## Bonus multiplier, BASE .. BASE + SPAN.
static func scale_for(cards: Array, cb: Dictionary) -> float:
	return BASE + SPAN * focus(cards, cb) * size_weight(cards.size())

static func deck_cards(p: Player, casting: String) -> Array:
	var out: Array = []
	out.append_array(p.deck.draw_pile)
	out.append_array(p.deck.discard)
	for h: String in p.deck.hand:
		if h != "":
			out.append(h)
	if p.deck.reserved_slot >= 0:
		out.append(casting)
	return out

## Called before a card resolves. Returns the combo that fired ({} if none) and remembers this card for the next one.
static func on_cast(p: Player, card_id: String, card: Dictionary) -> Dictionary:
	var el := element_of(card_id)
	if el == "":
		return {}
	var fired := {}
	if p.combo_t > 0.0:
		fired = find(p.combo_el, el)
	if fired.is_empty():
		p.combo_el = el
		p.combo_t = window()
		return {}
	p.combo_el = ""   # a combo is spent: the next one needs a fresh opener
	p.combo_t = 0.0
	var k := scale_for(deck_cards(p, card_id), fired)
	var hits := apply(p, fired, k, card)
	p.last_combo = {"id": String(fired.id), "scale": k, "hits": hits}
	p.feedback.emit(String(fired.name).to_upper(), Color(String(fired.get("color", "#e0d0b0"))), p.global_position + Vector2(0, -40))
	return fired

static func _ahead(p: Player, reach: float) -> Array:
	var out: Array = []
	for e: Enemy in Spells._enemies(p):
		var d := e.global_position - p.global_position
		if d.x * p.facing >= -8.0 and absf(d.y) <= 48.0 and absf(d.x) <= reach:
			out.append(e)
	out.sort_custom(func(x: Enemy, y: Enemy) -> bool: return absf(x.global_position.x - p.global_position.x) < absf(y.global_position.x - p.global_position.x))
	return out

## Applies the bonus. Returns how many foes it hit.
static func apply(p: Player, cb: Dictionary, k: float, _card: Dictionary = {}) -> int:
	var dmg := float(cb.get("damage", 0.0)) * k * p.spell_mult * p.empower_mult()
	var reach := float(cb.get("reach", 96.0))
	match String(cb.id):
		"shatter":
			var foes := _ahead(p, reach)
			if foes.is_empty():
				return 0
			(foes[0] as Enemy).take_hit(dmg, Vector2(p.facing * 40.0, 0), {"poise": 10.0 * k})
			return 1
		"gust":
			var foes2 := _ahead(p, reach * (0.75 + 0.25 * k))
			var burn := maxi(1, roundi(float(cb.get("burn", 2)) * k))
			for e: Enemy in foes2:
				e.take_hit(dmg, Vector2(p.facing * float(cb.get("push", 180.0)) * k, -40.0), {"poise": 6.0, "status": [["burn", 4.0, burn]]})
			return foes2.size()
		"chain":
			var foes3 := _ahead(p, reach)
			if foes3.is_empty():
				return 0
			var jumps := maxi(1, roundi(float(cb.get("jumps", 2)) * k))
			var hit: Array = [foes3[0]]
			var cur: Enemy = foes3[0]
			cur.take_hit(dmg, Vector2.ZERO, {"poise": 6.0})
			for i in jumps:
				var nxt: Enemy = null
				var bd := float(cb.get("jump", 110.0))
				for e2: Enemy in Spells._enemies(p):
					if e2 in hit:
						continue
					var d := e2.global_position.distance_to(cur.global_position)
					if d <= bd:
						bd = d
						nxt = e2
				if nxt == null:
					break
				nxt.take_hit(dmg, Vector2.ZERO, {"poise": 4.0})
				hit.append(nxt)
				cur = nxt
			return hit.size()
	return 0
