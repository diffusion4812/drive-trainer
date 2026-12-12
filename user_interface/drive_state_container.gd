extends Control
class_name PanZoomViewer2D

## Pan / zoom viewer for a CanvasItem (Control or Node2D) that is a child of this node.
## The content may be assigned, swapped, or modified at any time; the viewer re-measures
## and re-frames itself automatically.

## Node to display. Must be a child of this viewer. Assigning at runtime attaches it automatically.
@export var content: CanvasItem:
	set(value):
		if content == value:
			return
		_detach_content()
		content = value
		_has_bounds = false
		_user_moved = false
		if is_node_ready():
			_attach_content()

@export var background_color: Color = Color(0.07, 0.08, 0.10):
	set(value):
		background_color = value
		queue_redraw()

@export_group("Zoom")
@export var zoom_step: float = 1.15
## Maximum zoom, relative to the fitted size.
@export var max_zoom: float = 6.0:
	set(value):
		max_zoom = maxf(value, 1.0)
## Minimum zoom, relative to the fitted size (1.0 = cannot zoom out past fit).
@export_range(0.1, 1.0) var min_zoom_factor: float = 1.0:
	set(value):
		min_zoom_factor = value
		if is_node_ready():
			_queue_refresh()

@export_group("Pan")
@export var pan_with_left_button: bool = true
@export var pan_with_middle_button: bool = true
@export var pan_with_right_button: bool = true
## Multiplier for two-finger trackpad scrolling (InputEventPanGesture). Tune to taste.
@export var pan_gesture_speed: float = 10.0

@export_group("Framing")
## Values above 1.0 leave a margin around the fitted content.
@export_range(0.5, 2.0, 0.01) var padding: float = 1.0:
	set(value):
		padding = value
		if is_node_ready():
			_queue_refresh()
## Higher = snappier. 0 disables smoothing.
@export var smoothing: float = 12.0
## Reset position/scale of the old content when it is replaced.
@export var restore_content_on_detach: bool = true
@export var debug_print: bool = false

# Current (displayed) and target state
var _scale: float = 1.0
var _pos: Vector2 = Vector2.ZERO
var _target_scale: float = 1.0
var _target_pos: Vector2 = Vector2.ZERO

var _rect: Rect2 = Rect2()          # content bounds, in content space
var _has_bounds: bool = false
var _fit_scale: float = 1.0
var _user_moved: bool = false
var _panning: bool = false

var _refresh_queued: bool = false
var _watched: Dictionary = {}       # instance_id -> Node


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------
func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)

	resized.connect(_on_resized)

	if content != null:
		_attach_content()
	else:
		push_warning("PanZoomViewer2D: no content assigned yet.")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_VISIBILITY_CHANGED:
			_panning = false
			if is_node_ready() and is_visible_in_tree():
				_queue_refresh()
		NOTIFICATION_FOCUS_EXIT:
			_panning = false


func _draw() -> void:
	if background_color.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), background_color)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
## Swap in new content. If keep_view is true, the user's current pan/zoom is preserved.
func set_content(new_content: CanvasItem, keep_view: bool = false) -> void:
	var was_moved := _user_moved
	content = new_content
	if keep_view:
		_user_moved = was_moved


## Re-measure the content immediately. Usually unnecessary; changes are detected automatically.
func refresh_bounds() -> void:
	if not _content_valid():
		return
	var r := _measure_content()
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return   # keep the last valid bounds
	var first := not _has_bounds
	_rect = r
	_has_bounds = true
	_update_fit()
	if _user_moved:
		_target_scale = maxf(_target_scale, _fit_scale * min_zoom_factor)
		_target_pos = _clamp_pos(_target_pos, _target_scale)
		_commit(first)
	else:
		reset_view(first)
	if debug_print:
		print("PanZoomViewer2D: bounds = ", _rect, "  fit scale = ", _fit_scale)


## Fit the whole content in view, centred.
func reset_view(snap: bool = false) -> void:
	if not _has_bounds:
		return
	_target_scale = _fit_scale
	_target_pos = _centered_pos(_fit_scale)
	_user_moved = false
	_commit(snap)


