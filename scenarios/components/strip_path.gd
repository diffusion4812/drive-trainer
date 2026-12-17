class_name StripPath
extends MeshInstance3D

const SHADER := preload("res://scenarios/components/strip_scroll.gdshader")

## Strip width along the roll axis (m). Editable at runtime.
@export var width: float = 1.0:
	set(v):
		width = maxf(v, 0.001)
		_rebuild()

## Strip thickness (m); keeps the strip just off the roll surfaces. Editable at runtime.
@export var thickness: float = 0.005:
	set(v):
		thickness = maxf(v, 0.0)
		_rebuild()

@export var tile_length: float = 0.5:
	set(v):
		tile_length = maxf(v, 0.001)
		if _mat:
			_mat.set_shader_parameter("tile_length", tile_length)

@export_group("Geometry")
@export var straight_subdivisions: int = 24:
	set(v):
		straight_subdivisions = maxi(v, 1)
		_replan()
@export_range(1.0, 15.0) var arc_step_deg: float = 4.0:
	set(v):
		arc_step_deg = maxf(v, 1.0)
		_replan()

@export_group("Tension")
@export var strain_rate_gain: float = 1.0
@export var max_slack_strain: float = 0.02
@export var max_tension_strain: float = 0.02

@export_group("Slack visuals")
@export var max_lift: float = 0.3          # metres above the taut path at full slack
@export var wobble_amount: float = 0.05
@export var wobble_speed: float = 3.0
@export var wobble_waves: float = 2.0

var tension: float = 0.0      # normalised, -1 slack ... +1 over-tension
var path_length: float = 0.0  # taut path length incl. wrap (m)

var _mesh := ImmediateMesh.new()
var _mat := ShaderMaterial.new()
var _travel: float = 0.0
var _strain: float = 0.0
var _time: float = 0.0

# Cached polyline from the last successful update_path() (used by _rebuild)
var _pts: Array[Vector2] = []
var _s: PackedFloat32Array = PackedFloat32Array()
var _t_peak: float = 0.5
var _has_path: bool = false

# Cached update_path() inputs (used by _replan)
var _has_args: bool = false
var _arg_a: Vector3
var _arg_defl_top: Vector3
var _arg_defl_radius: float
var _arg_coil_center: Vector3
var _arg_coil_radius: float
var _arg_roll_axis: Vector3
var _arg_overwind: bool

func _init() -> void:
	top_level = true  # vertices are built in world space
	mesh = _mesh
	_mat.shader = SHADER
	material_override = _mat

func _ready() -> void:
	_mat.set_shader_parameter("tile_length", tile_length)

# ── Motion and tension ────────────────────────────────────────────────────

## Pattern travel, anchored at the mill (material is fed in at mill speed).
func advance(v_mill: float, delta: float) -> void:
	_time += delta
	_travel = fmod(_travel + v_mill * delta, tile_length)
	_mat.set_shader_parameter("scroll", _travel)

## Tension from the two end speeds only. The deflector does not take part.
func update_tension(v_mill: float, v_coil: float, delta: float) -> void:
	var l := maxf(path_length, 0.0001)
	_strain += strain_rate_gain * (v_coil - v_mill) / l * delta
	_strain = clampf(_strain, -max_slack_strain, max_tension_strain)

	var t := _strain / max_tension_strain if _strain >= 0.0 else _strain / max_slack_strain
	tension = clampf(t, -1.0, 1.0)
	_mat.set_shader_parameter("tension", tension)

## Use this if the simulation provides a normalised tension directly (< 0 = slack).
func set_tension(p_tension: float) -> void:
	tension = clampf(p_tension, -1.0, 1.0)
	_mat.set_shader_parameter("tension", tension)

# ── Dynamic dimensions ────────────────────────────────────────────────────

## Convenience: change several dimensions at once with a single rebuild.
func set_dimensions(p_width: float, p_thickness: float) -> void:
	width = maxf(p_width, 0.001)
	thickness = maxf(p_thickness, 0.0)
	# The setters have already rebuilt; no additional call is required.

## Rebuilds the mesh from the cached polyline (cheap; no path recomputation).
func _rebuild() -> void:
	if _has_path:
		_build_mesh(_pts, _s, _t_peak)

## Recomputes the full path from the cached update_path() inputs.
func _replan() -> void:
	if _has_args:
		update_path(_arg_a, _arg_defl_top, _arg_defl_radius, _arg_coil_center,
				_arg_coil_radius, _arg_roll_axis, _arg_overwind)

# ── Geometry ──────────────────────────────────────────────────────────────

var _origin: Vector3
var _ex: Vector3
var _ey: Vector3
var _axis: Vector3

func _to3(q: Vector2) -> Vector3:
	return _origin + _ex * q.x + _ey * q.y

