extends Control

# --- Scenario selection ---
@onready var scenario_selection_vbox_container: VBoxContainer = %ScenarioSelectionVBoxContainer
@onready var scenario_selection_hbox_container: HBoxContainer = %ScenarioSelectionHBoxContainer
@onready var scenario_option_button: OptionButton = %Simulation/ScrollContainer/VBoxContainer/ScenarioOptionButton/OptionButton
@onready var model_viewport_container: SubViewportContainer = %ModelViewportContainer

# --- Hosts ---
@onready var sim_root: Node = %SimRoot
@onready var model_3d_host: Node = %Model3DHost
@onready var drive_state_host: Control = %DriveStateHost
@onready var settings_host: VBoxContainer = %SettingsHost
@onready var tab_container: TabContainer = %SettingsHost/Tabs
@onready var automation_tab: AutomationEditor = %SettingsHost/Tabs/Automation
@onready var simulation_tab: Control = %SettingsHost/Tabs/Simulation
@onready var tab_button_bar: HBoxContainer = %SettingsHost/Buttons

# --- Generic controls ---
@onready var enable_automation: Button = %ControlStrip/ModeSwitch/PLCControl
@onready var pause_button: Button = %ControlStrip/SimPauseButton
@onready var step_button: Button = %ControlStrip/SimStepButton
@onready var license_button: Button = %Simulation/ScrollContainer/VBoxContainer/SimButtons/Licence
@onready var reset_button: Button = %Simulation/ScrollContainer/VBoxContainer/SimButtons/Reset
@onready var time_scale_spinbox: SpinBox = %Simulation/ScrollContainer/VBoxContainer/TimeScaleSpinBox/SpinBox
@onready var physics_rate_spinbox: SpinBox = %Simulation/ScrollContainer/VBoxContainer/PhysicsRateSpinBox/SpinBox
@onready var enable_advanced_checkbox: CheckButton = %Simulation/ScrollContainer/VBoxContainer/AdvancedSettingsCheckbox/CheckButton
@onready var live_plot: LivePlot = %LivePlot
@onready var plot_pause_button: Button = %LivePlotPauseButton

const ABOUT_SCENE: PackedScene = preload("res://user_interface/license/license.tscn")

var _current_scenario_id: StringName = &""
var _loaded_nodes: Array[Node] = []
var _paused: bool = false
var _stepping: bool = false
var _step_source: ScenarioSimulation
var _tab_button_group: ButtonGroup = ButtonGroup.new()
var _tab_entries: Array[Dictionary] = []  # {"node": Control, "title": String, "advanced": bool}

func _ready() -> void:
	_set_scaling()
	get_tree().root.size_changed.connect(_set_scaling)
	
	_populate_scenario_ui()

	# Scenario selection from the settings dropdown
	scenario_option_button.item_selected.connect(func(idx: int) -> void:
		_select_scenario(scenario_option_button.get_item_metadata(idx))
	)

	# Generic controls
	enable_automation.toggled.connect(func(enabled: bool) -> void: automation_tab.is_running = enabled)
	pause_button.toggled.connect(_set_paused)
	step_button.pressed.connect(_step_once)
	step_button.disabled = true
	license_button.pressed.connect(_show_license)
	reset_button.pressed.connect(func() -> void:
		SimHub.reset_all()
		live_plot.clear_data())
	plot_pause_button.toggled.connect(func(paused: bool) -> void:
		live_plot.set_capture_paused(paused)
		plot_pause_button.text = "Resume" if paused else "Pause")

	time_scale_spinbox.value_changed.connect(func(v: float) -> void: Engine.time_scale = v)
	time_scale_spinbox.set_value_no_signal(Engine.time_scale)
	physics_rate_spinbox.value_changed.connect(func(v: float) -> void: Engine.physics_ticks_per_second = int(v))
	physics_rate_spinbox.set_value_no_signal(float(Engine.physics_ticks_per_second))

	enable_advanced_checkbox.toggled.connect(func(_v: bool) -> void:
		_rebuild_tab_buttons()
	)

	# Tab bar: the TabContainer hides its own tabs, the buttons drive it
	_tab_button_group.allow_unpress = false
	_rebuild_tab_buttons()

func _get_scale_factor() -> float:
	# On desktop, calculate physical DPI / OS display scale for separate OS windows
	var current_screen: int = DisplayServer.window_get_current_screen()
	var scale_factor: float = DisplayServer.screen_get_scale(current_screen)
	
	if OS.get_name() != "macOS":
		var screen_dpi: int = DisplayServer.screen_get_dpi(current_screen)
		scale_factor = maxf(scale_factor, screen_dpi / 96.0)
	
	return clampf(scale_factor, 1.0, 3.0)

