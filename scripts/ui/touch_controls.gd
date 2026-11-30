## On-screen touch buttons for Android. Each TouchScreenButton fires the same input action
## as keyboard/gamepad, so gameplay code has one input path. Left: move pad. Right: verbs.
extends CanvasLayer

const BTN := 34
var _buttons: Array = []
var _tex_cache: Dictionary = {}

func _ready() -> void:
	layer = 50
	_build()
	get_viewport().size_changed.connect(_layout)
	_layout()
	visible = Settings.show_touch_controls

func _tex(col: Color, size: int, round := true) -> Texture2D:
	var key := "%s_%d_%s" % [col.to_html(), size, round]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := (Vector2(x + 0.5, y + 0.5) - c).length()
			var inside := d <= size * 0.5 - 1 if round else true
			if inside:
				var edge := d > size * 0.5 - 3 if round else (x < 2 or y < 2 or x >= size - 2 or y >= size - 2)
				img.set_pixel(x, y, Color(col, 0.85) if edge else Color(col.darkened(0.6), 0.45))
	var t := ImageTexture.create_from_image(img)
	_tex_cache[key] = t
	return t

func _add(action: String, label: String, col: Color, size := BTN) -> TouchScreenButton:
	var b := TouchScreenButton.new()
	b.action = action
	b.texture_normal = _tex(col, size)
	b.texture_pressed = _tex(col.lightened(0.4), size)
	b.passby_press = action.begins_with("move_")
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 8)
	l.size = Vector2(size, size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	add_child(b)
	_buttons.append({"node": b, "action": action})
	return b

func _build() -> void:
	_add("move_left", "<", Color("#c8c8d0"))
	_add("move_right", ">", Color("#c8c8d0"))
	_add("move_up", "^", Color("#c8c8d0"), 26)
	_add("move_down", "v", Color("#c8c8d0"), 26)
	_add("jump", "JUMP", Color("#b9f2c8"), 40)
	_add("light", "HIT", Color("#ffffff"), 38)
	_add("heavy", "HVY", Color("#ffb070"))
	_add("dodge", "DODGE", Color("#9fd6ff"))
	_add("parry", "PARRY", Color("#ffe08a"))
	_add("spell_1", "1", Color("#e8642c"), 28)
	_add("spell_2", "2", Color("#8fd3ff"), 28)
	_add("spell_3", "3", Color("#a98bff"), 28)
	_add("spell_4", "4", Color("#b9f2c8"), 28)
	_add("spell_5", "5", Color("#ffd27a"), 28)
	_add("mine", "DIG", Color("#b0a690"), 26)
	_add("place", "PUT", Color("#9c6b3d"), 26)
	_add("cycle_block", "BLK", Color("#808080"), 22)
	_add("pause", "MENU", Color("#c9a66b"), 28)
	_add("spellbook", "BOOK", Color("#a98bff"), 28)
	_add("interact", "USE", Color("#ffd8a8"), 34)   # shown only next to a bench / door / chest / bed / the Peddler

func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	var pos := {
		"move_left": Vector2(10, vs.y - 52),
		"move_right": Vector2(62, vs.y - 52),
		"move_up": Vector2(40, vs.y - 86),
		"move_down": Vector2(40, vs.y - 30),
		"jump": Vector2(vs.x - 50, vs.y - 50),
		"light": Vector2(vs.x - 94, vs.y - 46),
		"heavy": Vector2(vs.x - 92, vs.y - 88),
		"dodge": Vector2(vs.x - 46, vs.y - 92),
		"parry": Vector2(vs.x - 134, vs.y - 70),
		"spell_1": Vector2(vs.x - 164, vs.y - 104),
		"spell_2": Vector2(vs.x - 134, vs.y - 120),
		"spell_3": Vector2(vs.x - 102, vs.y - 128),
		"spell_4": Vector2(vs.x - 70, vs.y - 130),
		"spell_5": Vector2(vs.x - 38, vs.y - 126),
		"mine": Vector2(vs.x - 32, vs.y - 166),
		"place": Vector2(vs.x - 32, vs.y - 196),
		"cycle_block": Vector2(vs.x - 30, vs.y - 222),
		"pause": Vector2(vs.x - 36, 62),   # under the pack list
		"spellbook": Vector2(vs.x - 70, 62),
		"interact": Vector2(vs.x - 92, vs.y - 176),
	}
	for b in _buttons:
		b.node.position = pos[b.action]

## USE appears only when E would do something here; every button hides while a panel / menu holds the input
## (the panels have their own 40 px targets, and a hidden button can't leak a press into the game).
func _process(_d: float) -> void:
	if not visible:
		return
	var m := get_tree().get_first_node_in_group("main")
	var pl: Player = m.get("player") if m else null
	var locked := pl != null and pl.input_locked
	for b in _buttons:
		var n: TouchScreenButton = b.node
		if b.action == "interact":
			n.visible = not locked and m != null and m.has_method("can_interact") and bool(m.can_interact())
		else:
			n.visible = not locked

func button(action: String) -> TouchScreenButton:
	for b in _buttons:
		if b.action == action:
			return b.node
	return null
