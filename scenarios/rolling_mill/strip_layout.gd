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

var _mill_top: Node3D
var _deflector_top: Node3D
var _mandrel_pivot: Node3D

var _strip: StripPath
var _coil: CoilMesh

var _v_mill: float = 0.0
var _v_coil: float = 0.0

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

func _process(delta: float) -> void:
	var roll_axis := coiler_mandrel.global_transform.basis.x.normalized()  # adapt to your model

	_strip.update_path(
		_mill_top.global_position,
		_deflector_top.global_position,
		deflector_radius,
		_mandrel_pivot.global_position,  # must be the shaft centre, see notes
		_coil.outer_radius,
		roll_axis,
		overwind
	)
	_strip.advance(_v_mill, delta)
	_strip.update_tension(_v_mill, _v_coil, delta)