## Builds the strip: mill point -> tangent -> arc over deflector -> tangent -> coil.
## a: mill strip pivot, defl_top: top of deflector roll, coil_center: mandrel centre.
func update_path(a: Vector3, defl_top: Vector3, defl_radius: float,
		coil_center: Vector3, coil_radius: float,
		roll_axis: Vector3, overwind: bool) -> void:
	# Cache inputs so that setters can re-plan without the caller
	_arg_a = a
	_arg_defl_top = defl_top
	_arg_defl_radius = defl_radius
	_arg_coil_center = coil_center
	_arg_coil_radius = coil_radius
	_arg_roll_axis = roll_axis
	_arg_overwind = overwind
	_has_args = true

	_axis = roll_axis.normalized()
	var ex := (coil_center - a).slide(_axis)
	if ex.length_squared() < 0.000001:
		_has_path = false
		visible = false
		return
	ex = ex.normalized()
	var ey := _axis.cross(ex)
	if ey.y < 0.0:  # make the plane's "up" point upwards in the world
		_axis = -_axis
		ey = -ey
	_origin = a
	_ex = ex
	_ey = ey
	visible = true

	# 2D coordinates in the plane perpendicular to the roll axis
	var pa := Vector2.ZERO
	var pd_top := Vector2((defl_top - a).dot(_ex), (defl_top - a).dot(_ey))
	var pc := Vector2((coil_center - a).dot(_ex), (coil_center - a).dot(_ey))
	var cd := pd_top - Vector2(0.0, defl_radius)

	# Signed radii: negative = circle lies to the right of the travel direction.
	# The strip runs over the deflector (circle below) and either over (-) or under (+) the coil.
	var rd := -defl_radius
	var rc := -coil_radius if overwind else coil_radius

	var tan1 := _tangent(pa, 0.0, cd, rd)
	var tan2 := _tangent(cd, rd, pc, rc)
	var t1: Vector2 = tan1[1]
	var t2: Vector2 = tan2[0]
	var t3: Vector2 = tan2[1]

	# Polyline
	var pts: Array[Vector2] = []
	for i in straight_subdivisions:
		pts.append(pa.lerp(t1, float(i) / straight_subdivisions))

	var ang1 := (t1 - cd).angle()
	var ang2 := (t2 - cd).angle()
	var sweep := fposmod(ang1 - ang2, TAU)  # clockwise around the deflector
	var arc_steps := maxi(2, ceili(rad_to_deg(sweep) / arc_step_deg))
	var arc_first := pts.size()
	for i in arc_steps + 1:
		var ang := ang1 - sweep * float(i) / arc_steps
		pts.append(cd + Vector2.from_angle(ang) * defl_radius)
	var arc_last := pts.size() - 1

	for i in range(1, straight_subdivisions + 1):
		pts.append(t2.lerp(t3, float(i) / straight_subdivisions))

	# Arc length along the taut path
	var s: PackedFloat32Array = [0.0]
	for i in range(1, pts.size()):
		s.append(s[i - 1] + pts[i].distance_to(pts[i - 1]))
	path_length = s[s.size() - 1]
	var t_peak := 0.5 * (s[arc_first] + s[arc_last]) / maxf(path_length, 0.0001)
	t_peak = clampf(t_peak, 0.01, 0.99)

	# Cache for width/thickness rebuilds
	_pts = pts
	_s = s
	_t_peak = t_peak
	_has_path = true

	_build_mesh(pts, s, t_peak)

## Tangent line between two circles with signed radii (negative = circle on the right).
## Returns [point on circle 1, point on circle 2].
func _tangent(c1: Vector2, r1: float, c2: Vector2, r2: float) -> Array:
	var d_vec := c2 - c1
	var dist := d_vec.length()
	if dist < 0.0001:
		return [c1, c2]
	var k := clampf((r2 - r1) / dist, -0.999, 0.999)
	var beta := acos(k)
	for sgn in [1.0, -1.0]:
		var n := d_vec.normalized().rotated(sgn * beta)  # left normal of the travel direction
		var d := Vector2(n.y, -n.x)                      # travel direction
		if d.dot(d_vec) > 0.0:
			return [c1 - n * r1, c2 - n * r2]
	return [c1, c2]

func _build_mesh(pts: Array[Vector2], s: PackedFloat32Array, t_peak: float) -> void:
	var slack := clampf(-tension, 0.0, 1.0)
	var n_pts := pts.size()
	var total := maxf(path_length, 0.0001)

	# Lift the path: zero at both ends, maximum at the deflector
	var pos3: Array[Vector3] = []
	for i in n_pts:
		var t := s[i] / total
		var bump := sin(0.5 * PI * t / t_peak) if t < t_peak \
				else sin(0.5 * PI * (1.0 - t) / (1.0 - t_peak))
		var wave := sin(t * wobble_waves * TAU - _time * wobble_speed) * bump
		var lift := slack * (max_lift * bump + wobble_amount * wave)
		pos3.append(_to3(pts[i]) + _ey * lift)

	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var half := width * 0.5
	for i in n_pts:
		var prev := pos3[maxi(i - 1, 0)]
		var next := pos3[mini(i + 1, n_pts - 1)]
		var dir := (next - prev).normalized()
		var nrm := _axis.cross(dir).normalized()  # outward normal on the roll
		var p := pos3[i] + nrm * thickness * 0.5
		for side in [-1.0, 1.0]:
			_mesh.surface_set_normal(nrm)
			_mesh.surface_set_uv(Vector2(s[i], 0.5 + 0.5 * side))
			_mesh.surface_add_vertex(p + _axis * half * side)
	_mesh.surface_end()
