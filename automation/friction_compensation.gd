class_name FrictionComp extends Object

## Array of points (X = RPM, Y = Torque in kNm)
## Example: [Vector2(0, 0.5), Vector2(1000, 1.2), Vector2(3000, 4.5)]
var friction_table: PackedVector2Array = []

var enabled: bool = true
var use_friction_factor: bool = false
var friction_factor: float = 1.0
var additional_offset: float = 0.0
var speed_scale: float = 1.0 # Equivalent to InvSpdScale

## Calculates the friction torque based on speed and direction
func calculate(current_rpm: float, tn_ctrl_neg_dir: bool) -> float:
    if not enabled or friction_table.is_empty():
        return 0.0

    # 1. Normalize speed (following PLC logic: ABS(spd) / scale)
    var abs_rpm = abs(current_rpm)
    var scaled_spd = abs_rpm / speed_scale
    
    # 2. Linear Interpolation (Replaces CtrLinXY)
    var base_fric = _interpolate_table(scaled_spd)
    
    # 3. Apply Friction Factor (FricFac)
    if use_friction_factor:
        base_fric *= friction_factor
    
    # 4. Determine Sign (Friction opposes motion)
    var sign_val: float = 1.0
    if current_rpm < 0.0:
        sign_val = -1.0
    elif current_rpm == 0.0 and tn_ctrl_neg_dir:
        sign_val = -1.0
    else:
        sign_val = 1.0
        
    # 5. Final Calculation
    return sign_val * (base_fric + additional_offset)

func _interpolate_table(target_x: float) -> float:
    # Handle out of bounds
    if target_x <= friction_table[0].x:
        return friction_table[0].y
    if target_x >= friction_table[-1].x:
        return friction_table[-1].y
    
    # Find segment
    for i in range(friction_table.size() - 1):
        var p1 = friction_table[i]
        var p2 = friction_table[i+1]
        
        if target_x >= p1.x and target_x <= p2.x:
            # Linear interpolation: y = y1 + (x - x1) * (y2 - y1) / (x2 - x1)
            var t = (target_x - p1.x) / (p2.x - p1.x)
            return lerp(p1.y, p2.y, t)
            
    return 0.0
