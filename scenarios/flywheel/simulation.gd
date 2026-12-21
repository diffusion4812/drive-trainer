class_name FlywheelSimulation
extends ScenarioSimulation

@export var drive: Drive
@export var motor: Motor
@export var motor_brake: Brake
@export var gearbox: Gearbox
@export var rotational_load: RotationalLoad 
@export var load_brake: Brake

var t_load_raw: float = 0.0
var t_reflected: float = 0.0
var motor_acceleration: float = 0.0
var _diagnostics := DriveDiagnostics.new()

func get_diagnostics() -> DriveDiagnostics:
	_diagnostics.update(drive, motor, gearbox, t_load_raw, t_reflected, motor_acceleration)
	return _diagnostics

func _ready() -> void:
	var drive_store: SimMemory = SimHub.get_store(&"Drive")
	var motor_store: SimMemory = SimHub.get_store(&"Motor")
	var motor_brake_store: SimMemory = SimHub.get_store(&"Motor Brake")
	var gearbox_store: SimMemory = SimHub.get_store(&"Gearbox")
	var load_store: SimMemory = SimHub.get_store(&"Load")
	var load_brake_store: SimMemory = SimHub.get_store(&"Load Brake")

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

	# _motor Brake
	motor_brake_store.bind_property("Interface.AppliedLevel", motor_brake, &"level")
	motor_brake_store.bind_property("Config.RatedTorque", motor_brake, &"max_torque_nm")
	motor_brake_store.bind_property("Config.ApplyRate", motor_brake, &"apply_rate")
	motor_brake_store.bind_property("Config.ReleaseRate", motor_brake, &"release_rate")
	motor_brake_store.bind_property("Config.StandstillDeadband", motor_brake, &"omega_0")

	# Gearbox
	gearbox_store.bind_property("Config.Ratio", gearbox, &"ratio")
	gearbox_store.bind_property("Config.Efficiency", gearbox, &"efficiency")

	# Load
	load_store.bind_property("Config.Inertia", rotational_load, &"inertia")
	load_store.bind_property("Config.Friction", rotational_load, &"friction")

	# Load Brake
	load_brake_store.bind_property("Interface.AppliedLevel", load_brake, &"level")
	load_brake_store.bind_property("Config.RatedTorque", load_brake, &"max_torque_nm")
	load_brake_store.bind_property("Config.ApplyRate", load_brake, &"apply_rate")
	load_brake_store.bind_property("Config.ReleaseRate", load_brake, &"release_rate")
	load_brake_store.bind_property("Config.StandstillDeadband", load_brake, &"omega_0")

	# Derived value: must come AFTER all motor properties have been applied
	motor_store.tag_changed.connect(_update_torque_constant)
	_update_torque_constant()

func _update_torque_constant(_path: String = "", _value: Variant = null) -> void:
	SimHub.get_store(&"Drive").set_value("Config.TorqueConstant", drive.kt)

func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	before_step.emit(delta)
	var previous_motor_speed := motor.omega_r
	# 1. Calculate how much inertia is "felt" at the motor shaft
	var reflected_j = gearbox.get_reflected_inertia(rotational_load.inertia)

	# 2. Pass that value to the motor
	motor.update_system_physics(reflected_j)

	# 3. Advance brake ramps
	motor_brake.step(delta)
	load_brake.step(delta)

	# 4. Calculate torques
	var out_speed = gearbox.get_output_speed(motor.omega_r)
	t_load_raw = rotational_load.get_torque(out_speed) + load_brake.get_torque(out_speed)
	t_reflected = gearbox.get_reflected_torque(t_load_raw, motor.omega_r) + motor_brake.get_torque(motor.omega_r)

	# 5. Step the simulation
	drive.step(motor.get_speed_rpm(), delta)
	motor.set_load_torque(t_reflected)
	motor.step(drive.iq_output, delta)
	motor_acceleration = (motor.omega_r - previous_motor_speed) / delta
	stepped.emit(delta)
