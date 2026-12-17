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
			var retained := mini(count, capacity)
			var new_times := PackedFloat64Array()
			var new_values := PackedFloat32Array()
			var new_breaks := PackedByteArray()
			new_times.resize(capacity)
			new_values.resize(capacity)
			new_breaks.resize(capacity)
			for i in retained:
				new_times[i] = time_at(count - retained + i)
				new_values[i] = value_at(count - retained + i)
				new_breaks[i] = int(break_at(count - retained + i))
			times = new_times
			values = new_values
			breaks = new_breaks
			count = retained
			_head = 0
		var index := (_head + count) % capacity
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
		var padding := (max_v - min_v) * 0.05
		if is_equal_approx(min_v, max_v):
			padding = maxf(absf(min_v) * 0.05, 0.5)
		min_v -= padding
		max_v += padding

class AxisSettings:
	var mode: AxisScaleMode = AxisScaleMode.EXPAND_ONLY
	var minimum: float = -1.0
	var maximum: float = 1.0
	var observed := AxisBounds.new()
	var expanded := AxisBounds.new()

@export_group("Visuals")
@export var background_color: Color = Color(0.05, 0.05, 0.05, 0.9)
@export var axis_color: Color = Color(0.6, 0.6, 0.6, 0.5)
@export var font: Font = ThemeDB.fallback_font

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

var signals: Dictionary[String, PlotSignal] = {}
var _axis_settings: Dictionary[int, AxisSettings] = {}
var _displayed_bounds: Dictionary[int, AxisBounds] = {}
var capture_paused: bool = false
var _source: ScenarioSimulation
var _definitions: Array[PlotSignalDefinition] = []
var _sample_interval: float = 0.02
var _sample_elapsed: float = 0.0
var _simulation_time: float = 0.0
var _latest_time: float = 0.0
var _new_segment: bool = false
var _redraw_pending: bool = false

func configure_capture(source: ScenarioSimulation, definition: ScenarioDefinition) -> bool:
	clear()
	if not is_instance_valid(source) or definition == null:
		push_error("LivePlot: capture requires a simulation and scenario definition")
		return false
	if definition.plot_signals.is_empty():
		return true
	var diagnostics := source.get_diagnostics()
	if diagnostics == null:
		push_error("LivePlot: scenario did not provide diagnostics")
		return false
	var fields: Dictionary[StringName, int] = {}
	for property in diagnostics.get_property_list():
		fields[property["name"]] = property["type"]
	var names: Dictionary[String, bool] = {}
	for entry in definition.plot_signals:
		if entry == null or entry.title.strip_edges().is_empty():
			push_error("LivePlot: plot signal definitions require a title")
			return false
		if names.has(entry.title):
			push_error("LivePlot: duplicate signal title '%s'" % entry.title)
			return false
		if not fields.has(entry.diagnostic) or fields[entry.diagnostic] not in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL]:
			push_error("LivePlot: '%s' is not a numeric scenario diagnostic" % entry.diagnostic)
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
	for entry in _definitions:
		var plot_signal := PlotSignal.new(entry.title, entry.color, entry.axis)
		plot_signal.enabled = entry.enabled
		signals[entry.title] = plot_signal
	_source = source
	_source.stepped.connect(_on_simulation_stepped)
	signals_changed.emit()
	queue_redraw()
	return true

func clear() -> void:
	if is_instance_valid(_source) and _source.stepped.is_connected(_on_simulation_stepped):
		_source.stepped.disconnect(_on_simulation_stepped)
	_source = null
	_definitions.clear()
	signals.clear()
	_axis_settings.clear()
	_displayed_bounds.clear()
	capture_paused = false
	_simulation_time = 0.0
	_latest_time = 0.0
	_sample_elapsed = 0.0
	_new_segment = false
	signals_changed.emit()
	queue_redraw()

func clear_data() -> void:
	for plot_signal in signals.values():
		plot_signal.clear()
	for settings in _axis_settings.values():
		settings.observed = AxisBounds.new()
		settings.expanded = AxisBounds.new()
	_displayed_bounds.clear()
	_latest_time = _simulation_time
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

