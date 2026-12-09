# res://scenarios/scenario_registry.gd
class_name ScenarioRegistry
extends RefCounted

const DEFINITIONS: Array[ScenarioDefinition] = [
	preload("res://scenarios/flywheel/flywheel.tres"),
	preload("res://scenarios/rolling_mill/rolling_mill.tres"),
]

static func get_by_id(id: StringName) -> ScenarioDefinition:
	for def in DEFINITIONS:
		if def.id == id:
			return def
	return null
