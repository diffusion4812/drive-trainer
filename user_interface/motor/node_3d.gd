extends Node3D

@export var model_root: Node3D
@export var camera: Camera3D
@export_range(1.0, 1.5, 0.05) var padding := 1.15


func _ready() -> void:
	get_viewport().size_changed.connect(fit_model)
	call_deferred("fit_model")


func fit_model() -> void:
	if model_root == null or camera == null:
		return

	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	if meshes.is_empty():
		return

	var bounds_min := Vector3(INF, INF, INF)
	var bounds_max := Vector3(-INF, -INF, -INF)

	# Build world-space bounds from every mesh's transformed AABB corners.
	for mesh_instance in meshes:
		var aabb := mesh_instance.get_aabb()
		var aabb_end := aabb.position + aabb.size

		for x in [aabb.position.x, aabb_end.x]:
			for y in [aabb.position.y, aabb_end.y]:
				for z in [aabb.position.z, aabb_end.z]:
					var corner := mesh_instance.global_transform * Vector3(x, y, z)
					bounds_min = bounds_min.min(corner)
					bounds_max = bounds_max.max(corner)

	var center := (bounds_min + bounds_max) * 0.5

	# Keep the view angle consistent as the viewport changes shape.
	camera.keep_aspect = Camera3D.KEEP_HEIGHT

	# Position the camera along a fixed isometric-style viewing direction.
	var view_direction := Vector3(1.0, -1.0, 0.7).normalized()
	camera.global_position = center + view_direction * 10.0
	camera.look_at(center, Vector3.UP)

	var aspect := viewport_size.x / viewport_size.y
	var tan_vertical := tan(deg_to_rad(camera.fov * 0.5))
	var tan_horizontal := tan_vertical * aspect

	var right := camera.global_basis.x
	var up := camera.global_basis.y
	var toward_camera := view_direction

	var required_distance := 0.1

	# Find the distance needed to fit every bounds corner in the camera frustum.
	for x in [bounds_min.x, bounds_max.x]:
		for y in [bounds_min.y, bounds_max.y]:
			for z in [bounds_min.z, bounds_max.z]:
				var offset := Vector3(x, y, z) - center
				var depth_component := offset.dot(toward_camera)
				var horizontal_component: float = abs(offset.dot(right))
				var vertical_component: float = abs(offset.dot(up))

				var horizontal_distance := depth_component + horizontal_component / tan_horizontal
				var vertical_distance := depth_component + vertical_component / tan_vertical
				required_distance = max(
					required_distance,
					max(horizontal_distance, vertical_distance)
				)

	var distance := required_distance * padding + camera.near
	camera.global_position = center + view_direction * distance
	camera.look_at(center, Vector3.UP)

	# Avoid clipping the far side of large models.
	camera.far = max(camera.far, distance + (bounds_max - bounds_min).length() * 2.0)


func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		result.append(node)

	for child in node.get_children():
		_collect_meshes(child, result)
