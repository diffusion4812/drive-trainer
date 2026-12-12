class_name Gearbox extends Node

## Transmission properties
var ratio      : float = -5.0:    # Reduction ratio (e.g., 5:1)
	set(v):
		if is_zero_approx(v):
			ratio = 0.00001
		else:
			ratio = v

var efficiency : float = 0.96   # 0.0 to 1.0
var inertia    : float = 0.02   # Internal gears inertia (kg·m²)
var friction   : float = 0.005  # Internal viscous friction

## Converts motor speed to output speed
func get_output_speed(omega_motor: float) -> float:
	return omega_motor / ratio

## Converts load torque back to the motor shaft (Reflected Torque)
## T_reflected = (T_load / (ratio * efficiency)) + T_internal_losses
func get_reflected_torque(t_load: float, omega_motor: float) -> float:
	var internal_friction = friction * omega_motor
	var reflected = (t_load / (ratio * efficiency)) + internal_friction
	return reflected

## The motor "feels" the load's inertia differently through a gear
## J_reflected = J_load / (ratio^2)
func get_reflected_inertia(j_load: float) -> float:
	return (j_load / (ratio ** 2)) + inertia
