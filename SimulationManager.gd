extends Node


@export var plc: Automation
@export var memory: SimMemory

@export var drive: Drive
@export var motor: Motor
@export var gearbox: Gearbox
@export var load: Load
@export var brake: Brake
@export var brake_slider: VSlider

@export var plot: LivePlot
@export var plot_pause_button: Button
var plot_paused := false
@export var signal_list: LivePlotSignalList

@export var diagram: Control
@export var visuals: Node3D

# Unit factors, see "Units to verify" below
const TRQ_TO_NM := 1.0          # manager-internal torque unit -> Nm (motor, load, limits)
const RAD_S_TO_RPM := 60.0 / TAU

var _t_load_raw := 0.0
var _t_reflected := 0.0

func _ready():
	drive.command_run()
	plot.add_signal("Reference Speed", Color.DARK_RED)
	plot.add_signal("Reference Speed (Ramped)", Color.CORNFLOWER_BLUE)
	plot.add_signal("Actual Speed", Color.LIGHT_BLUE)
	plot.add_signal("Actual Current", Color.DARK_MAGENTA)
	plot.add_signal("Actual Torque", Color.GREEN)
	plot.add_signal("SPC Positive Limit", Color.YELLOW)
	plot.add_signal("SPC Negative Limit", Color.DARK_ORANGE)
	plot.add_signal("Brake Torque", Color.ORANGE)
	if brake_slider != null:
		brake_slider.value_changed.connect(_on_brake_slider_changed)
		_on_brake_slider_changed(brake_slider.value)
	if plot_pause_button != null:
		plot_pause_button.toggle_mode = true
		plot_pause_button.toggled.connect(set_plot_paused)
	set_plot_paused(false)

func set_plot_paused(value: bool) -> void:
	plot_paused = value
	if plot_pause_button != null:
		plot_pause_button.set_pressed_no_signal(value)   # keeps button and hotkey in sync
		plot_pause_button.text = "Resume" if value else "Pause"

func _physics_process(dt: float) -> void:
	# 1. Calculate how much inertia is "felt" at the motor shaft
	var reflected_j = gearbox.get_reflected_inertia(load.inertia)
	
	# 2. Pass that value to the motor
	motor.update_system_physics(reflected_j)
	
	# 3. Calculate torque as usual
	var out_speed = gearbox.get_output_speed(motor.omega_r)
	var t_load_raw = load.get_torque(out_speed)
	var t_reflected = gearbox.get_reflected_torque(t_load_raw, motor.omega_r)
	_t_load_raw = t_load_raw
	_t_reflected = t_reflected
	
	# 4. Step the simulation
	drive.step(motor.get_speed_rpm(), dt)
	motor.set_load_torque(t_reflected)
	motor.step(drive.iq_output, dt)

func _process(_dt):
	drive.speed_ref_rpm = %InterfaceParams/SpdRef.value
	drive.torque_ref_nm = %InterfaceParams/AddTrq.value
	drive.spc_trqlim_p = %InterfaceParams/SPCPosLim.value
	drive.spc_trqlim_n = %InterfaceParams/SPCNegLim.value
	# Speed referencing
	#if memory.get_value("OverwriteSpdRef", false):
	#	drive.speed_ref_rpm = memory.get_value("SpdRef", 0.0)
	#else:
	#	drive.speed_ref_rpm = plc.ramp.Y
	# Additional torque reference
	#if memory.get_value("OverwriteAddTrq", false):
	#	drive.torque_ref_nm = memory.get_value("AddTrq", 0.0)
	#else:
	#	drive.torque_ref_nm = plc.inertia_comp

	# Speed controller torque limits
	#if memory.get_value("OverwriteSPCTrqLims", false):
	#	drive.spc_trqlim_p = memory.get_value("SPCTrqLimPos", 0.0)
	#	drive.spc_trqlim_n = memory.get_value("SPCTrqLimNeg", 0.0)
	#else:
	#	if memory.get_value("SPCTrqLims=FricTrq", false):
	#		drive.spc_trqlim_p = plc.current_fric
	#		drive.spc_trqlim_n = -plc.current_fric
	#	else:
	#		drive.spc_trqlim_p = plc.torque_ctrl.ref_trq_drv_max
	#		drive.spc_trqlim_n = plc.torque_ctrl.ref_trq_drv_min
	#		
	if not plot_paused:
		_push_plot_data()
	
	visuals.motor_speed = motor.omega_r
	visuals.load_speed  = gearbox.get_output_speed(motor.omega_r)
	visuals.gear_ratio  = gearbox.ratio
	
	_update_diagram()

func _push_plot_data() -> void:
	plot.push_data("Reference Speed", drive.speed_ref_rpm)
	plot.push_data("Reference Speed (Ramped)", drive.ramped_ref_rpm)
	plot.push_data("Actual Speed", motor.get_speed_rpm())
	plot.push_data("Actual Current", drive.iq_output)
	plot.push_data("Actual Torque", motor.electromagnetic_torque)
	plot.push_data("SPC Positive Limit", drive.spc_trqlim_p)
	plot.push_data("SPC Negative Limit", drive.spc_trqlim_n)

func _on_brake_slider_changed(value: float) -> void:
	brake.level = value / 100.0

func _update_diagram() -> void:
	if diagram == null:
		return
	var d := diagram

	# Static parameters
	d.kp = drive.speed_kp                      # N·m per rpm
	d.ki = drive.speed_ki                      # N·m per (rpm·s)
	d.ramp_rpm_s = drive.accel_ramp_rpm_s
	d.current_limit_a = drive.max_current_a
	d.current_limit_nm = drive.max_current_a * drive.kt

	# Speeds
	d.speed_ref = drive.speed_ref_rpm
	d.speed_ramped = drive.ramped_ref_rpm
	d.speed_act = motor.get_speed_rpm()
	d.speed_error = drive.diag_error_rpm

	# Speed controller path (torque domain), straight from the drive diagnostics
	d.spc_nm_p = drive.diag_trq_p
	d.spc_nm_i = drive.diag_trq_i
	d.spc_nm_sum = drive.diag_trq_pi_raw
	d.spc_nm_lim = drive.diag_trq_pi_limited
	d.iq_lim_p = drive.diag_trq_lim_p
	d.iq_lim_n = drive.diag_trq_lim_n
	d.iq_ff = drive.diag_trq_ff
	d.iq_sum = drive.diag_iq_cmd
	d.iq_out = drive.diag_iq_out                 # final current reference (A)
	d.integrator_clamped = drive.diag_integrator_clamped

	# Torques (Nm)
	d.spc_limit_p_nm = drive.spc_trqlim_p * TRQ_TO_NM
	d.spc_limit_n_nm = drive.spc_trqlim_n * TRQ_TO_NM
	d.add_torque_nm = drive.torque_ref_nm * TRQ_TO_NM
	d.motor_torque_nm = motor.electromagnetic_torque * TRQ_TO_NM
	d.load_torque_refl_nm = _t_reflected * TRQ_TO_NM
	d.load_torque_nm = _t_load_raw * TRQ_TO_NM

	# Load side
	d.load_speed_rpm = gearbox.get_output_speed(motor.omega_r) * RAD_S_TO_RPM
	d.gear_ratio = gearbox.ratio

	d.refresh()
