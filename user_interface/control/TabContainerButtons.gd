extends VBoxContainer

@onready var tab_container: TabContainer = $Tabs
@onready var tab_button_bar: HBoxContainer = $Buttons

var _style_selected: StyleBox
var _style_unselected: StyleBox
var _style_hovered: StyleBox
var _style_focus: StyleBox


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	tab_button_bar.add_theme_constant_override("separation", 0)
	tab_container.tabs_visible = false

	# Cache the styles once from the TabContainer's theme
	_style_selected = tab_container.get_theme_stylebox("tab_selected")
	_style_unselected = tab_container.get_theme_stylebox("tab_unselected")
	_style_hovered = tab_container.get_theme_stylebox("tab_hovered")
	_style_focus = tab_container.get_theme_stylebox("tab_focus")


## Applies the tab look to a button. Called by main.gd for each generated button.
func style_tab_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("pressed", _style_selected)
	btn.add_theme_stylebox_override("hover_pressed", _style_selected)
	btn.add_theme_stylebox_override("normal", _style_unselected)
	btn.add_theme_stylebox_override("hover", _style_hovered)
	btn.add_theme_stylebox_override("focus", _style_focus)
