class_name DriveDiagram
extends Control

const COL_SPEED := Color(0.35, 0.60, 0.95)
const COL_SPC := Color(0.30, 0.80, 0.40)
const COL_FF := Color(0.90, 0.85, 0.30)
const COL_CURRENT := Color(0.30, 0.85, 0.80)
const COL_TORQUE := Color(0.75, 0.55, 0.95)
const COL_LIMIT := Color(1.00, 0.30, 0.30)
const COL_WARN := Color(1.00, 0.60, 0.20)
const COL_GREY := Color(0.75, 0.75, 0.75)

class LimitStyle:
	var box: StyleBoxFlat
	var border: Color
	var fill: Color
	var active: bool = false

var _diagnostics: DriveDiagnostics
var _wires: Dictionary
var _blocks: Dictionary
var _limits: Dictionary
var _alarm_flags: Dictionary
var _status_rules: Array
var _idle_status: Dictionary
var _wire_nodes: Dictionary[String, FlowWire] = {}
var _block_nodes: Dictionary[String, FlowBlock] = {}
var _alarm_nodes: Dictionary[String, CanvasItem] = {}
var _styles: Dictionary[String, LimitStyle] = {}
var _status_labels: Array[Label] = []
var _configured: bool = false

## Layout tables and the diagnostic source belong to the scenario, not this renderer.
## Wires use key/fmt/col; blocks map line numbers to [format, [diagnostic fields]].
func configure(wires: Dictionary, blocks: Dictionary, limits: Dictionary,
		alarms: Dictionary, status_rules: Array, status_node: String, idle_status: Dictionary) -> void:
	_wires = wires
	_blocks = blocks
	_limits = limits
	_alarm_flags = alarms
	_status_rules = status_rules
	_idle_status = idle_status
	if not _validate_fields():
		set_process(false)
		return

	for wire_name: String in _wires:
		var node := find_child(wire_name, true, false)
		if node == null:
			push_warning("%s: wire '%s' not found" % [name, wire_name])
		elif node is FlowWire:
			_wire_nodes[wire_name] = node
		else:
			push_error("%s: '%s' must be a FlowWire" % [name, wire_name])
			set_process(false)
			return
	var block_names: Array = _blocks.keys()
	for block_name in _limits:
		if not block_names.has(block_name):
			block_names.append(block_name)
	for block_name: String in block_names:
		var node := find_child(block_name, true, false)
		if node == null:
			push_warning("%s: block '%s' not found" % [name, block_name])
		elif node is FlowBlock:
			_block_nodes[block_name] = node
		else:
			push_error("%s: '%s' must be a FlowBlock" % [name, block_name])
			set_process(false)
			return
	for block_name: String in _limits:
		var block: FlowBlock = _block_nodes.get(block_name)
		if block == null:
			continue
		var box := block.get_theme_stylebox("panel") as StyleBoxFlat
		if box == null:
			push_warning("%s: block '%s' requires a flat panel style for alerts" % [name, block_name])
			continue
		var style := LimitStyle.new()
		style.box = box.duplicate() as StyleBoxFlat
		style.border = box.border_color
		style.fill = box.bg_color
		block.add_theme_stylebox_override("panel", style.box)
		_styles[block_name] = style
	for alarm_name: String in _alarm_flags:
		var alarm := find_child(alarm_name, true, false) as CanvasItem
		if alarm == null:
			push_warning("%s: alarm '%s' not found" % [name, alarm_name])
		else:
			_alarm_nodes[alarm_name] = alarm
	if not status_node.is_empty():
		var box := find_child(status_node, true, false)
		if box == null:
			push_warning("%s: status node '%s' not found" % [name, status_node])
		else:
			for child in box.get_children():
				if child is Label:
					_status_labels.append(child)
	_configured = true

func _validate_fields() -> bool:
	if _diagnostics == null:
		push_error("%s: a diagnostic snapshot is required" % name)
		return false
	var fields: Dictionary[String, bool] = {}
	for property in _diagnostics.get_property_list():
		fields[property["name"]] = true
	var required: Array = []
	for entry: Dictionary in _wires.values():
		required.append(entry["key"])
	for lines: Dictionary in _blocks.values():
		for entry: Array in lines.values():
			required.append_array(entry[1])
	required.append_array(_limits.values())
	required.append_array(_alarm_flags.values())
	for rule: Dictionary in _status_rules:
		required.append(rule["flag"])
	var valid := true
	for key: String in required:
		if not fields.has(key):
			push_error("%s: diagnostic field '%s' was not provided" % [name, key])
			valid = false
	return valid

func _update_diagnostics() -> void:
	push_error("%s must implement its scenario diagnostic adapter" % name)
	set_process(false)

func _process(_delta: float) -> void:
	if not _configured or not is_visible_in_tree():
		return
	_update_diagnostics()
	if not is_processing():
		return
	for wire_name: String in _wire_nodes:
		var entry: Dictionary = _wires[wire_name]
		set_wire(wire_name, entry["fmt"] % [_diagnostics.get(entry["key"])], entry["col"])
	for block_name: String in _blocks:
		if not _block_nodes.has(block_name):
			continue
		var lines: Dictionary = _blocks[block_name]
		for line_no: int in lines:
			var entry: Array = lines[line_no]
			var args: Array = []
			for key: String in entry[1]:
				args.append(_diagnostics.get(key))
			set_line(block_name, line_no, entry[0] % args)
	for block_name: String in _styles:
		_set_alert(block_name, _diagnostics.get(_limits[block_name]))
	for alarm_name: String in _alarm_nodes:
		_alarm_nodes[alarm_name].visible = _diagnostics.get(_alarm_flags[alarm_name])
	var messages: Array = []
	for rule: Dictionary in _status_rules:
		if _diagnostics.get(rule["flag"]):
			messages.append(rule)
	if messages.is_empty():
		messages.append(_idle_status)
	_set_status(messages)

func set_wire(wire_name: String, text: String, color: Color) -> void:
	var wire: FlowWire = _wire_nodes.get(wire_name)
	if wire != null:
		wire.show_value(text, color)

func set_line(block_name: String, line_no: int, text: String) -> void:
	var block: FlowBlock = _block_nodes.get(block_name)
	if block != null:
		block.set_line(line_no, text)

func _set_alert(block_name: String, active: bool) -> void:
	var style := _styles[block_name]
	if style.active == active:
		return
	style.active = active
	style.box.border_color = COL_LIMIT if active else style.border
	style.box.bg_color = style.fill.lerp(COL_LIMIT, 0.25) if active else style.fill

func _set_status(messages: Array) -> void:
	for i in _status_labels.size():
		var label := _status_labels[i]
		label.visible = i < messages.size()
		if not label.visible:
			continue
		var message: Dictionary = messages[i]
		if label.text != message["text"]:
			label.text = message["text"]
		if label.get_theme_color("font_color") != message["col"]:
			label.add_theme_color_override("font_color", message["col"])
