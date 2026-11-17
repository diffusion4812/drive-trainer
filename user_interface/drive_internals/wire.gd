extends Node2D

func show_value(text: String, col: Color) -> void:
	$Line.default_color = col
	$Head.color = col
	var label := get_node_or_null("Tag/ValueLabel") as Label
	if label != null:
		label.text = text
		label.add_theme_color_override("font_color", col)
