extends VBoxContainer

@onready var tab_container: TabContainer = $TabContainer
@onready var tab_buttons: Array[Button] = [
	$ControlButtons/InterfaceButton,
	$ControlButtons/PLCButton,
	$ControlButtons/DriveButton,
	$ControlButtons/MotorButton,
	$ControlButtons/GearboxButton,
	$ControlButtons/LoadButton,
	$ControlButtons/SimulationButton
]

func _ready() -> void:
	# 1. Create a shared ButtonGroup so only one button stays toggled at a time
	var group = ButtonGroup.new()
	
	# 2. Grab the exact StyleBoxes from the TabContainer's default theme
	var style_selected = tab_container.get_theme_stylebox("tab_selected")
	var style_unselected = tab_container.get_theme_stylebox("tab_unselected")
	var style_hovered = tab_container.get_theme_stylebox("tab_hovered")
	var style_focus = tab_container.get_theme_stylebox("tab_focus")
	
	add_theme_constant_override("separation", 0)

	for i in range(tab_buttons.size()):
		var btn = tab_buttons[i]
		
		# 3. Enable toggle mode and assign the shared ButtonGroup
		btn.toggle_mode = true
		btn.button_group = group
		
		# 4. Apply the tab styles to the button states
		btn.add_theme_stylebox_override("pressed", style_selected)
		btn.add_theme_stylebox_override("hover_pressed", style_selected)
		btn.add_theme_stylebox_override("normal", style_unselected)
		btn.add_theme_stylebox_override("hover", style_hovered)
		btn.add_theme_stylebox_override("focus", style_focus)
		
		# 5. Connect the click signal
		btn.pressed.connect(func(): tab_container.current_tab = i)
	
	# Select the first tab on startup
	tab_buttons[0].button_pressed = true
