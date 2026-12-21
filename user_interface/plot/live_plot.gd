class_name LivePlot
extends Control

signal signals_changed
signal signal_updated(signal_name: String)
signal axis_limits_changed(axis_id: int)

enum AxisScaleMode { AUTO_FIT, EXPAND_ONLY, FIXED }

class PlotSignal:
	var name: String
	var color: Color
	var enabled: bool = true
	var axis_id: int
	var times := PackedFloat64Array()
	var values := PackedFloat32Array()
	var breaks := PackedByteArray()
	var count: int = 0
	var _head: int = 0

	func _init(signal_name: String, signal_color: Color, axis: int) -> void:
		name = signal_name
		color = signal_color
		axis_id = axis

	func time_at(index: int) -> float:
		return times[(_head + index) % times.size()]

	func value_at(index: int) -> float:
		return values[(_head + index) % values.size()]

	func break_at(index: int) -> bool:
		return breaks[(_head + index) % breaks.size()] != 0

	func append(timestamp: float, value: float, capacity: int, new_segment: bool) -> void:
		if times.size() != capacity:
			var retained: int = mini(count, capacity)
			var new_times := PackedFloat64Array()
			var new_values := PackedFloat32Array()
			var new_breaks := PackedByteArray()
			new_times.resize(capacity)
			new_values.resize(capacity)
			new_breaks.resize(capacity)
			var i: int = 0
			while i < retained:
				new_times[i] = time_at(count - retained + i)
				new_values[i] = value_at(count - retained + i)
				new_breaks[i] = int(break_at(count - retained + i))
				i += 1
			times = new_times
			values = new_values
			breaks = new_breaks
			count = retained
			_head = 0
		var index: int = (_head + count) % capacity
		times[index] = timestamp
		values[index] = value
		breaks[index] = int(new_segment)
		if count < capacity:
			count += 1
		else:
			_head = (_head + 1) % capacity

	func clear() -> void:
		count = 0
		_head = 0

class AxisBounds:
	var min_v: float = INF
	var max_v: float = -INF

	func update(value: float) -> void:
		min_v = minf(min_v, value)
		max_v = maxf(max_v, value)

	func pad() -> void:
		var padding: float = (max_v - min_v) * 0.05
		if is_equal_approx(min_v, max_v):
			padding = maxf(absf(min_v) * 0.05, 0.5)
		min_v -= padding
		max_v += padding

class AxisSettings:
	var mode: AxisScaleMode = AxisScaleMode.EXPAND_ONLY
	var minimum: float = -1.0
	var maximum: float = 1.0
	var show_value_bars: bool = true
	var value_bar_alpha: float = 0.85
	var min_tick_step: float = 0.0
	var snap_bounds_to_step: bool = true
	var observed := AxisBounds.new()
	var expanded := AxisBounds.new()

@export_group("Visuals")
@export var background_color: Color = Color(0.05, 0.05, 0.05, 0.9)
@export var axis_color: Color = Color(0.6, 0.6, 0.6, 0.5)
@export var grid_color: Color = Color(0.6, 0.6, 0.6, 0.16):
	set(value):
		grid_color = value
		queue_redraw()
@export var show_horizontal_grid: bool = true:
	set(value):
		show_horizontal_grid = value
		queue_redraw()
@export_range(2, 16) var target_axis_ticks: int = 5:
	set(value):
		target_axis_ticks = value
		queue_redraw()
@export var snap_axes_to_nice_steps: bool = true:
	set(value):
		snap_axes_to_nice_steps = value
		queue_redraw()
@export var font: Font = ThemeDB.fallback_font
@export var show_axis_value_bars: bool = true:
	set(value):
		show_axis_value_bars = value
		queue_redraw()
@export_range(1.0, 12.0, 0.5) var axis_value_bar_width: float = 3.0:
	set(value):
		axis_value_bar_width = value
		queue_redraw()
@export_range(0.0, 4.0, 0.5) var axis_value_bar_gap: float = 1.0:
	set(value):
		axis_value_bar_gap = value
		queue_redraw()
@export_range(0.0, 16.0, 0.5) var axis_value_bar_offset: float = 2.0:
	set(value):
		axis_value_bar_offset = value
		queue_redraw()
@export_range(0.05, 1.0, 0.05) var axis_value_bar_alpha: float = 0.85:
	set(value):
		axis_value_bar_alpha = value
		queue_redraw()

@export_group("Time Window")
@export var time_window: float = 10.0:
	set(value):
		time_window = maxf(value, 0.1)
		queue_redraw()
@export_range(1, 20) var time_divisions: int = 5
## History is bounded by this capacity, not by the current zoom window.
@export_range(2, 100000) var max_points: int = 2000

