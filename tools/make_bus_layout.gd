extends SceneTree
func _init() -> void:
	for spec in [["SFX", "Master"], ["Combat", "SFX"], ["Tells", "Combat"], ["Spells", "SFX"], ["Foley", "SFX"], ["Voice", "SFX"], ["Boss", "SFX"], ["UI", "Master"], ["Ambience", "Master"]]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, spec[0])
		AudioServer.set_bus_send(i, spec[1])
	print(ResourceSaver.save(AudioServer.generate_bus_layout(), "res://default_bus_layout.tres"))
	quit()
