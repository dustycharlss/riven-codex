# Headless compile check for every .gdshader (canvas_item + spatial).
# Usage: godot --headless --path . --script res://tools/_compile_shaders.gd
extends SceneTree

func _initialize() -> void:
	var paths := _find("res://", "gdshader")
	paths.sort()
	for path in paths:
		print("compiling ", path)
		var shader := load(path) as Shader
		if shader == null:
			push_error("Shader compilation failed: null shader at " + path)
			quit(1)
			return
		shader.get_shader_uniform_list()
	print("Compiled %d shaders" % paths.size())
	quit(0)

func _find(dir: String, ext: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == ext:
			found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			found.append_array(_find(dir.path_join(sub), ext))
	return found
