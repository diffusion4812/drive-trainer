extends Control

# ── Colours ────────────────────────────────────────────────────────────────
const COL_SPEED   := Color(0.35, 0.60, 0.95)
const COL_SPC     := Color(0.30, 0.80, 0.40)
const COL_FF      := Color(0.90, 0.85, 0.30)
const COL_CURRENT := Color(0.30, 0.85, 0.80)
const COL_TORQUE  := Color(0.75, 0.55, 0.95)
const COL_LIMIT   := Color(1.00, 0.30, 0.30)
const COL_WARN    := Color(1.00, 0.60, 0.20)
const COL_GREY    := Color(0.75, 0.75, 0.75)

# ── Thresholds ─────────────────────────────────────────────────────────────
const LIMIT_EPS := 0.01   # clipping detection (Nm / A)
const RAMP_EPS  := 0.5    # rpm
const T_ACC_EPS := 1.0    # Nm

# ── Wires: node name -> signal key, format, colour ─────────────────────────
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
}

# ── Blocks: node name -> { line number: [format, [signal keys]] } ──────────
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
		1: ["Ratio %.2f : 1", ["gear_ratio"]],
		2: ["n_load = %.1f rpm", ["load_speed_rpm"]],
		3: ["T_load = %.0f Nm", ["load_torque_nm"]],
	},
}

# ── Limit blocks that turn red while clipping: node name -> flag ───────────
const LIMIT_BLOCKS := {
	"TorqueLimit":  "spc_limited",
	"CurrentLimit": "hw_limited",
}

# ── Alarm indicators: node name -> flag (visible while true) ───────────────
const ALARMS := {
	"AlarmAntiWindup":   "integrator_clamped",
	"AlarmSpcLimit":     "spc_limited",
	"AlarmCurrentLimit": "hw_limited",
}

# ── Plain-language status, in display order ────────────────────────────────
const STATUS_NODE := "StatusBox"
const STATUS := [
	{"flag": "ramping",            "col": COL_SPEED,
	 "text": "Reference ramp active: the PI controller follows n_ramp, not n_ref"},
	{"flag": "spc_limited",        "col": COL_LIMIT,
	 "text": "SPC limit active: the PI output is clipped, the feedforward is not affected"},
	{"flag": "integrator_clamped", "col": COL_WARN,
	 "text": "Anti-windup active: the integrator is clamped to the SPC limit"},
	{"flag": "hw_limited",         "col": COL_LIMIT,
	 "text": "Hardware current limit active: the final Iq is clipped"},
]
const STATUS_IDLE := {"text": "All limiters inactive: Iq = PI output + feedforward", "col": COL_GREY}

# ── Runtime state ──────────────────────────────────────────────────────────
var _sim: FlywheelSimulation
var _nodes: Dictionary = {}    # node name -> Node (only nodes that were found)
var _styles: Dictionary = {}   # block name -> {sb, border, fill}
var _warned: Dictionary = {}   # signal keys already reported as missing

func _ready() -> void:
	_sim = get_tree().get_first_node_in_group(&"scenario_simulation") as FlywheelSimulation
	if _sim == null:
		push_error("%s requires a FlywheelSimulation in group 'scenario_simulation'" % name)
		set_process(false)
		return

	var names: Array = []
	names.append_array(WIRES.keys())
	names.append_array(BLOCKS.keys())
	names.append_array(LIMIT_BLOCKS.keys())
	names.append_array(ALARMS.keys())
	names.append(STATUS_NODE)

	for node_name in names:
		var n := find_child(node_name, true, false)
		if n == null:
			push_warning("drive_diagram: node '%s' not found" % node_name)
		else:
			_nodes[node_name] = n

	# Private style per limit block, so each can turn red on its own
	for block_name in LIMIT_BLOCKS:
		var block := _nodes.get(block_name) as Control
		if block == null:
			continue
		var sb := block.get_theme_stylebox("panel") as StyleBoxFlat
		if sb == null:
			continue
		sb = sb.duplicate() as StyleBoxFlat
		block.add_theme_stylebox_override("panel", sb)
		_styles[block_name] = {"sb": sb, "border": sb.border_color, "fill": sb.bg_color}

# ── Per-frame update: pulls signals directly from the simulation ───────────
func _process(_delta: float) -> void:
	var v := _with_derived(_collect_signals())

	# Wires
	for wire_name in WIRES:
		var def: Dictionary = WIRES[wire_name]
		set_wire(wire_name, def["fmt"] % [_read(v, def["key"])], def["col"])

	# Blocks
	for block_name in BLOCKS:
		var block: Node = _nodes.get(block_name)
		if block == null:
			continue
		var lines: Dictionary = BLOCKS[block_name]
		for line_no in lines:
			var entry: Array = lines[line_no]
			var args: Array = []
			for key in entry[1]:
				args.append(_read(v, key))
			block.set_line(line_no, entry[0] % args)

	# Limit blocks and alarms
	for block_name in LIMIT_BLOCKS:
		_set_alert(block_name, bool(_read(v, LIMIT_BLOCKS[block_name])))
	for alarm_name in ALARMS:
		var alarm := _nodes.get(alarm_name) as CanvasItem
		if alarm != null:
			alarm.visible = bool(_read(v, ALARMS[alarm_name]))

	# Status
	var msgs: Array = []
	for rule in STATUS:
		if bool(_read(v, rule["flag"])):
			msgs.append(rule)
	if msgs.is_empty():
		msgs.append(STATUS_IDLE)
	_set_status(msgs)

