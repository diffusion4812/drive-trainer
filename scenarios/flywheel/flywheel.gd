extends Node3D

const INPUT_PIVOT := "Input_Shaft_Pivot"
const OUTPUT_PIVOT := "Reduced_Output_Pivot"

@export var motor: Node3D
@export var gearbox: Node3D
@export var flywheel: Node3D

var _sim: FlywheelSimulation

var _motor_shaft: RotatingShaft
var _gearbox_input_shaft: RotatingShaft
var _gearbox_output_shaft: RotatingShaft
var _load_shaft: RotatingShaft

func _ready() -> void:
	_sim = get_tree().get_first_node_in_group(&"scenario_simulation") as FlywheelSimulation
	if _sim == null:
		push_error("%s requires a FlywheelSimulation in group 'scenario_simulation'" % name)
		set_process(false)
		return

	_motor_shaft          = _make_shaft(motor, INPUT_PIVOT, "Motor")
	_gearbox_input_shaft  = _make_shaft(gearbox, INPUT_PIVOT, "Gearbox")
	_gearbox_output_shaft = _make_shaft(gearbox, OUTPUT_PIVOT, "Gearbox")
	_load_shaft           = _make_shaft(flywheel, OUTPUT_PIVOT, "Flywheel")

	var shafts := [_motor_shaft, _gearbox_input_shaft, _gearbox_output_shaft, _load_shaft]
	for shaft in shafts:
		if not shaft.is_valid():
			set_process(false)
			return

func _make_shaft(model: Node3D, pivot_name: String, context: String) -> RotatingShaft:
	return RotatingShaft.new(PivotFinder.find_pivot(model, pivot_name, context))

func _process(delta: float) -> void:
	var omega_in: float = _sim.motor.omega_r
	var omega_out: float = _sim.gearbox.get_output_speed(omega_in)

	_motor_shaft.spin(omega_in, delta)
	_gearbox_input_shaft.spin(omega_in, delta)
	_gearbox_output_shaft.spin(omega_out, delta)
	_load_shaft.spin(omega_out, delta)
