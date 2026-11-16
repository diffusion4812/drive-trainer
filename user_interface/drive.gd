extends Control
class_name PanZoomViewer2D

## Node to display. Can be a Control or a Node2D (anything with position and scale).
@export var content: CanvasItem
## Leave at (0, 0) to measure the content automatically from its visible
## Control / Sprite2D children. Set a value to force a fixed logical size.
@export var design_size := Vector2.ZERO
@export var background_color := Color(0.07, 0.08, 0.10)

@export_group("Zoom")
@export var zoom_step: float = 1.15
## Maximum zoom, relative to the fitted size.
@export var max_zoom: float = 6.0
## Minimum zoom, relative to the fitted size (1.0 = cannot zoom out past fit).
@export_range(0.1, 1.0) var min_zoom_factor: float = 1.0

@export_group("Pan")
@export var pan_with_left_button: bool = true
@export var pan_with_middle_button: bool = true
@export var pan_with_right_button: bool = true

@export_group("Framing")
@export var padding: float = 1.0
@export var smoothing: float = 12.0
@export var debug_print: bool = false

# Current (displayed) and target state
var _scale: float = 1.0
var _pos: Vector2 = Vector2.ZERO
var _target_scale: float = 1.0
var _target_pos: Vector2 = Vector2.ZERO

var _rect: Rect2 = Rect2(Vector2.ZERO, Vector2(600.0, 300.0))  # content bounds, content space
var _fit_scale: float = 1.0
var _user_moved: bool = false
var _panning: bool = false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	if content == null:
		push_warning("PanZoomViewer2D: no content assigned.")
		set_process(false)
		return

	if content is Control:
		var c := content as Control
		c.set_anchors_preset(Control.PRESET_TOP_LEFT)
		c.pivot_offset = Vector2.ZERO
		if design_size != Vector2.ZERO:
			c.size = design_size

	resized.connect(_on_resized)
	visibility_changed.connect(_on_resized)

	refresh_bounds()
	refresh_bounds.call_deferred()   # again once layout/parent sizes are final


func _draw() -> void:
	pass
	#if background_color.a > 0.0:
	#	draw_rect(Rect2(Vector2.ZERO, size), background_color)


# ---------------------------------------------------------------------------
# Bounds and framing
# ---------------------------------------------------------------------------
## Re-measure the content. Call this if the content changes at runtime.
func refresh_bounds() -> void:
	if content == null:
		return
	_rect = _measure_content()
	if _rect.size.x <= 0.0 or _rect.size.y <= 0.0:
		push_warning("PanZoomViewer2D: no visible content found.")
		return
	_update_fit()
	if _user_moved:
		_target_scale = maxf(_target_scale, _fit_scale * min_zoom_factor)
		_target_pos = _clamp_pos(_target_pos, _target_scale)
		_snap()
	else:
		reset_view(true)
	if debug_print:
		print("PanZoomViewer2D: bounds = ", _rect, "  fit scale = ", _fit_scale)


## Bounds of the content expressed in the content's own local space.
func _measure_content() -> Rect2:
	if design_size != Vector2.ZERO:
		return Rect2(Vector2.ZERO, design_size)

	var result := Rect2()
	var first := true
	var inv := content.get_global_transform().affine_inverse()

	var nodes: Array = [content]
	nodes.append_array(content.find_children("*", "CanvasItem", true, false))

	for n in nodes:
		var ci := n as CanvasItem
		if not ci.is_visible_in_tree():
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
	_fit_scale = minf(size.x / _rect.size.x, size.y / _rect.size.y) / padding


func _centered_pos(s: float) -> Vector2:
	return (size - _rect.size * s) * 0.5 - _rect.position * s


## Fit the whole content in view, centred.
func reset_view(snap: bool = false) -> void:
	_target_scale = _fit_scale
	_target_pos = _centered_pos(_fit_scale)
	_user_moved = false
	if snap:
		_snap()
	else:
		_request_update()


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
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(mb.position, 1.0 / zoom_step)

	elif event is InputEventMouseMotion and _panning:
		_user_moved = true
		_target_pos = _clamp_pos(_target_pos + (event as InputEventMouseMotion).relative, _target_scale)
		_request_update()
		accept_event()

	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_at(mg.position, mg.factor)
		accept_event()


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
	accept_event()


# ---------------------------------------------------------------------------
# Smooth update
# ---------------------------------------------------------------------------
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
	var t := 1.0 - exp(-smoothing * delta)
	_scale = lerpf(_scale, _target_scale, t)
	_pos = _pos.lerp(_target_pos, t)   # linear in both, so the cursor anchor stays exact

	if absf(_scale - _target_scale) < 0.0001 and _pos.distance_to(_target_pos) < 0.01:
		_snap()
		set_process(false)   # settled: stop processing until the next input
		return
	_apply_transform()


func _apply_transform() -> void:
	content.set("position", _pos)
	content.set("scale", Vector2(_scale, _scale))


func _on_resized() -> void:
	if content == null or size.x <= 0.0 or size.y <= 0.0:
		return
	queue_redraw()
	_update_fit()
	if not _user_moved:
		reset_view(true)   # untouched view always stays fully fitted
		return
	# Keep the user's view, but never zoom out below the new fitted size
	_target_scale = maxf(_target_scale, _fit_scale * min_zoom_factor)
	_target_pos = _clamp_pos(_target_pos, _target_scale)
	_snap()
