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

# ── Inputs, written by the simulation manager ──────────────────────────────
# speeds in rpm, currents in A, torques in Nm
var kp := 0.0
var ki := 0.0
var ramp_rpm_s := 0.0
var current_limit_a := 0.0
var current_limit_nm := 0.0

var speed_ref := 0.0
var speed_ramped := 0.0
var speed_act := 0.0
var speed_error := 0.0

var spc_nm_p := 0.0
var spc_nm_i := 0.0
var spc_nm_sum = 0.0
var spc_nm_lim = 0.0

var iq_pi_raw := 0.0
var iq_pi_limited := 0.0
var iq_lim_p := 0.0
var iq_lim_n := 0.0
var iq_ff := 0.0
var iq_sum := 0.0
var iq_out := 0.0
var integrator_clamped := false

var spc_limit_p_nm := 0.0
var spc_limit_n_nm := 0.0
var add_torque_nm := 0.0
var torque_ref_sum := 0.0

var motor_torque_nm := 0.0
var load_torque_refl_nm := 0.0
var load_torque_nm := 0.0
var load_speed_rpm := 0.0
var gear_ratio := 1.0

# ── Node lookup (names as agreed; change here if yours differ) ─────────────
var _missing := false

func _find(node_name: String) -> Node:
	var n := find_child(node_name, true, false)
	if n == null:
		_missing = true
		push_warning("drive_diagram: node '%s' not found" % node_name)
	return n

# Blocks (FlowBlock instances)
@onready var _ramp   = _find("RampBlock")
@onready var _ctrl   = _find("PIBlock")
@onready var _spc    = _find("SPCLimitBlock")
@onready var _ff     = _find("FFBlock")
@onready var _hw     = _find("HWLimitBlock")
@onready var _motor  = _find("MotorBlock")
@onready var _load   = _find("LoadBlock")

# Wires (Wire instances)
@onready var _w_nref      = _find("W_nref")
@onready var _w_nramp     = _find("W_nramp")
@onready var _w_error     = _find("W_error")
@onready var _w_piout     = _find("W_piout")
@onready var _w_splimited = _find("W_splimited")
@onready var _w_ff        = _find("W_ff")
@onready var _w_sum       = _find("W_sum")
@onready var _w_iq        = _find("W_iq")
@onready var _w_te        = _find("W_te")
@onready var _w_tload     = _find("W_tload")
@onready var _w_feedback  = _find("W_feedback")

# Alarms and status
@onready var _alarm_pi  = _find("AlarmAntiWindup")
@onready var _alarm_spc = _find("AlarmSpcLimit")
@onready var _alarm_hw  = _find("AlarmCurrentLimit")
@onready var _status    = _find("StatusBox")

# Own copies of the limit blocks' styles, so one block can turn red alone
var _sb_spc: StyleBoxFlat
var _sb_hw: StyleBoxFlat
var _border_normal := Color.WHITE
var _fill_normal := Color.BLACK

func _ready() -> void:
	if _missing:
		return
	_sb_spc = _own_style(_spc)
	_sb_hw = _own_style(_hw)
	if _sb_spc != null:
		_border_normal = _sb_spc.border_color
		_fill_normal = _sb_spc.bg_color

func _own_style(block: Control) -> StyleBoxFlat:
	var sb := block.get_theme_stylebox("panel") as StyleBoxFlat
	if sb == null:
		return null
	sb = sb.duplicate() as StyleBoxFlat
	block.add_theme_stylebox_override("panel", sb)
	return sb

