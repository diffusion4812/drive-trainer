extends Label

@onready var info_panel: Label = $InfoLabel

const MARGIN := 8.0
const FADE_TIME := 0.15

var _tween: Tween

func _ready() -> void:
	# --- Icon (this node) ---
	text = "i"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	custom_minimum_size = Vector2(24, 24)
	mouse_filter = Control.MOUSE_FILTER_STOP   # Labels ignore the mouse by default

	# --- Info panel (child label) ---
	info_panel.text = "Click and drag: Rotate\nMouse wheel: Zoom in/out\nRight-click and drag: Pan"
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.top_level = true        # Position independently of the icon
	info_panel.modulate.a = 0.0
	info_panel.visible = false

	# A Label has no background by default, so add one via a StyleBox
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.95)
	style.set_corner_radius_all(6)
	style.set_border_width_all(1)
	style.border_color = Color(1, 1, 1, 0.25)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	info_panel.add_theme_stylebox_override("normal", style)

	mouse_entered.connect(_show_info)
	mouse_exited.connect(_hide_info)

func _show_info() -> void:
	info_panel.reset_size()

	# Place the panel below the icon, right-aligned to it
	var pos := global_position + Vector2(size.x - info_panel.size.x, size.y + MARGIN)

	# Keep the panel inside the viewport
	var viewport_size := get_viewport_rect().size
	pos.x = clamp(pos.x, MARGIN, max(MARGIN, viewport_size.x - info_panel.size.x - MARGIN))
	pos.y = clamp(pos.y, MARGIN, max(MARGIN, viewport_size.y - info_panel.size.y - MARGIN))
	info_panel.global_position = pos

	info_panel.visible = true
	_fade_to(1.0)

func _hide_info() -> void:
	_fade_to(0.0, true)

func _fade_to(alpha: float, hide_when_done := false) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(info_panel, "modulate:a", alpha, FADE_TIME)
	if hide_when_done:
		_tween.tween_callback(func(): info_panel.visible = false)
