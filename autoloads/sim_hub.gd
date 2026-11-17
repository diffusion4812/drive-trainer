extends Node

## Fires for any change in any store, with the full address ("PLC.Cmd.Inv.SwOn")
signal any_tag_changed(address: String, value: Variant)

## Store name -> definition file. Add new memories here.
const STORE_DEFINITIONS := {
	&"Drive": "res://data/drive_defaults.json",
	&"Motor": "res://data/motor_defaults.json",
	&"Motor Brake": "res://data/motor_brake_defaults.json",
	&"Gearbox": "res://data/gearbox_defaults.json",
	&"Load": "res://data/load_defaults.json",
	&"Load Brake": "res://data/load_brake_defaults.json",
	&"PLC": "res://data/plc_defaults.json",
	&"Sim": "res://data/sim_defaults.json"
}

var _stores: Dictionary = {} # StringName -> SimMemory

func _ready() -> void:
	for store_name: StringName in STORE_DEFINITIONS:
		add_store(store_name).load_definitions(STORE_DEFINITIONS[store_name])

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