@export_group("Interaction")
@export_range(1.01, 2.0) var zoom_speed: float = 1.1
@export_range(0.1, 10.0) var min_window: float = 0.1

const AXIS_LABEL_WIDTH: float = 56.0
const AXIS_BAR_TAIL_PADDING: float = 6.0
const LEGEND_MARGIN: float = 10.0
const LEGEND_ROW_HEIGHT: float = 18.0
const LEGEND_ROW_GAP: int = 2
const LEGEND_FONT_SIZE: int = 12

var signals: Dictionary[String, PlotSignal] = {}
var _axis_settings: Dictionary[int, AxisSettings] = {}
var _displayed_bounds: Dictionary[int, AxisBounds] = {}
var _axis_tick_steps: Dictionary[int, float] = {}
var capture_paused: bool = false
var _definitions: Array[PlotSignalDefinition] = []
var _sample_interval: float = 0.02
var _sample_elapsed: float = 0.0
var _latest_time: float = 0.0
var _new_segment: bool = false
var _redraw_pending: bool = false
var _legend: PanelContainer
var _legend_rows: VBoxContainer

func _ready() -> void:
	_legend = PanelContainer.new()
	_legend.name = "Legend"
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend.theme_type_variation = &"PlotLegend"
	add_child(_legend)
	_legend_rows = VBoxContainer.new()
	_legend_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend_rows.add_theme_constant_override("separation", LEGEND_ROW_GAP)
	_legend.add_child(_legend_rows)
	signals_changed.connect(_refresh_legend)
	signal_updated.connect(_on_legend_signal_updated)
	resized.connect(_refresh_legend)
	_refresh_legend()

func _on_legend_signal_updated(_signal_name: String) -> void:
	_refresh_legend()

func _refresh_legend() -> void:
	for child: Node in _legend_rows.get_children():
		_legend_rows.remove_child(child)
		child.queue_free()
	var enabled_signals: Array[PlotSignal] = []
	for plot_signal: PlotSignal in signals.values():
		if plot_signal.enabled:
			enabled_signals.append(plot_signal)
	var padding := _legend.get_theme_stylebox("panel").get_minimum_size()
	var available_height := size.y - 2.0 * LEGEND_MARGIN - padding.y
	var max_rows := int((available_height + LEGEND_ROW_GAP) / (LEGEND_ROW_HEIGHT + LEGEND_ROW_GAP))
	if enabled_signals.is_empty() or max_rows < 1 or size.x < 100.0:
		_legend.hide()
		return
	var shown_count := enabled_signals.size()
	if shown_count > max_rows:
		shown_count = max_rows - 1
	var width: float = 0.0
	for i in range(shown_count):
		var plot_signal: PlotSignal = enabled_signals[i]
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = LEGEND_ROW_HEIGHT
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		var swatch := ColorRect.new()
		swatch.color = plot_signal.color
		swatch.custom_minimum_size = Vector2(18.0, 3.0)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(swatch)
		var label := _make_legend_label(plot_signal.name)
		row.add_child(label)
		_legend_rows.add_child(row)
		width = maxf(width, font.get_string_size(plot_signal.name, HORIZONTAL_ALIGNMENT_LEFT, -1,
			LEGEND_FONT_SIZE).x + 26.0)
	if shown_count < enabled_signals.size():
		var text := "+%d more" % (enabled_signals.size() - shown_count)
		_legend_rows.add_child(_make_legend_label(text))
		width = maxf(width, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			LEGEND_FONT_SIZE).x)
	width = minf(width + padding.x, size.x * 0.6)
	_legend.custom_minimum_size.x = width
	_legend.size = Vector2(width, _legend.get_combined_minimum_size().y)
	_legend.position = Vector2(size.x - _legend.size.x - LEGEND_MARGIN, LEGEND_MARGIN)
	_legend.show()

func _make_legend_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.y = LEGEND_ROW_HEIGHT
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", LEGEND_FONT_SIZE)
	label.theme_type_variation = &"SecondaryLabel"
	return label

