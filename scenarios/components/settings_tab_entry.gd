class_name SettingsTabEntry
extends Resource

@export_file("*.tscn") var scene_path: String
@export var title: String = ""        # Empty = use the node name
@export var advanced: bool = false
@export var default: bool = false
