class_name PivotFinder
extends RefCounted

## Finds a single Node3D by name inside a model instance.
## Returns null (and pushes an error) if not found.
static func find_pivot(model: Node3D, pivot_name: String, context: String = "") -> Node3D:
	if model == null:
		push_error("%s: model is not assigned (looking for '%s')." % [context, pivot_name])
		return null

	var pivot := model.find_child(pivot_name, true, false) as Node3D
	if pivot == null:
		push_error("%s: '%s' was not found inside '%s'." % [context, pivot_name, model.name])
	return pivot

## Finds several pivots at once.
## Returns a Dictionary { pivot_name: Node3D }, or an empty Dictionary if any is missing.
static func find_pivots(model: Node3D, pivot_names: Array[String], context: String = "") -> Dictionary:
	var result := {}
	var all_found := true
	for pivot_name in pivot_names:
		var pivot := find_pivot(model, pivot_name, context)
		if pivot == null:
			all_found = false
		result[pivot_name] = pivot
	return result if all_found else {}
