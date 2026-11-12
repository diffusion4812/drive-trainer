class_name Brake extends Node

@export var max_torque_nm := 200.0   # at the reel shaft, 100 % slider
@export var response_s    := 0.15    # smoothing, 0 = instant
@export var omega_0       := 0.5     # rad/s, standstill blending

var level := 0.0                     # 0..1, set by the slider
var applied := 0.0                   # smoothed level actually used
var torque_nm := 0.0                 # last computed torque, for plot and label

func _physics_process(dt: float) -> void:
	if response_s <= 0.0:
		applied = level
	else:
		applied = lerpf(applied, level, 1.0 - exp(-dt / response_s))

# Positive result opposes positive rotation
func get_torque(omega_reel_rad_s: float) -> float:
	torque_nm = applied * max_torque_nm * tanh(omega_reel_rad_s / omega_0)
	return torque_nm