# ── Update, called by the simulation manager once per frame ────────────────
func refresh() -> void:
	if _missing:
		return

	var spc_lim := absf(spc_nm_sum - spc_nm_lim) > 0.01
	var hw_lim := absf(iq_sum - iq_out) > 0.01
	var ramping := absf(speed_ref - speed_ramped) > 0.5
	var t_acc := motor_torque_nm - load_torque_refl_nm
	var spc_state := "saturated" if spc_lim else ""
	var motor_state := "accelerating" if t_acc > 1.0 else ("decelerating" if t_acc < -1.0 else "steady state")
	var motoring := motor_torque_nm * speed_act >= 0.0

	# Blocks (titles and static lines are set in the editor)
	_ramp.line1 = "%.0f rpm/s" % ramp_rpm_s
	_ctrl.line1 = "P %.1f Nm" % spc_nm_p
	_ctrl.line2 = "I %.1f Nm" % spc_nm_i
	_spc.line1 = "pos: %.0f Nm" % spc_limit_p_nm
	_spc.line2 = "neg: %.0f Nm" % spc_limit_n_nm
	_ff.line1 = "%.1f Nm" % add_torque_nm
	_hw.line1 = "+/- %.0f A" % current_limit_a
	_motor.line1 = "Te = kT x Iq = %.0f Nm" % motor_torque_nm
	_motor.line3 = "= %+.0f Nm (%s)" % [t_acc, motor_state]
	_motor.line4 = "Speed n = %.0f rpm" % speed_act
	_motor.line5 = "Motoring" if motoring else "Regenerating"
	_load.line1 = "Ratio %.2f : 1" % gear_ratio
	_load.line2 = "n_load = %.1f rpm" % load_speed_rpm
	_load.line3 = "T_load = %.0f Nm" % load_torque_nm

	# Limit blocks turn red while clipping
	_set_alert(_sb_spc, spc_lim)
	_set_alert(_sb_hw, hw_lim)

	# Wires: live value and colour
	_set_wire(_w_nref, "%.0f rpm" % speed_ref, COL_SPEED)
	_set_wire(_w_nramp, "%.0f rpm" % speed_ramped, COL_SPEED)
	_set_wire(_w_error, "%.0f rpm" % speed_error, COL_SPEED)
	_set_wire(_w_piout, "%.1f Nm" % spc_nm_sum, COL_SPC)
	_set_wire(_w_splimited, "%.1f Nm" % spc_nm_lim, COL_SPC)
	_set_wire(_w_ff, "%.1f Nm" % add_torque_nm, COL_FF)
	_set_wire(_w_sum, "%.1f Nm" % torque_ref_sum, COL_FF)
	_set_wire(_w_iq, "%.1f A" % iq_out, COL_CURRENT)
	_set_wire(_w_te, "%.0f Nm" % motor_torque_nm, COL_TORQUE)
	_set_wire(_w_tload, "%.0f Nm" % load_torque_refl_nm, COL_TORQUE)
	_set_wire(_w_feedback, "%.0f rpm" % speed_act, COL_SPEED)

	# Alarms
	_alarm_pi.visible = integrator_clamped
	_alarm_spc.visible = spc_lim
	_alarm_hw.visible = hw_lim

	# Plain-language status
	var msgs: Array = []
	if ramping:
		msgs.append(["Reference ramp active: the PI controller follows n_ramp, not n_ref", COL_SPEED])
	if spc_lim:
		msgs.append(["SPC limit active: the PI output is clipped, the feedforward is not affected", COL_LIMIT])
	if integrator_clamped:
		msgs.append(["Anti-windup active: the integrator is clamped to the SPC limit", COL_WARN])
	if hw_lim:
		msgs.append(["Hardware current limit active: the final Iq is clipped", COL_LIMIT])
	if msgs.is_empty():
		msgs.append(["All limiters inactive: Iq = PI output + feedforward", COL_GREY])
	_set_status(msgs)

# ── Helpers ────────────────────────────────────────────────────────────────
func _set_wire(w: Node, text: String, col: Color) -> void:
	w.get_node("Line").default_color = col
	w.get_node("Head").color = col
	var v := w.get_node_or_null("Tag/ValueLabel") as Label
	if v != null:
		v.text = text
		v.add_theme_color_override("font_color", col)

func _set_alert(sb: StyleBoxFlat, active: bool) -> void:
	if sb == null:
		return
	sb.border_color = COL_LIMIT if active else _border_normal
	sb.bg_color = _fill_normal.lerp(COL_LIMIT, 0.25) if active else _fill_normal

func _set_status(msgs: Array) -> void:
	# StatusBox holds a fixed set of labels; show one per active message
	var labels := _status.get_children()
	for i in labels.size():
		var l := labels[i] as Label
		if l == null:
			continue
		if i < msgs.size():
			l.visible = true
			l.text = msgs[i][0]
			l.add_theme_color_override("font_color", msgs[i][1])
		else:
			l.visible = false
