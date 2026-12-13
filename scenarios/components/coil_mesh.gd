class_name CoilMesh
extends MeshInstance3D

## Hollow cylinder representing a coil on the mandrel.
## The mesh is rebuilt only when a parameter changes.

@export var inner_radius: float = 0.3:
	set(v):
		inner_radius = maxf(v, 0.001)
		_dirty = true
@export var outer_radius: float = 0.6:
	set(v):
		outer_radius = v
		_dirty = true
@export var coil_width: float = 1.0:
	set(v):
		coil_width = maxf(v, 0.001)
		_dirty = true
@export_range(8, 128) var segments: int = 48:
	set(v):
		segments = v
		_dirty = true
@export var color: Color = Color(0.6, 0.6, 0.65)

## Local axis of the mandrel (the coil is built around this axis).
@export var axis: Vector3 = Vector3.FORWARD

var _dirty := true

func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.metallic = 0.8
	mat.roughness = 0.4
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat
	_rebuild()

func _process(_delta: float) -> void:
	if _dirty:
		_rebuild()

## Convenience setter for simulation use.
func set_dimensions(p_inner: float, p_outer: float, p_width: float) -> void:
	inner_radius = p_inner
	outer_radius = maxf(p_outer, p_inner + 0.001)
	coil_width = p_width

## Outer radius derived from the wound strip length and thickness (spiral area).
## Area of wound strip: L * t = PI * (R^2 - r^2)
func set_from_strip_length(strip_length: float, strip_thickness: float, p_width: float) -> void:
	var r_out := sqrt(inner_radius * inner_radius + strip_length * strip_thickness / PI)
	set_dimensions(inner_radius, r_out, p_width)

func _rebuild() -> void:
	_dirty = false
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half := coil_width * 0.5
	for i in segments:
		var a0 := TAU * float(i) / segments
		var a1 := TAU * float(i + 1) / segments
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)

		# Outer surface (normals outwards)
		_quad(st,
			Vector3(outer_radius * c0, outer_radius * s0, -half),
			Vector3(outer_radius * c1, outer_radius * s1, -half),
			Vector3(outer_radius * c1, outer_radius * s1, half),
			Vector3(outer_radius * c0, outer_radius * s0, half),
			Vector3(c0, s0, 0), Vector3(c1, s1, 0))

		# Inner surface (normals inwards)
		_quad(st,
			Vector3(inner_radius * c1, inner_radius * s1, -half),
			Vector3(inner_radius * c0, inner_radius * s0, -half),
			Vector3(inner_radius * c0, inner_radius * s0, half),
			Vector3(inner_radius * c1, inner_radius * s1, half),
			Vector3(-c1, -s1, 0), Vector3(-c0, -s0, 0))

		# Front face (+Z)
		_quad(st,
			Vector3(inner_radius * c0, inner_radius * s0, half),
			Vector3(inner_radius * c1, inner_radius * s1, half),
			Vector3(outer_radius * c1, outer_radius * s1, half),
			Vector3(outer_radius * c0, outer_radius * s0, half),
			Vector3.BACK, Vector3.BACK)

		# Back face (-Z)
		_quad(st,
			Vector3(inner_radius * c1, inner_radius * s1, -half),
			Vector3(inner_radius * c0, inner_radius * s0, -half),
			Vector3(outer_radius * c0, outer_radius * s0, -half),
			Vector3(outer_radius * c1, outer_radius * s1, -half),
			Vector3.FORWARD, Vector3.FORWARD)

	mesh = st.commit()

## Adds a quad (two triangles). n_a is the normal at the first edge, n_b at the second.
func _quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, n_a: Vector3, n_b: Vector3) -> void:
	st.set_normal(n_a); st.add_vertex(v0)
	st.set_normal(n_b); st.add_vertex(v1)
	st.set_normal(n_b); st.add_vertex(v2)

	st.set_normal(n_a); st.add_vertex(v0)
	st.set_normal(n_b); st.add_vertex(v2)
	st.set_normal(n_a); st.add_vertex(v3)
