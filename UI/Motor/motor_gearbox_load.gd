extends Node3D

var motor_speed: float = 0.0
var load_speed: float = 0.0
var gear_ratio: float = 1.0

var input_shaft_pivot: Node3D
var output_shaft_pivot: Node3D


func _ready() -> void:
	input_shaft_pivot = find_child(
		"Input_Shaft_Pivot",
		true,
		false
	) as Node3D

	output_shaft_pivot = find_child(
		"Reduced_Output_Pivot",
		true,
		false
	) as Node3D

	if input_shaft_pivot == null:
		push_error("Input_Shaft_Pivot was not found inside the GLB instance.")
	if output_shaft_pivot == null:
		push_error("Reduced_Output_Pivot was not found inside the GLB instance.")


func _process(delta: float) -> void:
	if input_shaft_pivot != null:
		input_shaft_pivot.rotate_object_local(
			Vector3.RIGHT,
			motor_speed * delta
		)

	if output_shaft_pivot != null:
		output_shaft_pivot.rotate_object_local(
			Vector3.RIGHT,
			load_speed * delta
		)
