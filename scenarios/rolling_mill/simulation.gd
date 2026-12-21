class_name RollingMillSimulation
extends ScenarioSimulation

@export var millstand: Millstand
@export var deflector: Deflector
@export var drive: Drive
@export var motor: Motor
@export var motor_brake: Brake
@export var gearbox: Gearbox
@export var coiler: Coiler

var t_load_raw: float = 0.0
var t_reflected: float = 0.0
var deflector_strip_speed: float = 0.0

var strip_layout: StripLayout
var strip_brake_torque: float = 0.0
var motor_acceleration: float = 0.0

class RollingMillDiagnostics extends DriveDiagnostics:
	var strip_slack_m: float
	var strip_stretch_m: float
	var strip_tension_n: float
	var strip_brake_torque_nm: float
	var mill_speed_m_s: float
	var coil_speed_m_s: float
	## Actual material-balance change from the latest physics step, not a visual estimate.
	var strip_delta_length_m: float
	var mill_speed_rpm: float
	var mill_speed_ref_rpm: float
	var strip_speed_difference_m_s: float
	var coil_radius_m: float
	var coil_diameter_m: float
	var coil_wound_length_m: float
	var strip_state: String

var _diagnostics := RollingMillDiagnostics.new()

func get_diagnostics() -> DriveDiagnostics:
	_diagnostics.update(drive, motor, gearbox, t_load_raw, t_reflected, motor_acceleration)
	_diagnostics.strip_slack_m = strip_layout.slack_length
	_diagnostics.strip_stretch_m = strip_layout.stretch_length
	_diagnostics.strip_tension_n = strip_layout.tension_force
	_diagnostics.strip_brake_torque_nm = strip_brake_torque
	_diagnostics.mill_speed_m_s = millstand.get_strip_speed()
	_diagnostics.coil_speed_m_s = coiler.get_strip_speed()
	_diagnostics.strip_delta_length_m = strip_layout.delta_strip_length
	_diagnostics.mill_speed_rpm = millstand.omega * 60.0 / TAU
	_diagnostics.mill_speed_ref_rpm = millstand.speed_ref_rpm
	_diagnostics.strip_speed_difference_m_s = _diagnostics.mill_speed_m_s - _diagnostics.coil_speed_m_s
	_diagnostics.coil_radius_m = coiler.get_outer_radius()
	_diagnostics.coil_diameter_m = 2.0 * _diagnostics.coil_radius_m
	_diagnostics.coil_wound_length_m = coiler.wound_length
	_diagnostics.strip_state = "Slack" if strip_layout.slack_length > 0.0 \
			else ("Stretched" if strip_layout.stretch_length > 0.0 else "Taut")
	return _diagnostics

func _ready() -> void:
	var drive_store: SimMemory = SimHub.get_store(&"Drive")
	var motor_store: SimMemory = SimHub.get_store(&"Motor")
	var motor_brake_store: SimMemory = SimHub.get_store(&"Motor Brake")
	var gearbox_store: SimMemory = SimHub.get_store(&"Gearbox")
	var load_store: SimMemory = SimHub.get_store(&"Load")
	var rolling_mill_store: SimMemory = SimHub.get_store(&"Rolling Mill")

	# Drive
	drive_store.bind_property("Interface.State", drive, &"state")
	drive_store.bind_property("Interface.SpdRef", drive, &"speed_ref_rpm")
	drive_store.bind_property("Interface.AddTrq", drive, &"torque_ref_nm")
	drive_store.bind_property("Interface.SPCTrqLimPos", drive, &"spc_trqlim_p")
	drive_store.bind_property("Interface.SPCTrqLimNeg", drive, &"spc_trqlim_n")
	drive_store.bind_property("Config.SpeedKp", drive, &"speed_kp")
	drive_store.bind_property("Config.SpeedKi", drive, &"speed_ki")
	drive_store.bind_property("Config.SpeedRamp", drive, &"accel_ramp_rpm_s")
	drive_store.bind_property("Config.MaxCurrent", drive, &"max_current_a")

	# Motor
	motor_store.bind_property("Config.RatedTorque", motor, &"rated_torque_nm")
	motor_store.bind_property("Config.PolePairs", motor, &"pole_pairs")
	motor_store.bind_property("Config.MagInd", motor, &"lm")
	motor_store.bind_property("Config.MagCurr", motor, &"id_rated")
	motor_store.bind_property("Config.Inertia", motor, &"inertia")
	motor_store.bind_property("Config.Friction", motor, &"friction")

	# Motor brake
	motor_brake_store.bind_property("Interface.AppliedLevel", motor_brake, &"level")
	motor_brake_store.bind_property("Config.RatedTorque", motor_brake, &"max_torque_nm")
	motor_brake_store.bind_property("Config.ApplyRate", motor_brake, &"apply_rate")
	motor_brake_store.bind_property("Config.ReleaseRate", motor_brake, &"release_rate")
	motor_brake_store.bind_property("Config.StandstillDeadband", motor_brake, &"omega_0")

	# Gearbox
	gearbox_store.bind_property("Config.Ratio", gearbox, &"ratio")
	gearbox_store.bind_property("Config.Efficiency", gearbox, &"efficiency")

	# Load (coiler): base inertia only, the coil inertia is added by the coiler itself
	load_store.bind_property("Config.Inertia", coiler, &"base_inertia")
	load_store.bind_property("Config.Friction", coiler, &"friction")

	# Rolling mill
	rolling_mill_store.bind_property("Interface.SpdRef", millstand, &"speed_ref_rpm")
	rolling_mill_store.bind_property("Config.AccRef", millstand, &"accel_rpm_s")
	rolling_mill_store.bind_property("Config.ForwardSlip", millstand, &"forward_slip")
	rolling_mill_store.bind_property("Config.StripThickness", coiler, &"strip_thickness")
	rolling_mill_store.bind_property("Config.StripWidth", coiler, &"strip_width")

	# Derived value: must come AFTER all motor properties have been applied
	motor_store.tag_changed.connect(_update_torque_constant)
	_update_torque_constant()

