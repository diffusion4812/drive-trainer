extends Control

@onready var drive_run_button: Button = %InterfaceParams/DriveState/HBoxContainer/RunButton
@onready var drive_idle_button: Button = %InterfaceParams/DriveState/HBoxContainer/IdleButton

@onready var motor_brake_button: Button = %MotorBrakeParams/HBoxContainer/PanelContainer/Button
@onready var motor_brake_progress: ProgressBar = %MotorBrakeParams/HBoxContainer/PanelContainer/ProgressBar

@onready var load_brake_spinbox: SpinBox = %LoadBrakeParams/HBoxContainer/HBoxContainer/SpinBox
@onready var load_brake_button: Button = %LoadBrakeParams/HBoxContainer/HBoxContainer/PanelContainer/Button
@onready var load_brake_progress: ProgressBar = %LoadBrakeParams/HBoxContainer/HBoxContainer/PanelContainer/ProgressBar

var _sim: FlywheelSimulation
var _is_load_brake_held: bool = false

func _ready() -> void:
	_sim = get_tree().get_first_node_in_group(&"scenario_simulation") as FlywheelSimulation
	if _sim == null:
		push_error("%s requires a FlywheelSimulation in group 'scenario_simulation'" % name)
		set_process(false)
		return

	drive_run_button.pressed.connect(func() -> void:
		SimHub.get_store(&"Drive").set_value("Interface.State", Drive.State.RUNNING)
		drive_idle_button.button_pressed = false
	)
	drive_idle_button.pressed.connect(func() -> void:
		SimHub.get_store(&"Drive").set_value("Interface.State", Drive.State.IDLE)
		drive_run_button.button_pressed = false
	)
	drive_run_button.button_pressed = true if SimHub.get_store(&"Drive").get_value("Interface.State", false) else false
	drive_idle_button.button_pressed = false if SimHub.get_store(&"Drive").get_value("Interface.State", true) else true

	motor_brake_button.toggled.connect(func(pressed: bool) -> void:
		SimHub.get_store(&"Motor Brake").set_value("Interface.AppliedLevel", 1.0 if pressed else 0.0)
	)

	load_brake_button.button_down.connect(func() -> void:
		_is_load_brake_held = true
		_apply_load_brake()
	)
	load_brake_button.button_up.connect(func() -> void:
		_is_load_brake_held = false
		_set_load_brake_level(0.0)
	)
	load_brake_button.gui_input.connect(_on_load_brake_gui_input)

func _process(_delta: float) -> void:
	var motor_brake: Brake = _sim.motor_brake
	var load_brake: Brake = _sim.load_brake
	
	if motor_brake.max_torque_nm > 0.0:
		motor_brake_progress.value = motor_brake.applied_nm / motor_brake.max_torque_nm
	if load_brake.max_torque_nm > 0.0:
		load_brake_progress.value = load_brake.applied_nm / load_brake.max_torque_nm

func _on_load_brake_gui_input(event: InputEvent) -> void:
	if not (_is_load_brake_held and event is InputEventMouseButton and event.is_pressed()):
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		load_brake_spinbox.value += 1.0
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		load_brake_spinbox.value -= 1.0
	else:
		return
	_apply_load_brake()

func _apply_load_brake() -> void:
	_set_load_brake_level(load_brake_spinbox.value / 100.0)

func _set_load_brake_level(level: float) -> void:
	SimHub.get_store(&"Load Brake").set_value("Interface.AppliedLevel", level)
