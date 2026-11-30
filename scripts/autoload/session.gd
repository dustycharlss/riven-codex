## What the front-end picked for this play session (character + world). Main reads it on start.
extends Node

var character: CharacterData
var world_settings: WorldSettings
var world_save: Dictionary = {}   # loaded world save to replay (optional)
