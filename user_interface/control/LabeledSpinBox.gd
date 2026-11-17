@tool
class_name LabeledSpinBox
extends HBoxContainer

## Emitted for user edits only (not for changes coming from the memory)
signal value_changed(new_value: float)

@export var label_text: String = "Label":
	set(v):
		label_text = v
		if is_node_ready():
			$Label.text = v

## Untick for display-only values driven by the simulation
@export var editable: bool = true:
	set(v):
		editable = v
		if is_node_ready():
			_apply_editable()

@export var suffix: String = "":
	set(v):
		suffix = v
		if is_node_ready():
			$SpinBox.suffix = v

@export var min_value: float = 0.0:
	set(v):
		min_value = v
		if is_node_ready():
			$SpinBox.min_value = v

@export var max_value: float = 100.0:
	set(v):
		max_value = v
		if is_node_ready():
			$SpinBox.max_value = v

@export var step: float = 1.0:
	set(v):
		step = v
		if is_node_ready():
			$SpinBox.step = v

@export var value: float = 0.0:
	set(v):
		value = v
		if is_node_ready():
			$SpinBox.value = v

## Tooltip shown on the whole control. Overridden by the tag description if one exists
@export_multiline var tooltip: String = "":
	set(v):
		tooltip = v
		if is_node_ready():
			_apply_tooltip(v)

## Use the tag's $min, $max, $unit and $description when bound
@export var use_tag_metadata: bool = true

@export_group("Binding")

@export var address: String = "":
	set(v):
		address = v
		if is_node_ready() and not Engine.is_editor_hint():
			bind_address()

var _store: SimMemory
var _path: String
var _syncing: bool = false # true while pushing a memory value into the UI


func _ready() -> void:
	$Label.text = label_text
	$SpinBox.suffix = suffix
	$SpinBox.min_value = min_value
	$SpinBox.max_value = max_value
	$SpinBox.step = step
	$SpinBox.value = value
	_apply_tooltip(tooltip)
	_apply_editable()
	if Engine.is_editor_hint():
		return # SimHub autoload does not exist in the editor
	$SpinBox.value_changed.connect(_on_spin_changed)
	bind_address()


func _enter_tree() -> void:
	# Re-bind if the node was removed and added back to the tree
	if is_node_ready() and not Engine.is_editor_hint():
		bind_address()


func _exit_tree() -> void:
	_unbind()


func _apply_editable() -> void:
	$SpinBox.editable = editable
	$SpinBox.modulate = Color.WHITE if editable else Color(1, 1, 1, 0.7)


## Set the tooltip on the label and the spin box, so it shows anywhere on the row
func _apply_tooltip(text: String) -> void:
	$Label.tooltip_text = text
	$Label.mouse_filter = Control.MOUSE_FILTER_STOP if not text.is_empty() else Control.MOUSE_FILTER_IGNORE
	$SpinBox.tooltip_text = text


## Configure range, unit, step and tooltip from the tag definition
func _apply_metadata() -> void:
	if not use_tag_metadata or _store == null or not _store.has_tag(_path):
		return
	var tag_min: Variant = _store.get_min(_path)
	var tag_max: Variant = _store.get_max(_path)
	if tag_min != null:
		min_value = float(tag_min)
	if tag_max != null:
		max_value = float(tag_max)
	# Step: explicit $step, or automatic from type and range
	step = _store.get_step(_path)
	if _store.is_int(_path):
		$SpinBox.rounded = true
	var unit := _store.get_unit(_path)
	if not unit.is_empty():
		suffix = " " + unit
	var desc := _store.get_description(_path)
	if not desc.is_empty():
		var tip := desc
		if tag_min != null and tag_max != null:
			tip += "\nRange: %s to %s" % [tag_min, tag_max]
		var def_val: Variant = _store.get_default(_path)
		if def_val != null:
			tip += "\nDefault: %s" % str(def_val)
		_apply_tooltip(tip)


# ---------------------------------------------------------------- Binding

func bind_address() -> void:
	_unbind()
	if address.is_empty():
		return
	var r: Dictionary = SimHub.resolve(address)
	if r.is_empty():
		push_warning("LabeledSpinBox '%s': cannot resolve address '%s'" % [name, address])
		return
	_store = r.store
	_path = r.path
	if not _store.has_tag(_path):
		push_warning("LabeledSpinBox '%s': tag '%s' is not defined" % [name, address])

	_syncing = true # range changes below can clamp the old value and emit value_changed
	_apply_metadata()
	_syncing = false

	_store.watch(_path, _on_tag_changed)
	_on_tag_changed(_store.get_value(_path, value)) # initial sync, guarded internally


func _unbind() -> void:
	if _store:
		_store.unwatch(_path, _on_tag_changed)
	_store = null
	_path = ""


# Memory -> UI
func _on_tag_changed(v: Variant) -> void:
	if v == null:
		return
	_syncing = true
	value = float(v) # setter updates the SpinBox
	_syncing = false


# UI -> Memory
func _on_spin_changed(v: float) -> void:
	if _syncing:
		return # change originated from the memory, do not write it back
	if not editable:
		$SpinBox.set_value_no_signal(value) # revert, read-only fields never write
		return
	value = v
	value_changed.emit(v)
	if _store:
		_store.set_value(_path, v) # the store coerces to int/float as declared
