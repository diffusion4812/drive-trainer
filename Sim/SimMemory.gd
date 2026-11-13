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

var values: Dictionary = {}    # path -> current value
var defaults: Dictionary = {}  # path -> default value
var _types: Dictionary = {}    # path -> Variant.Type
var _watchers: Dictionary = {} # path -> Array[Callable]


# ------------------------------------------------------------ Definitions

## Register a single tag. Does not overwrite an existing live value.
func define(path: String, default_value: Variant, type: int = TYPE_NIL) -> void:
	if type == TYPE_NIL:
		type = typeof(default_value)
	_types[path] = type
	var coerced: Variant = _coerce(path, default_value)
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
			define(path, node["$default"], type)
		else:
			_define_group(node, path)


# ----------------------------------------------------------------- Access

func has_tag(path: String) -> bool:
	return values.has(path)


func get_value(path: String, default = null):
	return values.get(path, default)


func set_value(path: String, value) -> void:
	if warn_on_undefined and not defaults.is_empty() and not _types.has(path):
		push_warning("SimMemory '%s': write to undefined tag '%s'" % [name, path])
	value = _coerce(path, value)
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


# --------------------------------------------------------------- Watchers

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
