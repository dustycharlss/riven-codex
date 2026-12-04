## One-line, steady danger preview for World Create (batch 3). Plain text, no motion.
class_name FeltDanger
extends RefCounted

static func line(settings: WorldSettings, difficulty := "standard") -> String:
	if settings == null:
		return ""
	var diffs: Dictionary = GameData.difficulties
	var dlab := "Standard"
	var incoming := 1.0
	if diffs.has(difficulty):
		var dd: Dictionary = diffs[difficulty]
		dlab = String(dd.get("label", difficulty.capitalize()))
		incoming = float(dd.get("incoming_damage", 1.0))
	var tlab := String(WorldSettings.TIER_NAMES[settings.tier])
	var mult := incoming * settings.tier_damage_mult()
	var hit := "hits land at their base" if absf(mult - 1.0) < 0.05 else "hits land at about %.1f× a Settled/Standard blow" % (round(mult * 10.0) / 10.0)
	var raid := "Raids are off."
	if settings.raids_enabled():
		raid = "Raids are frequent." if settings.raid_frequency >= 1.5 else "House raids are on."
	var extra := ""
	if settings.enemy_spawn_rate <= 0.05:
		extra += " Roaming foes are off."
	elif settings.enemy_spawn_rate >= 1.5:
		extra += " Roaming foes are thick."
	if int(settings.get("cinderblight")) > 0:
		extra += " Cinderblight is seeded."
	return "%s in a %s world: %s. %s%s" % [dlab, tlab, hit, raid, extra]
