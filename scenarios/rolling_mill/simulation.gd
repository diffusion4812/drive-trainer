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

func _ready() -> void:
	var drive_store := SimHub.get_store(&"Drive")
	var motor_store := SimHub.get_store(&"Motor")
	var motor_brake_store := SimHub.get_store(&"Motor Brake")
	var gearbox_store := SimHub.get_store(&"Gearbox")
	var load_store := SimHub.get_store(&"Load")
	var mill_store := SimHub.get_store(&"Mill Stand")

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

	# Mill stand (tag names are assumptions, adapt to your store)
	mill_store.bind_property("Interface.SpdRef", millstand, &"speed_ref_rpm")
	mill_store.bind_property("Config.Ramp", millstand, &"accel_rpm_s")
	mill_store.bind_property("Config.ForwardSlip", millstand, &"forward_slip")

	# Derived value: must come AFTER all motor properties have been applied
	motor_store.tag_changed.connect(_update_torque_constant)
	_update_torque_constant()

func _update_torque_constant(_path: String = "", _value: Variant = null) -> void:
	SimHub.get_store(&"Drive").set_value("Config.TorqueConstant", drive.kt)

func _physics_process(delta: float) -> void:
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
	coiler.step(out_speed, delta)
	deflector_strip_speed = 0.5 * (millstand.get_strip_speed() + coiler.get_strip_speed())
	deflector.step(deflector_strip_speed, delta)
