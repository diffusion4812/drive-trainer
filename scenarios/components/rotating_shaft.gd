class_name RotatingShaft
extends RefCounted

var pivot: Node3D
var axis: Vector3

func _init(p_pivot: Node3D, p_axis: Vector3 = Vector3.LEFT) -> void:
	pivot = p_pivot
	axis = p_axis

func is_valid() -> bool:
	return pivot != null

func spin(omega: float, delta: float) -> void:
	if pivot:
		pivot.rotate_object_local(axis, omega * delta)
