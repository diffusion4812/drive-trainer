class_name Drive extends Node

enum State { IDLE, RUNNING }

# ── Controller parameters ──────────────────────────────────────────────────
# Speed controller now outputs TORQUE. Gains were scaled by kt (≈ 2.88 N·m/A)
# so the closed-loop behaviour matches the previous current-based tuning:
#   0.5 A/rpm * 2.88 = 1.44 N·m/rpm,  2.5 A/(rpm·s) * 2.88 = 7.2 N·m/(rpm·s)
var speed_kp         : float = 1.44    # N·m per rpm
var speed_ki         : float = 7.2     # N·m per (rpm·s)
var max_current_a    : float = 50.0    # Hardware safety limit (A)
var accel_ramp_rpm_s : float = 200.0

# Motor torque-constant mirror
var kt               : float = 1.5 * 2.0 * 0.12 * 8.0  # ≈ 2.88 N·m/A

# ── Inputs ─────────────────────────────────────────────────────────────────
var speed_ref_rpm    : float = 0.0
var torque_ref_nm    : float = 0.0     # Torque feedforward (N·m)
var spc_trqlim_p     : float = 0.0     # Positive torque limit (N·m)
var spc_trqlim_n     : float = 0.0     # Negative torque limit (N·m, signed, i.e. <= 0)

# ── Outputs ────────────────────────────────────────────────────────────────
var state            : State = State.IDLE
var iq_output        : float = 0.0     # Final current reference (A)
var torque_output    : float = 0.0     # Final torque reference after HW limit (N·m)
var stator_omega     : float = 0.0
var ramped_ref_rpm   : float = 0.0

# ── Private ────────────────────────────────────────────────────────────────
var _integrator      : float = 0.0     # Integral of speed error (rpm·s)

# ── Diagnostics (read-only, used by the diagram) ───────────────────────────
var diag_error_rpm          : float = 0.0
var diag_trq_p              : float = 0.0   # Kp * error (N·m)
var diag_trq_i              : float = 0.0   # Ki * integrator (N·m)
var diag_trq_pi_raw         : float = 0.0   # P + I, before SPC limit (N·m)
var diag_trq_pi_limited     : float = 0.0   # after SPC limit (N·m)
var diag_trq_ff             : float = 0.0   # feedforward (N·m)
var diag_trq_sum            : float = 0.0   # limited PI + FF, before HW limit (N·m)
var diag_trq_lim_p          : float = 0.0   # (N·m)
var diag_trq_lim_n          : float = 0.0   # (N·m)
var diag_iq_cmd             : float = 0.0   # torque sum converted to A, before HW limit
var diag_iq_out             : float = 0.0   # actual output current (A)
var diag_integrator_clamped : bool  = false

func _reset_diag() -> void:
	diag_error_rpm = 0.0
	diag_trq_p = 0.0
	diag_trq_i = 0.0
	diag_trq_pi_raw = 0.0
	diag_trq_pi_limited = 0.0
	diag_trq_ff = 0.0
	diag_trq_sum = 0.0
	diag_trq_lim_p = 0.0
	diag_trq_lim_n = 0.0
	diag_iq_cmd = 0.0
	diag_integrator_clamped = false

func get_state_name() -> String:
	return "RUNNING" if state == State.RUNNING else "IDLE"

# ── Commands ───────────────────────────────────────────────────────────────
func command_run() -> void:
	if state == State.IDLE:
		_integrator    = 0.0
		ramped_ref_rpm = 0.0
		state          = State.RUNNING

func command_stop() -> void:
	state         = State.IDLE
	iq_output     = 0.0
	torque_output = 0.0
	stator_omega  = 0.0
	_integrator   = 0.0

# ── Main update ────────────────────────────────────────────────────────────
func step(actual_speed_rpm: float, dt: float) -> float:
	if state != State.RUNNING:
		iq_output     = 0.0
		torque_output = 0.0
		stator_omega  = 0.0
		_integrator   = 0.0
		_reset_diag()
		return 0.0

	# 1. Ramp the speed reference ──────────────────────────────────────────
	var delta : float = speed_ref_rpm - ramped_ref_rpm
	ramped_ref_rpm += clampf(delta, -accel_ramp_rpm_s * dt, accel_ramp_rpm_s * dt)

	var safe_kt : float = maxf(kt, 1e-6)
	var safe_ki : float = maxf(speed_ki, 1e-6)

	# 2. PI speed controller → torque reference (N·m) ──────────────────────
	var speed_error : float = ramped_ref_rpm - actual_speed_rpm

	# Anti-windup: clamp the integral so that Ki * integrator stays within
	# the torque limits
	var i_lim_p      : float = spc_trqlim_p / safe_ki
	var i_lim_n      : float = spc_trqlim_n / safe_ki
	var i_unclamped  : float = _integrator + speed_error * dt
	_integrator = clampf(i_unclamped, i_lim_n, i_lim_p)
	diag_integrator_clamped = not is_equal_approx(i_unclamped, _integrator)

	var trq_p  : float = speed_kp * speed_error
	var trq_i  : float = speed_ki * _integrator
	var trq_pi : float = trq_p + trq_i

	# 3. SPC torque limit (applied to the speed controller output only) ────
	var trq_pi_limited : float = clampf(trq_pi, spc_trqlim_n, spc_trqlim_p)

	# 4. Torque feedforward (N·m) ──────────────────────────────────────────
	# Added after SPC limiting; not subject to spc_trqlim
	var trq_ff  : float = torque_ref_nm
	var trq_sum : float = trq_pi_limited + trq_ff

	# 5. Torque → current conversion and hardware current limit ────────────
	var iq_cmd : float = trq_sum / safe_kt
	iq_output     = clampf(iq_cmd, -max_current_a, max_current_a)
	torque_output = iq_output * kt

	# Diagnostics ──────────────────────────────────────────────────────────
	diag_error_rpm      = speed_error
	diag_trq_p          = trq_p
	diag_trq_i          = trq_i
	diag_trq_pi_raw     = trq_pi
	diag_trq_pi_limited = trq_pi_limited
	diag_trq_ff         = trq_ff
	diag_trq_sum        = trq_sum
	diag_trq_lim_p      = spc_trqlim_p
	diag_trq_lim_n      = spc_trqlim_n
	diag_iq_cmd         = iq_cmd
	diag_iq_out         = iq_output

	# 6. Stator frequency ──────────────────────────────────────────────────
	var slip_comp_rpm : float = iq_output * 0.25
	stator_omega = (ramped_ref_rpm + slip_comp_rpm) * TAU / 60.0

	return iq_output
