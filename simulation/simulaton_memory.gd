class_name SimMemory extends Node

## Emitted for every effective change (useful for logging, trends, dirty flags)
signal tag_changed(path: String, value: Variant)

const TYPE_NAMES := {
	"bool": TYPE_BOOL,
	"int": TYPE_INT,
	"float": TYPE_FLOAT,
	"string": TYPE_STRING,
}

## Warn when a tag is written that was never defined (catches address typos)
@export var warn_on_undefined: bool = true
## Clamp numeric writes to $min / $max instead of accepting any value
@export var clamp_to_limits: bool = true

var values: Dictionary = {}    # path -> current value
var defaults: Dictionary = {}  # path -> default value
var _types: Dictionary = {}    # path -> Variant.Type
var _meta: Dictionary = {}     # path -> { min, max, unit, description }
var _watchers: Dictionary = {} # path -> Array[Callable]


# ------------------------------------------------------------ Definitions

## Register a single tag. Does not overwrite an existing live value.
## meta keys (all optional): "min", "max", "unit", "description"
func define(path: String, default_value: Variant, type: int = TYPE_NIL, meta: Dictionary = {}) -> void:
	if type == TYPE_NIL:
		type = typeof(default_value)
	_types[path] = type
	_meta[path] = meta
	var coerced: Variant = _coerce(path, default_value)
	if meta.has("min") or meta.has("max"):
		if clamp_to_limits:
			coerced = _clamp_to_meta(path, coerced)
		if (meta.has("min") and coerced < meta["min"]) or (meta.has("max") and coerced > meta["max"]):
			push_warning("SimMemory '%s': default of '%s' is outside its limits" % [name, path])
	defaults[path] = coerced
	if not values.has(path):
		values[path] = coerced


## Load tag definitions from a JSON file. Returns true on success.
func load_definitions(file_path: String) -> bool:
	if not FileAccess.file_exists(file_path):
		push_error("SimMemory '%s': definition file not found: %s" % [name, file_path])
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not data is Dictionary:
		push_error("SimMemory '%s': invalid JSON in %s" % [name, file_path])
		return false
	_define_group(data, "")
	return true


## Removes all tags, definitions and watchers whose owners are gone.
## Keeps watchers that are still valid (e.g. those registered by main.gd).
func clear_definitions() -> void:
	values.clear()
	defaults.clear()
	_types.clear()
	_meta.clear()
	_prune_watchers()


func _prune_watchers() -> void:
	for path in _watchers.keys():
		var list: Array = _watchers[path]
		for i in range(list.size() - 1, -1, -1):
			if not list[i].is_valid():
				list.remove_at(i)
		if list.is_empty():
			_watchers.erase(path)


func _define_group(group: Dictionary, prefix: String) -> void:
	for key in group:
		var key_str := String(key)
		if key_str.begins_with("$"):
			continue # metadata such as $comment
		var path := key_str if prefix.is_empty() else "%s.%s" % [prefix, key_str]
		if not group[key] is Dictionary:
			push_warning("SimMemory '%s': '%s' must be an object with $default, skipped" % [name, path])
			continue
		var node: Dictionary = group[key]
		if node.has("$default"):
			var type := TYPE_NIL
			if node.has("$type"):
				var type_name := String(node["$type"]).to_lower()
				if not TYPE_NAMES.has(type_name):
					push_error("SimMemory '%s': unknown $type '%s' at '%s'" % [name, type_name, path])
					continue
				type = TYPE_NAMES[type_name]
			define(path, node["$default"], type, _read_meta(node))
		else:
			_define_group(node, path)


## Extract the optional metadata keys from a tag definition
func _read_meta(node: Dictionary) -> Dictionary:
	var meta := {}
	if node.has("$min"):
		meta["min"] = node["$min"]
	if node.has("$max"):
		meta["max"] = node["$max"]
	if node.has("$step"):
		meta["step"] = float(node["$step"])
	if node.has("$unit"):
		meta["unit"] = String(node["$unit"])
	if node.has("$description"):
		meta["description"] = String(node["$description"])
	return meta


# ----------------------------------------------------------------- Access

func has_tag(path: String) -> bool:
	return values.has(path)


func get_value(path: String, default = null):
	return values.get(path, default)


func set_value(path: String, value) -> void:
	if warn_on_undefined and not defaults.is_empty() and not _types.has(path):
		push_warning("SimMemory '%s': write to undefined tag '%s'" % [name, path])
	value = _coerce(path, value)
	if clamp_to_limits:
		value = _clamp_to_meta(path, value)
	# Ignore writes that change nothing (important for simulation loops)
	if values.has(path) and typeof(values[path]) == typeof(value) and values[path] == value:
		return
	values[path] = value
	tag_changed.emit(path, value)
	if _watchers.has(path):
		for cb: Callable in _watchers[path].duplicate():
			if cb.is_valid():
				cb.call(value)


## Restore all tags to their defaults and notify bound fields
func reset_to_defaults() -> void:
	for path in defaults:
		set_value(path, defaults[path])