## Applies DPI-based UI scaling. Runs at startup and whenever the
## display/resolution context changes (rotation, external monitor, etc.).
func _set_scaling() -> void:
	var root: Node = get_tree().root
	
	# 1. Update the scale factor
	root.content_scale_factor = _get_scale_factor()
	
	# 2. Prevent window clipping on desktop platforms
	# If the window isn't maximized or fullscreen, we must ensure it isn't smaller 
	# than the base design resolution multiplied by our new scale factor.
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_WINDOWED:
		# Replace these with your project's actual base design resolution widths/heights
		var base_width: int = ProjectSettings.get_setting("display/window/size/viewport_width")
		var base_height: int = ProjectSettings.get_setting("display/window/size/viewport_height")
		
		var min_width: int = int(base_width * _get_scale_factor())
		var min_height: int = int(base_height * _get_scale_factor())
		
		# Prevent the OS window from shrinking smaller than the required scaled size
		DisplayServer.window_set_min_size(Vector2i(min_width, min_height))
		
		# If the current window size is now too small, expand it to match
		var current_size: Vector2i = DisplayServer.window_get_size()
		if current_size.x < min_width or current_size.y < min_height:
			DisplayServer.window_set_size(Vector2i(min_width, min_height))

	# 3. Force UI containers to recalculate positions immediately
	# This prevents old layout rect caches from clipping elements in the center
	root.propagate_notification(Window.NOTIFICATION_WM_SIZE_CHANGED)

# ---------------------------------------------------------------------------
# Scenario selection UI
# ---------------------------------------------------------------------------

func _populate_scenario_ui() -> void:
	scenario_option_button.clear()
	for child in scenario_selection_hbox_container.get_children():
		child.queue_free()

	for def in ScenarioRegistry.DEFINITIONS:
		# Settings dropdown
		scenario_option_button.add_item(def.display_name)
		scenario_option_button.set_item_metadata(scenario_option_button.item_count - 1, def.id)

		# Start screen button
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text = def.display_name
		button.tooltip_text = def.description
		button.icon = def.thumbnail
		button.pressed.connect(_select_scenario.bind(def.id))
		scenario_selection_hbox_container.add_child(button)

	# No scenario is active yet
	scenario_option_button.select(-1)


func _select_item_by_id(option_button: OptionButton, id: StringName) -> void:
	if String(id).is_empty():
		option_button.select(-1)
		return
	for i in option_button.item_count:
		if option_button.get_item_metadata(i) == id:
			option_button.select(i)
			return
	push_warning("Scenario ID '%s' not found in OptionButton." % id)


# ---------------------------------------------------------------------------
# Scenario loading
# ---------------------------------------------------------------------------

func _select_scenario(id: StringName) -> void:
	if id == _current_scenario_id:
		return

	var def: ScenarioDefinition = ScenarioRegistry.get_by_id(id)
	if def == null:
		push_error("Unknown scenario: %s" % id)
		return

	# 1. Tear down the previous scenario
	_unload_scenario()
	pause_button.button_pressed = false  # Triggers _set_paused(false)

	# 2. Replace all stores with the scenario's set
	SimHub.load_stores(def.stores)
	_current_scenario_id = id

	# 3. Mount: simulation first, so the other scenes can find it
	var simulation := _mount(def.simulation_path, sim_root) as ScenarioSimulation
	_mount(def.model_3d_path, model_3d_host)
	_mount(def.drive_state_path, drive_state_host)
	if simulation == null:
		push_error("Scenario '%s' requires a ScenarioSimulation" % id)
	elif SimHub.configure_diagnostics(simulation, def):
		live_plot.configure_capture(def)
	plot_pause_button.set_pressed_no_signal(false)
	plot_pause_button.text = "Pause"

	_tab_entries.clear()
	for entry in def.settings_tabs:
		var node: Node = _mount(entry.scene_path, tab_container)
		if node == null:
			continue
		_tab_entries.append({
			"node": node,
			"title": entry.title if not entry.title.is_empty() else String(node.name),
			"advanced": entry.advanced,
			"default": entry.default
		})

	# 4. Keep the generic tab last, then rebuild the button bar to match
	tab_container.move_child(simulation_tab, tab_container.get_child_count() - 1)
	_rebuild_tab_buttons(true)
	
	# 5. Load the initial automation code
	automation_tab.lua_editor.text = def.start_code
	enable_automation.set_pressed_no_signal(false)

	_select_item_by_id(scenario_option_button, id)

	scenario_selection_vbox_container.hide()
	model_viewport_container.show()

