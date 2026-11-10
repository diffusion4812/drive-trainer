@tool
extends Node2D

enum SignType { PLUS, MINUS }

@export var current_type: SignType = SignType.PLUS:
	set(value):
		current_type = value
		queue_redraw() # Instantly forces Godot to redraw the shape

@export var symbol_size: float = 10.0
@export var line_width: float = 2.0
@export var symbol_color: Color = Color.WHITE
@export var antialiased: bool = false

func _draw() -> void:
	var half: float = symbol_size / 2.0
	
	match current_type:
		SignType.MINUS:
			# Horizontal line centered at local (0,0)
			draw_line(Vector2(-half, 0), Vector2(half, 0), symbol_color, line_width, antialiased)
			
		SignType.PLUS:
			# Horizontal line
			draw_line(Vector2(-half, 0), Vector2(half, 0), symbol_color, line_width, antialiased)
			# Vertical line
			draw_line(Vector2(0, -half), Vector2(0, half), symbol_color, line_width, antialiased)