## Replace all definitions with a new set and push the defaults to watchers.
func reload_definitions(file_path: String) -> bool:
	clear_definitions()
	if not load_definitions(file_path):
		return false
	for path in defaults:
		values[path] = defaults[path]
		tag_changed.emit(path, values[path])
		for cb: Callable in _watchers.get(path, []).duplicate():
			if cb.is_valid():
				cb.call(values[path])
	return true

# --------------------------------------------------------------- Metadata

func get_min(path: String, fallback: Variant = null) -> Variant:
	return _meta.get(path, {}).get("min", fallback)

func get_max(path: String, fallback: Variant = null) -> Variant:
	return _meta.get(path, {}).get("max", fallback)

func get_unit(path: String) -> String:
	return _meta.get(path, {}).get("unit", "")

func get_description(path: String) -> String:
	return _meta.get(path, {}).get("description", "")

func get_default(path: String, fallback: Variant = null) -> Variant:
	return defaults.get(path, fallback)

func get_step(path: String) -> float:
	if _types.get(path, TYPE_NIL) == TYPE_INT:
		return 1.0
	var meta: Dictionary = _meta.get(path, {})
	if meta.has("step") and float(meta["step"]) > 0.0:
		return float(meta["step"])
	# Automatic: one tenth of a decade below the span, snapped to 1 / 2 / 5 x 10^n
	var span := 0.0
	if meta.has("min") and meta.has("max"):
		span = absf(float(meta["max"]) - float(meta["min"]))
	if span <= 0.0:
		span = absf(float(defaults.get(path, 1.0)))
	if span <= 0.0:
		return 0.01
	return _nice_step(span / 100.0)

func _nice_step(raw: float) -> float:
	var exponent := floorf(log(raw) / log(10.0))
	var base := pow(10.0, exponent)
	var m := raw / base
	var nice := 1.0
	if m >= 5.0:
		nice = 5.0
	elif m >= 2.0:
		nice = 2.0
	return nice * base

func is_int(path: String) -> bool:
	return _types.get(path, TYPE_NIL) == TYPE_INT

## Configure a SpinBox from the tag definition: range, step, suffix and tooltip
func apply_to_spinbox(path: String, spin: SpinBox) -> void:
	if not has_tag(path):
		push_warning("SimMemory '%s': cannot configure SpinBox for undefined tag '%s'" % [name, path])
		return
	var meta: Dictionary = _meta.get(path, {})
	if meta.has("min"):
		spin.min_value = float(meta["min"])
	if meta.has("max"):
		spin.max_value = float(meta["max"])
	if _types.get(path) == TYPE_INT:
		spin.step = 1.0
		spin.rounded = true
	var unit := get_unit(path)
	spin.suffix = "" if unit.is_empty() else " " + unit
	spin.tooltip_text = get_description(path)
	spin.set_value_no_signal(float(values[path]))

# ---------------------------------------------------------------- Watchers

func watch(path: String, cb: Callable) -> void:
	var list: Array = _watchers.get_or_add(path, [])
	if not list.has(cb):
		list.append(cb)

func unwatch(path: String, cb: Callable) -> void:
	if _watchers.has(path):
		_watchers[path].erase(cb)

## Register a watcher and call it immediately with the current value
func watch_now(path: String, cb: Callable) -> void:
	watch(path, cb)
	if values.has(path):
		cb.call(values[path])


## Bind a tag directly to a property of an object, with an initial push
func bind_property(path: String, target: Object, property: StringName) -> void:
	if not has_tag(path):
		push_warning("SimMemory '%s': cannot bind undefined tag '%s'" % [name, path])
		return
	watch_now(path, func(v: Variant) -> void:
		if is_instance_valid(target):
			target.set(property, v)
	)


## Call every registered watcher with the current value (e.g. after loading a project)
func refresh_watchers() -> void:
	for path in _watchers:
		if not values.has(path):
			continue
		for cb: Callable in _watchers[path].duplicate():
			if cb.is_valid():
				cb.call(values[path])

# ---------------------------------------------------------------- Helpers

## Enforce the declared type, e.g. a SpinBox float written to an int tag
func _coerce(path: String, value: Variant) -> Variant:
	match _types.get(path, TYPE_NIL):
		TYPE_INT:
			return int(value)
		TYPE_FLOAT:
			return float(value)
		TYPE_BOOL:
			return bool(value)
		TYPE_STRING:
			return str(value)
	return value


## Clamp numeric values to the declared $min / $max (no effect on bool/string)
func _clamp_to_meta(path: String, value: Variant) -> Variant:
	var t: int = _types.get(path, TYPE_NIL)
	if t != TYPE_INT and t != TYPE_FLOAT:
		return value
	var meta: Dictionary = _meta.get(path, {})
	if meta.has("min") and value < meta["min"]:
		value = meta["min"]
	if meta.has("max") and value > meta["max"]:
		value = meta["max"]
	return _coerce(path, value)