func _on_simulation_stepped(delta: float) -> void:
	_simulation_time += delta
	if capture_paused:
		return
	_sample_elapsed += delta
	if _sample_elapsed + 0.000001 < _sample_interval:
		return
	_sample_elapsed = fmod(maxf(_sample_elapsed - _sample_interval, 0.0), _sample_interval)
	var diagnostics := _source.get_diagnostics()
	if diagnostics == null:
		push_error("LivePlot: active scenario lost its diagnostic source")
		clear()
		return
	for entry in _definitions:
		push_data(entry.title, float(diagnostics.get(entry.diagnostic)), _simulation_time, _new_segment)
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
	var time := timestamp if timestamp >= 0.0 else Time.get_ticks_usec() * 1e-6
	if not is_finite(timestamp) or not is_finite(value) or max_points < 2:
		push_error("LivePlot: samples must be finite and capacity must be at least two")
		return
	var plot_signal := signals[signal_name]
	if plot_signal.count > 0 and time < plot_signal.time_at(plot_signal.count - 1):
		push_error("LivePlot: timestamps must be ordered for '%s'" % signal_name)
		return
	plot_signal.append(time, value, max_points, new_segment)
	var settings := get_axis_settings(plot_signal.axis_id)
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
	for plot_signal in signals.values():
		if not ids.has(plot_signal.axis_id):
			ids.append(plot_signal.axis_id)
	ids.sort()
	return ids

func get_axis_settings(axis_id: int) -> AxisSettings:
	if not _axis_settings.has(axis_id):
		_axis_settings[axis_id] = AxisSettings.new()
	return _axis_settings[axis_id]

## Fixed bounds are exact. Expand-only bounds reset on entering the mode or clearing data.
func set_axis_scale(axis_id: int, mode: AxisScaleMode,
		minimum: float = -1.0, maximum: float = 1.0) -> bool:
	if axis_id < 0 or mode not in [AxisScaleMode.AUTO_FIT, AxisScaleMode.EXPAND_ONLY, AxisScaleMode.FIXED]:
		push_error("LivePlot: invalid axis or scaling mode")
		return false
	if mode == AxisScaleMode.FIXED and (not is_finite(minimum) or not is_finite(maximum) or minimum >= maximum):
		push_error("LivePlot: fixed axis limits must be finite with minimum below maximum")
		return false
	var settings := get_axis_settings(axis_id)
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

func get_axis_limits(axis_id: int) -> AxisBounds:
	var settings := get_axis_settings(axis_id)
	var bounds := AxisBounds.new()
	if settings.mode != AxisScaleMode.FIXED and _displayed_bounds.has(axis_id):
		bounds.min_v = _displayed_bounds[axis_id].min_v
		bounds.max_v = _displayed_bounds[axis_id].max_v
	else:
		bounds.min_v = settings.minimum
		bounds.max_v = settings.maximum
	return bounds

