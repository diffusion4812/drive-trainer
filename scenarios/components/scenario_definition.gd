class_name ScenarioDefinition
extends Resource

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var thumbnail: Texture2D

@export_group("Scenes")
@export_file("*.tscn") var simulation_path: String  # -> SimRoot
@export_file("*.tscn") var model_3d_path: String    # -> Model3DHost
@export_file("*.tscn") var drive_state_path: String # -> DriveStateHost
@export var settings_tabs: Array[SettingsTabEntry] = []

@export_group("Stores")
@export var stores: Array[StoreDefinition] = []
