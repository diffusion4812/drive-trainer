class_name Coiler
extends Node

@export var mandrel_radius: float = 0.3      # m
@export var strip_thickness: float = 0.05   # m
@export var strip_width: float = 1.0         # m
@export var density: float = 5000.0          # kg/m³

## Inertia of mandrel and fixed parts (kg·m²), without the coil.
@export var base_inertia: float = 35.0

var wound_length: float = 0.0  # m
var omega: float = 0.0         # rad/s

var rotational_load := RotationalLoad.new()

# Pass-through properties, so bindings can address the coiler directly.
var friction: float:
	get: return rotational_load.friction
	set(v): rotational_load.friction = v

var static_load: float:
	get: return rotational_load.static_load
	set(v): rotational_load.static_load = v

## Total inertia including the coil (kg·m²).
var inertia: float:
	get: return rotational_load.inertia

func _ready() -> void:
	add_child(rotational_load)
	_update_inertia()

func reset() -> void:
	wound_length = 0.0
	_update_inertia()

# ── Geometry ──────────────────────────────────────────────────────────────

func get_outer_radius() -> float:
	return sqrt(mandrel_radius * mandrel_radius
			+ wound_length * strip_thickness / PI)

func get_strip_speed() -> float:
	return omega * get_outer_radius()

func get_coil_mass() -> float:
	var r := get_outer_radius()
	return PI * (r * r - mandrel_radius * mandrel_radius) * strip_width * density

func get_coil_inertia() -> float:
	var r := get_outer_radius()
	return 0.5 * get_coil_mass() * (r * r + mandrel_radius * mandrel_radius)

func _update_inertia() -> void:
	rotational_load.inertia = base_inertia + get_coil_inertia()

# ── Load interface ────────────────────────────────────────────────────────

## Load torque at the mandrel (N·m), delegated to RotationalLoad.
func get_torque(omega_load: float) -> float:
	return rotational_load.get_torque(omega_load)

func get_total_inertia() -> float:
	return rotational_load.get_total_inertia()

# ── Simulation step ───────────────────────────────────────────────────────

## omega_in: mandrel speed from the gearbox output (rad/s).
func step(omega_in: float, delta: float) -> void:
	omega = omega_in
	wound_length = maxf(wound_length + get_strip_speed() * delta, 0.0)
	_update_inertia()
