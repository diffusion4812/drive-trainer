class_name SRamp extends Object

# Inputs
var X: float = 0.0
var SpdUp: float = 0.0
var SpdDn: float = 0.0
var SShape: float = 0.0

# Outputs
var Y: float = 0.0       # Current Speed (Output)
var DerivY: float = 0.0  # Current Acceleration (Output)

## S-Ramp calculation logic
## X: Target Speed
## SpdUp: Max Accel rate (units/s^2)
## SpdDn: Max Decel rate (units/s^2)
## SShape: Jerk (units/s^3) - how fast acceleration changes
func step(dt: float) -> void:
    if dt <= 0: return

    var diff = X - Y
    
    # 1. Calculate the 'Braking Distance' for Acceleration
    # This is the speed we will cover while ramping acceleration back to zero
    # Formula: V_delta = a^2 / (2 * jerk)
    var stopping_dist = (DerivY * DerivY) / (2.0 * SShape)
    
    # 2. Determine Target Acceleration
    var target_accel: float = 0.0
    
    if abs(diff) < 0.001 and abs(DerivY) < (SShape * dt):
        # Close enough to snap to target and zero out
        Y = X
        DerivY = 0.0
        return

    if diff > 0: # We need to go faster (positive direction)
        if diff > stopping_dist:
            # We have room to accelerate or maintain max accel
            target_accel = SpdUp
        else:
            # We are approaching target, must ramp acceleration down to zero
            target_accel = 0.0
            
    elif diff < 0: # We need to go slower (negative direction)
        if abs(diff) > stopping_dist:
            # We have room to decelerate (acceleration goes negative)
            target_accel = -SpdDn
        else:
            # We are approaching target, must ramp acceleration back up to zero
            target_accel = 0.0

    # 3. Apply Jerk (SShape) to reach Target Acceleration
    # This move_toward ensures the acceleration curve is sloped (S-curve)
    DerivY = move_toward(DerivY, target_accel, SShape * dt)
    
    # 4. Integrate Acceleration into Velocity
    Y += DerivY * dt
    
    # 5. Final Safety: If speed crosses the target with negligible acceleration, snap it.
    # (Prevents tiny floating point oscillations)
    if (diff > 0 and Y > X) or (diff < 0 and Y < X):
        if abs(DerivY) < (SShape * dt * 2.0):
            Y = X
            DerivY = 0.0

func get_acceleration_rad_s() -> float:
    # Convert RPM/s to Rad/s^2 for inertia torque calculations
    return (DerivY * 2.0 * PI) / 60.0
