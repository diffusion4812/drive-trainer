class_name ScenarioSignalDefinition
extends Resource

## Public signal name and source field in the scenario's diagnostic snapshot.
@export var diagnostic: StringName
@export var unit: String
@export_multiline var description: String
@export var automation_available: bool = true
