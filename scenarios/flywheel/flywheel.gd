extends Node3D

# ── Runtime state ──────────────────────────────────────────────────────────
var _sim: FlywheelSimulation
var motor_speed: float = 0.0
var load_speed: float = 0.0
var gear_ratio: float = 1.0

@export var motor: Node3D
var motor_shaft_pivot

@export var gearbox: Node3D
var gearbox_input_shaft_pivot
var gearbox_output_shaft_pivot

@export var flywheel: Node3D
var load_shaft_pivot

func _find_motor_pivot() -> void:
	motor_shaft_pivot = motor.find_child(
		"Input_Shaft_Pivot",
		true,
		false
	) as Node3D

	if motor_shaft_pivot == null:
		push_error("Reduced_Output_Pivot was not found inside the motor GLB instance.")
		set_process(false)

func _find_gearbox_pivots() -> void:
	gearbox_input_shaft_pivot = gearbox.find_child(
		"Input_Shaft_Pivot",
		true,
		false
	) as Node3D

	gearbox_output_shaft_pivot = gearbox.find_child(
		"Reduced_Output_Pivot",
		true,
		false
	) as Node3D

	if gearbox_input_shaft_pivot == null:
		push_error("Input_Shaft_Pivot was not found inside the gearbox GLB instance.")
		set_process(false)
	if gearbox_output_shaft_pivot == null:
		push_error("Reduced_Output_Pivot was not found inside the gearbox GLB instance.")
		set_process(false)

func _find_load_pivot() -> void:
	load_shaft_pivot = flywheel.find_child(
		"Reduced_Output_Pivot",
		true,
		false
	) as Node3D

	if load_shaft_pivot == null:
		push_error("Reduced_Output_Pivot was not found inside the load GLB instance.")
		set_process(false)
	

func _ready() -> void:
	_sim = get_tree().get_first_node_in_group(&"scenario_simulation") as FlywheelSimulation
	if _sim == null:
		push_error("%s requires a FlywheelSimulation in group 'scenario_simulation'" % name)
		set_process(false)
		return

	_find_motor_pivot()
	_find_gearbox_pivots()
	_find_load_pivot()

func _process(delta: float) -> void:
	motor_shaft_pivot.rotate_object_local(
		Vector3.RIGHT,
		_sim.motor.omega_r * delta
	)

	gearbox_input_shaft_pivot.rotate_object_local(
		Vector3.RIGHT,
		_sim.motor.omega_r * delta
	)

	gearbox_output_shaft_pivot.rotate_object_local(
		Vector3.RIGHT,
		_sim.gearbox.get_output_speed(_sim.motor.omega_r) * delta
	)

	load_shaft_pivot.rotate_object_local(
		Vector3.RIGHT,
		_sim.gearbox.get_output_speed(_sim.motor.omega_r) * delta
	)
