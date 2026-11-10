class_name Automation extends Node

# --- Configuration ---
@export_group("Drive Setup")
@export var gear_ratio: float = 12.5
@export var load_diameter_mm: float = 600.0
@export var system_inertia: float = 0.15 # kg*m^2

@export_group("Ramp Parameters")
@export var max_accel: float = 800.0 # RPM/s
@export var max_decel: float = 800.0 # RPM/s
@export var s_jerk: float = 2000.0    # RPM/s^2

# inputs
var target_rpm = 0.0

# --- Component Instances ---
var ramp: SRamp
var torque_ctrl: TrqLims
var friction: FrictionComp

var current_fric: float = 0.0
var inertia_comp: float = 0.0

func _init() -> void:
    ramp = SRamp.new()
    torque_ctrl = TrqLims.new()
    friction = FrictionComp.new()
    
    # Setup example friction table
    friction.friction_table = [
        Vector2(0, 0.2),    # 0 RPM -> 0.2 kNm
        Vector2(1500, 1.5), # 1500 RPM -> 1.5 kNm
        Vector2(3000, 3.0)  # 3000 RPM -> 3.0 kNm
    ]

func _physics_process(dt: float) -> void:
    # 1. Update Speed Ramp (X -> Y, DerivY)
    ramp.SpdUp = max_accel
    ramp.SpdDn = max_decel
    ramp.SShape = s_jerk
    ramp.X = target_rpm
    ramp.step(dt)

    # 2. Calculate Friction (opponent torque)
    var tn_neg = torque_ctrl.tn_ctrl_or_ov_spd_in_neg_dir
    current_fric = friction.calculate(ramp.Y, tn_neg)

    # 3. Calculate Inertia Compensation (T = J * Alpha)
    # Convert RPM/s to Rad/s^2
    var rad_s2 = (ramp.DerivY * 2.0 * PI) / 60.0
    inertia_comp = system_inertia * rad_s2

    # 4. Update Torque Limits (The TIA Portal Logic)
    torque_ctrl.ref_trq_fric = current_fric
    torque_ctrl.act_mot_trq = _read_actual_torque() # From Drive
    torque_ctrl.update(dt, 50.0) # 50.0 is Torque Ramp Speed

func _read_actual_torque() -> float:
    return 0.0 # Placeholder
