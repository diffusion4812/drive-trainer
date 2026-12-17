extends DriveDiagram

const WIRES := {
	"SpeedReferenceToSpeedRamp":   {"key": "speed_ref",           "fmt": "%.0f rpm", "col": COL_SPEED},
	"SpeedRampToSpeedSum":         {"key": "speed_ramped",        "fmt": "%.0f rpm", "col": COL_SPEED},
	"SpeedSumToSpeedController":   {"key": "speed_error",         "fmt": "%.0f rpm", "col": COL_SPEED},
	"SpeedControllerToTorqueLimit":{"key": "spc_nm_sum",          "fmt": "%.1f Nm",  "col": COL_SPC},
	"TorqueLimitToTorqueSum":      {"key": "spc_nm_lim",          "fmt": "%.1f Nm",  "col": COL_SPC},
	"AddTorqueToTorqueSum":        {"key": "add_torque_nm",       "fmt": "%.1f Nm",  "col": COL_FF},
	"TorqueSumToCurrentLimit":     {"key": "torque_ref_sum",      "fmt": "%.1f Nm",  "col": COL_FF},
	"CurrentLimitToMotor":         {"key": "iq_out",              "fmt": "%.1f A",   "col": COL_CURRENT},
	"MotorToGearbox":              {"key": "motor_torque_nm",     "fmt": "%.0f Nm",  "col": COL_TORQUE},
	"GearboxToMotor":              {"key": "load_torque_refl_nm", "fmt": "%.0f Nm",  "col": COL_TORQUE},
	"MotorToSpeedSum":             {"key": "speed_act",           "fmt": "%.0f rpm", "col": COL_SPEED},
	"MillstandToStrip":            {"key": "mill_speed_m_s",      "fmt": "%.4f m/s", "col": COL_SPEED},
	"StripToCoiler":               {"key": "coil_speed_m_s",      "fmt": "%.4f m/s", "col": COL_SPEED},
	"StripBrakeToGearbox":         {"key": "strip_brake_torque_nm", "fmt": "%.2f Nm", "col": COL_TORQUE},
}

const BLOCKS := {
	"SpeedRamp": {
		1: ["%.0f rpm/s", ["ramp_rpm_s"]],
	},
	"SpeedController": {
		1: ["P: %.1f Nm", ["spc_nm_p"]],
		2: ["I: %.1f Nm", ["spc_nm_i"]],
	},
	"TorqueLimit": {
		1: ["pos: %.0f Nm", ["spc_limit_p_nm"]],
		2: ["neg: %.0f Nm", ["spc_limit_n_nm"]],
	},
	"AddTorque": {
		1: ["%.1f Nm", ["add_torque_nm"]],
	},
	"CurrentLimit": {
		1: ["+/- %.0f A", ["current_limit_a"]],
	},
	"Motor": {
		1: ["Te = kT x Iq = %.0f Nm", ["motor_torque_nm"]],
		3: ["= %+.0f Nm (%s)", ["t_acc", "motor_state"]],
		4: ["Speed n = %.0f rpm", ["speed_act"]],
		5: ["%s", ["power_mode"]],
	},
	"Load": {
		1: ["n_coil = %.2f rpm", ["load_speed_rpm"]],
		2: ["Strip = %.4f m/s", ["coil_speed_m_s"]],
		3: ["Radius = %.4f m", ["coil_radius_m"]],
		4: ["Wound = %.3f m", ["coil_wound_length_m"]],
		5: ["T_load = %.2f Nm", ["load_torque_nm"]],
	},
	"Gearbox": {
		1: ["Ratio %.2f : 1", ["gear_ratio"]],
	},
	"Millstand": {
		1: ["Actual = %.2f rpm", ["mill_speed_rpm"]],
		2: ["Reference = %.2f rpm", ["mill_speed_ref_rpm"]],
		3: ["Strip = %.4f m/s", ["mill_speed_m_s"]],
		4: ["v_mill - v_coil = %+.4f m/s", ["strip_speed_difference_m_s"]],
	},
	"StripTension": {
		1: ["Simulation tension = %.2f N", ["strip_tension_n"]],
		2: ["Delta length = %+.6f m/tick", ["strip_delta_length_m"]],
		3: ["Slack = %.6f m", ["strip_slack_m"]],
		4: ["Stretch = %.6f m", ["strip_stretch_m"]],
		5: ["State: %s", ["strip_state"]],
	},
	"StripBrake": {
		1: ["Torque = %.2f Nm", ["strip_brake_torque_nm"]],
		2: ["Tension = %.2f N", ["strip_tension_n"]],
	},
}

const LIMIT_BLOCKS := {
	"TorqueLimit": "spc_limited",
	"CurrentLimit": "hw_limited",
}

const ALARMS := {
	"AlarmAntiWindup": "integrator_clamped",
	"AlarmSpcLimit": "spc_limited",
	"AlarmCurrentLimit": "hw_limited",
}

const STATUS_NODE := "StatusBox"
const STATUS := [
	{"flag": "ramping", "col": COL_SPEED,
	 "text": "Reference ramp active: the PI controller follows n_ramp, not n_ref"},
	{"flag": "spc_limited", "col": COL_LIMIT,
	 "text": "SPC limit active: the PI output is clipped, the feedforward is not affected"},
	{"flag": "integrator_clamped", "col": COL_WARN,
	 "text": "Anti-windup active: the integrator is clamped to the SPC limit"},
	{"flag": "hw_limited", "col": COL_LIMIT,
	 "text": "Hardware current limit active: the final Iq is clipped"},
]
const STATUS_IDLE := {"text": "All limiters inactive: Iq = PI output + feedforward", "col": COL_GREY}

var _sim: RollingMillSimulation

func _ready() -> void:
	_sim = get_tree().get_first_node_in_group(&"scenario_simulation") as RollingMillSimulation
	if _sim == null:
		push_error("%s requires a RollingMillSimulation in group 'scenario_simulation'" % name)
		set_process(false)
		return
	_diagnostics = _sim.get_diagnostics()
	configure(WIRES, BLOCKS, LIMIT_BLOCKS, ALARMS, STATUS, STATUS_NODE, STATUS_IDLE)

func _update_diagnostics() -> void:
	_diagnostics = _sim.get_diagnostics()