func _update_torque_constant(_path: String = "", _value: Variant = null) -> void:
	SimHub.get_store(&"Drive").set_value("Config.TorqueConstant", drive.kt)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(strip_layout):
		push_error("%s requires a StripLayout from the rolling mill model" % name)
		set_physics_process(false)
		return
	if delta <= 0.0:
		return
	before_step.emit(delta)
	var previous_motor_speed := motor.omega_r

	# 1. Inertia felt at the motor shaft (includes the growing coil)
	var reflected_j = gearbox.get_reflected_inertia(coiler.inertia)

	# 2. Pass it to the motor
	motor.update_system_physics(reflected_j)

	# 3. Advance brake ramps
	motor_brake.step(delta)

	# 4. Torques
	var out_speed = gearbox.get_output_speed(motor.omega_r)
	t_load_raw = coiler.get_torque(out_speed)
	t_reflected = gearbox.get_reflected_torque(t_load_raw, motor.omega_r) \
			+ motor_brake.get_torque(motor.omega_r)

	# 5. Step the drive and motor
	drive.step(motor.get_speed_rpm(), delta)
	motor.set_load_torque(t_reflected)
	motor.step(drive.iq_output, delta)

	# 6. Strip line
	millstand.step(delta)
	# Use the newly integrated speed, not the previous tick's gearbox output.
	out_speed = gearbox.get_output_speed(motor.omega_r)
	var radius := coiler.get_outer_radius()
	var mill_speed := millstand.get_strip_speed()
	var coil_speed: float = out_speed * radius
	strip_layout.set_speeds(mill_speed, coil_speed)
	var effective_mass: float = motor.total_system_inertia \
			* (gearbox.ratio / radius) ** 2 * gearbox.efficiency
	var length_change := strip_layout.step(delta, effective_mass)
	var damped_coil_speed := mill_speed - length_change / delta
	strip_brake_torque = 0.0
	if strip_layout.tension_force > 0.0:
		var damped_out_speed := damped_coil_speed / radius
		var damped_motor_speed: float = damped_out_speed * gearbox.ratio
		var reaction: float = (motor.omega_r - damped_motor_speed) \
				* motor.total_system_inertia / delta
		strip_brake_torque = reaction * gearbox.ratio * gearbox.efficiency
		t_load_raw += strip_brake_torque
		t_reflected += reaction
		motor.set_load_torque(t_reflected)
		motor.omega_r = damped_motor_speed
		out_speed = damped_out_speed
	coiler.step(out_speed, delta)
	motor_acceleration = (motor.omega_r - previous_motor_speed) / delta
	deflector_strip_speed = 0.5 * (millstand.get_strip_speed() + coiler.get_strip_speed())
	deflector.step(deflector_strip_speed, delta)
	stepped.emit(delta)
