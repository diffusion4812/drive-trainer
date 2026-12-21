extends Node

class TestSimulation extends ScenarioSimulation:
	var snapshot := DriveDiagnostics.new()
	var reads: int = 0

	func get_diagnostics() -> DriveDiagnostics:
		reads += 1
		return snapshot

	func advance(delta: float, speed: float) -> void:
		before_step.emit(delta)
		snapshot.speed_act = speed
		stepped.emit(delta)

var _failures: int = 0
@onready var root: Window = get_tree().root

func _ready() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _signal(diagnostic: StringName, available: bool = true) -> ScenarioSignalDefinition:
	var entry := ScenarioSignalDefinition.new()
	entry.diagnostic = diagnostic
	entry.unit = "rpm"
	entry.description = "Test measurement."
	entry.automation_available = available
	return entry

func _run() -> void:
	_test_shared_snapshot_and_lua()
	_test_scenarios()
	_test_editor_lifecycle()
	await _test_plot_legend()
	await _test_main_controls()
	SimHub.clear_diagnostics()
	if _failures == 0:
		print("Shared signal tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_shared_snapshot_and_lua() -> void:
	var source := TestSimulation.new()
	root.add_child(source)
	source.snapshot.speed_act = 12.0
	source.snapshot.power_mode = "Motoring"
	var definition := ScenarioDefinition.new()
	definition.signals.assign([
		_signal(&"speed_act"), _signal(&"speed_ref", false),
		_signal(&"power_mode"), _signal(&"integrator_clamped"),
	])
	var plot_entry := PlotSignalDefinition.new()
	plot_entry.signal_definition = definition.signals[0]
	plot_entry.title = "Motor speed"
	definition.plot_signals.append(plot_entry)
	_check(SimHub.configure_diagnostics(source, definition), "Configure shared diagnostics")
	var copy := SimHub.diagnostics
	copy[&"speed_act"] = 999.0
	var catalog := SimHub.get_diagnostic_catalog()
	catalog[&"speed_ref"]["automation_available"] = true
	_check(SimHub.read_diagnostic(&"speed_act") == 12.0, "Snapshot copies must not alter telemetry")

	var store := SimHub.add_store(&"Drive")
	store.define("Interface.SpdRef", 0.0, TYPE_FLOAT, {"min": -100.0, "max": 100.0})
	var lua := LuaState.new()
	lua.open_libraries()
	_check(SimulationLuaAPI.install(lua) == null, "Install Lua API")
	var result: Variant = lua.do_string("""
		assert(sim.read("speed_act") == 12.0)
		assert(sim.read("power_mode") == "Motoring")
		assert(sim.read("integrator_clamped") == false)
		assert(sim.signals().speed_act.unit == "rpm")
		assert(sim.signals().speed_ref == nil)
		local metadata = sim.signals()
		metadata.speed_act.unit = "changed"
		assert(sim.signals().speed_act.unit == "rpm")
		local ok, message = pcall(sim.read, "typo")
		assert(not ok and string.find(message, "Unknown diagnostic"))
		ok, message = pcall(sim.read, "speed_ref")
		assert(not ok and string.find(message, "not available"))
		ok, message = pcall(sim.write, "speed_act", 999)
		assert(not ok and string.find(message, "read%-only"))
		ok, message = pcall(sim.write, "Drive.Interface.Typo", 1)
		assert(not ok and string.find(message, "Unknown command"))
		ok, message = pcall(sim.write, "Drive.Interface.SpdRef", 0/0)
		assert(not ok and string.find(message, "finite number"))
		ok, message = pcall(sim.write, "Drive.Interface.SpdRef", "bad")
		assert(not ok and string.find(message, "finite number"))
		sim.write("Drive.Interface.SpdRef", 200)
		function step(dt)
			previous_speed = sim.read("speed_act")
			sim.write("Drive.Interface.SpdRef", previous_speed)
		end
	""")
	_check(not result is LuaError, "Lua API checks: %s" % str(result))
	_check(store.get_value("Interface.SpdRef") == 100.0, "Commands preserve store clamping")
	_check(not store.has_tag("Interface.Typo"), "Commands must not create undefined tags")
	var plot := LivePlot.new()
	root.add_child(plot)
	_check(plot.configure_capture(definition), "Configure plot from shared catalog")
	var step_fn: LuaFunction = lua.globals["step"]
	var callback := func(delta: float) -> void:
		var step_result: Variant = step_fn.invoke(delta)
		_check(not step_result is LuaError, "Physics-driven Lua step")
	SimHub.automation_step.connect(callback)
	source.advance(0.01, 20.0)
	_check(lua.globals["previous_speed"] == 12.0, "Lua reads previous completed tick")
	_check(store.get_value("Interface.SpdRef") == 12.0, "Lua commands apply before publication")
	source.advance(0.01, 30.0)
	var plotted: LivePlot.PlotSignal = plot.signals["Motor speed"]
	_check(plotted.count == 1 and plotted.value_at(0) == 30.0, "Plot samples the new hub snapshot")
	_check(is_equal_approx(plotted.time_at(0), 0.02), "Plot uses simulation time")
	_check(source.reads == 3, "One diagnostic extraction per tick, shared by Lua and plot")
	plot.set_capture_paused(true)
	source.advance(0.02, 40.0)
	_check(plotted.count == 1 and SimHub.read_diagnostic(&"speed_act") == 40.0,
		"Capture pause does not pause diagnostics or automation")
	plot.set_capture_paused(false)
	source.advance(0.02, 50.0)
	_check(plotted.count == 2 and plotted.break_at(1), "Resume preserves the capture gap")
	SimHub.automation_step.disconnect(callback)
	SimHub.clear_diagnostics()
	_check(plot.signals.is_empty() and SimHub.diagnostics.is_empty(), "Unload clears shared state")
	plot.free()
	source.free()
	SimHub.load_stores([])

func _test_scenarios() -> void:
	for definition: ScenarioDefinition in ScenarioRegistry.DEFINITIONS:
		SimHub.load_stores(definition.stores)
		var scene: PackedScene = load(definition.simulation_path)
		var source := scene.instantiate() as ScenarioSimulation
		root.add_child(source)
		source.set_physics_process(false)
		var layout: StripLayout
		if source is RollingMillSimulation:
			layout = StripLayout.new()
			source.strip_layout = layout
			source.coiler.wound_length = 10.0
			layout.tension_force = 123.0
		_check(SimHub.configure_diagnostics(source, definition), "Configure scenario %s" % definition.id)
		var lua := LuaState.new()
		lua.open_libraries()
		_check(SimulationLuaAPI.install(lua) == null, "Install scenario API")
		var initial_script: Variant = lua.do_string(definition.start_code)
		_check(not initial_script is LuaError, "Scenario starter script compiles")
		var starter_step: LuaFunction = lua.globals["step"]
		_check(starter_step != null, "Both scenarios provide a step function")
		var starter_result: Variant = starter_step.invoke(0.02)
		_check(not starter_result is LuaError, "Scenario starter script runs")
		if definition.id == &"flywheel":
			_check(is_equal_approx(float(SimHub.read("Drive.Interface.SpdRef")),
				100.0 * sin(TAU * 0.5 * 0.02)), "Starter script preserves sine reference")
		else:
			_check(SimHub.read("Rolling Mill.Interface.SpdRef") == 5.0,
				"Rolling mill starter commands the millstand")
			_check(SimHub.read("Rolling Mill.Config.AccRef") == 2.0,
				"Rolling mill starter enables an acceleration ramp")
			_check(SimHub.read("Drive.Interface.SpdRef") == 0.0,
				"Tension above target reduces the initial winding reference")
		if source is RollingMillSimulation:
			var result: Variant = lua.do_string("""
				assert(sim.read("strip_tension_n") == 123.0)
				assert(sim.read("mill_speed_rpm") == 0.0)
				assert(sim.read("coil_diameter_m") == 2 * sim.read("coil_radius_m"))
				assert(sim.read("coil_diameter_m") > 0.6)
				assert(sim.signals().coil_diameter_m.unit == "m")
			""")
			_check(not result is LuaError, "Rolling mill measurements: %s" % str(result))
		var plot := LivePlot.new()
		root.add_child(plot)
		_check(plot.configure_capture(definition), "Configure scenario plot")
		source.call("_physics_process", 0.02)
		for entry: PlotSignalDefinition in definition.plot_signals:
			var signal_data: LivePlot.PlotSignal = plot.signals[entry.title]
			_check(signal_data.count == 1, "Scenario signal captured: %s" % entry.title)
			_check(is_equal_approx(signal_data.value_at(0),
				float(SimHub.read_diagnostic(entry.signal_definition.diagnostic))),
				"Plot and Lua share scenario value: %s" % entry.title)
		var callback := func(delta: float) -> void:
			var result: Variant = starter_step.invoke(delta)
			_check(not result is LuaError, "Example runs on each physics tick")
		SimHub.automation_step.connect(callback)
		for tick in range(1200):
			source.call("_physics_process", 1.0 / 240.0)
		SimHub.automation_step.disconnect(callback)
		_check(is_finite(float(SimHub.read_diagnostic(&"speed_act"))),
			"Example motor speed remains finite")
		if source is RollingMillSimulation:
			_check(source.coiler.wound_length > 10.0 and source.millstand.omega > 0.0,
				"Winding example advances the millstand and grows the coil")
			var speed: float = SimHub.read_diagnostic(&"mill_speed_m_s")
			var tension: float = SimHub.read_diagnostic(&"strip_tension_n")
			var diameter: float = SimHub.read_diagnostic(&"coil_diameter_m")
			var ratio: float = SimHub.read_diagnostic(&"gear_ratio")
			starter_step.invoke(1.0 / 240.0)
			var trim := clampf((100.0 - tension) * 0.0002, -0.02, 0.02)
			_check(is_equal_approx(float(SimHub.read("Drive.Interface.SpdRef")),
				maxf(0.0, speed + trim) * 60.0 * ratio / (PI * diameter)),
				"Winding reference uses actual tension, diameter, and gear ratio")
		elif source is FlywheelSimulation:
			source.motor.omega_r = 200.0 * TAU / 60.0
			source.stepped.emit(0.02)
			starter_step.invoke(0.02)
			_check(SimHub.read("Drive.Interface.State") == Drive.State.IDLE
				and SimHub.read("Drive.Interface.SpdRef") == 0.0,
				"Flywheel example stops on actual overspeed")
			source.motor.omega_r = 0.0
			source.stepped.emit(0.02)
			starter_step.invoke(0.02)
			_check(SimHub.read("Drive.Interface.State") == Drive.State.IDLE,
				"Flywheel overspeed stop stays latched")
		SimHub.clear_diagnostics()
		var old_result: Variant = lua.do_string('return sim.read("speed_act")')
		_check(old_result is LuaError, "Old Lua API cannot read unloaded diagnostics")
		plot.free()
		source.free()
		if layout != null:
			layout.free()
	SimHub.load_stores([])

func _test_editor_lifecycle() -> void:
	var editor := AutomationEditor.new()
	var container := VBoxContainer.new()
	container.name = "VBoxContainer"
	editor.add_child(container)
	var code_edit := LuaCodeEdit.new()
	code_edit.name = "LuaCodeEdit"
	container.add_child(code_edit)
	var buttons := HBoxContainer.new()
	buttons.name = "HBoxContainer"
	container.add_child(buttons)
	var button := Button.new()
	button.name = "Button"
	buttons.add_child(button)
	var label := Label.new()
	label.name = "Label"
	buttons.add_child(label)
	var signals_container := VBoxContainer.new()
	signals_container.name = "Signals"
	container.add_child(signals_container)
	var toggle := CheckButton.new()
	toggle.name = "Toggle"
	toggle.button_pressed = true
	signals_container.add_child(toggle)
	var tree := Tree.new()
	tree.name = "Tree"
	tree.columns = 3
	tree.hide_root = true
	signals_container.add_child(tree)
	var hint := Label.new()
	hint.name = "Hint"
	signals_container.add_child(hint)
	root.add_child(editor)
	var source := TestSimulation.new()
	root.add_child(source)
	var definition := ScenarioDefinition.new()
	definition.signals.assign([_signal(&"speed_act"), _signal(&"speed_ref", false)])
	_check(SimHub.configure_diagnostics(source, definition), "Configure editor diagnostics")
	_check(tree.get_root().get_child_count() == 1
		and tree.get_root().get_child(0).get_text(0) == "speed_act",
		"Signal browser immediately lists only automation-visible signals")
	var row := tree.get_root().get_child(0)
	_check(row.get_text(2) == "rpm" and row.get_tooltip_text(0).contains("Test measurement."),
		"Signal browser displays units and descriptions")
	code_edit.text = "local speed = "
	code_edit.set_caret_column(code_edit.text.length())
	row.select(0)
	tree.item_activated.emit()
	_check(code_edit.text == 'local speed = sim.read("speed_act")',
		"Activating a signal inserts its Lua read expression")
	toggle.button_pressed = false
	_check(not tree.visible and not hint.visible, "Signal browser can collapse")
	toggle.button_pressed = true
	code_edit.text = "elapsed = 0\nfunction step(dt) elapsed = elapsed + dt end"
	editor.is_running = true
	source.advance(0.02, 10.0)
	editor.call("_process", 0.0)
	_check(row.get_text(1).to_float() == 10.0, "Signal browser displays the latest snapshot value")
	_check(is_equal_approx(float(editor.lua.globals["elapsed"]), 0.02), "Editor runs once per physics tick")
	editor.is_running = false
	source.advance(0.02, 20.0)
	_check(is_equal_approx(float(editor.lua.globals["elapsed"]), 0.02), "Disabled automation does not step")
	code_edit.text = 'function step(dt) sim.read("unknown_signal") end'
	_check(editor.compile(code_edit.text), "Compile script with a runtime diagnostic error")
	editor.is_running = true
	source.advance(0.02, 30.0)
	_check(not editor.is_running and editor.status_label.text.begins_with("Runtime Error:"),
		"Invalid Lua reads stop automation and surface the error")
	SimHub.clear_diagnostics()
	_check(not editor.is_compiled and editor.lua == null and editor.step_fn == null,
		"Scenario changes discard compiled Lua and cached references")
	_check(tree.get_root().get_child(0).get_text(0) == "No automation signals available",
		"Unloading clears stale signal browser rows")
	editor.free()
	source.free()

func _test_plot_legend() -> void:
	var plot := LivePlot.new()
	plot.size = Vector2(320.0, 220.0)
	root.add_child(plot)
	plot.add_signal("Motor speed (rpm)", Color.RED)
	plot.add_signal("Hidden signal", Color.BLUE)
	plot.set_signal_enabled("Hidden signal", false)
	plot.add_signal("A very long signal name that must fit inside the plot", Color.YELLOW)
	await get_tree().process_frame
	await get_tree().process_frame
	var legend: PanelContainer = plot.get_node("Legend")
	var ui_theme: Theme = load("res://resources/project_theme.tres")
	_check(legend.get_theme_stylebox("panel") == ui_theme.get_stylebox("panel", "PlotLegend"),
		"Dynamically created plot legends use the shared theme")
	var rows := legend.get_child(0) as VBoxContainer
	_check(legend.visible and rows.get_child_count() == 2,
		"Legend lists enabled signals even before samples arrive")
	var row := rows.get_child(0) as HBoxContainer
	var label := row.get_child(1) as Label
	var swatch := row.get_child(0) as ColorRect
	_check(label.text == "Motor speed (rpm)" and swatch.color == Color.RED,
		"Legend pairs each signal name with its trace color")
	_check(is_equal_approx(legend.position.x + legend.size.x, plot.size.x - 10.0)
		and is_equal_approx(legend.position.y, 10.0),
		"Legend overlays the plot's top-right corner")
	_check(legend.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and label.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Legend does not intercept plot mouse input")
	plot.set_signal_color("Motor speed (rpm)", Color.GREEN)
	plot.set_signal_enabled("Hidden signal", true)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(rows.get_child_count() == 3, "Legend follows signal visibility changes")
	row = rows.get_child(0) as HBoxContainer
	swatch = row.get_child(0) as ColorRect
	_check(swatch.color == Color.GREEN, "Legend follows trace color changes")
	plot.size = Vector2(160.0, 80.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var summary := rows.get_child(rows.get_child_count() - 1) as Label
	_check(summary != null and summary.text == "+2 more",
		"Small plots summarize legend entries rather than overflowing")
	_check(Rect2(Vector2.ZERO, plot.size).encloses(legend.get_rect()),
		"Legend stays inside the plot after resizing")
	var padded_style: StyleBox = legend.get_theme_stylebox("panel").duplicate()
	padded_style.set_content_margin_all(20.0)
	legend.add_theme_stylebox_override("panel", padded_style)
	plot.size = Vector2(160.0, 100.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(rows.get_child_count() == 2 and Rect2(Vector2.ZERO, plot.size).encloses(legend.get_rect()),
		"Legend overflow sizing respects customized theme content margins")
	plot.clear()
	_check(not legend.visible, "Clearing the plot removes the legend")
	plot.free()

func _test_main_controls() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var main: Control = scene.instantiate()
	root.add_child(main)
	main.call("_select_scenario", &"flywheel")
	var editor: AutomationEditor = main.get("automation_tab")
	main.call("_show_tab", editor)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(editor.signal_tree.size.y >= 100.0 and editor.lua_editor.size.y >= 80.0,
		"Automation layout leaves room for both the signal browser and code editor (tree=%s, code=%s)" % [
			editor.signal_tree.size, editor.lua_editor.size])
	var ui_theme: Theme = load("res://resources/project_theme.tres")
	_check(editor.lua_editor.get_theme_stylebox("normal") == ui_theme.get_stylebox("normal", "CodeEdit")
		and editor.signal_tree.get_theme_stylebox("panel") == ui_theme.get_stylebox("panel", "Tree"),
		"The automation editor and signal browser inherit the project theme")
	editor.lua_editor.text = "elapsed = 0\nfunction step(dt) elapsed = elapsed + dt end"
	editor.is_running = true
	var pause_button: Button = main.get("pause_button")
	pause_button.button_pressed = true
	await get_tree().physics_frame
	await get_tree().process_frame
	_check(float(editor.lua.globals["elapsed"]) == 0.0, "Simulation pause also pauses Lua")
	main.call("_step_once")
	await get_tree().physics_frame
	await get_tree().process_frame
	_check(is_equal_approx(float(editor.lua.globals["elapsed"]),
		1.0 / Engine.physics_ticks_per_second), "Single step runs exactly one Lua physics tick")
	await get_tree().physics_frame
	await get_tree().process_frame
	_check(is_equal_approx(float(editor.lua.globals["elapsed"]),
		1.0 / Engine.physics_ticks_per_second), "Single step leaves the simulation paused")
	main.call("_select_scenario", &"rolling_mill")
	_check(editor.lua == null and not editor.is_running, "Switching scenarios resets the editor")
	_check(SimHub.diagnostics.has(&"coil_diameter_m"), "Switching scenarios installs the new catalog")
	var automation_buttons := 0
	var bar: HBoxContainer = main.get("tab_button_bar")
	for child: Node in bar.get_children():
		if child is Button and child.text == "Automation":
			automation_buttons += 1
			_check(child.get_theme_stylebox("pressed") == ui_theme.get_stylebox("tab_selected", "TabContainer"),
				"Generated scenario tab buttons reuse the project tab styles")
	_check(automation_buttons == 1, "Rolling mill exposes exactly one Automation tab button")
	var names: Array[String] = []
	for row: TreeItem in editor.signal_tree.get_root().get_children():
		names.append(row.get_text(0))
	_check(names.has("coil_diameter_m") and names.has("strip_tension_n"),
		"Scenario switching refreshes the signal browser while paused")
	_check(editor.lua_editor.text == ScenarioRegistry.get_by_id(&"rolling_mill").start_code,
		"Rolling mill loads its automation example")
	main.call("_unload_scenario")
	main.free()
