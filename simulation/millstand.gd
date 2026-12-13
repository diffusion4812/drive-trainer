class_name Millstand extends Node

@export var roll_radius: float = 0.4          # m
@export var speed_ref_rpm: float = 0.0        # work roll speed reference
@export var accel_rpm_s: float = 200.0        # ramp limit
@export var forward_slip: float = 0.0         # e.g. 0.05 = 5 % faster strip exit

var omega: float = 0.0  # rad/s, ramped

func step(delta: float) -> void:
	var target := speed_ref_rpm * TAU / 60.0
	var max_step := accel_rpm_s * TAU / 60.0 * delta
	omega = move_toward(omega, target, max_step)

## Strip exit speed in m/s.
func get_strip_speed() -> float:
	return omega * roll_radius * (1.0 + forward_slip)
