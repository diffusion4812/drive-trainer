extends Node3D

@export var millstand: Node3D
@export var deflector: Node3D
@export var motor: Node3D
@export var gearbox: Node3D
@export var coiler: Node3D

@export var strip_layout: StripLayout

var _sim: RollingMillSimulation

var _motor_shaft: RotatingShaft
var _gearbox_input_shaft: RotatingShaft
var _gearbox_output_shaft: RotatingShaft
var _upper_millstand_pivot: RotatingShaft
var _lower_millstand_pivot: RotatingShaft
var _deflector_pivot: RotatingShaft
var _coiler_pivot: RotatingShaft

func _ready() -> void:
	_sim = get_tree().get_first_node_in_group(&"scenario_simulation") as RollingMillSimulation
	if _sim == null:
		push_error("%s requires a RollingMillSimulation in group 'scenario_simulation'" % name)
		set_process(false)
		return

	_sim.strip_layout = strip_layout

	_motor_shaft          = _make_shaft(motor, "Input_Shaft_Pivot", "Motor")
	_gearbox_input_shaft  = _make_shaft(gearbox, "Input_Shaft_Pivot", "Gearbox")
	_gearbox_output_shaft = _make_shaft(gearbox, "Reduced_Output_Pivot", "Gearbox")
	_upper_millstand_pivot = _make_shaft(millstand, "Upper Rotation Pivot", "Millstand")
	_lower_millstand_pivot = _make_shaft(millstand, "Lower Rotation Pivot", "Millstand", Vector3.RIGHT)
	_deflector_pivot      = _make_shaft(deflector, "Rotation Pivot", "Deflector")
	_coiler_pivot         = _make_shaft(coiler, "Rotation Pivot", "Coiler")

	var shafts := [_motor_shaft, _gearbox_input_shaft, _gearbox_output_shaft, _deflector_pivot, _coiler_pivot]
	for shaft in shafts:
		if not shaft.is_valid():
			set_process(false)
			return

func _make_shaft(model: Node3D, pivot_name: String, context: String, p_axis: Vector3 = Vector3.LEFT) -> RotatingShaft:
	return RotatingShaft.new(PivotFinder.find_pivot(model, pivot_name, context), p_axis)

func _process(delta: float) -> void:
	var omega_in: float = _sim.motor.omega_r
	var omega_out: float = _sim.gearbox.get_output_speed(omega_in)

	_motor_shaft.spin(omega_in, delta)
	_gearbox_input_shaft.spin(omega_in, delta)
	_gearbox_output_shaft.spin(omega_out, delta)
	_upper_millstand_pivot.spin(_sim.millstand.omega, delta)
	_lower_millstand_pivot.spin(_sim.millstand.omega, delta)
	_deflector_pivot.spin(_sim.deflector.omega, delta)
	_coiler_pivot.spin(omega_out, delta)

	strip_layout.set_coil_size(_sim.coiler.strip_width, _sim.coiler.get_outer_radius())
	strip_layout.update_visuals(_sim.coiler.strip_thickness, _sim.coiler.strip_width, delta)
