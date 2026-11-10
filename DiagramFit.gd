@tool
class_name DiagramFit
extends Panel

@export var content: Panel
@export var design_size := Vector2(1560.0, 600.0)

func _ready() -> void:
	custom_minimum_size = design_size * 0.5   # smallest allowed scale of 50%
	resized.connect(_fit)
	_fit()

func _fit() -> void:
	if content == null:
		return
	content.pivot_offset = Vector2.ZERO
	content.size = design_size
	var s := minf(size.x / design_size.x, size.y / design_size.y)
	content.scale = Vector2(s, s)
	content.position = (size - design_size * s) * 0.5   # centre, letterboxed
