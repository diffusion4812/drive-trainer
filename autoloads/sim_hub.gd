extends Node

signal any_tag_changed(address: String, value: Variant)
signal automation_step(delta: float)
signal diagnostics_updated(delta: float)
signal diagnostics_configured
signal diagnostics_cleared

var _stores: Dictionary = {} # StringName -> SimMemory
var _diagnostic_source: ScenarioSimulation
var _signal_catalog: Dictionary[StringName, Dictionary] = {}
var _diagnostics: Dictionary[StringName, Variant] = {}

## Copies prevent callers from changing the published state or signal permissions.
var diagnostics: Dictionary[StringName, Variant]:
	get:
		return _diagnostics.duplicate()

var _diagnostic_time: float = 0.0
var diagnostic_time: float:
	get:
		return _diagnostic_time

func configure_diagnostics(source: ScenarioSimulation, definition: ScenarioDefinition) -> bool:
	clear_diagnostics()
	if not is_instance_valid(source) or definition == null:
		push_error("SimHub: diagnostics require a simulation and scenario definition")
		return false
	var snapshot := source.get_diagnostics()
	if snapshot == null:
		push_error("SimHub: scenario did not provide a diagnostic snapshot")
		return false
	var fields: Dictionary[StringName, int] = {}
	for property: Dictionary in snapshot.get_property_list():
		fields[property["name"]] = property["type"]
	var catalog: Dictionary[StringName, Dictionary] = {}
	for entry: ScenarioSignalDefinition in definition.signals:
		if entry == null or String(entry.diagnostic).strip_edges().is_empty():
			push_error("SimHub: scenario signals require a diagnostic name")
			return false
		if catalog.has(entry.diagnostic):
			push_error("SimHub: duplicate diagnostic '%s'" % entry.diagnostic)
			return false
		if fields.get(entry.diagnostic, TYPE_NIL) not in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL, TYPE_STRING]:
			push_error("SimHub: '%s' is not a scalar scenario diagnostic" % entry.diagnostic)
			return false
		catalog[entry.diagnostic] = {
			"unit": entry.unit,
			"description": entry.description,
			"type": fields[entry.diagnostic],
			"automation_available": entry.automation_available,
		}
	_signal_catalog = catalog
	if not _publish_diagnostics(snapshot):
		clear_diagnostics()
		return false
	_diagnostic_source = source
	source.before_step.connect(_on_before_step)
	source.stepped.connect(_on_simulation_stepped)
	diagnostics_configured.emit()
	return true

func clear_diagnostics() -> void:
	if is_instance_valid(_diagnostic_source):
		_diagnostic_source.before_step.disconnect(_on_before_step)
		_diagnostic_source.stepped.disconnect(_on_simulation_stepped)
	_diagnostic_source = null
	_signal_catalog.clear()
	_diagnostics.clear()
	_diagnostic_time = 0.0
	diagnostics_cleared.emit()

func get_diagnostic_catalog() -> Dictionary[StringName, Dictionary]:
	return _signal_catalog.duplicate(true)

func read_diagnostic(diagnostic: StringName) -> Variant:
	if not _diagnostics.has(diagnostic):
		push_error("SimHub: unknown diagnostic '%s'" % diagnostic)
		return null
	return _diagnostics[diagnostic]

func read_automation_diagnostic(diagnostic: StringName) -> Dictionary:
	if not _signal_catalog.has(diagnostic):
		return {"error": "Unknown diagnostic '%s'" % diagnostic}
	if not _signal_catalog[diagnostic]["automation_available"]:
		return {"error": "Diagnostic '%s' is not available to automation" % diagnostic}
	return {"value": _diagnostics[diagnostic]}

## Lua commands use the existing stores, but cannot create tags or write diagnostics.
func write_command(address: String, value: Variant) -> String:
	var resolved := resolve(address)
	if resolved.is_empty() or not resolved.store.has_tag(resolved.path):
		return "Unknown command address '%s' (diagnostics are read-only)" % address
	var current: Variant = resolved.store.get_value(resolved.path)
	var expected := typeof(current)
	var actual := typeof(value)
	if expected in [TYPE_FLOAT, TYPE_INT]:
		if actual not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value)):
			return "Command '%s' requires a finite number" % address
	elif actual != expected:
		return "Command '%s' requires %s" % [address, type_string(expected)]
	resolved.store.set_value(resolved.path, value)
	return ""

func _on_before_step(delta: float) -> void:
	automation_step.emit(delta)

func _on_simulation_stepped(delta: float) -> void:
	var snapshot := _diagnostic_source.get_diagnostics()
	if snapshot == null:
		push_error("SimHub: active scenario lost its diagnostic snapshot")
		clear_diagnostics()
		return
	if not _publish_diagnostics(snapshot):
		clear_diagnostics()
		return
	_diagnostic_time += delta
	diagnostics_updated.emit(delta)

func _publish_diagnostics(snapshot: DriveDiagnostics) -> bool:
	var next: Dictionary[StringName, Variant] = {}
	for diagnostic: StringName in _signal_catalog:
		var value: Variant = snapshot.get(diagnostic)
		if typeof(value) != _signal_catalog[diagnostic]["type"] \
				or (value is float and not is_finite(value)):
			push_error("SimHub: invalid value for diagnostic '%s'" % diagnostic)
			return false
		next[diagnostic] = value
	_diagnostics = next
	return true

## Replaces all stores with the given set.
func load_stores(definitions: Array[StoreDefinition]) -> void:
	clear_diagnostics()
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