func _resolve_axis_bounds(axis_id: int, visible_bounds: AxisBounds) -> AxisBounds:
	var settings := get_axis_settings(axis_id)
	var bounds := AxisBounds.new()
	if settings.mode == AxisScaleMode.FIXED:
		bounds.min_v = settings.minimum
		bounds.max_v = settings.maximum
	else:
		bounds.min_v = visible_bounds.min_v
		bounds.max_v = visible_bounds.max_v
		if settings.mode == AxisScaleMode.EXPAND_ONLY:
			settings.observed.update(bounds.min_v)
			settings.observed.update(bounds.max_v)
			bounds.min_v = settings.observed.min_v
			bounds.max_v = settings.observed.max_v
		bounds.pad()
		if settings.mode == AxisScaleMode.EXPAND_ONLY:
			# Retain padded display limits too, so a changing padding never shrinks an axis.
			settings.expanded.update(bounds.min_v)
			settings.expanded.update(bounds.max_v)
			bounds.min_v = settings.expanded.min_v
			bounds.max_v = settings.expanded.max_v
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
	for i in plot_signal.count:
		var time := plot_signal.time_at(i)
		if time < start_time:
			continue
		if plot_signal.break_at(i) and not points.is_empty():
			segments.append(points)
			points = PackedVector2Array()
		var value := plot_signal.value_at(i)
		if points.is_empty() and i > 0 and not plot_signal.break_at(i):
			var previous_time := plot_signal.time_at(i - 1)
			if previous_time < start_time:
				var fraction := (start_time - previous_time) / (time - previous_time)
				points.append(Vector2(0.0, lerpf(plot_signal.value_at(i - 1), value, fraction)))
		# Relative time preserves precision when callers supply wall-clock timestamps.
		points.append(Vector2(time - start_time, value))
	if not points.is_empty():
		segments.append(points)
	return segments

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), background_color)
	var axes: Dictionary[int, AxisBounds] = {}
	var visible_signals: Dictionary[String, Array] = {}
	var start_time := _latest_time - time_window
	for plot_signal in signals.values():
		if not plot_signal.enabled or plot_signal.count == 0:
			continue
		var segments := _visible_segments(plot_signal, start_time)
		if segments.is_empty():
			continue
		visible_signals[plot_signal.name] = segments
		if not axes.has(plot_signal.axis_id):
			axes[plot_signal.axis_id] = AxisBounds.new()
		for segment in segments:
			for point in segment:
				axes[plot_signal.axis_id].update(point.y)
	var axis_ids: Array = axes.keys()
	axis_ids.sort()
	var margin_left := 10.0 + axis_ids.size() * 60.0
	var rect := Rect2(margin_left, 16.0, size.x - margin_left - 20.0, size.y - 46.0)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	_draw_time_grid(rect)
	for i in axis_ids.size():
		var axis_id: int = axis_ids[i]
		var bounds := _resolve_axis_bounds(axis_id, axes[axis_id])
		axes[axis_id] = bounds
		_draw_value_axis(rect, rect.position.x - i * 60.0 - 5.0, axis_id, bounds)
	for signal_name in visible_signals:
		var plot_signal := signals[signal_name]
		var bounds := axes[plot_signal.axis_id]
		for segment: PackedVector2Array in visible_signals[signal_name]:
			if segment.size() < 2:
				continue
			var points := PackedVector2Array()
			for point in segment:
				points.append(Vector2(rect.position.x + point.x / time_window * rect.size.x,
						rect.end.y - (point.y - bounds.min_v) / (bounds.max_v - bounds.min_v) * rect.size.y))
			if get_axis_settings(plot_signal.axis_id).mode == AxisScaleMode.FIXED:
				var polygon := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
						rect.end, Vector2(rect.position.x, rect.end.y)])
				for clipped in Geometry2D.intersect_polyline_with_polygon(points, polygon):
					if clipped.size() >= 2:
						draw_polyline(clipped, plot_signal.color, 1.5, true)
			else:
				draw_polyline(points, plot_signal.color, 1.5, true)

func _draw_time_grid(rect: Rect2) -> void:
	var divisions := maxi(time_divisions, 1)
	for i in divisions + 1:
		var fraction := float(i) / divisions
		var x := rect.position.x + fraction * rect.size.x
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), axis_color)
		draw_string(font, Vector2(x - 15.0, rect.end.y + 18.0),
				"%.1fs" % ((fraction - 1.0) * time_window), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.GRAY)

func _draw_value_axis(rect: Rect2, x: float, axis_id: int, bounds: AxisBounds) -> void:
	draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), axis_color)
	draw_string(font, Vector2(x - 20.0, rect.position.y - 2.0),
			"A%d" % axis_id, HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color.WHITE)
	for i in 5:
		var fraction := i / 4.0
		var y := rect.end.y - fraction * rect.size.y
		var value := lerpf(bounds.min_v, bounds.max_v, fraction)
		var label := String.num(value, 2) if bounds.max_v - bounds.min_v >= 0.1 \
				else String.num_scientific(value)
		draw_string(font, Vector2(x - 55.0, y + 4.0), label,
				HORIZONTAL_ALIGNMENT_RIGHT, -1, 9, Color.LIGHT_GRAY)
