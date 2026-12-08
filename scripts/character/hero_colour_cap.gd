class_name HeroColourCap
## Riven 2x (Squid): keeps every hero loadout at <= 12 colours on screen (style guide budget).
## Call once whenever the outfit / gear / palettes change, BEFORE pushing the stops into the palette-swap shaders.
## layers: Array of {"layer": String (e.g. "cape_back"), "variant": String, "stops": Array[Color] (4)} in draw order.
## Returns the same Array with "stops" replaced where needed. Base outfits (<= 12 already) are returned unchanged.
## Rule: colours in use = the stops each layer really uses (index budget below). While > 12, the colour of an EXTRA layer
## (accent, pack, headwear, cape, facial hair - in that order), used only by extra layers, that is closest to another colour
## in use is merged into it. Base layers keep their own stops.

const MAX_COLOURS := 12
const EXTRA_ORDER := ["accent", "pack", "headwear", "cape_back", "cape_front", "facial_hair"]
const KEEP3 := ["ashiron_body", "ashiron_legs", "ashiron_helm", "miners_lamp_cap"]

static func used_idx(layer: String, variant: String) -> Array:
	if variant in KEEP3:
		return [0, 1, 2, 3]
	if layer == "eyes" or layer == "accent":
		return [0, 2]
	return [0, 1, 2]

static func _key(c: Color) -> int:
	return c.r8 * 65536 + c.g8 * 256 + c.b8

static func _dist(a: Color, b: Color) -> float:
	var dr := float(a.r8 - b.r8)
	var dg := float(a.g8 - b.g8) * 1.3
	var db := float(a.b8 - b.b8) * 0.8
	return dr * dr + dg * dg + db * db

static func cap(layers: Array) -> Array:
	var out: Array = []
	for l: Dictionary in layers:
		var d := l.duplicate()
		d["stops"] = (l["stops"] as Array).duplicate()
		out.append(d)
	if out.is_empty():
		return out
	var ink_key := _key(out[0]["stops"][0])
	for _guard in 64:
		var used := {}   # key -> Array of [layer index, stop index]
		var col := {}    # key -> Color
		for k in out.size():
			var l: Dictionary = out[k]
			for i in used_idx(String(l["layer"]), String(l["variant"])):
				var c: Color = l["stops"][i]
				var kk := _key(c)
				if not used.has(kk):
					used[kk] = []
					col[kk] = c
				used[kk].append([k, i])
		if used.size() <= MAX_COLOURS:
			break
		var best_d := INF
		var best_c := -1
		var best_t := -1
		for slot: String in EXTRA_ORDER:
			for c: int in used:
				if c == ink_key:
					continue
				var has := false
				var only_extra := true
				for p: Array in used[c]:
					var ln := String(out[p[0]]["layer"])
					if ln == slot:
						has = true
					if not (ln in EXTRA_ORDER):
						only_extra = false
				if not has or not only_extra:   # never recolour a base layer
					continue
				for t: int in used:
					if t == c:
						continue
					var d := _dist(col[c], col[t])
					if d < best_d:
						best_d = d
						best_c = c
						best_t = t
			if best_c != -1:
				break
		if best_c == -1:
			for c: int in used:
				if c == ink_key:
					continue
				for t: int in used:
					if t != c:
						var d2 := _dist(col[c], col[t])
						if d2 < best_d:
							best_d = d2
							best_c = c
							best_t = t
		if best_c == -1:
			break
		for p: Array in used[best_c]:
			out[p[0]]["stops"][p[1]] = col[best_t]
	return out
