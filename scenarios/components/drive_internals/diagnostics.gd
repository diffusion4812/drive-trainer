class_name DriveDiagnostics
extends RefCounted

const LIMIT_EPS := 0.01
const RAMP_EPS := 0.5
const T_ACC_EPS := 1.0

var speed_ref: float
var ramp_rpm_s: float
var speed_ramped: float
var speed_error: float
var spc_nm_p: float
var spc_nm_i: float
var spc_nm_sum: float
var spc_limit_p_nm: float
var spc_limit_n_nm: float
var spc_nm_lim: float
var integrator_clamped: bool
var add_torque_nm: float
var torque_ref_sum: float
var iq_sum: float
var current_limit_a: float
var iq_out: float
var motor_torque_nm: float
var load_torque_refl_nm: float
var load_torque_nm: float
var speed_act: float
var gear_ratio: float
var load_speed_rpm: float
var t_acc: float
var motor_state: String
var power_mode: String
var spc_limited: bool
var hw_limited: bool
var ramping: bool

## Refreshes a reusable snapshot; scenario-specific diagnostics can extend this class.
func update(drive: Drive, motor: Motor, gearbox: Gearbox,
		raw_load_torque: float, reflected_load_torque: float, acceleration: float) -> void:
	speed_ref = drive.speed_ref_rpm
	ramp_rpm_s = drive.accel_ramp_rpm_s
	speed_ramped = drive.ramped_ref_rpm
	speed_error = drive.diag_error_rpm
	spc_nm_p = drive.diag_trq_p
	spc_nm_i = drive.diag_trq_i
	spc_nm_sum = drive.diag_trq_pi_raw
	spc_limit_p_nm = drive.spc_trqlim_p
	spc_limit_n_nm = drive.spc_trqlim_n
	spc_nm_lim = drive.diag_trq_pi_limited
	integrator_clamped = drive.diag_integrator_clamped
	add_torque_nm = drive.diag_trq_ff
	torque_ref_sum = drive.diag_trq_sum
	iq_sum = drive.diag_iq_cmd
	current_limit_a = drive.max_current_a
	iq_out = drive.diag_iq_out
	motor_torque_nm = motor.electromagnetic_torque
	load_torque_refl_nm = reflected_load_torque
	load_torque_nm = raw_load_torque
	speed_act = motor.get_speed_rpm()
	gear_ratio = gearbox.ratio
	load_speed_rpm = gearbox.get_output_speed(speed_act)
	t_acc = acceleration * motor.total_system_inertia
	motor_state = "steady state"
	if absf(t_acc) > T_ACC_EPS:
		motor_state = "accelerating" if is_zero_approx(motor.omega_r) \
				or acceleration * motor.omega_r > 0.0 else "decelerating"
	power_mode = "Motoring" if motor_torque_nm * speed_act >= 0.0 else "Regenerating"
	spc_limited = absf(spc_nm_sum - spc_nm_lim) > LIMIT_EPS
	hw_limited = absf(iq_sum - iq_out) > LIMIT_EPS
	ramping = absf(speed_ref - speed_ramped) > RAMP_EPS
