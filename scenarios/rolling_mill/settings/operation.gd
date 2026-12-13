extends Control

@onready var drive_run_button: Button = %InterfaceParams/DriveState/HBoxContainer/RunButton
@onready var drive_idle_button: Button = %InterfaceParams/DriveState/HBoxContainer/IdleButton

@onready var motor_brake_button: Button = %MotorBrakeParams/HBoxContainer/PanelContainer/Button
@onready var motor_brake_progress: ProgressBar = %MotorBrakeParams/HBoxContainer/PanelContainer/ProgressBar

var _sim: RollingMillSimulation

func _ready() -> void:
	_sim = get_tree().get_first_node_in_group(&"scenario_simulation") as RollingMillSimulation
	if _sim == null:
		push_error("%s requires a RollingMillSimulation in group 'scenario_simulation'" % name)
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

	motor_brake_button.toggled.connect(func(pressed: bool) -> void:
		SimHub.get_store(&"Motor Brake").set_value("Interface.AppliedLevel", 1.0 if pressed else 0.0)
	)

func _process(_delta: float) -> void:
	var motor_brake: Brake = _sim.motor_brake
	
	if motor_brake.max_torque_nm > 0.0:
		motor_brake_progress.value = motor_brake.applied_nm / motor_brake.max_torque_nm
