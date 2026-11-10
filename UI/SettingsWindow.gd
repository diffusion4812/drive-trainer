class_name SettingsWindow extends Window

signal parameter_changed(target: Object, property: String, value: float)

# ── Model references (assign in the Inspector) ─────────────────────────────
@export var drive: Drive
@export var motor: Motor
@export var gearbox: Gearbox
@export var load_model: Load    # named load_model to avoid shadowing the built-in load()

# ── UI references (nodes marked "Access as Unique Name") ───────────────────
# Drive
@onready var sb_speed_kp     : SpinBox = %SpeedKp
@onready var sb_speed_ki     : SpinBox = %SpeedKi
@onready var sb_speed_ramp   : SpinBox = %SpeedRamp
@onready var sb_max_current  : SpinBox = %MaxCurrent
@onready var sb_drive_kt     : SpinBox = %DriveKt        # display only, derived from motor
# Motor
@onready var sb_rated_torque   : SpinBox = %RatedTorque
@onready var sb_pole_pairs     : SpinBox = %PolePairs
@onready var sb_lm             : SpinBox = %Lm
@onready var sb_id_rated       : SpinBox = %IdRated
@onready var sb_motor_inertia  : SpinBox = %MotorInertia
@onready var sb_motor_friction : SpinBox = %MotorFriction
# Gearbox / Load
@onready var sb_gear_ratio   : SpinBox = %GearRatio
@onready var sb_load_inertia : SpinBox = %LoadInertia
# Simulation
@onready var sb_time_scale   : SpinBox = %TimeScale
@onready var sb_physics_rate : SpinBox = %PhysicsRate

# Motor properties that change kt = 1.5 · p · Lm · Id
const KT_PROPS : Array[String] = ["pole_pairs", "lm", "id_rated"]

# Each entry: { "box", "target", "prop", "default", "is_int" }
var _bindings : Array[Dictionary] = []

func _ready() -> void:
	close_requested.connect(hide)
	visibility_changed.connect(_on_visibility_changed)

	# Drive
	_bind(sb_speed_kp,    drive, "speed_kp")
	_bind(sb_speed_ki,    drive, "speed_ki")
	_bind(sb_speed_ramp,  drive, "accel_ramp_rpm_s")
	_bind(sb_max_current, drive, "max_current_a")

	# Motor
	_bind(sb_rated_torque,   motor, "rated_torque_nm")
	_bind(sb_pole_pairs,     motor, "pole_pairs")
	_bind(sb_lm,             motor, "lm")
	_bind(sb_id_rated,       motor, "id_rated")
	_bind(sb_motor_inertia,  motor, "inertia")
	_bind(sb_motor_friction, motor, "friction")

	# Gearbox / Load
	_bind(sb_gear_ratio,   gearbox,    "ratio")
	_bind(sb_load_inertia, load_model, "inertia")

	# Simulation
	_bind(sb_time_scale,   Engine, "time_scale")
	_bind(sb_physics_rate, Engine, "physics_ticks_per_second")

	# kt is derived from the motor, so the box is a read-only display
	sb_drive_kt.editable = false
	_sync_kt()

	hide()   # open later with popup_centered()

# ── Binding helper ─────────────────────────────────────────────────────────
func _bind(box: SpinBox, target: Object, prop: String) -> void:
	if box == null:
		push_warning("SettingsWindow: SpinBox for '%s' not found, skipped" % prop)
		return
	if target == null or not (prop in target):
		push_warning("SettingsWindow: '%s' not found on %s, skipped" % [prop, target])
		box.editable = false
		return

	var current = target.get(prop)
	var is_int : bool = typeof(current) == TYPE_INT
	box.set_value_no_signal(float(current))
	box.value_changed.connect(_on_value_changed.bind(target, prop, is_int))

	_bindings.append({
		"box": box, "target": target, "prop": prop,
		"default": current, "is_int": is_int,
	})

# ── Behaviour ──────────────────────────────────────────────────────────────
func _on_value_changed(value: float, target: Object, prop: String, is_int: bool) -> void:
	var v = int(round(value)) if is_int else value
	target.set(prop, v)
	if target == motor and prop in KT_PROPS:
		_sync_kt()
	parameter_changed.emit(target, prop, float(v))

# Keep the drive's torque constant consistent with the motor model
func _sync_kt() -> void:
	if drive == null or motor == null:
		return
	drive.kt = motor.get_kt()
	sb_drive_kt.set_value_no_signal(drive.kt)

# Re-read live values so the window reflects changes made elsewhere
func _refresh_values() -> void:
	for b in _bindings:
		(b["box"] as SpinBox).set_value_no_signal(float(b["target"].get(b["prop"])))
	_sync_kt()

func _on_visibility_changed() -> void:
	if visible:
		_refresh_values()