# ---------------------------------------------------------------------------
# Attaching / detaching content
# ---------------------------------------------------------------------------
func _content_valid() -> bool:
	return content != null and is_instance_valid(content)


func _attach_content() -> void:
	if not _content_valid():
		return

	if content.get_parent() != self:
		push_warning("PanZoomViewer2D: content should be a direct child of the viewer.")

	if content is Control:
		var c := content as Control
		c.set_anchors_preset(Control.PRESET_TOP_LEFT)
		c.pivot_offset = Vector2.ZERO

	_watch_subtree(content)
	_queue_refresh()


func _detach_content() -> void:
	for id in _watched:
		var n: Node = _watched[id]
		if is_instance_valid(n):
			_unwatch(n)
	_watched.clear()

	if _content_valid() and restore_content_on_detach:
		content.set("position", Vector2.ZERO)
		content.set("scale", Vector2.ONE)


func _watch_subtree(root: Node) -> void:
	_watch(root)
	for n in root.find_children("*", "", true, false):
		_watch(n)


func _unwatch_subtree(root: Node) -> void:
	_unwatch(root)
	for n in root.find_children("*", "", true, false):
		_unwatch(n)


func _connect_once(sig: Signal, callable: Callable) -> void:
	if not sig.is_connected(callable):
		sig.connect(callable)


func _disconnect_safe(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)


func _watch(node: Node) -> void:
	var id := node.get_instance_id()
	if _watched.has(id):
		return
	_watched[id] = node

	_connect_once(node.child_entered_tree, _on_child_entered)
	_connect_once(node.child_exiting_tree, _on_child_exiting)
	if node is CanvasItem:
		_connect_once((node as CanvasItem).visibility_changed, _queue_refresh)
	if node is Control:
		_connect_once((node as Control).resized, _queue_refresh)
	if node is Sprite2D:
		_connect_once((node as Sprite2D).texture_changed, _queue_refresh)


func _unwatch(node: Node) -> void:
	_watched.erase(node.get_instance_id())

	_disconnect_safe(node.child_entered_tree, _on_child_entered)
	_disconnect_safe(node.child_exiting_tree, _on_child_exiting)
	if node is CanvasItem:
		_disconnect_safe((node as CanvasItem).visibility_changed, _queue_refresh)
	if node is Control:
		_disconnect_safe((node as Control).resized, _queue_refresh)
	if node is Sprite2D:
		_disconnect_safe((node as Sprite2D).texture_changed, _queue_refresh)


func _on_child_entered(node: Node) -> void:
	_watch_subtree(node)   # covers already-populated subtrees (e.g. instanced scenes)
	_queue_refresh()


func _on_child_exiting(node: Node) -> void:
	_unwatch_subtree(node)
	_queue_refresh()       # deferred: the node is still in the tree during this signal


## Coalesces bursts of change notifications into one refresh per frame.
func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_do_queued_refresh.call_deferred()


func _do_queued_refresh() -> void:
	_refresh_queued = false
	_user_moved = false
	if is_inside_tree():
		refresh_bounds()


# ---------------------------------------------------------------------------
# Bounds and framing
# ---------------------------------------------------------------------------
## Bounds of the content expressed in the content's own local space.
func _measure_content() -> Rect2:
	var result := Rect2()
	var first := true
	var inv := content.get_global_transform().affine_inverse()

	var nodes: Array = [content]
	nodes.append_array(content.find_children("*", "CanvasItem", true, false))

	for n in nodes:
		var ci := n as CanvasItem
		if not ci.is_visible_in_tree() or ci.is_queued_for_deletion():
			continue
		var local_rect := Rect2()
		if ci is Control:
			local_rect = Rect2(Vector2.ZERO, (ci as Control).size)
		elif ci is Sprite2D:
			local_rect = (ci as Sprite2D).get_rect()
		else:
			continue
		if local_rect.size == Vector2.ZERO:
			continue
		var in_content: Rect2 = (inv * ci.get_global_transform()) * local_rect
		if first:
			result = in_content
			first = false
		else:
			result = result.merge(in_content)
	return result