func configure_capture(definition: ScenarioDefinition) -> bool:
	clear()
	if definition == null:
		push_error("LivePlot: capture requires a scenario definition")
		return false
	if definition.plot_signals.is_empty():
		return true
	var catalog := SimHub.get_diagnostic_catalog()
	var names: Dictionary[String, bool] = {}
	for entry: PlotSignalDefinition in definition.plot_signals:
		if entry == null or entry.title.strip_edges().is_empty():
			push_error("LivePlot: plot signal definitions require a title")
			return false
		if names.has(entry.title):
			push_error("LivePlot: duplicate signal title '%s'" % entry.title)
			return false
		if entry.signal_definition == null or not definition.signals.has(entry.signal_definition):
			push_error("LivePlot: '%s' must reference a signal in the scenario catalog" % entry.title)
			return false
		var diagnostic := entry.signal_definition.diagnostic
		if not catalog.has(diagnostic) or catalog[diagnostic]["type"] not in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL]:
			push_error("LivePlot: '%s' is not a numeric scenario diagnostic" % diagnostic)
			return false
		if entry.axis < 0:
			push_error("LivePlot: axis IDs must be non-negative")
			return false
		names[entry.title] = true
	if not is_finite(definition.plot_sample_interval) or definition.plot_sample_interval <= 0.0:
		push_error("LivePlot: capture interval must be positive")
		return false
	_definitions.assign(definition.plot_signals)
	_sample_interval = definition.plot_sample_interval
	for entry: PlotSignalDefinition in _definitions:
		var plot_signal := PlotSignal.new(entry.title, entry.color, entry.axis)
		plot_signal.enabled = entry.enabled
		signals[entry.title] = plot_signal
	SimHub.diagnostics_updated.connect(_on_diagnostics_updated)
	SimHub.diagnostics_cleared.connect(clear)
	signals_changed.emit()
	queue_redraw()
	return true

func clear() -> void:
	if SimHub.diagnostics_updated.is_connected(_on_diagnostics_updated):
		SimHub.diagnostics_updated.disconnect(_on_diagnostics_updated)
	if SimHub.diagnostics_cleared.is_connected(clear):
		SimHub.diagnostics_cleared.disconnect(clear)
	_definitions.clear()
	signals.clear()
	_axis_settings.clear()
	_displayed_bounds.clear()
	_axis_tick_steps.clear()
	capture_paused = false
	_latest_time = 0.0
	_sample_elapsed = 0.0
	_new_segment = false
	signals_changed.emit()
	queue_redraw()

func clear_data() -> void:
	for plot_signal: PlotSignal in signals.values():
		plot_signal.clear()
	for settings: AxisSettings in _axis_settings.values():
		settings.observed = AxisBounds.new()
		settings.expanded = AxisBounds.new()
	_displayed_bounds.clear()
	_axis_tick_steps.clear()
	_latest_time = SimHub.diagnostic_time
	_sample_elapsed = 0.0
	_new_segment = false
	queue_redraw()

## The simulation keeps running; resumed capture starts a new curve segment after the gap.
func set_capture_paused(paused: bool) -> void:
	if capture_paused == paused:
		return
	capture_paused = paused
	_sample_elapsed = 0.0
	_new_segment = true

func _on_diagnostics_updated(delta: float) -> void:
	if capture_paused:
		return
	_sample_elapsed += delta
	if _sample_elapsed + 0.000001 < _sample_interval:
		return
	_sample_elapsed = fmod(maxf(_sample_elapsed - _sample_interval, 0.0), _sample_interval)
	for entry: PlotSignalDefinition in _definitions:
		var raw_val: Variant = SimHub.read_diagnostic(entry.signal_definition.diagnostic)
		push_data(entry.title, float(raw_val), SimHub.diagnostic_time, _new_segment)
	_new_segment = false

func add_signal(signal_name: String, color: Color = Color.WHITE, axis: int = 0) -> void:
	if signal_name.is_empty() or axis < 0:
		push_error("LivePlot: signals require a name and a non-negative axis")
		return
	if signals.has(signal_name):
		return
	signals[signal_name] = PlotSignal.new(signal_name, color, axis)
	signals_changed.emit()
	queue_redraw()

func push_data(signal_name: String, value: float, timestamp: float = -1.0,
		new_segment: bool = false) -> void:
	if not signals.has(signal_name):
		push_error("LivePlot: unknown signal '%s'" % signal_name)
		return
	var time: float = timestamp if timestamp >= 0.0 else Time.get_ticks_usec() * 1e-6
	if not is_finite(timestamp) or not is_finite(value) or max_points < 2:
		push_error("LivePlot: samples must be finite and capacity must be at least two")
		return
	var plot_signal: PlotSignal = signals[signal_name]
	if plot_signal.count > 0 and time < plot_signal.time_at(plot_signal.count - 1):
		push_error("LivePlot: timestamps must be ordered for '%s'" % signal_name)
		return
	plot_signal.append(time, value, max_points, new_segment)
	var settings: AxisSettings = get_axis_settings(plot_signal.axis_id)
	if plot_signal.enabled and settings.mode == AxisScaleMode.EXPAND_ONLY:
		settings.observed.update(value)
	_latest_time = maxf(_latest_time, time)
	_redraw_pending = true

func set_signal_enabled(signal_name: String, enabled: bool) -> void:
	if not _has_signal(signal_name):
		return
	signals[signal_name].enabled = enabled
	signal_updated.emit(signal_name)
	queue_redraw()

