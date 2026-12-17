class_name FlowWire
extends Node2D

var _last_text: String
var _last_color: Color
var _has_value: bool = false

func show_value(text: String, col: Color) -> void:
	if _has_value and text == _last_text and col == _last_color:
		return
	_last_text = text
	_last_color = col
	_has_value = true
	$Line.default_color = col
	$Head.color = col
	var label := get_node_or_null("Tag/ValueLabel") as Label
	if label != null:
		label.text = text
		label.add_theme_color_override("font_color", col)
