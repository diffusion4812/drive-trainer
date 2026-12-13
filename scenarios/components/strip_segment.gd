class_name StripSegment
extends MeshInstance3D

const SHADER := preload("res://scenarios/components/strip_scroll.gdshader")

@export var width: float = 1.0:
	set(v):
		width = v
		_update_size()
@export var tile_length: float = 0.5:
	set(v):
		tile_length = maxf(v, 0.001)
		if _mat:
			_mat.set_shader_parameter("tile_length", tile_length)

@export_group("Tension")
@export var strain_rate_gain: float = 1.0
@export var max_slack_strain: float = 0.02   # strain at which slack = 1
@export var max_tension_strain: float = 0.02 # strain at which over-tension = 1
var tension: float = 0.0  # normalised, read-only for outside use

var _plane := PlaneMesh.new()
var _mat := ShaderMaterial.new()
var _travel: float = 0.0  # accumulated strip travel in metres
var _strain: float = 0.0

func _init() -> void:
	top_level = true
	_plane.subdivide_width = 32   # along X (length)
	_plane.subdivide_depth = 1    # across the strip width
	mesh = _plane
	_mat.shader = SHADER
	material_override = _mat
	_update_size()

func _ready() -> void:
	_mat.set_shader_parameter("tile_length", tile_length)

func _update_size() -> void:
	if _plane:
		_plane.size = Vector2(1.0, width)

## Advances the pattern. Positive speed = movement from "from" towards "to".
func advance(speed: float, delta: float) -> void:
	_travel = fmod(_travel + speed * delta, tile_length)
	_mat.set_shader_parameter("scroll", _travel)

func update_between(from: Vector3, to: Vector3, width_axis: Vector3 = Vector3.FORWARD) -> void:
	var dir := to - from
	var length := dir.length()
	if length < 0.0001:
		visible = false
		return
	visible = true
	_mat.set_shader_parameter("strip_length", length)

	var x_axis := dir / length
	var z_axis := width_axis.slide(x_axis).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()

	var b := Basis(x_axis, y_axis, z_axis)
	b = b.scaled_local(Vector3(length, 1.0, 1.0))
	global_transform = Transform3D(b, (from + to) * 0.5)

func update_tension(v_upstream: float, v_downstream: float, length: float, delta: float) -> void:
	if length < 0.0001:
		return
	_strain += strain_rate_gain * (v_downstream - v_upstream) / length * delta
	_strain = clampf(_strain, -max_slack_strain, max_tension_strain)

	var t := _strain / max_tension_strain if _strain >= 0.0 else _strain / max_slack_strain
	_apply_tension(t)

func set_tension(p_tension: float) -> void:
	_apply_tension(p_tension)

func _apply_tension(t: float) -> void:
	tension = clampf(t, -1.0, 1.0)
	_mat.set_shader_parameter("tension", tension)
