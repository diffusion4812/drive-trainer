extends Control

@onready var reset_button: Button = %ResetSimButton/Button
@onready var enable_advanced_checkbox: CheckButton = %AdvancedFeaturesCheckbox/CheckButton

@onready var drive_button: Button = %ControlButtons/DriveButton
@onready var motor_button: Button = %ControlButtons/MotorButton
@onready var gearbox_button: Button = %ControlButtons/GearboxButton
@onready var load_button: Button = %ControlButtons/LoadButton

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	reset_button.pressed.connect(func() -> void: SimHub.reset_all())
	enable_advanced_checkbox.toggled.connect(
		func(v) -> void:
			drive_button.visible = v
			motor_button.visible = v
			gearbox_button.visible = v
			load_button.visible = v
	)