func set_signal_axis(signal_name: String, axis_id: int) -> void:
	if not _has_signal(signal_name):
		return
	if axis_id < 0:
		push_error("LivePlot: axis IDs must be non-negative")
		return
	signals[signal_name].axis_id = axis_id
	signal_updated.emit(signal_name)
	queue_redraw()

func set_signal_color(signal_name: String, color: Color) -> void:
	if not _has_signal(signal_name):
		return
	signals[signal_name].color = color
	signal_updated.emit(signal_name)
	queue_redraw()

func get_axis_ids() -> Array[int]:
	var ids: Array[int] = []
	for plot_signal: PlotSignal in signals.values():
		if not ids.has(plot_signal.axis_id):
			ids.append(plot_signal.axis_id)
	ids.sort()
	return ids

func get_axis_settings(axis_id: int) -> AxisSettings:
	if not _axis_settings.has(axis_id):
		_axis_settings[axis_id] = AxisSettings.new()
	return _axis_settings[axis_id]

func autoscale_axis(axis_id: int) -> bool:
	if axis_id < 0:
		push_error("LivePlot: axis IDs must be non-negative")
		return false
	var settings: AxisSettings = get_axis_settings(axis_id)
	var start_time: float = _latest_time - time_window
	var visible_bounds := AxisBounds.new()

	for plot_signal: PlotSignal in signals.values():
		if not plot_signal.enabled or plot_signal.axis_id != axis_id or plot_signal.count == 0:
			continue
		var signal_had_point: bool = false
		var segments: Array[PackedVector2Array] = _visible_segments(plot_signal, start_time)
		for segment: PackedVector2Array in segments:
			for point: Vector2 in segment:
				if is_finite(point.y):
					visible_bounds.update(point.y)
					signal_had_point = true
		if not signal_had_point:
			var fallback_val: float = plot_signal.value_at(plot_signal.count - 1)
			if is_finite(fallback_val):
				visible_bounds.update(fallback_val)

	if not is_finite(visible_bounds.min_v) or not is_finite(visible_bounds.max_v):
		push_warning("LivePlot: autoscale_axis(%d) had no finite samples (min=%s, max=%s)" % [
			axis_id, visible_bounds.min_v, visible_bounds.max_v
		])
		return false

	# Clear BOTH observed and expanded before resolving so stale bounds cannot leak back.
	settings.observed = AxisBounds.new()
	settings.expanded = AxisBounds.new()

	var resolved: AxisBounds = _resolve_axis_bounds(axis_id, visible_bounds)
	if not is_finite(resolved.min_v) or not is_finite(resolved.max_v) or resolved.max_v <= resolved.min_v:
		resolved.min_v = visible_bounds.min_v - 0.5
		resolved.max_v = visible_bounds.max_v + 0.5
		_axis_tick_steps[axis_id] = _compute_nice_step(resolved.max_v - resolved.min_v, settings.min_tick_step, maxf(absf(resolved.min_v), absf(resolved.max_v)))

	match settings.mode:
		AxisScaleMode.FIXED:
			settings.minimum = resolved.min_v
			settings.maximum = resolved.max_v
		AxisScaleMode.EXPAND_ONLY:
			settings.observed.update(visible_bounds.min_v)
			settings.observed.update(visible_bounds.max_v)
			settings.expanded.update(resolved.min_v)
			settings.expanded.update(resolved.max_v)
		AxisScaleMode.AUTO_FIT:
			pass

	_displayed_bounds[axis_id] = resolved
	axis_limits_changed.emit(axis_id)
	queue_redraw()
	return true

## Fixed bounds are exact. Expand-only bounds reset on entering the mode or clearing data.
func set_axis_scale(axis_id: int, mode: AxisScaleMode,
		minimum: float = -1.0, maximum: float = 1.0) -> bool:
	if axis_id < 0 or mode not in [AxisScaleMode.AUTO_FIT, AxisScaleMode.EXPAND_ONLY, AxisScaleMode.FIXED]:
		push_error("LivePlot: invalid axis or scaling mode")
		return false
	if mode == AxisScaleMode.FIXED and (not is_finite(minimum) or not is_finite(maximum) or minimum >= maximum):
		push_error("LivePlot: fixed axis limits must be finite with minimum below maximum")
		return false
	var settings: AxisSettings = get_axis_settings(axis_id)
	if settings.mode != mode:
		settings.observed = AxisBounds.new()
		settings.expanded = AxisBounds.new()
	settings.mode = mode
	if mode == AxisScaleMode.FIXED:
		settings.minimum = minimum
		settings.maximum = maximum
	axis_limits_changed.emit(axis_id)
	queue_redraw()
	return true

