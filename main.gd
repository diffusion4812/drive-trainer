extends Control

@onready var license_button: Button = %SimButtons/Licence
@onready var reset_button: Button = %SimButtons/Reset
@onready var enable_advanced_checkbox: CheckButton = %AdvancedFeaturesCheckbox/CheckButton

@onready var drive_button: Button = %ControlButtons/DriveButton
@onready var motor_button: Button = %ControlButtons/MotorButton
@onready var gearbox_button: Button = %ControlButtons/GearboxButton
@onready var load_button: Button = %ControlButtons/LoadButton

@onready var motor_brake_button: Button = %MotorBrakeParams/HBoxContainer/PanelContainer/Button
@onready var motor_brake_progress: ProgressBar = %MotorBrakeParams/HBoxContainer/PanelContainer/ProgressBar
@onready var load_brake_spinbox: SpinBox = %LoadBrakeParams/HBoxContainer/HBoxContainer/SpinBox
@onready var load_brake_button: Button = %LoadBrakeParams/HBoxContainer/HBoxContainer/PanelContainer/Button
@onready var load_brake_progress: ProgressBar = %LoadBrakeParams/HBoxContainer/HBoxContainer/PanelContainer/ProgressBar

@export var _motor_brake: Brake
@export var _load_brake: Brake
var _is_load_brake_held: bool = false

const about_scene: PackedScene = preload("res://user_interface/license/license.tscn")

func _ready() -> void:
	license_button.pressed.connect(func() -> void:
		var popup = about_scene.instantiate()
		get_tree().root.add_child(popup)
		
		# 1. Find the RichTextLabel inside your pop-up scene
		var label: RichTextLabel = popup.get_node("RichTextLabel") 
		label.clear() # Clear any placeholder text
		
		# 2. Automatically generate the main Godot MIT License text
		label.append_text("[b]Godot Engine Copyright & License[/b]\n")
		label.append_text("—".repeat(40) + "\n\n")
		label.append_text(Engine.get_license_text() + "\n\n")
		
		# 3. Automatically append all required third-party component licenses
		label.append_text("[b]Third-Party Engine Components[/b]\n")
		label.append_text("—".repeat(40) + "\n")
		
		var copyright_info: Array = Engine.get_copyright_info()
		for component in copyright_info:
			label.append_text("\n[b]" + component["name"] + "[/b]\n")
			for part in component["parts"]:
				for holder in part["copyright"]:
					label.append_text("© " + holder + "\n")
				label.append_text("License: " + part["license"] + "\n")
		
		# 4. Open the window
		popup.popup_centered()
	)

	reset_button.pressed.connect(func() -> void: SimHub.reset_all())
	enable_advanced_checkbox.toggled.connect(
		func(v) -> void:
			drive_button.visible = v
			motor_button.visible = v
			gearbox_button.visible = v
			load_button.visible = v
	)

	motor_brake_button.toggled.connect(
		func(pressed: bool) -> void:
			SimHub.get_store(&"Motor Brake").set_value("Interface.AppliedLevel", 1.0 if pressed else 0.0)
	)

# Apply the brake level when pressed down
	load_brake_button.button_down.connect(
		func() -> void:
			_is_load_brake_held = true # Mark as held
			SimHub.get_store(&"Load Brake").set_value("Interface.AppliedLevel", load_brake_spinbox.value / 100.0)
	)
	
	# Reset or release the brake when let go
	load_brake_button.button_up.connect(
		func() -> void:
			_is_load_brake_held = false # Mark as released
			SimHub.get_store(&"Load Brake").set_value("Interface.AppliedLevel", 0.0)
	)

	# 2. Intercept GUI input events directly on the button
	load_brake_button.gui_input.connect(
		func(event: InputEvent) -> void:
			# Only care about mouse wheel movements while the button is held down
			if _is_load_brake_held and event is InputEventMouseButton and event.is_pressed():

				# Scroll Up: Increase spinbox value
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					load_brake_spinbox.value += 1.0 # Adjust step size as needed
					# Update the store immediately with the new value
					SimHub.get_store(&"Load Brake").set_value("Interface.AppliedLevel", load_brake_spinbox.value / 100.0)
					
				# Scroll Down: Decrease spinbox value
				elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					load_brake_spinbox.value -= 1.0 # Adjust step size as needed
					# Update the store immediately with the new value
					SimHub.get_store(&"Load Brake").set_value("Interface.AppliedLevel", load_brake_spinbox.value / 100.0)
	)
	
	SimHub.get_store(&"Sim").watch("Config.TimeScale", func(v) -> void: Engine.time_scale = v)
	SimHub.get_store(&"Sim").watch("Config.PhysicsRate", func(v) -> void: Engine.physics_ticks_per_second = v)

func _process(_delta: float) -> void:
	motor_brake_progress.value = _motor_brake.applied_nm / _motor_brake.max_torque_nm
	load_brake_progress.value = _load_brake.applied_nm / _load_brake.max_torque_nm
