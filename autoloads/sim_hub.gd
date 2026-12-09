extends Node

signal any_tag_changed(address: String, value: Variant)

var _stores: Dictionary = {} # StringName -> SimMemory

## Replaces all stores with the given set.
func load_stores(definitions: Array[StoreDefinition]) -> void:
	_remove_all_stores()
	for def in definitions:
		if def.store_name == &"" or def.definition_path.is_empty():
			push_warning("SimHub: incomplete store definition skipped")
			continue
		if _stores.has(def.store_name):
			push_warning("SimHub: duplicate store '%s' skipped" % def.store_name)
			continue
		var store: SimMemory = add_store(def.store_name)
		store.load_definitions(def.definition_path)

func _remove_all_stores() -> void:
	for s: SimMemory in _stores.values():
		remove_child(s)
		s.queue_free()
	_stores.clear()

func add_store(store_name: StringName) -> SimMemory:
	var s := SimMemory.new()
	s.name = store_name
	add_child(s)
	_stores[store_name] = s
	s.tag_changed.connect(_on_store_tag_changed.bind(store_name))
	return s

func get_store(store_name: StringName) -> SimMemory:
	return _stores.get(store_name)

func reset_all() -> void:
	for s: SimMemory in _stores.values():
		s.reset_to_defaults()

func refresh_all() -> void:
	for s: SimMemory in _stores.values():
		s.refresh_watchers()

func resolve(address: String) -> Dictionary:
	var parts := address.split(".", true, 1)
	if parts.size() < 2 or not _stores.has(StringName(parts[0])):
		return {}
	return { "store": _stores[StringName(parts[0])], "path": parts[1] }

func read(address: String, default = null) -> Variant:
	var r := resolve(address)
	return default if r.is_empty() else r.store.get_value(r.path, default)

func write(address: String, value) -> void:
	var r := resolve(address)
	if r.is_empty():
		push_warning("SimHub: unknown address '%s'" % address)
		return
	r.store.set_value(r.path, value)

func _on_store_tag_changed(path: String, value: Variant, store_name: StringName) -> void:
	any_tag_changed.emit("%s.%s" % [store_name, path], value)