func set_axis_value_bars(axis_id: int, enabled: bool, alpha: float = -1.0) -> void:
	if axis_id < 0:
		push_error("LivePlot: axis IDs must be non-negative")
		return
	var settings: AxisSettings = get_axis_settings(axis_id)
	settings.show_value_bars = enabled
	if alpha >= 0.0:
		settings.value_bar_alpha = clampf(alpha, 0.0, 1.0)
	axis_limits_changed.emit(axis_id)
	queue_redraw()

func set_axis_tick_quantization(axis_id: int, min_step: float = 0.0, snap_bounds: bool = true) -> void:
	if axis_id < 0:
		push_error("LivePlot: axis IDs must be non-negative")
		return
	var settings: AxisSettings = get_axis_settings(axis_id)
	settings.min_tick_step = maxf(min_step, 0.0)
	settings.snap_bounds_to_step = snap_bounds
	axis_limits_changed.emit(axis_id)
	queue_redraw()

func get_axis_limits(axis_id: int) -> AxisBounds:
	var settings: AxisSettings = get_axis_settings(axis_id)
	var bounds := AxisBounds.new()
	if settings.mode != AxisScaleMode.FIXED and _displayed_bounds.has(axis_id):
		bounds.min_v = _displayed_bounds[axis_id].min_v
		bounds.max_v = _displayed_bounds[axis_id].max_v
	else:
		bounds.min_v = settings.minimum
		bounds.max_v = settings.maximum
	return bounds

func _compute_nice_step(span: float, min_step: float, reference_magnitude: float = 0.0) -> float:
	var intervals: int = maxi(target_axis_ticks - 1, 1)
	var effective_span: float = span
	if effective_span <= 0.0 or not is_finite(effective_span):
		var ref_mag: float = maxf(absf(reference_magnitude), 1e-12)
		effective_span = ref_mag * 0.1
	var raw_step: float = effective_span / float(intervals)
	if min_step > 0.0:
		raw_step = maxf(raw_step, min_step)
	# Use log10 directly; Guard against subnormal/zero edge cases.
	var exponent: float = floor(log(maxf(raw_step, 1e-30)) / log(10.0))
	var magnitude: float = pow(10.0, exponent)
	var normalized: float = raw_step / magnitude
	var nice_norm: float = 10.0
	if normalized <= 1.0 + 1e-9:
		nice_norm = 1.0
	elif normalized <= 2.0 + 1e-9:
		nice_norm = 2.0
	elif normalized <= 5.0 + 1e-9:
		nice_norm = 5.0
	var step: float = nice_norm * magnitude
	if min_step > 0.0 and step < min_step:
		step = ceil(min_step / magnitude) * magnitude
	return step

func _resolve_axis_bounds(axis_id: int, visible_bounds: AxisBounds) -> AxisBounds:
	var settings: AxisSettings = get_axis_settings(axis_id)
	var bounds := AxisBounds.new()

	if settings.mode == AxisScaleMode.FIXED:
		var min_fixed: float = settings.minimum
		var max_fixed: float = settings.maximum
		if not is_finite(min_fixed) or not is_finite(max_fixed) or min_fixed >= max_fixed:
			min_fixed = -1.0
			max_fixed = 1.0
		bounds.min_v = min_fixed
		bounds.max_v = max_fixed
		_axis_tick_steps[axis_id] = _compute_nice_step(bounds.max_v - bounds.min_v, settings.min_tick_step)
		_displayed_bounds[axis_id] = bounds
		return bounds

	var has_valid_visible: bool = visible_bounds != null and is_finite(visible_bounds.min_v) and is_finite(visible_bounds.max_v)
	if has_valid_visible:
		bounds.min_v = visible_bounds.min_v
		bounds.max_v = visible_bounds.max_v
	elif _displayed_bounds.has(axis_id) and is_finite(_displayed_bounds[axis_id].min_v) and is_finite(_displayed_bounds[axis_id].max_v):
		bounds.min_v = _displayed_bounds[axis_id].min_v
		bounds.max_v = _displayed_bounds[axis_id].max_v
	else:
		bounds.min_v = settings.minimum if is_finite(settings.minimum) else -1.0
		bounds.max_v = settings.maximum if is_finite(settings.maximum) else 1.0

	if bounds.min_v > bounds.max_v:
		var tmp: float = bounds.min_v
		bounds.min_v = bounds.max_v
		bounds.max_v = tmp

	if settings.mode == AxisScaleMode.EXPAND_ONLY:
		if has_valid_visible:
			settings.observed.update(bounds.min_v)
			settings.observed.update(bounds.max_v)
		if is_finite(settings.observed.min_v) and is_finite(settings.observed.max_v):
			bounds.min_v = settings.observed.min_v
			bounds.max_v = settings.observed.max_v

	bounds.pad()

	var ref_mag: float = maxf(absf(bounds.min_v), absf(bounds.max_v))
	var step: float = _compute_nice_step(bounds.max_v - bounds.min_v, settings.min_tick_step, ref_mag)

	if snap_axes_to_nice_steps and settings.snap_bounds_to_step and step > 0.0 and is_finite(step):
		bounds.min_v = floor(bounds.min_v / step) * step
		bounds.max_v = ceil(bounds.max_v / step) * step
		if is_equal_approx(bounds.min_v, bounds.max_v):
			bounds.min_v -= step
			bounds.max_v += step
		ref_mag = maxf(absf(bounds.min_v), absf(bounds.max_v))
		step = _compute_nice_step(bounds.max_v - bounds.min_v, settings.min_tick_step, ref_mag)
	elif is_equal_approx(bounds.min_v, bounds.max_v):
		var fallback_pad: float = maxf(step * 0.5, 0.5)
		bounds.min_v -= fallback_pad
		bounds.max_v += fallback_pad

	if settings.mode == AxisScaleMode.EXPAND_ONLY:
		if is_finite(settings.expanded.min_v) and is_finite(settings.expanded.max_v):
			settings.expanded.update(bounds.min_v)
			settings.expanded.update(bounds.max_v)
			bounds.min_v = settings.expanded.min_v
			bounds.max_v = settings.expanded.max_v
		else:
			settings.expanded = AxisBounds.new()
			settings.expanded.update(bounds.min_v)
			settings.expanded.update(bounds.max_v)

	_axis_tick_steps[axis_id] = step
	_displayed_bounds[axis_id] = bounds
	return bounds

