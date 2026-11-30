extends SceneTree
func _process(_d):
	var th: Theme = load("res://scripts/ui/ui_kit.gd").make_theme()
	var n := 0; var bad := 0
	for t in ["Button","PrimaryButton","SelectedButton","OptionButton","CheckBox","LineEdit","Panel","PanelContainer","InsetPanel","VScrollBar"]:
		for s in th.get_stylebox_list(t):
			var sb = th.get_stylebox(s, t); n += 1
			if sb is StyleBoxTexture and sb.texture == null: bad += 1; print("MISSING ", t, " ", s)
	for i in ["checked","unchecked","checked_disabled","unchecked_disabled"]:
		if th.get_icon(i, "CheckBox") == null: bad += 1
	var names := DirAccess.get_files_at("res://assets/ui/"); var tex := 0
	for f in names:
		if f.ends_with(".png"):
			var t2 = load("res://assets/ui/" + f); if t2 == null: bad += 1; print("LOADFAIL ", f)
			else: tex += 1
	for d in ["res://assets/icons/","res://assets/cards/frames/","res://assets/cards/chips/","res://assets/cards/art/","res://assets/cards/badges/"]:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".png"):
				if load(d + f) == null: bad += 1; print("LOADFAIL ", d, f)
				else: tex += 1
	print("SKIN CHECK styleboxes=", n, " textures=", tex, " bad=", bad)
	quit(0 if bad == 0 else 1)
	return true