func _update_fit() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _rect.size.x <= 0.0 or _rect.size.y <= 0.0:
		return
	_fit_scale = minf(size.x / _rect.size.x, size.y / _rect.size.y) / maxf(padding, 0.01)


func _centered_pos(s: float) -> Vector2:
	return (size - _rect.size * s) * 0.5 - _rect.position * s


func _clamp_pos(p: Vector2, s: float) -> Vector2:
	var offset := _rect.position * s
	var scaled := _rect.size * s
	for axis in 2:
		if scaled[axis] <= size[axis]:
			p[axis] = (size[axis] - scaled[axis]) * 0.5 - offset[axis]   # smaller than view: centre
		else:
			p[axis] = clampf(p[axis], size[axis] - scaled[axis] - offset[axis], -offset[axis])  # no empty gaps
	return p


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if not _content_valid() or not _has_bounds:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed and mb.double_click:
					_panning = false
					reset_view()
				else:
					_panning = mb.pressed and pan_with_left_button
				accept_event()
			MOUSE_BUTTON_MIDDLE:
				if mb.pressed and mb.double_click:
					_panning = false
					reset_view()
				else:
					_panning = mb.pressed and pan_with_middle_button
				accept_event()
			MOUSE_BUTTON_RIGHT:
				_panning = mb.pressed and pan_with_right_button
				accept_event()
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_at(mb.position, zoom_step)
				accept_event()   # always consume, so parents (e.g. ScrollContainer) don't scroll
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(mb.position, 1.0 / zoom_step)
				accept_event()

	elif event is InputEventMouseMotion and _panning:
		_pan_by((event as InputEventMouseMotion).relative)
		accept_event()

	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_at(mg.position, mg.factor)
		accept_event()

	elif event is InputEventPanGesture:
		_pan_by(-(event as InputEventPanGesture).delta * pan_gesture_speed)
		accept_event()


func _pan_by(delta_px: Vector2) -> void:
	_user_moved = true
	_target_pos = _clamp_pos(_target_pos + delta_px, _target_scale)
	_request_update()


func _zoom_at(pos: Vector2, factor: float) -> void:
	var old_s := _target_scale
	var new_s := clampf(old_s * factor, _fit_scale * min_zoom_factor, _fit_scale * max_zoom)
	if is_equal_approx(new_s, old_s):
		return
	# Keep the content point under the cursor fixed while zooming
	var local := (pos - _target_pos) / old_s
	_target_scale = new_s
	_target_pos = _clamp_pos(pos - local * new_s, new_s)
	_user_moved = true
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
	_scale = _target_scale
	_pos = _target_pos
	_apply_transform()


func _process(delta: float) -> void:
	if not _content_valid():
		set_process(false)
		return

	var t := 1.0 - exp(-smoothing * delta)
	_scale = lerpf(_scale, _target_scale, t)
	_pos = _pos.lerp(_target_pos, t)   # linear in both, so the cursor anchor stays exact

	if absf(_scale - _target_scale) < 0.0001 and _pos.distance_to(_target_pos) < 0.01:
		_snap()
		set_process(false)   # settled: stop processing until the next change
		return
	_apply_transform()


func _apply_transform() -> void:
	if not _content_valid():
		return
	content.set("position", _pos)
	content.set("scale", Vector2(_scale, _scale))


func _on_resized() -> void:
	queue_redraw()
	if not _has_bounds or not _content_valid() or size.x <= 0.0 or size.y <= 0.0:
		return

	# Remember the relative zoom so the user's zoom level survives the resize
	var relative_zoom := _target_scale / maxf(_fit_scale, 0.000001)
	_update_fit()

	if not _user_moved:
		reset_view(true)   # untouched view always stays fully fitted
		return

	_target_scale = maxf(relative_zoom * _fit_scale, _fit_scale * min_zoom_factor)
	_target_pos = _clamp_pos(_target_pos, _target_scale)
	_snap()
