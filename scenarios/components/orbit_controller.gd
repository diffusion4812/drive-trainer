extends Node3D
class_name ModelViewer

## Orbit / pan / zoom viewer for 3D content placed below $Model3DHost.
## Models can be added, removed, shown or hidden at any time; the viewer re-measures
## and re-frames itself automatically.

@export_group("Rotation")
@export var rotate_speed: float = 0.005
@export_range(-89.0, 0.0) var min_pitch_deg: float = -89.0
@export_range(0.0, 89.0) var max_pitch_deg: float = 89.0

@export_group("Pan")
## Maximum pan distance from the model centre, as a multiple of the model radius.
@export var max_pan_factor: float = 2.0

@export_group("Zoom")
@export var zoom_step: float = 0.1
@export var min_distance_factor: float = 0.2:
	set(value):
		min_distance_factor = maxf(value, 0.001)
		_queue_refresh()
@export var max_distance_factor: float = 5.0:
	set(value):
		max_distance_factor = maxf(value, 1.0)
		_queue_refresh()

@export_group("Framing")
@export_range(0.5, 3.0, 0.01) var padding: float = 1.2:
	set(value):
		padding = value
		_queue_refresh()
## Higher = snappier. 0 disables smoothing.
@export var smoothing: float = 12.0
@export var initial_pitch_deg: float = -20.0
@export var debug_print: bool = false

@onready var model_root: Node3D = $Model3DHost
@onready var pivot: Node3D = $Pivot
@onready var camera: Camera3D = $Pivot/Camera3D

# Current (displayed) and target state
var _yaw: float = 0.0
var _pitch: float = 0.0
var _distance: float = 5.0
var _pan: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _target_distance: float = 5.0
var _target_pan: Vector3 = Vector3.ZERO

var _fit_distance: float = 5.0
var _min_distance: float = 0.5
var _max_distance: float = 50.0
var _radius: float = 1.0
var _has_bounds: bool = false

var _user_moved: bool = false
var _dragging: bool = false
var _panning: bool = false

var _refresh_queued: bool = false
var _watched: Dictionary = {}   # instance_id -> Node


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------
func _ready() -> void:
	set_process(false)
	_normalize_rig()
	_watch_subtree(model_root)
	_queue_refresh()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_dragging = false
			_panning = false
			if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and is_visible_in_tree():
				_queue_refresh()


## Force the rig into a known state so the orbit centre, model and camera axis coincide.
func _normalize_rig() -> void:
	model_root.transform = Transform3D.IDENTITY
	pivot.transform = Transform3D.IDENTITY
	camera.transform = Transform3D.IDENTITY
	camera.h_offset = 0.0
	camera.v_offset = 0.0


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
## Re-measure and re-frame immediately. Usually unnecessary; changes below the
## model host are detected automatically. Call it after changes that emit no signal
## (e.g. swapping a MeshInstance3D's mesh).
func refresh_bounds() -> void:
	if not is_inside_tree() or not _rig_valid():
		return

	var aabb := _compute_aabb()
	# Degenerate bounds would give a zero radius, a zero fit distance and invalid near/far
	if aabb.size.length() < 0.0001:
		return   # keep the last valid framing

	var first := not _has_bounds
	var relative_zoom := _target_distance / maxf(_fit_distance, 0.000001)

	# Shift the host so the centre of the bounds sits at the pivot (origin).
	# The host has no rotation or scale, so this space matches the pivot space.
	# Re-running this is harmless: the measured centre is then ~0.
	model_root.position -= aabb.get_center()

	_radius = aabb.size.length() * 0.5
	var half_fov := deg_to_rad(camera.fov) * 0.5
	_fit_distance = (_radius / sin(half_fov)) * padding
	_min_distance = _radius * min_distance_factor
	_max_distance = _fit_distance * max_distance_factor

	camera.near = maxf(0.001, _fit_distance * 0.01)
	camera.far = _fit_distance + _radius * 20.0

	_has_bounds = true

	if _user_moved and not first:
		# Keep the user's orientation and relative zoom, adapt to the new size
		_target_distance = clampf(_fit_distance * relative_zoom, _min_distance, _max_distance)
		_target_pan = _target_pan.limit_length(_radius * max_pan_factor)
		_commit(false)
	else:
		reset_view(first)

	if debug_print:
		print("ModelViewer: radius = ", _radius, "  fit distance = ", _fit_distance)


## Return to the initial framing.
func reset_view(snap: bool = false) -> void:
	if not _has_bounds:
		return
	_target_yaw = 0.0
	_target_pitch = deg_to_rad(initial_pitch_deg)
	_target_distance = _fit_distance
	_target_pan = Vector3.ZERO
	_user_moved = false
	_commit(snap)


## Forget the current framing, e.g. before loading a completely different model.
func clear_view_state() -> void:
	_has_bounds = false
	_user_moved = false
	_queue_refresh()


# ---------------------------------------------------------------------------
# Watching the model subtree
# ---------------------------------------------------------------------------
func _rig_valid() -> bool:
	return is_instance_valid(model_root) and is_instance_valid(pivot) and is_instance_valid(camera)


func _connect_once(sig: Signal, callable: Callable) -> void:
	if not sig.is_connected(callable):
		sig.connect(callable)


func _disconnect_safe(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)