func _has_signal(signal_name: String) -> bool:
	if signals.has(signal_name):
		return true
	push_error("LivePlot: unknown signal '%s'" % signal_name)
	return false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			time_window = maxf(min_window, time_window / zoom_speed)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			time_window *= zoom_speed
			accept_event()

func _process(_delta: float) -> void:
	if _redraw_pending and is_visible_in_tree():
		queue_redraw()
		_redraw_pending = false

func _visible_segments(plot_signal: PlotSignal, start_time: float) -> Array[PackedVector2Array]:
	var segments: Array[PackedVector2Array] = []
	var points := PackedVector2Array()
	for i: int in plot_signal.count:
		var time: float = plot_signal.time_at(i)
		if time < start_time:
			continue
		if plot_signal.break_at(i) and not points.is_empty():
			segments.append(points)
			points = PackedVector2Array()
		var value: float = plot_signal.value_at(i)
		if points.is_empty() and i > 0 and not plot_signal.break_at(i):
			var previous_time: float = plot_signal.time_at(i - 1)
			if previous_time < start_time:
				var fraction: float = (start_time - previous_time) / (time - previous_time)
				points.append(Vector2(0.0, lerpf(plot_signal.value_at(i - 1), value, fraction)))
		# Relative time preserves precision when callers supply wall-clock timestamps.
		points.append(Vector2(time - start_time, value))
	if not points.is_empty():
		segments.append(points)
	return segments

