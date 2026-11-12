extends Node3D
class_name ModelViewer

@export_group("Rotation")
@export var rotate_speed: float = 0.005
@export_range(-89.0, 0.0) var min_pitch_deg: float = -89.0
@export_range(0.0, 89.0) var max_pitch_deg: float = 89.0

@export_group("Zoom")
@export var zoom_step: float = 0.1
@export var min_distance_factor: float = 0.2
@export var max_distance_factor: float = 5.0

@export_group("Framing")
@export var padding: float = 1.2
@export var smoothing: float = 12.0
@export var initial_pitch_deg: float = -20.0
@export var debug_print: bool = false

@onready var model_root: Node3D = $ModelRoot
@onready var model: Node3D = $ModelRoot/Model
@onready var pivot: Node3D = $Pivot
@onready var camera: Camera3D = $Pivot/Camera3D

var _yaw: float = 0.0
var _pitch: float = 0.0
var _distance: float = 5.0
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _target_distance: float = 5.0

var _fit_distance: float = 5.0
var _min_distance: float = 0.5
var _max_distance: float = 50.0
var _radius: float = 1.0

var _dragging: bool = false


func _ready() -> void:
	_normalize_rig()
	_center_and_frame(model)


## Force the rig into a known state so the orbit centre, model and camera axis coincide.
func _normalize_rig() -> void:
	model_root.transform = Transform3D.IDENTITY
	pivot.transform = Transform3D.IDENTITY
	camera.transform = Transform3D.IDENTITY
	camera.h_offset = 0.0
	camera.v_offset = 0.0

# ---------------------------------------------------------------------------
# Centring and framing
# ---------------------------------------------------------------------------
func _center_and_frame(model: Node3D) -> void:
	var aabb := _compute_aabb()
	if aabb.size == Vector3.ZERO:
		push_warning("ModelViewer: no visible geometry found.")
		return

	# Shift the model so the centre of its bounds sits at the pivot (origin)
	# model_root has an identity transform, so this space matches the pivot space.
	model.position -= aabb.get_center()

	if debug_print:
		var check := _compute_aabb()
		print("ModelViewer: residual centre offset = ", check.get_center())

	# Fit the camera to the bounding sphere
	_radius = aabb.size.length() * 0.5
	var half_fov := deg_to_rad(camera.fov) * 0.5
	_fit_distance = (_radius / sin(half_fov)) * padding

	_min_distance = _radius * min_distance_factor
	_max_distance = _fit_distance * max_distance_factor

	camera.near = max(0.001, _fit_distance * 0.01)
	camera.far = _fit_distance + _radius * 20.0

	reset_view()
	# Snap straight to the target so there is no start-up glide
	_yaw = _target_yaw
	_pitch = _target_pitch
	_distance = _target_distance
	_apply_transform()


## Combined AABB of all geometry, expressed in this node's local space.
func _compute_aabb() -> AABB:
	var result := AABB()
	var first := true
	var inv_self := global_transform.affine_inverse()

	for node in model_root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var local_aabb := gi.get_aabb()
		if local_aabb.size == Vector3.ZERO:
			continue
		var in_self_space: AABB = (inv_self * gi.global_transform) * local_aabb
		if first:
			result = in_self_space
			first = false
		else:
			result = result.merge(in_self_space)
	return result


func reset_view() -> void:
	_target_yaw = 0.0
	_target_pitch = deg_to_rad(initial_pitch_deg)
	_target_distance = _fit_distance


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = mb.pressed
				if mb.pressed and mb.double_click:
					reset_view()
			MOUSE_BUTTON_WHEEL_UP:
				_zoom(1.0 - zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(1.0 + zoom_step)

	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_target_yaw -= mm.relative.x * rotate_speed
		_target_pitch = clamp(
			_target_pitch - mm.relative.y * rotate_speed,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)

	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / (event as InputEventMagnifyGesture).factor)


func _zoom(factor: float) -> void:
	_target_distance = clamp(_target_distance * factor, _min_distance, _max_distance)


# ---------------------------------------------------------------------------
# Smooth update
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	var t := 1.0 - exp(-smoothing * delta)
	_yaw = lerp_angle(_yaw, _target_yaw, t)
	_pitch = lerp(_pitch, _target_pitch, t)
	_distance = lerp(_distance, _target_distance, t)
	_apply_transform()


func _apply_transform() -> void:
	pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	camera.position = Vector3(0.0, 0.0, _distance)
