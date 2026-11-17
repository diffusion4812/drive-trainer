extends Node

@export var plc: Automation
@export var memory: SimMemory

@export var _drive: Drive
@export var _motor: Motor
@export var _motor_brake: Brake
@export var _gearbox: Gearbox
@export var _load: Load
@export var _load_brake: Brake

@export var plot: LivePlot
@export var plot_pause_button: Button
var plot_paused := false
@export var signal_list: LivePlotSignalList

@export var sim_pause_button: Button
var sim_paused: bool = false
@export var sim_step_button: Button
var stepping: bool = false

@export var diagram: Control
@export var visuals: Node3D

# Unit factors, see "Units to verify" below
const RAD_S_TO_RPM := 60.0 / TAU

var _t_load_raw := 0.0
var _t_reflected := 0.0

func _ready():
	_drive.command_run()
	plot.add_signal("Reference Speed", Color.DARK_RED)
	plot.add_signal("Reference Speed (Ramped)", Color.CORNFLOWER_BLUE)
	plot.add_signal("Actual Speed", Color.LIGHT_BLUE)
	plot.add_signal("Actual Current", Color.DARK_MAGENTA)
	plot.add_signal("Actual Torque", Color.GREEN)
	plot.add_signal("SPC Positive Limit", Color.YELLOW)
	plot.add_signal("SPC Negative Limit", Color.DARK_ORANGE)
	plot.add_signal("Brake Torque", Color.ORANGE)

	if plot_pause_button != null:
		plot_pause_button.toggle_mode = true
		plot_pause_button.toggled.connect(set_plot_paused)
	set_plot_paused(false)
	
	if sim_pause_button != null:
		sim_pause_button.toggle_mode = true
		sim_pause_button.toggled.connect(set_sim_paused)
	set_sim_paused(false)
	if sim_step_button != null:
		sim_step_button.pressed.connect(func() -> void: stepping = true)
	
	_wire_model()

func _wire_model() -> void:
	var _drive_store := SimHub.get_store(&"Drive")
	var _motor_store := SimHub.get_store(&"Motor")
	var _motor_brake_store := SimHub.get_store(&"Motor Brake")
	var gearbox_store := SimHub.get_store(&"Gearbox")
	var load_store := SimHub.get_store(&"Load")
	var load_brake_store := SimHub.get_store(&"Load Brake")

	# Drive
	_drive_store.bind_property("Interface.SpdRef", _drive, &"speed_ref_rpm")
	_drive_store.bind_property("Interface.AddTrq", _drive, &"torque_ref_nm")
	_drive_store.bind_property("Interface.SPCTrqLimPos", _drive, &"spc_trqlim_p")
	_drive_store.bind_property("Interface.SPCTrqLimNeg", _drive, &"spc_trqlim_n")
	_drive_store.bind_property("Config.SpeedKp", _drive, &"speed_kp")
	_drive_store.bind_property("Config.SpeedKi", _drive, &"speed_ki")
	_drive_store.bind_property("Config.SpeedRamp", _drive, &"accel_ramp_rpm_s")
	_drive_store.bind_property("Config.MaxCurrent", _drive, &"max_current_a")

	# Motor
	_motor_store.bind_property("Config.RatedTorque", _motor, &"rated_torque_nm")
	_motor_store.bind_property("Config.PolePairs", _motor, &"pole_pairs")
	_motor_store.bind_property("Config.MagInd", _motor, &"lm")
	_motor_store.bind_property("Config.MagCurr", _motor, &"id_rated")
	_motor_store.bind_property("Config.Inertia", _motor, &"inertia")
	_motor_store.bind_property("Config.Friction", _motor, &"friction")

	# _motor Brake
	_motor_brake_store.bind_property("Interface.AppliedLevel", _motor_brake, &"level")
	_motor_brake_store.bind_property("Config.RatedTorque", _motor_brake, &"max_torque_nm")
	_motor_brake_store.bind_property("Config.ApplyRate", _motor_brake, &"apply_rate")
	_motor_brake_store.bind_property("Config.ReleaseRate", _motor_brake, &"release_rate")
	_motor_brake_store.bind_property("Config.StandstillDeadband", _motor_brake, &"omega_0")

	# Gearbox
	gearbox_store.bind_property("Config.Ratio", _gearbox, &"ratio")
	gearbox_store.bind_property("Config.Efficiency", _gearbox, &"efficiency")

	# Load
	load_store.bind_property("Config.Inertia", _load, &"inertia")
	load_store.bind_property("Config.Friction", _load, &"friction")

	# Load Brake
	load_brake_store.bind_property("Interface.AppliedLevel", _load_brake, &"level")
	load_brake_store.bind_property("Config.RatedTorque", _load_brake, &"max_torque_nm")
	load_brake_store.bind_property("Config.ApplyRate", _load_brake, &"apply_rate")
	load_brake_store.bind_property("Config.ReleaseRate", _load_brake, &"release_rate")
	load_brake_store.bind_property("Config.StandstillDeadband", _load_brake, &"omega_0")

	# Derived value: must come AFTER all motor properties have been applied
	_motor_store.tag_changed.connect(_update_torque_constant)
	_update_torque_constant()

