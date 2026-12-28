## Crafted boss chimes (batch 4): Navechime and Cistern Chime. Used in the matching arena, consumed on a successful
## start or rematch. They do not call a boss from across the world. docs/design/BOSS_02.md
class_name BossSummons
extends RefCounted

const NAVES := "navechime"
const CISTERN := "cistern_chime"
const VAULT := "stillvault_chime"
const ROOT := "roothollow_chime"
const DEEP := "deepvein_chime"
const IDS := [NAVES, CISTERN, VAULT, ROOT, DEEP]
const FIELD := {ROOT: "rootwarden", DEEP: "lodekeeper"}

static func is_chime(id: String) -> bool:
	return id in IDS

static func beaten(ch: CharacterData, boss: String) -> bool:
	if ch == null:
		return false
	return Gear.boss_beaten(ch) if boss == "embercantor" else ch.bosses_beaten.has(boss)

static func try_use(p: Player) -> bool:
	if p == null or p.world == null:
		return false
	var id := String(p.selected_item)
	if not is_chime(id) or int(p.inventory.get(id, 0)) <= 0:
		return false
	var main: Node = p.get_tree().get_first_node_in_group("main")
	var why := ""
	if FIELD.has(id):
		if main == null or main.get("field") == null:
			why = "No answer here"
		else:
			why = main.field.summon_from_chime(String(FIELD[id]))
	elif id == NAVES:
		if main == null or main.arena == null:
			why = "No nave in this world"
		else:
			why = main.arena.summon_from_chime()
	elif id == CISTERN:
		if main == null or main.cistern == null:
			why = "No cistern in this world"
		else:
			why = main.cistern.summon_from_chime()
	else:
		if main == null or main.get("vault") == null or main.vault == null:
			why = "No Stillvault in this world"
		else:
			why = main.vault.summon_from_chime()
	if why != "":
		p.feedback.emit(why, Color8(170, 170, 170), p.global_position + Vector2(0, -26))
		return false
	p.inventory[id] = int(p.inventory[id]) - 1
	if int(p.inventory[id]) <= 0:
		p.inventory.erase(id)
	p.pack()
	return true
