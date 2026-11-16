extends Control

# --- CORE SIMULATION INPUTS ---
# (Your main application loop will push values directly to these variables)
var motor_speed: float = 0.0          # Radians per second
var load_speed: float = 0.0           # Radians per second (lags behind due to inertia)
var gear_ratio: float = 3.0           # 3:1 reduction ratio
var torque_stress: float = 0.0        # Range 0.0 to 1.0 (PID overshoot/torsion)
var system_faulted: bool = false      # True if commissioning step fails catastrophically

# --- NODE REFERENCES ---
@onready var motor_rotor: Sprite2D = $HBoxContainer/MotorModule/CenterAnchor/RotorShaft
@onready var motor_fan: Sprite2D = $HBoxContainer/MotorModule/CenterAnchor/CoolingFan
@onready var motor_stator: Polygon2D = $HBoxContainer/MotorModule/StatorChassis

@onready var coupling_1: Line2D = $HBoxContainer/Coupling1Container/Coupling1

@onready var input_gear: Sprite2D = $HBoxContainer/GearboxModule/InputPivot/InputGearMesh
@onready var output_gear: Sprite2D = $HBoxContainer/GearboxModule/OutputPivot/OutputGearMesh
@onready var gearbox_chassis: Polygon2D = $HBoxContainer/GearboxModule/GearboxChassis

@onready var coupling_2: Line2D = $HBoxContainer/Coupling2Container/Coupling2

@onready var flywheel: Sprite2D = $HBoxContainer/LoadModule/FlywheelPivot/FlywheelMass
@onready var load_chassis: Polygon2D = $HBoxContainer/LoadModule/LoadChassis
@onready var stress_overlay: Polygon2D = $HBoxContainer/LoadModule/StressOverlay

# --- INTERNAL TRACKING ---
var texture_offset_1: float = 0.0
var texture_offset_2: float = 0.0
var pulse_time: float = 0.0

@onready var original_motor_pos: Vector2 = $HBoxContainer/MotorModule/CenterAnchor.position
@onready var original_gearbox_pos: Vector2 = $HBoxContainer/GearboxModule.position if has_node("GearboxModule/InputPivot") else Vector2.ZERO

func _ready() -> void:
	# Ensure the warning overlay is hidden at startup
	if stress_overlay:
		stress_overlay.visible = false
		stress_overlay.modulate.a = 0.0
	
	# Cache original positions of central components for vibration math
	original_motor_pos = $HBoxContainer/MotorModule/CenterAnchor.position

func _process(delta: float) -> void:
	# ANIMATE COMPONENT ROTATIONS
	# Input side (Motor and Input Gear) spin at full speed
	motor_rotor.rotation += motor_speed * delta
	motor_fan.rotation += motor_speed * delta
	input_gear.rotation += motor_speed * delta
	
	# Output side: Meshed gears rotate in opposite directions
	output_gear.rotation += load_speed * delta
	# Flywheel spins at the calculated load speed (with its independent inertia lag)
	flywheel.rotation += load_speed * delta
	
	# ANIMATE TRANSLUCENT ENERGY FLOWS (Dashed Shaft Lines)
	# The higher the velocity, the faster the neon dashes travel along the shafts
	texture_offset_1 += motor_speed * delta * 20.0
	texture_offset_2 += load_speed * delta * 20.0
	
	# Wrap offsets cleanly based on texture width to avoid floating-point overflow bugs
	if coupling_1.texture:
		coupling_1.texture_texture_offset.x = wrapf(texture_offset_1, 0, coupling_1.texture.get_width())
	if coupling_2.texture:
		coupling_2.texture_texture_offset.x = wrapf(texture_offset_2, 0, coupling_2.texture.get_width())
		
	# VISUALIZE MECHANICAL STRESS & PID INSTABILITY
	if torque_stress > 0.1:
		apply_mechanical_stress_effects(delta)
	else:
		reset_mechanical_stress_effects()
		
	# HANDLE CATASTROPHIC FAULT VISUALS
	if system_faulted:
		trigger_emergency_fault_loop(delta)

## Handles visual vibration and color shifts when the drive loop is unstable
func apply_mechanical_stress_effects(delta: float) -> void:
	# Calculate a rapid, high-frequency position jitter proportional to torque stress
	var jitter_range = torque_stress * 4.0
	var displacement = Vector2(randf_range(-jitter_range, jitter_range), randf_range(-jitter_range, jitter_range))
	
	# Shake the rotating motor assembly inside its static chassis housing
	$HBoxContainer/MotorModule/CenterAnchor.position = original_motor_pos + displacement
	
	# Animate the stress overlay visibility (Pulsing Glow over the Load block)
	pulse_time += delta * (torque_stress * 10.0)
	stress_overlay.visible = true
	stress_overlay.modulate.a = (sin(pulse_time) + 1.0) / 2.0 * torque_stress
	
	# Skew the thick coupling shaft line to visually show structural torsion (twisting under load)
	coupling_2.skew = lerp(coupling_2.skew, torque_stress * 0.15, delta * 5.0)

## Resets visual feedback to normal once the PID loop achieves steady-state stability
func reset_mechanical_stress_effects() -> void:
	$HBoxContainer/MotorModule/CenterAnchor.position = original_motor_pos
	coupling_2.skew = lerp(coupling_2.skew, 0.0, 0.1)
	if stress_overlay.visible:
		stress_overlay.modulate.a = move_toward(stress_overlay.modulate.a, 0.0, 0.05)
		if stress_overlay.modulate.a == 0.0:
			stress_overlay.visible = false

## Triggers an obvious full-dashboard red alert state if a critical safety condition trips
func trigger_emergency_fault_loop(delta: float) -> void:
	# Instantly drop velocities down to zero
	motor_speed = move_toward(motor_speed, 0.0, delta * 50.0)
	load_speed = move_toward(load_speed, 0.0, delta * 20.0)
	
	# Pulse the entire drivetrain outline structure in bright warning orange/red
	pulse_time += delta * 5.0
	var fault_color = Color(1.0, 0.2, 0.2).lerp(Color(0.2, 0.2, 0.2), (sin(pulse_time) + 1.0) / 2.0)
	
	motor_stator.modulate = fault_color
	gearbox_chassis.modulate = fault_color
	load_chassis.modulate = fault_color
	
	# Turn connection paths completely dark to illustrate lost power transmission
	coupling_1.modulate = Color(0.1, 0.1, 0.1, 1.0)
	coupling_2.modulate = Color(0.1, 0.1, 0.1, 1.0)