func _update_torque_constant(_path: String = "", _value: Variant = null) -> void:
	SimHub.get_store(&"Drive").set_value("Config.TorqueConstant", _drive.kt)

func set_plot_paused(value: bool) -> void:
	plot_paused = value
	if plot_pause_button != null:
		plot_pause_button.set_pressed_no_signal(value)
		plot_pause_button.text = "Resume" if value else "Pause"

func set_sim_paused(value: bool) -> void:
	sim_paused = value
	if sim_pause_button != null:
		sim_pause_button.set_pressed_no_signal(value)
		sim_pause_button.text = "Resume" if value else "Pause"
	if sim_step_button != null:
		sim_step_button.disabled = not sim_paused

func _physics_process(dt: float) -> void:
	if not sim_paused or stepping:
		# 1. Calculate how much inertia is "felt" at the motor shaft
		var reflected_j = _gearbox.get_reflected_inertia(_load.inertia)

		# 2. Pass that value to the motor
		_motor.update_system_physics(reflected_j)

		# 3. Advance brake ramps (only while the sim is running)
		_motor_brake.step(dt)
		_load_brake.step(dt)

		# 4. Calculate torques
		var out_speed = _gearbox.get_output_speed(_motor.omega_r)
		var t_load_raw = _load.get_torque(out_speed) + _load_brake.get_torque(out_speed)
		var t_reflected = _gearbox.get_reflected_torque(t_load_raw, _motor.omega_r)
		t_reflected += _motor_brake.get_torque(_motor.omega_r)
		_t_load_raw = t_load_raw
		_t_reflected = t_reflected

		# 5. Step the simulation
		_drive.step(_motor.get_speed_rpm(), dt)
		_motor.set_load_torque(t_reflected)
		_motor.step(_drive.iq_output, dt)

	stepping = false

func _process(_dt):
	if not plot_paused:
		_push_plot_data()

	visuals.motor_speed = _motor.omega_r
	visuals.load_speed  = _gearbox.get_output_speed(_motor.omega_r)
	visuals.gear_ratio  = _gearbox.ratio

	_update_diagram()

func _push_plot_data() -> void:
	plot.push_data("Reference Speed", _drive.speed_ref_rpm)
	plot.push_data("Reference Speed (Ramped)", _drive.ramped_ref_rpm)
	plot.push_data("Actual Speed", _motor.get_speed_rpm())
	plot.push_data("Actual Current", _drive.iq_output)
	plot.push_data("Actual Torque", _motor.electromagnetic_torque)
	plot.push_data("SPC Positive Limit", _drive.spc_trqlim_p)
	plot.push_data("SPC Negative Limit", _drive.spc_trqlim_n)

func _update_diagram() -> void:
	if diagram == null:
		return

	diagram.refresh({
		# Static parameters
		"ramp_rpm_s":      _drive.accel_ramp_rpm_s,
		"current_limit_a": _drive.max_current_a,

		# Speeds (rpm)
		"speed_ref":    _drive.speed_ref_rpm,
		"speed_ramped": _drive.ramped_ref_rpm,
		"speed_act":    _motor.get_speed_rpm(),
		"speed_error":  _drive.diag_error_rpm,

		# Speed controller path (Nm), straight from the _drive diagnostics
		"spc_nm_p":   _drive.diag_trq_p,
		"spc_nm_i":   _drive.diag_trq_i,
		"spc_nm_sum": _drive.diag_trq_pi_raw,
		"spc_nm_lim": _drive.diag_trq_pi_limited,
		"integrator_clamped": _drive.diag_integrator_clamped,

		# Current path (A)
		"iq_sum": _drive.diag_iq_cmd,
		"iq_out": _drive.diag_iq_out,   # final current reference

		# Torques (Nm)
		"spc_limit_p_nm":      _drive.spc_trqlim_p,
		"spc_limit_n_nm":      _drive.spc_trqlim_n,
		"add_torque_nm":       _drive.torque_ref_nm,
		"torque_ref_sum":      _drive.diag_trq_pi_limited + _drive.torque_ref_nm,   # see note 1
		"motor_torque_nm":     _motor.electromagnetic_torque,
		"load_torque_refl_nm": _t_reflected,
		"load_torque_nm":      _t_load_raw,

		# Load side
		"load_speed_rpm": _gearbox.get_output_speed(_motor.omega_r) * RAD_S_TO_RPM,
		"gear_ratio":     _gearbox.ratio,
	})
