class_name Brake extends Node

var max_torque_nm := 200.0    # at the reel shaft, 100 % slider
var apply_rate    := 50.0     # Nm/s, ramp rate when applying
var release_rate  := 100.0    # Nm/s, ramp rate when releasing
var omega_0       := 0.5      # rad/s, standstill blending

var level := 0.0                      # application (%)
var applied_nm := 0.0                 # ramped torque magnitude actually used (Nm)
var torque_nm := 0.0                  # last computed torque, for plot and label

func step(dt: float) -> void:
	var target_nm := level * max_torque_nm
	var rate := apply_rate if target_nm > applied_nm else release_rate
	applied_nm = move_toward(applied_nm, target_nm, rate * dt)

# Positive result opposes positive rotation
func get_torque(omega_reel_rad_s: float) -> float:
	torque_nm = applied_nm * tanh(omega_reel_rad_s / omega_0)
	return torque_nm