func _mount(path: String, host: Node) -> Node:
	if path.is_empty():
		return null
	var scene: PackedScene = load(path)
	if scene == null:
		push_error("Could not load: %s" % path)
		return null
	var node: Node = scene.instantiate()
	host.add_child(node)
	_loaded_nodes.append(node)
	return node


func _unload_scenario() -> void:
	if is_instance_valid(_step_source) and _step_source.stepped.is_connected(_finish_single_step):
		_step_source.stepped.disconnect(_finish_single_step)
	_step_source = null
	_stepping = false
	SimHub.clear_diagnostics()
	live_plot.clear()
	# Reverse order: presentation first, simulation last
	for i in range(_loaded_nodes.size() - 1, -1, -1):
		var node: Node = _loaded_nodes[i]
		if is_instance_valid(node):
			node.get_parent().remove_child(node)
			node.queue_free()
	_loaded_nodes.clear()
	_tab_entries.clear()


# ---------------------------------------------------------------------------
# Tab button bar
# ---------------------------------------------------------------------------

func _rebuild_tab_buttons(init: bool = false) -> void:
	for child in tab_button_bar.get_children():
		tab_button_bar.remove_child(child)
		child.queue_free()

	var show_advanced: bool = enable_advanced_checkbox.button_pressed
	var default_button: Button = null

	for entry in _tab_entries:
		if entry["advanced"] and not show_advanced:
			continue
		var button: Button = _create_tab_button(entry["title"], entry["node"])
		if entry["default"]:
			default_button = button

	if not _tab_entries.is_empty():
		_create_tab_button("Automation", automation_tab)

	# Generic tab is always last
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_button_bar.add_child(spacer)
	var sim_button: Button = _create_tab_button("Simulation", simulation_tab)

	var initial: Button = default_button if init and default_button != null else sim_button
	initial.set_pressed_no_signal(true)
	_show_tab(initial.get_meta(&"tab_node"))


func _create_tab_button(title: String, tab: Control) -> Button:
	var button := Button.new()
	button.text = title
	button.toggle_mode = true
	button.button_group = _tab_button_group
	#button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.set_meta(&"tab_node", tab)
	button.pressed.connect(_show_tab.bind(tab))
	settings_host.style_tab_button(button)
	tab_button_bar.add_child(button)
	return button


func _show_tab(tab: Control) -> void:
	var idx: int = tab_container.get_tab_idx_from_control(tab)
	if idx >= 0:
		tab_container.current_tab = idx


# ---------------------------------------------------------------------------
# Pause and step
# ---------------------------------------------------------------------------

func _set_paused(paused: bool) -> void:
	_paused = paused
	sim_root.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
	step_button.disabled = not paused


func _step_once() -> void:
	if not _paused or _stepping:
		return
	_step_source = get_tree().get_first_node_in_group(&"scenario_simulation") as ScenarioSimulation
	if _step_source == null:
		push_error("Cannot single-step without an active simulation")
		return
	_stepping = true
	_step_source.stepped.connect(_finish_single_step, CONNECT_ONE_SHOT)
	sim_root.process_mode = Node.PROCESS_MODE_INHERIT

func _finish_single_step(_delta: float) -> void:
	if _paused:
		sim_root.process_mode = Node.PROCESS_MODE_DISABLED
	_step_source = null
	_stepping = false


# ---------------------------------------------------------------------------
# Licence popup
# ---------------------------------------------------------------------------

func _show_license() -> void:
	var popup: Window = ABOUT_SCENE.instantiate()
	get_tree().root.add_child(popup)
	popup.close_requested.connect(popup.queue_free)

	var label: RichTextLabel = popup.get_node("RichTextLabel")
	label.clear()

	label.append_text("[b]Godot Engine Copyright & License[/b]\n")
	label.append_text("—".repeat(40) + "\n\n")
	label.append_text(Engine.get_license_text() + "\n\n")

	label.append_text("[b]Third-Party Engine Components[/b]\n")
	label.append_text("—".repeat(40) + "\n")

	for component in Engine.get_copyright_info():
		label.append_text("\n[b]" + component["name"] + "[/b]\n")
		for part in component["parts"]:
			for holder in part["copyright"]:
				label.append_text("© " + holder + "\n")
			label.append_text("License: " + part["license"] + "\n")

	popup.popup_centered()