func _axis_bars_width(axis_id: int, axis_signals: Array) -> float:
	if not show_axis_value_bars or axis_signals.is_empty():
		return 0.0
	var settings: AxisSettings = get_axis_settings(axis_id)
	if not settings.show_value_bars:
		return 0.0
	var lane_count: int = axis_signals.size()
	var lane_pitch: float = axis_value_bar_width + axis_value_bar_gap
	return axis_value_bar_offset + lane_count * lane_pitch - axis_value_bar_gap + AXIS_BAR_TAIL_PADDING

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), background_color)
	var axes: Dictionary[int, AxisBounds] = {}
	var visible_signals: Dictionary[String, Array] = {}
	var signals_by_axis: Dictionary[int, Array] = {}
	var start_time: float = _latest_time - time_window
	for plot_signal: PlotSignal in signals.values():
		if not plot_signal.enabled or plot_signal.count == 0:
			continue
		var axis_id: int = plot_signal.axis_id
		if not signals_by_axis.has(axis_id):
			var axis_list: Array = []
			signals_by_axis[axis_id] = axis_list
		var target_list: Array = signals_by_axis[axis_id]
		target_list.append(plot_signal)
		var segments: Array[PackedVector2Array] = _visible_segments(plot_signal, start_time)
		if segments.is_empty():
			continue
		visible_signals[plot_signal.name] = segments
		if not axes.has(axis_id):
			axes[axis_id] = AxisBounds.new()
		var axis_bounds: AxisBounds = axes[axis_id]
		for segment: PackedVector2Array in segments:
			for point: Vector2 in segment:
				axis_bounds.update(point.y)
	var axis_ids: Array = axes.keys()
	axis_ids.sort()

	var axis_slot_widths: Array[float] = []
	var margin_left: float = 8.0
	for axis_key: Variant in axis_ids:
		var axis_id: int = int(axis_key)
		var axis_signals: Array = signals_by_axis.get(axis_id, [])
		var slot_width: float = AXIS_LABEL_WIDTH + _axis_bars_width(axis_id, axis_signals)
		axis_slot_widths.append(slot_width)
		margin_left += slot_width

	var rect := Rect2(margin_left, 16.0, size.x - margin_left - 20.0, size.y - 46.0)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return

	var primary_bounds: AxisBounds = null
	var primary_step: float = 0.0
	if not axis_ids.is_empty():
		var first_axis_id: int = int(axis_ids[0])
		primary_bounds = _resolve_axis_bounds(first_axis_id, axes[first_axis_id])
		axes[first_axis_id] = primary_bounds
		primary_step = _axis_tick_steps.get(first_axis_id, 0.0)

	_draw_time_grid(rect)
	if show_horizontal_grid:
		_draw_horizontal_grid(rect, primary_bounds, primary_step)

	var cursor_x: float = 8.0
	var i: int = 0
	while i < axis_ids.size():
		var axis_id: int = int(axis_ids[i])
		var bounds: AxisBounds = axes[axis_id] if i == 0 else _resolve_axis_bounds(axis_id, axes[axis_id])
		axes[axis_id] = bounds
		var tick_step: float = _axis_tick_steps.get(axis_id, 0.0)
		var slot_width: float = axis_slot_widths[i]
		var axis_signals: Array = signals_by_axis.get(axis_id, [])
		var bars_width: float = _axis_bars_width(axis_id, axis_signals)
		var axis_x: float = cursor_x + slot_width - bars_width - 2.0
		_draw_value_axis(rect, axis_x, axis_id, bounds, tick_step)
		_draw_axis_value_bars(rect, axis_x, axis_id, bounds, axis_signals)
		cursor_x += slot_width
		i += 1

	var plot_clip := Rect2(rect.position, rect.size)
	var polygon := PackedVector2Array([
		plot_clip.position,
		Vector2(plot_clip.end.x, plot_clip.position.y),
		plot_clip.end,
		Vector2(plot_clip.position.x, plot_clip.end.y)
	])
	for signal_name: String in visible_signals:
		var plot_signal: PlotSignal = signals[signal_name]
		var bounds: AxisBounds = axes[plot_signal.axis_id]
		var segments: Array = visible_signals[signal_name]
		for segment_variant: Variant in segments:
			var segment: PackedVector2Array = segment_variant
			if segment.size() < 2:
				continue
			var points := PackedVector2Array()
			for point: Vector2 in segment:
				points.append(Vector2(
					rect.position.x + point.x / time_window * rect.size.x,
					_value_to_y(rect, point.y, bounds)
				))
			if get_axis_settings(plot_signal.axis_id).mode == AxisScaleMode.FIXED:
				var clipped_list: Array[PackedVector2Array] = Geometry2D.intersect_polyline_with_polygon(points, polygon)
				for clipped: PackedVector2Array in clipped_list:
					if clipped.size() >= 2:
						draw_polyline(clipped, plot_signal.color, 1.5, true)
			else:
				draw_polyline(points, plot_signal.color, 1.5, true)

func _value_to_y(rect: Rect2, value: float, bounds: AxisBounds) -> float:
	var span: float = bounds.max_v - bounds.min_v
	if is_zero_approx(span):
		return rect.end.y
	return rect.end.y - (value - bounds.min_v) / span * rect.size.y

