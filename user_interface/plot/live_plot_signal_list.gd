class_name LivePlotSignalList
extends ScrollContainer

@export var plot_node_path: NodePath

class SignalRow:
	var checkbox: CheckBox
	var color_picker: ColorPickerButton
	var label: Label
	var axis: SpinBox

class AxisRow:
	var mode: OptionButton
	var limits: HBoxContainer
	var autoscale: Button
	var minimum: LineEdit
	var maximum: LineEdit
	var error: Label

var container: VBoxContainer
var _plot: LivePlot
var _rows: Dictionary[String, SignalRow] = {}
var _axis_container: VBoxContainer
var _axis_rows: Dictionary[int, AxisRow] = {}

func _ready() -> void:
	_plot = get_node_or_null(plot_node_path) as LivePlot
	if _plot == null:
		push_error("%s requires a LivePlot at '%s'" % [name, plot_node_path])
		return
	if get_child_count() == 0:
		container = VBoxContainer.new()
		add_child(container)
	else:
		container = get_child(0) as VBoxContainer
		if container == null:
			push_error("%s requires a VBoxContainer child" % name)
			return
	container.show()
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plot.signals_changed.connect(refresh)
	_plot.signal_updated.connect(_on_signal_updated)
	_plot.axis_limits_changed.connect(_refresh_axis)
	refresh()

func refresh() -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	_rows.clear()
	var names: Array = _plot.signals.keys()
	names.sort()
	for signal_name: String in names:
		var row := SignalRow.new()
		var box := HBoxContainer.new()
		box.custom_minimum_size.y = 30.0
		row.checkbox = CheckBox.new()
		row.checkbox.toggled.connect(_on_enabled_changed.bind(signal_name))
		box.add_child(row.checkbox)
		row.color_picker = ColorPickerButton.new()
		row.color_picker.custom_minimum_size.x = 40.0
		row.color_picker.color_changed.connect(_on_color_changed.bind(signal_name))
		box.add_child(row.color_picker)
		row.label = Label.new()
		row.label.text = signal_name
		row.label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(row.label)
		row.axis = SpinBox.new()
		row.axis.prefix = "Axis "
		row.axis.min_value = 0.0
		row.axis.step = 1.0
		row.axis.allow_greater = true
		row.axis.custom_minimum_size.x = 100.0
		row.axis.value_changed.connect(_on_axis_changed.bind(signal_name))
		box.add_child(row.axis)
		container.add_child(box)
		_rows[signal_name] = row
		_refresh_signal(signal_name)
	_axis_container = VBoxContainer.new()
	container.add_child(_axis_container)
	_axis_rows.clear()
	_refresh_axes()

func _on_enabled_changed(enabled: bool, signal_name: String) -> void:
	_plot.set_signal_enabled(signal_name, enabled)

func _on_color_changed(color: Color, signal_name: String) -> void:
	_plot.set_signal_color(signal_name, color)

func _on_axis_changed(value: float, signal_name: String) -> void:
	_plot.set_signal_axis(signal_name, int(value))

func _refresh_signal(signal_name: String) -> void:
	if not _rows.has(signal_name) or not _plot.signals.has(signal_name):
		return
	var row := _rows[signal_name]
	var plot_signal := _plot.signals[signal_name]
	row.checkbox.set_pressed_no_signal(plot_signal.enabled)
	row.color_picker.set_block_signals(true)
	row.color_picker.color = plot_signal.color
	row.color_picker.set_block_signals(false)
	row.label.add_theme_color_override("font_color", plot_signal.color)
	row.axis.set_value_no_signal(plot_signal.axis_id)

func _on_signal_updated(signal_name: String) -> void:
	_refresh_signal(signal_name)
	_refresh_axes()

func _refresh_axes() -> void:
	var ids := _plot.get_axis_ids()
	var current: Array = _axis_rows.keys()
	current.sort()
	if ids == current:
		return
	for child in _axis_container.get_children():
		_axis_container.remove_child(child)
		child.queue_free()
	_axis_rows.clear()
	_axis_container.add_child(HSeparator.new())
	for axis_id in ids:
		var row := AxisRow.new()
		var box := HBoxContainer.new()
		var mode_line := HBoxContainer.new()
		var label := Label.new()
		label.text = "Axis %d" % axis_id
		mode_line.add_child(label)
		row.mode = OptionButton.new()
		row.mode.add_item("Auto-fit", LivePlot.AxisScaleMode.AUTO_FIT)
		row.mode.add_item("Expand only", LivePlot.AxisScaleMode.EXPAND_ONLY)
		row.mode.add_item("Fixed", LivePlot.AxisScaleMode.FIXED)
		row.mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mode.item_selected.connect(_on_scale_mode_selected.bind(axis_id))
		mode_line.add_child(row.mode)
		box.add_child(mode_line)
		row.limits = HBoxContainer.new()
		row.minimum = _make_limit_input("Min ")
		row.maximum = _make_limit_input("Max ")
		var min_label := Label.new()
		min_label.text = "Min"
		row.limits.add_child(min_label)
		row.limits.add_child(row.minimum)
		var max_label := Label.new()
		max_label.text = "Max"
		row.limits.add_child(max_label)
		row.limits.add_child(row.maximum)
		var apply_button := Button.new()
		apply_button.text = "Apply"
		apply_button.pressed.connect(_apply_fixed_limits.bind(axis_id))
		row.limits.add_child(apply_button)
		box.add_child(row.limits)
		row.autoscale = Button.new()
		row.autoscale.text = "Autoscale"
		row.autoscale.pressed.connect(_plot.autoscale_axis.bind(axis_id))
		box.add_child(row.autoscale)
		row.error = Label.new()
		row.error.text = "Enter valid numbers with minimum below maximum."
		row.error.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		row.error.hide()
		box.add_child(row.error)
		_axis_container.add_child(box)
		_axis_rows[axis_id] = row
		_refresh_axis(axis_id)

func _make_limit_input(prefix: String) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = prefix.strip_edges()
	input.tooltip_text = "%s axis limit (scientific notation is supported)" % prefix.strip_edges()
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size.x = 90.0
	return input

func _on_scale_mode_selected(index: int, axis_id: int) -> void:
	var row := _axis_rows[axis_id]
	var bounds := _plot.get_axis_limits(axis_id)
	_plot.set_axis_scale(axis_id, row.mode.get_item_id(index), bounds.min_v, bounds.max_v)

func _apply_fixed_limits(axis_id: int) -> void:
	var row := _axis_rows[axis_id]
	var minimum := row.minimum.text.strip_edges()
	var maximum := row.maximum.text.strip_edges()
	if not minimum.is_valid_float() or not maximum.is_valid_float():
		push_error("LivePlot: fixed axis limits must be valid numbers")
		row.error.show()
		return
	# Commit both fields together rather than applying an invalid intermediate range.
	row.error.visible = not _plot.set_axis_scale(axis_id, LivePlot.AxisScaleMode.FIXED,
			minimum.to_float(), maximum.to_float())

func _refresh_axis(axis_id: int) -> void:
	if not _axis_rows.has(axis_id):
		return
	var row := _axis_rows[axis_id]
	var settings := _plot.get_axis_settings(axis_id)
	row.mode.select(settings.mode)
	row.autoscale.visible = settings.mode == LivePlot.AxisScaleMode.EXPAND_ONLY or settings.mode == LivePlot.AxisScaleMode.FIXED
	row.limits.visible = settings.mode == LivePlot.AxisScaleMode.FIXED
	row.minimum.text = String.num_scientific(settings.minimum)
	row.maximum.text = String.num_scientific(settings.maximum)
	row.error.hide()
