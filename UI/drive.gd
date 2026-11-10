extends Control

@export var content: Control
@export var design_size := Vector2(600.0, 300.0)
@export var background_color := Color(0.07, 0.08, 0.10)   # same as the diagram's Background
@export var max_zoom := 6.0        # relative to the fitted size
@export var zoom_step := 1.15      # factor per wheel notch

var _fit_scale := 1.0
var _user_moved := false           # true once the user has zoomed or panned
var _panning := false

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Panel and diagram share one background colour, so letterbox bands are invisible
	var sb := StyleBoxFlat.new()
	sb.bg_color = background_color
	add_theme_stylebox_override("panel", sb)

	content.set_anchors_preset(Control.PRESET_TOP_LEFT)
	content.pivot_offset = Vector2.ZERO
	content.size = design_size

	resized.connect(_on_resized)
	visibility_changed.connect(_on_resized)
	_fit()                    # immediate attempt
	_fit.call_deferred()      # again once the parent has assigned the final size

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					_zoom_at(event.position, zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_zoom_at(event.position, 1.0 / zoom_step)
			MOUSE_BUTTON_MIDDLE:
				_panning = event.pressed
				if event.pressed and event.double_click:
					_panning = false
					_fit()          # double middle-click resets the view
				accept_event()
	elif event is InputEventMouseMotion and _panning:
		content.position += event.relative
		_user_moved = true
		_clamp_position()
		accept_event()

func _zoom_at(pos: Vector2, factor: float) -> void:
	var old_s := content.scale.x
	var new_s := clampf(old_s * factor, _fit_scale, _fit_scale * max_zoom)
	if is_equal_approx(new_s, old_s):
		return
	# Keep the diagram point under the cursor fixed while zooming
	var local := (pos - content.position) / old_s
	content.scale = Vector2(new_s, new_s)
	content.position = pos - local * new_s
	_user_moved = true
	_clamp_position()
	accept_event()

func _clamp_position() -> void:
	var scaled := design_size * content.scale.x
	var p := content.position
	for axis in 2:
		if scaled[axis] <= size[axis]:
			p[axis] = (size[axis] - scaled[axis]) * 0.5                  # smaller than view: centre
		else:
			p[axis] = clampf(p[axis], size[axis] - scaled[axis], 0.0)    # no empty gaps
	content.position = p

func _fit() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_fit_scale = minf(size.x / design_size.x, size.y / design_size.y)
	content.scale = Vector2(_fit_scale, _fit_scale)
	content.position = (size - design_size * _fit_scale) * 0.5
	_user_moved = false

func _on_resized() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	if not _user_moved:
		_fit()                # untouched view always stays fully zoomed out
		return
	# Keep the user's view, but never zoom out below the new fitted size
	_fit_scale = minf(size.x / design_size.x, size.y / design_size.y)
	var s := maxf(content.scale.x, _fit_scale)
	content.scale = Vector2(s, s)
	_clamp_position()