func _draw_axis_value_bars(rect: Rect2, axis_x: float, axis_id: int,
		bounds: AxisBounds, axis_signals: Array) -> void:
	if not show_axis_value_bars or axis_signals.is_empty():
		return
	var settings: AxisSettings = get_axis_settings(axis_id)
	if not settings.show_value_bars:
		return
	var lane_count: int = axis_signals.size()
	var lane_width: float = axis_value_bar_width
	var lane_pitch: float = lane_width + axis_value_bar_gap
	var lane_start_x: float = axis_x + axis_value_bar_offset
	var zero_y: float = _value_to_y(rect, 0.0, bounds)
	var is_fixed: bool = settings.mode == AxisScaleMode.FIXED
	if is_fixed:
		zero_y = clampf(zero_y, rect.position.y, rect.end.y)

	var lane_idx: int = 0
	while lane_idx < lane_count:
		var plot_signal: PlotSignal = axis_signals[lane_idx]
		if plot_signal.count == 0:
			lane_idx += 1
			continue
		var latest_value: float = plot_signal.value_at(plot_signal.count - 1)
		var val_y: float = _value_to_y(rect, latest_value, bounds)
		var top_y: float = minf(zero_y, val_y)
		var bottom_y: float = maxf(zero_y, val_y)
		if is_fixed:
			if bottom_y < rect.position.y or top_y > rect.end.y:
				lane_idx += 1
				continue
			top_y = clampf(top_y, rect.position.y, rect.end.y)
			bottom_y = clampf(bottom_y, rect.position.y, rect.end.y)
		var bar_height: float = bottom_y - top_y
		if bar_height < 0.5:
			bar_height = 1.0
			top_y = clampf(val_y - 0.5, rect.position.y, rect.end.y - 1.0)
		var bar_x: float = lane_start_x + lane_idx * lane_pitch
		var bar_color: Color = plot_signal.color
		bar_color.a *= settings.value_bar_alpha * axis_value_bar_alpha
		draw_rect(Rect2(bar_x, top_y, lane_width, bar_height), bar_color, true)
		lane_idx += 1

func _draw_time_grid(rect: Rect2) -> void:
	var divisions: int = maxi(time_divisions, 1)
	var i: int = 0
	while i <= divisions:
		var fraction: float = float(i) / float(divisions)
		var x: float = rect.position.x + fraction * rect.size.x
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), axis_color)
		draw_string(font, Vector2(x - 15.0, rect.end.y + 18.0),
				"%.1fs" % ((fraction - 1.0) * time_window), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.GRAY)
		i += 1

func _collect_tick_values(bounds: AxisBounds, step: float) -> Array[float]:
	var ticks: Array[float] = []
	var span: float = bounds.max_v - bounds.min_v
	if span <= 0.0 or step <= 0.0:
		ticks.append(bounds.min_v)
		return ticks
	var first_tick: float = ceil((bounds.min_v - step * 1e-6) / step) * step
	var max_ticks: int = 64
	var current: float = first_tick
	var count: int = 0
	while current <= bounds.max_v + step * 1e-6 and count < max_ticks:
		var clamped_tick: float = clampf(current, bounds.min_v, bounds.max_v)
		if ticks.is_empty() or absf(clamped_tick - ticks[ticks.size() - 1]) > step * 0.25:
			ticks.append(clamped_tick)
		current += step
		count += 1
	return ticks

func _draw_horizontal_grid(rect: Rect2, bounds: AxisBounds, step: float) -> void:
	if bounds == null:
		return
	var ticks: Array[float] = _collect_tick_values(bounds, step)
	for tick_value: float in ticks:
		var y: float = _value_to_y(rect, tick_value, bounds)
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), grid_color)

func _format_axis_value_for_step(value: float, step: float) -> String:
	var eps: float = maxf(step * 1e-4, 1e-9)
	if absf(value) <= eps:
		return "0"
	var abs_val: float = absf(value)
	var sign_prefix: String = "-" if value < 0.0 else ""
	if abs_val >= 1e9:
		return "%s%.2fG" % [sign_prefix, abs_val / 1e9]
	if abs_val >= 1e6:
		return "%s%.2fM" % [sign_prefix, abs_val / 1e6]
	if abs_val >= 1e3:
		return "%s%.2fk" % [sign_prefix, abs_val / 1e3]
	var effective_step: float = step if step > 0.0 else abs_val
	var decimals: int = maxi(0, -int(floor(log(effective_step) / log(10.0))))
	if decimals <= 4:
		var fmt: String = "%s%." + str(decimals) + "f"
		return fmt % [sign_prefix, abs_val]
	if abs_val >= 1e-3:
		return "%s%.2fm" % [sign_prefix, abs_val * 1e3]
	if abs_val >= 1e-6:
		return "%s%.2fu" % [sign_prefix, abs_val * 1e6]
	return String.num_scientific(value)

func _draw_value_axis(rect: Rect2, x: float, axis_id: int, bounds: AxisBounds, step: float) -> void:
	draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), axis_color)
	draw_string(font, Vector2(x - 20.0, rect.position.y - 2.0),
			"A%d" % axis_id, HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color.WHITE)
	var ticks: Array[float] = _collect_tick_values(bounds, step)
	for tick_value: float in ticks:
		var y: float = _value_to_y(rect, tick_value, bounds)
		draw_line(Vector2(x - 3.0, y), Vector2(x + 2.0, y), axis_color)
		var label: String = _format_axis_value_for_step(tick_value, step)
		draw_string(font, Vector2(x - 52.0, y + 4.0), label,
				HORIZONTAL_ALIGNMENT_RIGHT, -1, 9, Color.LIGHT_GRAY)