# ── Signal source ──────────────────────────────────────────────────────────
# Units: speeds in rpm, currents in A, torques in Nm.
# ADAPT THIS to the real FlywheelSimulation API.
func _collect_signals() -> Dictionary:
	return {
		"speed_ref":    _sim.drive.speed_ref_rpm,
		"ramp_rpm_s": _sim.drive.accel_ramp_rpm_s,
		"speed_ramped": _sim.drive.ramped_ref_rpm,
		"speed_error":     _sim.drive.diag_error_rpm,
		"spc_nm_p": _sim.drive.diag_trq_p,
		"spc_nm_i": _sim.drive.diag_trq_i,
		"spc_nm_sum":     _sim.drive.diag_trq_pi_raw,
		"spc_limit_p_nm": _sim.drive.spc_trqlim_p,
		"spc_limit_n_nm": _sim.drive.spc_trqlim_n,
		"spc_nm_lim":     _sim.drive.diag_trq_pi_limited,
		"integrator_clamped": _sim.drive.diag_integrator_clamped,
		
		"add_torque_nm":     _sim.drive.diag_trq_ff,
		"torque_ref_sum":     _sim.drive.diag_trq_sum,
		"iq_sum": _sim.drive.diag_iq_cmd,
		"current_limit_a": _sim.drive.max_current_a,
		"iq_out":     _sim.drive.diag_iq_out,
		
		"motor_torque_nm":     _sim.motor.electromagnetic_torque,
		"load_torque_refl_nm":     _sim.t_reflected,
		"load_torque_nm": _sim.t_load_raw,
		"speed_act":    _sim.motor.get_speed_rpm(),
		
		"gear_ratio": _sim.gearbox.ratio,
		
		"load_speed_rpm": _sim.gearbox.get_output_speed(_sim.motor.get_speed_rpm())
	}

# ── Public one-off setters ─────────────────────────────────────────────────
func set_wire(wire_name: String, text: String, col: Color) -> void:
	var w: Node = _nodes.get(wire_name)
	if w != null:
		w.show_value(text, col)

func set_line(block_name: String, line_no: int, text: String) -> void:
	var b: Node = _nodes.get(block_name)
	if b != null:
		b.set_line(line_no, text)

# ── Internals ──────────────────────────────────────────────────────────────
func _with_derived(sig: Dictionary) -> Dictionary:
	var v := sig.duplicate()
	var motor_nm: float = _read(sig, "motor_torque_nm")
	var t_acc: float = motor_nm - float(_read(sig, "load_torque_refl_nm"))

	v["t_acc"] = t_acc
	v["motor_state"] = "accelerating" if t_acc > T_ACC_EPS \
			else ("decelerating" if t_acc < -T_ACC_EPS else "steady state")
	v["power_mode"] = "Motoring" if motor_nm * float(_read(sig, "speed_act")) >= 0.0 \
			else "Regenerating"
	v["spc_limited"] = absf(float(_read(sig, "spc_nm_sum")) - float(_read(sig, "spc_nm_lim"))) > LIMIT_EPS
	v["hw_limited"] = absf(float(_read(sig, "iq_sum")) - float(_read(sig, "iq_out"))) > LIMIT_EPS
	v["ramping"] = absf(float(_read(sig, "speed_ref")) - float(_read(sig, "speed_ramped"))) > RAMP_EPS
	return v

func _read(v: Dictionary, key: String) -> Variant:
	if not v.has(key):
		if not _warned.has(key):
			_warned[key] = true
			push_warning("drive_diagram: signal '%s' was not provided" % key)
		return 0.0
	return v[key]

func _set_alert(block_name: String, active: bool) -> void:
	if not _styles.has(block_name):
		return
	var s: Dictionary = _styles[block_name]
	var sb: StyleBoxFlat = s["sb"]
	sb.border_color = COL_LIMIT if active else s["border"]
	sb.bg_color = (s["fill"] as Color).lerp(COL_LIMIT, 0.25) if active else s["fill"]

func _set_status(msgs: Array) -> void:
	var box: Node = _nodes.get(STATUS_NODE)
	if box == null:
		return
	var labels := box.get_children()
	for i in labels.size():
		var l := labels[i] as Label
		if l == null:
			continue
		if i < msgs.size():
			l.visible = true
			l.text = msgs[i]["text"]
			l.add_theme_color_override("font_color", msgs[i]["col"])
		else:
			l.visible = false
