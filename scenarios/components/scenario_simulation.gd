class_name ScenarioSimulation
extends Node

@warning_ignore("unused_signal")
signal stepped(delta: float)
@warning_ignore("unused_signal")
signal before_step(delta: float)

func _enter_tree() -> void:
	add_to_group(&"scenario_simulation")

func get_diagnostics() -> DriveDiagnostics:
	push_error("%s must provide a scenario diagnostic snapshot" % name)
	return null
