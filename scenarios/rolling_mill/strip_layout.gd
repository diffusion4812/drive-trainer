class_name StripLayout
extends Node3D

const STRIP_PIVOT := "Strip Pivot"

@export var mill_stand: Node3D
@export var deflector_roll: Node3D
@export var coiler_mandrel: Node3D

@export var strip_width: float = 1.0
@export var deflector_radius: float = 0.3
@export var mandrel_radius: float = 0.3
@export var overwind: bool = true

@export_group("Strip elasticity")
## Longitudinal spring stiffness (N/m); higher values allow less stretch.
@export_range(1.0, 1000000.0) var strip_stiffness: float = 200000.0
## Fraction of critical damping; below 1 permits a small, decaying rebound.
@export_range(0.0, 2.0) var damping_ratio: float = 0.5

var _mill_top: Node3D
var _deflector_top: Node3D
var _mandrel_pivot: Node3D

var _strip: StripPath
var _coil: CoilMesh

var _v_mill: float = 0.0
var _v_coil: float = 0.0

## Excess material above the taut path length (m).
var slack_length: float = 0.0
var stretch_length: float = 0.0
var delta_strip_length: float = 0.0
var tension_force: float = 0.0

func _ready() -> void:
	_mill_top = PivotFinder.find_pivot(mill_stand, STRIP_PIVOT, "Mill stand")
	_deflector_top = PivotFinder.find_pivot(deflector_roll, STRIP_PIVOT, "Deflector roll")
	_mandrel_pivot = PivotFinder.find_pivot(coiler_mandrel, STRIP_PIVOT, "Coiler mandrel")

	if _mill_top == null or _deflector_top == null or _mandrel_pivot == null:
		set_process(false)
		return

	_strip = StripPath.new()
	_strip.width = strip_width
	add_child(_strip)

	_coil = CoilMesh.new()
	_mandrel_pivot.add_child(_coil)
	_coil.set_dimensions(mandrel_radius, mandrel_radius + 0.01, strip_width)

func set_coil_size(p_outer_radius: float) -> void:
	if _coil:
		_coil.set_dimensions(mandrel_radius, p_outer_radius, strip_width)

func get_coil_radius() -> float:
	return _coil.outer_radius if _coil else mandrel_radius

func get_tension() -> float:
	return _strip.tension if _strip else 0.0

## Only the end speeds matter. The deflector roll is passive.
func set_speeds(v_mill: float, v_coil: float) -> void:
	_v_mill = v_mill
	_v_coil = v_coil

## Integrates elastic material balance using the coupled drive's linear mass (kg).
## Returns the actual change in free strip length (m), including elastic stretch.
func step(delta: float, effective_mass: float) -> float:
	var free_length := slack_length - stretch_length
	var relative_speed := _v_coil - _v_mill
	var predicted_stretch := relative_speed * delta - free_length
	tension_force = 0.0
	if predicted_stretch > 0.0:
		var damping := 2.0 * damping_ratio * sqrt(strip_stiffness * effective_mass)
		# Implicit spring/damper integration remains stable as coil inertia changes.
		tension_force = maxf((strip_stiffness * predicted_stretch + damping * relative_speed) \
				/ (1.0 + (strip_stiffness * delta * delta + damping * delta) / effective_mass), 0.0)
		# Damping must release at slack, not pull across an untensioned span.
		tension_force = minf(tension_force, predicted_stretch * effective_mass / (delta * delta))
		_v_coil -= tension_force * delta / effective_mass
	delta_strip_length = (_v_mill - _v_coil) * delta
	var next_length := free_length + delta_strip_length
	slack_length = maxf(next_length, 0.0)
	stretch_length = maxf(-next_length, 0.0)
	return delta_strip_length

## Presentation only: never changes the simulated material balance.
func update_visuals(delta: float) -> void:
	if _strip == null or _coil == null:
		return
	var roll_axis := coiler_mandrel.global_transform.basis.x.normalized()  # adapt to your model

	var slack_capacity := maxf(_strip.path_length * _strip.max_slack_strain, 0.0001)
	var stretch_capacity := maxf(_strip.path_length * _strip.max_tension_strain, 0.0001)
	_strip.set_tension(stretch_length / stretch_capacity if stretch_length > 0.0 \
			else -slack_length / slack_capacity)
	_strip.advance(_v_mill, delta)
	_strip.update_path(
		_mill_top.global_position,
		_deflector_top.global_position,
		deflector_radius,
		_mandrel_pivot.global_position,  # must be the shaft centre, see notes
		_coil.outer_radius,
		roll_axis,
		overwind
	)
