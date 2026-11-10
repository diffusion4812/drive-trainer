extends VBoxContainer

@onready var header_button = $Button
@onready var content_container = $MarginContainer
@onready var content_vbox = $MarginContainer/VBoxContainer

func setup(title: String, depth: int):
    header_button.text = " > " + title
    header_button.toggled.connect(_on_toggled)
    content_container.visible = false
    
    # Indent nested sections visually
    $MarginContainer.add_theme_constant_override("margin_left", 20)
    
    # Style based on depth (Optional: make top level headers darker/bolder)
    if depth == 0:
        header_button.add_theme_color_override("font_color", Color.CYAN)

func _on_toggled(is_pressed: bool):
    content_container.visible = is_pressed
    header_button.text = (" v " if is_pressed else " > ") + header_button.text.substr(3)

func get_content_node():
    return content_vbox
