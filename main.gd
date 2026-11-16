extends Control

@onready var license_button: Button = %SimButtons/Licence
@onready var reset_button: Button = %SimButtons/Reset
@onready var enable_advanced_checkbox: CheckButton = %AdvancedFeaturesCheckbox/CheckButton

@onready var drive_button: Button = %ControlButtons/DriveButton
@onready var motor_button: Button = %ControlButtons/MotorButton
@onready var gearbox_button: Button = %ControlButtons/GearboxButton
@onready var load_button: Button = %ControlButtons/LoadButton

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
