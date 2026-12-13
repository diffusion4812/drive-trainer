class_name Deflector extends Node

@export var radius: float = 0.3
@export var response_time: float = 0.2   # s, how quickly the roll follows the strip

var omega: float = 0.0  # rad/s

## v_strip: speed of the strip at the roll (m/s).
func step(v_strip: float, delta: float) -> void:
	var target := v_strip / maxf(radius, 0.001)
	var k := 1.0 - exp(-delta / maxf(response_time, 0.001))
	omega = lerpf(omega, target, k)