func _watch_subtree(root: Node) -> void:
	_watch(root)
	for n in root.find_children("*", "", true, false):
		_watch(n)


func _unwatch_subtree(root: Node) -> void:
	_unwatch(root)
	for n in root.find_children("*", "", true, false):
		_unwatch(n)


func _watch(node: Node) -> void:
	var id := node.get_instance_id()
	if _watched.has(id):
		return
	_watched[id] = node
	_connect_once(node.child_entered_tree, _on_child_entered)
	_connect_once(node.child_exiting_tree, _on_child_exiting)
	if node is Node3D:
		_connect_once((node as Node3D).visibility_changed, _queue_refresh)


func _unwatch(node: Node) -> void:
	_watched.erase(node.get_instance_id())
	_disconnect_safe(node.child_entered_tree, _on_child_entered)
	_disconnect_safe(node.child_exiting_tree, _on_child_exiting)
	if node is Node3D:
		_disconnect_safe((node as Node3D).visibility_changed, _queue_refresh)


func _on_child_entered(node: Node) -> void:
	_watch_subtree(node)   # covers already-populated subtrees (e.g. instanced scenes)
	_queue_refresh()


func _on_child_exiting(node: Node) -> void:
	_unwatch_subtree(node)
	_queue_refresh()       # deferred: the node is still in the tree during this signal


## Coalesces bursts of change notifications into one refresh per frame.
func _queue_refresh() -> void:
	if _refresh_queued or not is_node_ready():
		return
	_refresh_queued = true
	_do_queued_refresh.call_deferred()


func _do_queued_refresh() -> void:
	_refresh_queued = false
	_user_moved = false
	refresh_bounds()


# ---------------------------------------------------------------------------
# Measuring
# ---------------------------------------------------------------------------
## Combined AABB of all geometry, expressed in this node's local space.
func _compute_aabb() -> AABB:
	var result := AABB()
	var first := true
	var inv_self := global_transform.affine_inverse()

	for node in model_root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		if not gi.is_visible_in_tree() or gi.is_queued_for_deletion():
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


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not _has_bounds or not _rig_valid():
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = mb.pressed
				if mb.pressed and mb.double_click:
					reset_view()
			MOUSE_BUTTON_RIGHT:
				_panning = mb.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom(1.0 - zoom_step)
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom(1.0 + zoom_step)
				get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			_user_moved = true
			_target_yaw -= mm.relative.x * rotate_speed
			_target_pitch = clampf(
				_target_pitch - mm.relative.y * rotate_speed,
				deg_to_rad(min_pitch_deg),
				deg_to_rad(max_pitch_deg)
			)
			_request_update()
		if _panning:
			_pan_camera(mm.relative)

	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / (event as InputEventMagnifyGesture).factor)


func _zoom(factor: float) -> void:
	_user_moved = true
	_target_distance = clampf(_target_distance * factor, _min_distance, _max_distance)
	_request_update()


## Move the orbit pivot parallel to the screen plane.
func _pan_camera(relative: Vector2) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	# Camera3D.fov is vertical by default, horizontal when keep_aspect is KEEP_WIDTH
	var screen_extent := viewport_size.x if camera.keep_aspect == Camera3D.KEEP_WIDTH else viewport_size.y
	if screen_extent < 1.0:
		return   # viewport not ready yet
	var world_per_pixel := 2.0 * _target_distance * tan(deg_to_rad(camera.fov) * 0.5) / screen_extent

	# Camera axes derived from the target orientation (same Euler order as pivot.rotation)
	var cam_basis := Basis.from_euler(Vector3(_target_pitch, _target_yaw, 0.0))

	# Drag right -> scene follows the cursor right -> pivot moves left
	_user_moved = true
	_target_pan += (-cam_basis.x * relative.x + cam_basis.y * relative.y) * world_per_pixel
	_target_pan = _target_pan.limit_length(_radius * max_pan_factor)
	_request_update()


# ---------------------------------------------------------------------------
# Smooth update
# ---------------------------------------------------------------------------
func _commit(snap: bool) -> void:
	if snap:
		_snap()
	else:
		_request_update()


func _request_update() -> void:
	if smoothing <= 0.0:
		_snap()
	else:
		set_process(true)


func _snap() -> void:
	_yaw = _target_yaw
	_pitch = _target_pitch
	_distance = _target_distance
	_pan = _target_pan
	_apply_transform()


func _process(delta: float) -> void:
	if not _rig_valid():
		set_process(false)
		return

	var t := 1.0 - exp(-smoothing * delta)
	_yaw = lerp_angle(_yaw, _target_yaw, t)
	_pitch = lerpf(_pitch, _target_pitch, t)
	_distance = lerpf(_distance, _target_distance, t)
	_pan = _pan.lerp(_target_pan, t)

	var settled := absf(angle_difference(_yaw, _target_yaw)) < 0.0001 \
		and absf(_pitch - _target_pitch) < 0.0001 \
		and absf(_distance - _target_distance) < 0.0001 \
		and _pan.distance_to(_target_pan) < 0.0001
	if settled:
		_snap()
		set_process(false)   # stop processing until the next change
		return
	_apply_transform()


func _apply_transform() -> void:
	if not _rig_valid():
		return
	pivot.position = _pan
	pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	camera.position = Vector3(0.0, 0.0, _distance)
