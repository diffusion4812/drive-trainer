class_name Load extends Node

## Mechanical properties of the driven equipment
var inertia  : float = 35.0    # J_load (kg·m²)
var friction : float = 0.060   # B_load (N·m·s/rad)

## Dynamic state
var torque_reaction : float = 0.0 # Torque opposing the motor
var static_load     : float = 0.0 # Constant torque (e.g., gravity/lifting)

## Calculates the load torque based on current speed.
## If the load has high inertia, this value should be added 
## to the motor's total system inertia.
func get_torque(omega_load: float) -> float:
    # T_load = T_static + (B * omega)
    # For fans/pumps, you might use: B * pow(omega, 2)
    torque_reaction = static_load + (friction * omega_load)
    return torque_reaction

## Use this if the Load and Motor are rigidly coupled to 
## calculate a combined acceleration in a physics controller.
func get_total_inertia() -> float:
    return inertia
